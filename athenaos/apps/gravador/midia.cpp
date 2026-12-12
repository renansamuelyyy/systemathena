// libathena-gravador-midia: a parte do Gravador que usa o Qt Multimedia (ver midia.h)
#include "midia.h"
#include <QAudioBuffer>
#include <QAudioDecoder>
#include <QAudioInput>
#include <QAudioOutput>
#include <QAudioSource>
#include <QMediaCaptureSession>
#include <QMediaDevices>
#include <QMediaFormat>
#include <QMediaPlayer>
#include <QMediaRecorder>
#include <QObject>
#include <QPointer>
#include <QUrl>
#include <algorithm>
#include <cmath>
#include <memory>

class Midia : public QObject, public MidiaGravador
{
    Q_OBJECT
public:
    explicit Midia(QObject *pai) : QObject(pai)
    {
        m_player.setAudioOutput(&m_saida);
        connect(&m_player, &QMediaPlayer::positionChanged, this, &Midia::reproducaoMudou);
        connect(&m_player, &QMediaPlayer::durationChanged, this, &Midia::reproducaoMudou);
        connect(&m_player, &QMediaPlayer::playbackStateChanged, this, &Midia::reproducaoMudou);
        connect(&m_player, &QMediaPlayer::playbackRateChanged, this, &Midia::reproducaoMudou);
        // formato: Opus em Ogg (pequeno e bom para voz); sem ele, AAC em M4A; sem nenhum, WAV
        QMediaFormat f(QMediaFormat::Ogg);
        f.setAudioCodec(QMediaFormat::AudioCodec::Opus);
        if (!f.isSupported(QMediaFormat::Encode)) { f = QMediaFormat(QMediaFormat::Mpeg4Audio); f.setAudioCodec(QMediaFormat::AudioCodec::AAC); }
        if (!f.isSupported(QMediaFormat::Encode)) { f = QMediaFormat(QMediaFormat::Wave); f.setAudioCodec(QMediaFormat::AudioCodec::Wave); }
        m_gravador.setMediaFormat(f);
        m_gravador.setQuality(QMediaRecorder::HighQuality);
        m_gravador.setAudioChannelCount(1);
        m_sessao.setRecorder(&m_gravador);
        connect(&m_gravador, &QMediaRecorder::recorderStateChanged, this, [this](QMediaRecorder::RecorderState e) {
            if (e != QMediaRecorder::StoppedState || m_arquivo.isEmpty()) return;
            const QString c = m_gravador.actualLocation().toLocalFile().isEmpty() ? m_arquivo : m_gravador.actualLocation().toLocalFile();
            m_arquivo.clear();
            Q_EMIT gravacaoTerminou(c);
        });
        connect(&m_gravador, &QMediaRecorder::errorOccurred, this, [this](QMediaRecorder::Error, const QString &e) { Q_EMIT erro(e); });
        connect(&m_dispositivos, &QMediaDevices::audioInputsChanged, this, &Midia::microfoneMudou);
    }

    QObject *objeto() override { return this; }
    bool temMicrofone() const override { return !QMediaDevices::audioInputs().isEmpty(); }
    void setFonte(const QString &c) override
    {
        m_player.stop();
        m_player.setSource(c.isEmpty() ? QUrl() : QUrl::fromLocalFile(c));
        m_player.setPlaybackRate(1.0);
    }
    void tocarOuPausar() override
    {
        if (tocando()) m_player.pause();
        else {
            if (m_player.mediaStatus() == QMediaPlayer::EndOfMedia) m_player.setPosition(0);
            m_player.play();
        }
    }
    void parar() override { m_player.stop(); }
    bool tocando() const override { return m_player.playbackState() == QMediaPlayer::PlayingState; }
    double posicao() const override { return double(m_player.position()); }
    double duracao() const override { return double(m_player.duration()); }
    double velocidade() const override { return m_player.playbackRate(); }
    void setVelocidade(double v) override { m_player.setPlaybackRate(v); }
    void buscar(double ms) override { m_player.setPosition(qint64(ms)); }
    QString extensao() const override
    {
        const auto f = m_gravador.mediaFormat().fileFormat();
        return f == QMediaFormat::Ogg ? QStringLiteral(".ogg") : f == QMediaFormat::Mpeg4Audio ? QStringLiteral(".m4a") : QStringLiteral(".wav");
    }

    bool gravar(const QString &caminho) override
    {
        const QAudioDevice d = QMediaDevices::defaultAudioInput();
        if (d.isNull()) return false;
        m_player.stop();
        m_arquivo = caminho;
        if (!m_entrada) m_entrada = new QAudioInput(this);
        m_entrada->setDevice(d);
        m_sessao.setAudioInput(m_entrada);
        m_gravador.setOutputLocation(QUrl::fromLocalFile(caminho));
        // medidor do nível (a onda ao vivo e a onda guardada): outra leitura do mesmo microfone, 16 kHz mono
        QAudioFormat fmt;
        fmt.setSampleRate(16000);
        fmt.setChannelCount(1);
        fmt.setSampleFormat(QAudioFormat::Int16);
        if (!d.isFormatSupported(fmt)) fmt = d.preferredFormat();
        const int porBloco = std::max(1, fmt.sampleRate() / 20) * std::max(1, fmt.channelCount());
        m_pico = 0;
        m_noBloco = 0;
        m_medidor = new QAudioSource(d, fmt, this);
        QIODevice *dev = m_medidor->start();
        if (dev)
            connect(dev, &QIODevice::readyRead, this, [this, dev, fmt, porBloco] {
                const QByteArray b = dev->readAll();
                const int bytes = fmt.bytesPerSample();
                for (int i = 0; i + bytes <= b.size(); i += bytes) {
                    float v = 0;
                    if (fmt.sampleFormat() == QAudioFormat::Int16) v = std::abs(*reinterpret_cast<const qint16 *>(b.constData() + i)) / 32768.f;
                    else if (fmt.sampleFormat() == QAudioFormat::Float) v = std::abs(*reinterpret_cast<const float *>(b.constData() + i));
                    else if (fmt.sampleFormat() == QAudioFormat::Int32) v = std::abs(float(*reinterpret_cast<const qint32 *>(b.constData() + i)) / 2147483648.f);
                    m_pico = std::max(m_pico, v);
                    if (++m_noBloco >= porBloco) { Q_EMIT nivel(m_pico); m_pico = 0; m_noBloco = 0; }
                }
            });
        m_gravador.record();
        return true;
    }
    void pararGravacao() override
    {
        m_gravador.stop();
        if (m_medidor) { m_medidor->stop(); m_medidor->deleteLater(); }
    }

    // a onda de uma gravação feita fora daqui: decodifica e guarda um nível a cada 50 ms
    void analisar(const QString &caminho) override
    {
        auto *dec = new QAudioDecoder(this);
        dec->setSource(QUrl::fromLocalFile(caminho));
        auto niveis = std::make_shared<QList<float>>();
        auto acc = std::make_shared<std::pair<float, qint64>>(0.f, 0);
        connect(dec, &QAudioDecoder::bufferReady, this, [dec, niveis, acc] {
            const QAudioBuffer b = dec->read();
            const QAudioFormat fmt = b.format();
            const qint64 porBloco = std::max<qint64>(1, fmt.sampleRate() / 20) * std::max(1, fmt.channelCount());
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
                acc->first = std::max(acc->first, v);
                if (++acc->second >= porBloco) { niveis->append(acc->first); acc->first = 0; acc->second = 0; }
            }
        });
        auto fim = [this, dec, niveis, caminho] {
            dec->deleteLater();
            Q_EMIT analisado(caminho, niveis->size() * 50.0, *niveis);
        };
        connect(dec, &QAudioDecoder::finished, this, fim);
        connect(dec, qOverload<QAudioDecoder::Error>(&QAudioDecoder::error), this, fim);
        dec->start();
    }

Q_SIGNALS:
    void reproducaoMudou();
    void microfoneMudou();
    void nivel(float valor);
    void gravacaoTerminou(const QString &caminho);
    void analisado(const QString &caminho, double ms, const QList<float> &niveis);
    void erro(const QString &texto);

private:
    QMediaPlayer m_player;
    QAudioOutput m_saida;
    QMediaCaptureSession m_sessao;
    QMediaRecorder m_gravador;
    QMediaDevices m_dispositivos;
    QPointer<QAudioInput> m_entrada;
    QPointer<QAudioSource> m_medidor;
    QString m_arquivo;
    float m_pico = 0;
    int m_noBloco = 0;
};

extern "C" Q_DECL_EXPORT MidiaGravador *athena_gravador_midia(QObject *pai) { return new Midia(pai); }

#include "midia.moc"
