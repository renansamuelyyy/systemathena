// libathena-relogio-toque: o som do alarme (Qt Multimedia), carregado só quando um alarme toca. Assim o
// Relógio abre sem carregar a parte de som do Qt.
#include <QDataStream>
#include <QDir>
#include <QFile>
#include <QObject>
#include <QSoundEffect>
#include <QStandardPaths>
#include <QTimer>
#include <QUrl>
#include <algorithm>
#include <cmath>

// Som do alarme: um carrilhão suave gerado aqui mesmo (três notas que somem devagar), repetido até parar,
// começando baixo e subindo em 30 s.
class Toque : public QObject
{
    Q_OBJECT
public:
    explicit Toque(QObject *pai = nullptr);
    Q_INVOKABLE void tocar();
    Q_INVOKABLE void parar();

private:
    QSoundEffect m_som;
    QTimer m_subir;
    double m_volume = .25;
};

Toque::Toque(QObject *pai) : QObject(pai)
{
    const QString pasta = QStandardPaths::writableLocation(QStandardPaths::GenericCacheLocation) + QStringLiteral("/athena");
    QDir().mkpath(pasta);
    const QString arquivo = pasta + QStringLiteral("/alarme-v1.wav");
    if (!QFile::exists(arquivo)) {
        // 3 notas (Mi, Sol, Dó, como um carrilhão), cada uma com harmônicos que somem devagar; 2,4 s no total
        const int taxa = 44100;
        const double notas[3] = {1318.51, 1567.98, 2093.0};
        const double inicio[3] = {0.0, 0.22, 0.44};
        const int n = int(2.4 * taxa);
        QByteArray pcm(n * 2, 0);
        auto *s = reinterpret_cast<qint16 *>(pcm.data());
        for (int i = 0; i < n; ++i) {
            const double t = double(i) / taxa;
            double v = 0;
            for (int k = 0; k < 3; ++k) {
                const double u = t - inicio[k];
                if (u < 0) continue;
                const double ataque = std::min(1.0, u / 0.004);
                const double env = ataque * std::exp(-u * 3.2);
                v += env * (std::sin(2 * M_PI * notas[k] * u) + 0.32 * std::sin(2 * M_PI * notas[k] * 2.0 * u) * std::exp(-u * 4)
                            + 0.12 * std::sin(2 * M_PI * notas[k] * 3.01 * u) * std::exp(-u * 6));
            }
            s[i] = qint16(std::clamp(v * 0.28, -1.0, 1.0) * 32767);
        }
        QFile f(arquivo);
        if (f.open(QIODevice::WriteOnly)) {
            QDataStream d(&f);
            d.setByteOrder(QDataStream::LittleEndian);
            f.write("RIFF");
            d << quint32(36 + pcm.size());
            f.write("WAVEfmt ");
            d << quint32(16) << quint16(1) << quint16(1) << quint32(taxa) << quint32(taxa * 2) << quint16(2) << quint16(16);
            f.write("data");
            d << quint32(pcm.size());
            f.write(pcm);
        }
    }
    m_som.setSource(QUrl::fromLocalFile(arquivo));
    m_som.setLoopCount(QSoundEffect::Infinite);
    m_som.setVolume(float(m_volume));
    m_subir.setInterval(1000);
    connect(&m_subir, &QTimer::timeout, this, [this] {
        m_volume = std::min(1.0, m_volume + 0.025);
        m_som.setVolume(float(m_volume));
        if (m_volume >= 1.0) m_subir.stop();
    });
}

void Toque::tocar()
{
    m_volume = .25;
    m_som.setVolume(float(m_volume));
    m_som.play();
    m_subir.start();
}

void Toque::parar()
{
    m_subir.stop();
    m_som.stop();
}

extern "C" Q_DECL_EXPORT QObject *athena_relogio_toque(QObject *pai) { return new Toque(pai); }

#include "toque.moc"
