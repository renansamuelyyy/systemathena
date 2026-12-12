#include "gravador.h"
#include <algorithm>
#include <QAudioBuffer>
#include <QClipboard>
#include <QCryptographicHash>
#include <QDBusConnection>
#include <QDBusMessage>
#include <QDBusPendingCall>
#include <QDataStream>
#include <QDateTime>
#include <QDir>
#include <QFile>
#include <QFileInfo>
#include <QGuiApplication>
#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>
#include <QLocale>
#include <QMediaDevices>
#include <QMediaFormat>
#include <QMimeData>
#include <QProcess>
#include <QSaveFile>
#include <QStandardPaths>
#include <QUrl>
#include <cmath>
#include <memory>
#include <QDebug>

namespace
{
const QStringList EXTENSOES = {QStringLiteral("*.ogg"), QStringLiteral("*.opus"), QStringLiteral("*.m4a"), QStringLiteral("*.mp3"),
                               QStringLiteral("*.wav"), QStringLiteral("*.flac"), QStringLiteral("*.oga")};
constexpr int PICOS = 150;

QString pastaCache()
{
    const QString p = QStandardPaths::writableLocation(QStandardPaths::GenericCacheLocation) + QStringLiteral("/athena/gravador");
    QDir().mkpath(p);
    return p;
}

QString chaveCache(const QString &caminho)
{
    const QFileInfo i(caminho);
    const QByteArray k = (i.absoluteFilePath() + QString::number(i.lastModified().toMSecsSinceEpoch()) + QString::number(i.size())).toUtf8();
    return pastaCache() + QLatin1Char('/') + QString::fromLatin1(QCryptographicHash::hash(k, QCryptographicHash::Md5).toHex()) + QStringLiteral(".json");
}

QString textoDuracao(double ms)
{
    const int s = int(ms / 1000);
    const int h = s / 3600, m = s % 3600 / 60, ss = s % 60;
    return h ? QStringLiteral("%1:%2:%3").arg(h).arg(m, 2, 10, QLatin1Char('0')).arg(ss, 2, 10, QLatin1Char('0'))
             : QStringLiteral("%1:%2").arg(m).arg(ss, 2, 10, QLatin1Char('0'));
}

QString textoData(const QDateTime &d)
{
    const QLocale br(QLocale::Portuguese, QLocale::Brazil);
    const qint64 dias = d.date().daysTo(QDate::currentDate());
    const QString hora = d.toString(QStringLiteral("HH:mm"));
    if (dias == 0) return QStringLiteral("hoje, ") + hora;
    if (dias == 1) return QStringLiteral("ontem, ") + hora;
    if (dias < 7) return br.dayName(d.date().dayOfWeek(), QLocale::ShortFormat).remove(QLatin1Char('.')).toLower() + QStringLiteral(", ") + hora;
    return br.toString(d.date(), d.date().year() == QDate::currentDate().year() ? QStringLiteral("d 'de' MMM") : QStringLiteral("d/MM/yyyy"));
}

// reduz uma lista de níveis para PICOS barras (o maior de cada pedaço), de 0 a 1, com o mais alto em 1
QVariantList reduzir(const QList<float> &niveis)
{
    QVariantList r;
    if (niveis.isEmpty()) return r;
    QList<float> b(PICOS, 0.f);
    for (int i = 0; i < PICOS; ++i) {
        const int a = int(qint64(i) * niveis.size() / PICOS), z = std::max(a + 1, int(qint64(i + 1) * niveis.size() / PICOS));
        for (int k = a; k < z && k < niveis.size(); ++k) b[i] = std::max(b[i], niveis[k]);
    }
    const float maior = *std::max_element(b.cbegin(), b.cend());
    for (float v : std::as_const(b)) r.append(maior > 0 ? double(std::sqrt(v / maior)) : 0.0);   // raiz: a fala baixa aparece
    return r;
}
}

Gravador::Gravador(QObject *pai) : QObject(pai)
{
    QString musica = QStandardPaths::writableLocation(QStandardPaths::MusicLocation);
    if (musica.isEmpty()) musica = QDir::homePath() + QStringLiteral("/Música");
    m_pasta = musica + QStringLiteral("/Gravações");
    QDir().mkpath(m_pasta);


    listar();
    QTimer::singleShot(120, this, [this] {
        iniciarMidia();
        if (!m_lista.isEmpty() && m_atual.isEmpty()) setAtual(m_lista.first().toMap().value(QStringLiteral("caminho")).toString());
        else if (!m_atual.isEmpty()) { const QString a = m_atual; m_atual.clear(); setAtual(a); }
    });
}

void Gravador::iniciarMidia()
{
    if (m_player) return;
    m_player = new QMediaPlayer(this);
    m_saida = new QAudioOutput(this);
    m_sessao = new QMediaCaptureSession(this);
    m_gravador = new QMediaRecorder(this);
    m_player->setAudioOutput(m_saida);
    connect(m_player, &QMediaPlayer::positionChanged, this, &Gravador::reproducaoMudou);
    connect(m_player, &QMediaPlayer::durationChanged, this, &Gravador::reproducaoMudou);
    connect(m_player, &QMediaPlayer::playbackStateChanged, this, &Gravador::reproducaoMudou);
    connect(m_player, &QMediaPlayer::playbackRateChanged, this, &Gravador::reproducaoMudou);

    // formato: Opus em Ogg (pequeno e bom para voz); sem ele, AAC em M4A; sem nenhum, WAV
    QMediaFormat f(QMediaFormat::Ogg);
    f.setAudioCodec(QMediaFormat::AudioCodec::Opus);
    if (!f.isSupported(QMediaFormat::Encode)) { f = QMediaFormat(QMediaFormat::Mpeg4Audio); f.setAudioCodec(QMediaFormat::AudioCodec::AAC); }
    if (!f.isSupported(QMediaFormat::Encode)) { f = QMediaFormat(QMediaFormat::Wave); f.setAudioCodec(QMediaFormat::AudioCodec::Wave); }
    m_gravador->setMediaFormat(f);
    m_gravador->setQuality(QMediaRecorder::HighQuality);
    m_gravador->setAudioChannelCount(1);
    m_sessao->setRecorder(m_gravador);
    connect(m_gravador, &QMediaRecorder::recorderStateChanged, this, [this](QMediaRecorder::RecorderState e) {
        if (e != QMediaRecorder::StoppedState || m_arquivoGravando.isEmpty()) return;
        const QString caminho = m_gravador->actualLocation().toLocalFile().isEmpty() ? m_arquivoGravando : m_gravador->actualLocation().toLocalFile();
        const double ms = double(m_relogio.elapsed());
        m_arquivoGravando.clear();
        QTimer::singleShot(150, this, [this, caminho, ms] {
            guardarAnalise(caminho, ms, m_niveis);
            listar();
            setAtual(caminho);
        });
    });
    connect(m_gravador, &QMediaRecorder::errorOccurred, this, [this](QMediaRecorder::Error, const QString &erro) {
        qWarning() << "athena-gravador: erro ao gravar:" << erro;
        Q_EMIT aviso(QStringLiteral("Não deu para gravar: ") + erro);
    });
    auto *dispositivos = new QMediaDevices(this);
    connect(dispositivos, &QMediaDevices::audioInputsChanged, this, &Gravador::microfoneMudou);
    Q_EMIT microfoneMudou();
    Q_EMIT reproducaoMudou();
    analisarProxima();
}

Gravador::~Gravador()
{
    if (m_gravando) pararGravacao();
}

bool Gravador::temMicrofone() const { return m_player && !QMediaDevices::audioInputs().isEmpty(); }
bool Gravador::temCelular() const { return !QStandardPaths::findExecutable(QStringLiteral("kdeconnect-cli")).isEmpty(); }
double Gravador::duracao() const
{
    if (m_player && m_player->duration() > 0) return double(m_player->duration());
    for (const QVariant &v : m_lista)
        if (v.toMap().value(QStringLiteral("caminho")).toString() == m_atual) return v.toMap().value(QStringLiteral("duracao")).toDouble();
    return 0;
}

QVariantMap Gravador::analise(const QString &caminho) const
{
    QFile f(chaveCache(caminho));
    if (!f.open(QIODevice::ReadOnly)) return {};
    return QJsonDocument::fromJson(f.readAll()).object().toVariantMap();
}

void Gravador::guardarAnalise(const QString &caminho, double duracaoMs, const QList<float> &niveis)
{
    QJsonArray p;
    for (const QVariant &v : reduzir(niveis)) p.append(v.toDouble());
    QSaveFile s(chaveCache(caminho));
    if (s.open(QIODevice::WriteOnly)) {
        s.write(QJsonDocument(QJsonObject{{QStringLiteral("duracao"), duracaoMs}, {QStringLiteral("picos"), p}}).toJson(QJsonDocument::Compact));
        s.commit();
    }
}

void Gravador::listar()
{
    QDir d(m_pasta);
    const QFileInfoList arquivos = d.entryInfoList(EXTENSOES, QDir::Files, QDir::Time);
    QVariantList l;
    for (const QFileInfo &i : arquivos) {
        if (i.absoluteFilePath() == m_arquivoGravando) continue;
        const QVariantMap a = analise(i.absoluteFilePath());
        const double ms = a.value(QStringLiteral("duracao")).toDouble();
        if (a.isEmpty() && !m_fila.contains(i.absoluteFilePath())) m_fila.append(i.absoluteFilePath());
        l.append(QVariantMap{{QStringLiteral("caminho"), i.absoluteFilePath()}, {QStringLiteral("nome"), i.completeBaseName()},
                             {QStringLiteral("data"), textoData(i.birthTime().isValid() ? i.birthTime() : i.lastModified())},
                             {QStringLiteral("duracao"), ms}, {QStringLiteral("duracaoTexto"), a.isEmpty() ? QString() : textoDuracao(ms)}});
    }
    m_lista = l;
    Q_EMIT listaMudou();
    // a gravação aberta sumiu (apagada fora daqui) ou nenhuma aberta: abre a mais nova
    bool existe = false;
    for (const QVariant &v : std::as_const(m_lista)) existe = existe || v.toMap().value(QStringLiteral("caminho")).toString() == m_atual;
    if (!existe && !m_lista.isEmpty() && !m_gravando) setAtual(m_lista.first().toMap().value(QStringLiteral("caminho")).toString());
    analisarProxima();
}

void Gravador::analisarProxima()
{
    if (!m_player || m_decoder || m_fila.isEmpty()) return;
    const QString caminho = m_fila.takeFirst();
    if (!QFile::exists(caminho)) { analisarProxima(); return; }
    m_niveisDecodificados.clear();
    m_decoder = new QAudioDecoder(this);
    m_decoder->setSource(QUrl::fromLocalFile(caminho));
    // um nível a cada 50 ms, como na gravação
    auto acumulado = std::make_shared<std::pair<float, qint64>>(0.f, 0);
    connect(m_decoder, &QAudioDecoder::bufferReady, this, [this, acumulado] {
        const QAudioBuffer b = m_decoder->read();
        const QAudioFormat fmt = b.format();
        const int canais = std::max(1, fmt.channelCount());
        const qint64 porBloco = std::max<qint64>(1, fmt.sampleRate() / 20) * canais;
        const int n = b.sampleCount();
        for (int i = 0; i < n; ++i) {
            float v = 0;
            switch (fmt.sampleFormat()) {
            case QAudioFormat::Int16: v = std::abs(b.constData<qint16>()[i]) / 32768.f; break;
            case QAudioFormat::Int32: v = std::abs(float(b.constData<qint32>()[i]) / 2147483648.f); break;
            case QAudioFormat::Float: v = std::abs(b.constData<float>()[i]); break;
            case QAudioFormat::UInt8: v = std::abs((b.constData<quint8>()[i] - 128) / 128.f); break;
            default: break;
            }
            acumulado->first = std::max(acumulado->first, v);
            if (++acumulado->second >= porBloco) { m_niveisDecodificados.append(acumulado->first); acumulado->first = 0; acumulado->second = 0; }
        }
    });
    auto terminar = [this, caminho] {
        const double ms = m_niveisDecodificados.size() * 50.0;
        guardarAnalise(caminho, ms, m_niveisDecodificados);
        m_decoder->deleteLater();
        m_decoder = nullptr;
        for (int i = 0; i < m_lista.size(); ++i) {
            QVariantMap a = m_lista[i].toMap();
            if (a.value(QStringLiteral("caminho")).toString() != caminho) continue;
            a.insert(QStringLiteral("duracao"), ms);
            a.insert(QStringLiteral("duracaoTexto"), textoDuracao(ms));
            m_lista[i] = a;
        }
        Q_EMIT listaMudou();
        if (caminho == m_atual) {   // a onda da gravação aberta ficou pronta agora
            m_picos = analise(caminho).value(QStringLiteral("picos")).toList();
            Q_EMIT atualMudou();
        }
        analisarProxima();
    };
    connect(m_decoder, &QAudioDecoder::finished, this, terminar);
    connect(m_decoder, qOverload<QAudioDecoder::Error>(&QAudioDecoder::error), this, [terminar](QAudioDecoder::Error) { terminar(); });
    m_decoder->start();
}

void Gravador::setAtual(const QString &c)
{
    if (c == m_atual && !c.isEmpty()) return;
    m_atual = c;
    if (!m_player) { m_picos = analise(c).value(QStringLiteral("picos")).toList(); Q_EMIT atualMudou(); return; }
    m_player->stop();
    m_player->setSource(c.isEmpty() ? QUrl() : QUrl::fromLocalFile(c));
    m_player->setPlaybackRate(1.0);
    m_picos = analise(c).value(QStringLiteral("picos")).toList();
    Q_EMIT atualMudou();
    Q_EMIT reproducaoMudou();
}

QString Gravador::nomeNovo() const
{
    for (int i = 1;; ++i) {
        const QString n = QStringLiteral("Gravação %1").arg(i);
        bool existe = false;
        for (const QString &e : EXTENSOES)
            if (QFile::exists(m_pasta + QLatin1Char('/') + n + e.mid(1))) existe = true;
        if (!existe) return n;
    }
}

void Gravador::gravar()
{
    if (m_gravando) return;
    iniciarMidia();
    const QAudioDevice dispositivo = QMediaDevices::defaultAudioInput();
    if (dispositivo.isNull()) { Q_EMIT aviso(QStringLiteral("Nenhum microfone encontrado")); return; }
    m_player->stop();
    const QMediaFormat f = m_gravador->mediaFormat();
    const QString ext = f.fileFormat() == QMediaFormat::Ogg ? QStringLiteral(".ogg") : f.fileFormat() == QMediaFormat::Mpeg4Audio ? QStringLiteral(".m4a") : QStringLiteral(".wav");
    m_arquivoGravando = m_pasta + QLatin1Char('/') + nomeNovo() + ext;
    if (!m_entrada) m_entrada = new QAudioInput(this);
    m_entrada->setDevice(dispositivo);
    m_sessao->setAudioInput(m_entrada);
    m_gravador->setOutputLocation(QUrl::fromLocalFile(m_arquivoGravando));

    // medidor do nível (a onda ao vivo e a onda guardada): outra leitura do mesmo microfone, 16 kHz mono
    QAudioFormat fmt;
    fmt.setSampleRate(16000);
    fmt.setChannelCount(1);
    fmt.setSampleFormat(QAudioFormat::Int16);
    if (!dispositivo.isFormatSupported(fmt)) fmt = dispositivo.preferredFormat();
    m_amostrasPorBloco = std::max(1, fmt.sampleRate() / 20) * std::max(1, fmt.channelCount());
    m_niveis.clear();
    m_picoAtual = 0;
    m_amostrasNoBloco = 0;
    m_medidor = new QAudioSource(dispositivo, fmt, this);
    m_medidorDispositivo = m_medidor->start();
    if (m_medidorDispositivo)
        connect(m_medidorDispositivo, &QIODevice::readyRead, this, [this, fmt] {
            const QByteArray b = m_medidorDispositivo->readAll();
            const int bytes = fmt.bytesPerSample();
            for (int i = 0; i + bytes <= b.size(); i += bytes) {
                float v = 0;
                if (fmt.sampleFormat() == QAudioFormat::Int16) v = std::abs(*reinterpret_cast<const qint16 *>(b.constData() + i)) / 32768.f;
                else if (fmt.sampleFormat() == QAudioFormat::Float) v = std::abs(*reinterpret_cast<const float *>(b.constData() + i));
                else if (fmt.sampleFormat() == QAudioFormat::Int32) v = std::abs(float(*reinterpret_cast<const qint32 *>(b.constData() + i)) / 2147483648.f);
                m_picoAtual = std::max(m_picoAtual, v);
                if (++m_amostrasNoBloco >= m_amostrasPorBloco) {
                    m_niveis.append(m_picoAtual);
                    m_picoAtual = 0;
                    m_amostrasNoBloco = 0;
                    Q_EMIT nivelMudou();
                }
            }
        });
    m_gravador->record();
    m_relogio.start();
    m_gravando = true;
    Q_EMIT gravandoMudou();
    Q_EMIT nivelMudou();
}

void Gravador::pararGravacao()
{
    if (!m_gravando) return;
    m_gravador->stop();
    if (m_medidor) { m_medidor->stop(); m_medidor->deleteLater(); }
    m_gravando = false;
    Q_EMIT gravandoMudou();
}

QVariantList Gravador::aoVivo() const
{
    // as últimas 120 medidas (6 s), da mais velha para a mais nova
    QVariantList r;
    const int ini = std::max(0, int(m_niveis.size()) - 120);
    for (int i = ini; i < m_niveis.size(); ++i) r.append(double(std::min(1.f, std::sqrt(m_niveis[i]) * 1.4f)));
    return r;
}

void Gravador::tocarOuPausar()
{
    if (m_atual.isEmpty() || !m_player) return;
    if (tocando()) m_player->pause();
    else {
        if (m_player->mediaStatus() == QMediaPlayer::EndOfMedia) m_player->setPosition(0);
        m_player->play();
    }
}

void Gravador::buscar(double ms) { if (!m_player) return; m_player->setPosition(qint64(std::clamp(ms, 0.0, std::max(0.0, duracao())))); Q_EMIT reproducaoMudou(); }
void Gravador::pular(double ms) { buscar(posicao() + ms); }

void Gravador::trocarVelocidade()
{
    if (!m_player) return;
    static const QList<double> v = {1.0, 1.5, 2.0, 0.5};
    const int i = std::max(0, int(v.indexOf(m_player->playbackRate())));
    m_player->setPlaybackRate(v[(i + 1) % v.size()]);
}

bool Gravador::renomear(const QString &caminho, const QString &nome)
{
    QString n = nome.trimmed();
    n.remove(QLatin1Char('/'));
    if (n.isEmpty()) return false;
    const QFileInfo i(caminho);
    const QString novo = i.absolutePath() + QLatin1Char('/') + n + QLatin1Char('.') + i.suffix();
    if (novo == caminho) return true;
    if (QFile::exists(novo)) { Q_EMIT aviso(QStringLiteral("Já existe uma gravação com esse nome")); return false; }
    const QVariantMap a = analise(caminho);
    if (!m_player) iniciarMidia();
    const bool tocava = tocando();
    const qint64 pos = m_player->position();
    m_player->setSource(QUrl());
    if (!QFile::rename(caminho, novo)) { setAtual(QString()); setAtual(caminho); return false; }
    QFile::remove(chaveCache(caminho));
    QJsonArray p;   // a análise vai junto (a onda já está pronta; só muda o nome)
    for (const QVariant &x : a.value(QStringLiteral("picos")).toList()) p.append(x.toDouble());
    QSaveFile s(chaveCache(novo));
    if (s.open(QIODevice::WriteOnly)) {
        s.write(QJsonDocument(QJsonObject{{QStringLiteral("duracao"), a.value(QStringLiteral("duracao")).toDouble()}, {QStringLiteral("picos"), p}}).toJson(QJsonDocument::Compact));
        s.commit();
    }
    m_atual.clear();
    listar();
    setAtual(novo);
    m_player->setPosition(pos);
    if (tocava) m_player->play();
    return true;
}

void Gravador::apagar(const QString &caminho)
{
    if (caminho == m_atual) setAtual(QString());
    QFile::remove(chaveCache(caminho));
    if (!QFile::moveToTrash(caminho)) QFile::remove(caminho);
    listar();
    if (m_atual.isEmpty() && !m_lista.isEmpty()) setAtual(m_lista.first().toMap().value(QStringLiteral("caminho")).toString());
}

void Gravador::mostrarNoArquivos(const QString &caminho)
{
    auto m = QDBusMessage::createMethodCall(QStringLiteral("org.freedesktop.FileManager1"), QStringLiteral("/org/freedesktop/FileManager1"),
                                            QStringLiteral("org.freedesktop.FileManager1"), QStringLiteral("ShowItems"));
    m << QStringList{QUrl::fromLocalFile(caminho).toString()} << QString();
    QDBusConnection::sessionBus().asyncCall(m);
}

void Gravador::copiar(const QString &caminho)
{
    auto *d = new QMimeData;
    d->setUrls({QUrl::fromLocalFile(caminho)});
    d->setData(QStringLiteral("x-special/gnome-copied-files"), "copy\n" + QUrl::fromLocalFile(caminho).toEncoded());
    QGuiApplication::clipboard()->setMimeData(d);
    Q_EMIT aviso(QStringLiteral("Copiado. É só colar no Arquivos, no Discord ou no navegador."));
}

void Gravador::enviarAoCelular(const QString &caminho)
{
    auto *p = new QProcess(this);
    connect(p, &QProcess::finished, this, [this, p, caminho] {
        const QString id = QString::fromUtf8(p->readAllStandardOutput()).split(QLatin1Char('\n'), Qt::SkipEmptyParts).value(0).trimmed();
        p->deleteLater();
        if (id.isEmpty()) { Q_EMIT aviso(QStringLiteral("Nenhum celular conectado pelo KDE Connect")); return; }
        QProcess::startDetached(QStringLiteral("kdeconnect-cli"), {QStringLiteral("-d"), id, QStringLiteral("--share"), caminho});
        Q_EMIT aviso(QStringLiteral("Enviando para o celular…"));
    });
    p->start(QStringLiteral("kdeconnect-cli"), {QStringLiteral("-a"), QStringLiteral("--id-only")});
}

void Gravador::criarExemplo(const QString &nome, double segundos)
{
    // "fala" sintética: vogais com entonação, em frases separadas por pausas (só para testar sem microfone)
    const int taxa = 16000;
    const int n = int(segundos * taxa);
    QByteArray pcm(n * 2, 0);
    auto *s = reinterpret_cast<qint16 *>(pcm.data());
    double fase = 0;
    for (int i = 0; i < n; ++i) {
        const double t = double(i) / taxa;
        const double frase = std::fmod(t, 3.1);
        const double env = frase < 2.4 ? std::pow(std::sin(M_PI * frase / 2.4), .6) * (0.55 + 0.45 * std::abs(std::sin(t * 7.3))) : 0.0;
        const double f0 = 130 + 25 * std::sin(t * 1.7) + 12 * std::sin(t * 9.1);
        fase += 2 * M_PI * f0 / taxa;
        double v = 0;
        for (int h = 1; h <= 12; ++h) {
            const double fh = f0 * h;
            const double formante = std::exp(-std::pow((fh - 700) / 260, 2)) + .6 * std::exp(-std::pow((fh - 1200) / 300, 2)) + .15;
            v += formante * std::sin(fase * h) / h;
        }
        s[i] = qint16(std::clamp(v * env * 0.35, -1.0, 1.0) * 32767);
    }
    const QString caminho = m_pasta + QLatin1Char('/') + nome + QStringLiteral(".wav");
    QFile f(caminho);
    if (!f.open(QIODevice::WriteOnly)) return;
    QDataStream d(&f);
    d.setByteOrder(QDataStream::LittleEndian);
    f.write("RIFF");
    d << quint32(36 + pcm.size());
    f.write("WAVEfmt ");
    d << quint32(16) << quint16(1) << quint16(1) << quint32(taxa) << quint32(taxa * 2) << quint16(2) << quint16(16);
    f.write("data");
    d << quint32(pcm.size());
    f.write(pcm);
    f.close();
    listar();
}
