#include "gravador.h"
#include "../comum/hora.h"
#include <QLibrary>
#include "midia.h"
#include <algorithm>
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
    const QString hora = d.toString(Hora::formato());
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
    if (!m_lista.isEmpty()) setAtual(m_lista.first().toMap().value(QStringLiteral("caminho")).toString());
    // o som (Qt Multimedia) entra depois que a janela aparece
    QTimer::singleShot(150, this, &Gravador::iniciarMidia);
}

Gravador::~Gravador()
{
    if (m_gravando) pararGravacao();
}

void Gravador::iniciarMidia()
{
    if (m_midia) return;
    QLibrary lib(QStringLiteral(ATHENA_LIB) + QStringLiteral("/libathena-gravador-midia"));
    auto criar = reinterpret_cast<CriarMidiaGravador>(lib.resolve(ATHENA_GRAVADOR_MIDIA));
    if (!criar) { qWarning() << "athena-gravador: sem a parte de som:" << lib.errorString(); return; }
    m_midia = criar(this);
    QObject *o = m_midia->objeto();
    connect(o, SIGNAL(reproducaoMudou()), this, SIGNAL(reproducaoMudou()));
    connect(o, SIGNAL(microfoneMudou()), this, SIGNAL(microfoneMudou()));
    connect(o, SIGNAL(nivel(float)), this, SLOT(chegouNivel(float)));
    connect(o, SIGNAL(gravacaoTerminou(QString)), this, SLOT(terminouGravacao(QString)));
    connect(o, SIGNAL(analisado(QString,double,QList<float>)), this, SLOT(terminouAnalise(QString,double,QList<float>)));
    connect(o, SIGNAL(erro(QString)), this, SLOT(deuErro(QString)));
    if (!m_atual.isEmpty()) m_midia->setFonte(m_atual);
    Q_EMIT microfoneMudou();
    Q_EMIT reproducaoMudou();
    analisarProxima();
}

bool Gravador::temMicrofone() const { return m_midia && m_midia->temMicrofone(); }
bool Gravador::temCelular() const { return !QStandardPaths::findExecutable(QStringLiteral("kdeconnect-cli")).isEmpty(); }
bool Gravador::tocando() const { return m_midia && m_midia->tocando(); }
double Gravador::posicao() const { return m_midia ? m_midia->posicao() : 0; }
double Gravador::velocidade() const { return m_midia ? m_midia->velocidade() : 1.0; }
double Gravador::duracao() const
{
    if (m_midia && m_midia->duracao() > 0) return m_midia->duracao();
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
        if (a.isEmpty() && !m_fila.contains(i.absoluteFilePath()) && i.absoluteFilePath() != m_analisando) m_fila.append(i.absoluteFilePath());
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
    if (!m_midia || !m_analisando.isEmpty() || m_fila.isEmpty()) return;
    m_analisando = m_fila.takeFirst();
    if (!QFile::exists(m_analisando)) { m_analisando.clear(); analisarProxima(); return; }
    m_midia->analisar(m_analisando);
}

void Gravador::terminouAnalise(const QString &caminho, double ms, const QList<float> &niveis)
{
    guardarAnalise(caminho, ms, niveis);
    m_analisando.clear();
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
}

void Gravador::setAtual(const QString &c)
{
    if (c == m_atual && !c.isEmpty()) return;
    m_atual = c;
    if (m_midia) m_midia->setFonte(c);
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
    if (!m_midia || !m_midia->temMicrofone()) { Q_EMIT aviso(QStringLiteral("Nenhum microfone encontrado")); return; }
    m_arquivoGravando = m_pasta + QLatin1Char('/') + nomeNovo() + m_midia->extensao();
    m_niveis.clear();
    if (!m_midia->gravar(m_arquivoGravando)) { m_arquivoGravando.clear(); Q_EMIT aviso(QStringLiteral("Nenhum microfone encontrado")); return; }
    m_relogio.start();
    m_gravando = true;
    Q_EMIT gravandoMudou();
    Q_EMIT nivelMudou();
}

void Gravador::chegouNivel(float v)
{
    m_niveis.append(v);
    Q_EMIT nivelMudou();
}

void Gravador::pararGravacao()
{
    if (!m_gravando || !m_midia) return;
    m_duracaoGravada = double(m_relogio.elapsed());
    m_midia->pararGravacao();
    m_gravando = false;
    Q_EMIT gravandoMudou();
}

void Gravador::terminouGravacao(const QString &caminho)
{
    m_arquivoGravando.clear();
    const double ms = m_duracaoGravada;
    QTimer::singleShot(150, this, [this, caminho, ms] {
        guardarAnalise(caminho, ms, m_niveis);
        listar();
        setAtual(caminho);
    });
}

void Gravador::deuErro(const QString &erro)
{
    qWarning() << "athena-gravador: erro no som:" << erro;
    Q_EMIT aviso(QStringLiteral("Não deu para gravar: ") + erro);
}

QVariantList Gravador::aoVivo() const
{
    // as últimas 120 medidas (6 s), da mais velha para a mais nova
    QVariantList r;
    const int ini = std::max(0, int(m_niveis.size()) - 120);
    for (int i = ini; i < m_niveis.size(); ++i) r.append(double(std::min(1.f, std::sqrt(m_niveis[i]) * 1.4f)));
    return r;
}

void Gravador::tocarOuPausar() { if (!m_atual.isEmpty() && m_midia) m_midia->tocarOuPausar(); }
void Gravador::buscar(double ms) { if (!m_midia) return; m_midia->buscar(std::clamp(ms, 0.0, std::max(0.0, duracao()))); Q_EMIT reproducaoMudou(); }
void Gravador::pular(double ms) { buscar(posicao() + ms); }

void Gravador::trocarVelocidade()
{
    if (!m_midia) return;
    static const QList<double> v = {1.0, 1.5, 2.0, 0.5};
    const int i = std::max(0, int(v.indexOf(m_midia->velocidade())));
    m_midia->setVelocidade(v[(i + 1) % v.size()]);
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
    const bool era = caminho == m_atual, tocava = era && tocando();        // (pode ser outra: escreveu o nome e já clicou na seguinte)
    const double pos = posicao();
    if (era && m_midia) m_midia->setFonte(QString());
    if (!QFile::rename(caminho, novo)) { if (era) { m_atual.clear(); setAtual(caminho); } return false; }
    QFile::remove(chaveCache(caminho));
    QJsonArray p;   // a análise vai junto (a onda já está pronta; só muda o nome)
    for (const QVariant &x : a.value(QStringLiteral("picos")).toList()) p.append(x.toDouble());
    QSaveFile s(chaveCache(novo));
    if (s.open(QIODevice::WriteOnly)) {
        s.write(QJsonDocument(QJsonObject{{QStringLiteral("duracao"), a.value(QStringLiteral("duracao")).toDouble()}, {QStringLiteral("picos"), p}}).toJson(QJsonDocument::Compact));
        s.commit();
    }
    if (!era) { listar(); return true; }
    m_atual.clear();
    listar();
    setAtual(novo);
    if (m_midia) {
        m_midia->buscar(pos);
        if (tocava) m_midia->tocarOuPausar();
    }
    return true;
}

void Gravador::apagar(const QString &caminho)
{
    if (caminho == m_atual) { m_atual.clear(); if (m_midia) m_midia->setFonte(QString()); }
    QFile::remove(chaveCache(caminho));
    QString novo;
    if (!QFile::moveToTrash(caminho, &novo)) { Q_EMIT aviso(QStringLiteral("Não deu para mandar para a Lixeira: a gravação continua aqui")); listar(); return; }
    // apagou mais de uma em seguida: o aviso conta todas, e Desfazer traz todas
    const qint64 agora = QDateTime::currentMSecsSinceEpoch(); if (agora - m_apagouEm > 7000) m_apagadas.clear();
    m_apagouEm = agora; m_apagadas.append({caminho, novo});
    Q_EMIT apagou(m_apagadas.size() == 1 ? QStringLiteral("Foi para a Lixeira") : QStringLiteral("%1 gravações foram para a Lixeira").arg(m_apagadas.size()));
    listar();
    if (m_atual.isEmpty() && !m_lista.isEmpty()) setAtual(m_lista.first().toMap().value(QStringLiteral("caminho")).toString());
}

void Gravador::desfazerApagar()
{
    const auto l = m_apagadas; m_apagadas.clear(); m_apagouEm = 0; QString ultima;
    for (const auto &[antes, lixo] : l) {
        QString para = antes; const QFileInfo f(antes);
        for (int k = 2; QFileInfo::exists(para); ++k) para = f.absolutePath() + QLatin1Char('/') + f.completeBaseName() + QStringLiteral(" (%1).").arg(k) + f.suffix();
        if (lixo.isEmpty() || !QFile::rename(lixo, para)) { Q_EMIT aviso(QStringLiteral("Não consegui trazer de volta. Procure na Lixeira")); continue; }
        const QFileInfo t(lixo); QFile::remove(t.dir().absolutePath() + QStringLiteral("/../info/") + t.fileName() + QStringLiteral(".trashinfo")); ultima = para;
    }
    listar(); if (!ultima.isEmpty()) setAtual(ultima);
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
        if (id.isEmpty()) { Q_EMIT aviso(QStringLiteral("Nenhum celular conectado. Ligue um em Configurações, Compartilhamento")); return; }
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
