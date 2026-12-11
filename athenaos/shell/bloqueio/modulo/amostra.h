#pragma once
// Leitura das estatísticas do computador direto do kernel (/proc e /sys), sem programa externo.
// Usada pela área de trabalho (guarda o histórico de 6 h na memória, em $XDG_RUNTIME_DIR) e pelo app Gráfico
// (os números de agora, a cada segundo, enquanto a janela está aberta).
#include <QDateTime>
#include <QDir>
#include <QElapsedTimer>
#include <QFile>
#include <QHash>
#include <QList>
#include <QString>
#include <QStringList>
#include <algorithm>
#include <cmath>
#include <cstddef>
#include <cstdint>
#include <cstring>
#include <fcntl.h>
#include <unistd.h>

namespace Amostra
{
inline QByteArray lerArquivo(const QString &c, qint64 max = 1 << 20)
{
    QFile f(c);
    return f.open(QIODevice::ReadOnly) ? f.read(max) : QByteArray();
}
inline double numero(const QString &c, double padrao = NAN)
{
    bool ok = false;
    const double v = lerArquivo(c, 64).trimmed().toDouble(&ok);
    return ok ? v : padrao;
}

struct Leitura {
    qint64 t = 0;
    double cpu = NAN;               // % de 0 a 100
    QList<double> nucleos;          // % de cada núcleo
    double memTotal = 0, memUsada = 0, memCache = 0, swapTotal = 0, swapUsada = 0;   // bytes
    double temp = NAN;              // °C do processador
    double ventoinha = NAN;         // rpm
    double rx = NAN, tx = NAN;      // bytes/s
    double leitura = NAN, escrita = NAN;   // bytes/s
    double bateria = NAN;           // %
    QString estadoBateria;          // Charging, Discharging, Full…
};

class Leitor
{
public:
    Leitura ler()
    {
        Leitura r;
        r.t = QDateTime::currentMSecsSinceEpoch();
        const double dt = m_relogio.isValid() ? m_relogio.restart() / 1000.0 : (m_relogio.start(), 0.0);
        lerCpu(r);
        lerMemoria(r);
        lerTemperatura(r);
        lerRede(r, dt);
        lerDiscos(r, dt);
        lerBateria(r);
        return r;
    }

private:
    void lerCpu(Leitura &r)
    {
        const QList<QByteArray> linhas = lerArquivo(QStringLiteral("/proc/stat")).split('\n');
        int n = 0;
        for (const QByteArray &l : linhas) {
            if (!l.startsWith("cpu")) break;
            const QList<QByteArray> c = l.simplified().split(' ');
            if (c.size() < 8) continue;
            quint64 total = 0;
            for (int i = 1; i < c.size() && i <= 8; ++i) total += c[i].toULongLong();
            const quint64 ocioso = c[4].toULongLong() + c[5].toULongLong();
            const bool geral = c[0] == "cpu";
            const int k = geral ? 0 : ++n;
            if (m_cpu.size() <= k) m_cpu.resize(k + 1);
            auto &[t0, o0] = m_cpu[k];
            double uso = NAN;
            if (t0 && total > t0) uso = 100.0 * (1.0 - double(ocioso - o0) / double(total - t0));
            t0 = total;
            o0 = ocioso;
            if (geral) r.cpu = uso;
            else r.nucleos.append(std::isnan(uso) ? 0 : std::clamp(uso, 0.0, 100.0));
        }
        if (!std::isnan(r.cpu)) r.cpu = std::clamp(r.cpu, 0.0, 100.0);
    }
    void lerMemoria(Leitura &r)
    {
        QHash<QByteArray, double> m;
        for (const QByteArray &l : lerArquivo(QStringLiteral("/proc/meminfo")).split('\n')) {
            const int dp = l.indexOf(':');
            if (dp > 0) m.insert(l.left(dp), l.mid(dp + 1).simplified().split(' ').value(0).toDouble() * 1024.0);
        }
        r.memTotal = m.value("MemTotal");
        r.memUsada = r.memTotal - m.value("MemAvailable");
        r.memCache = m.value("Cached") + m.value("Buffers") + m.value("SReclaimable");
        r.swapTotal = m.value("SwapTotal");
        r.swapUsada = r.swapTotal - m.value("SwapFree");
    }
    void lerTemperatura(Leitura &r)
    {
        if (!m_procurouSensor) {
            m_procurouSensor = true;
            const QDir hw(QStringLiteral("/sys/class/hwmon"));
            int melhor = 99;
            static const QStringList preferidos = {QStringLiteral("k10temp"), QStringLiteral("coretemp"), QStringLiteral("zenpower"),
                                                   QStringLiteral("cpu_thermal"), QStringLiteral("soc_thermal"), QStringLiteral("acpitz")};
            for (const QString &d : hw.entryList(QDir::Dirs | QDir::NoDotAndDotDot)) {
                const QString base = hw.filePath(d);
                const QString nome = QString::fromLatin1(lerArquivo(base + QStringLiteral("/name"), 64).trimmed());
                const int p = preferidos.indexOf(nome);
                if (p >= 0 && p < melhor && QFile::exists(base + QStringLiteral("/temp1_input"))) { melhor = p; m_sensor = base + QStringLiteral("/temp1_input"); }
                for (int i = 1; i <= 6 && m_ventoinha.isEmpty(); ++i) {
                    const QString f = base + QStringLiteral("/fan%1_input").arg(i);
                    if (QFile::exists(f)) m_ventoinha = f;
                }
            }
            if (m_sensor.isEmpty()) {
                const QDir tz(QStringLiteral("/sys/class/thermal"));
                for (const QString &d : tz.entryList({QStringLiteral("thermal_zone*")}, QDir::Dirs)) {
                    const QString tipo = QString::fromLatin1(lerArquivo(tz.filePath(d) + QStringLiteral("/type"), 64).trimmed());
                    if (tipo == QLatin1String("x86_pkg_temp") || m_sensor.isEmpty()) m_sensor = tz.filePath(d) + QStringLiteral("/temp");
                }
            }
        }
        if (!m_sensor.isEmpty()) {
            const double v = numero(m_sensor);
            if (!std::isnan(v) && v > 0) r.temp = v / 1000.0;
        }
        if (!m_ventoinha.isEmpty()) r.ventoinha = numero(m_ventoinha);
    }
    void lerRede(Leitura &r, double dt)
    {
        double rx = 0, tx = 0;
        const QList<QByteArray> linhas = lerArquivo(QStringLiteral("/proc/net/dev")).split('\n');
        for (int i = 2; i < linhas.size(); ++i) {
            const int dp = linhas[i].indexOf(':');
            if (dp < 0) continue;
            const QByteArray nome = linhas[i].left(dp).trimmed();
            if (nome == "lo") continue;
            const QList<QByteArray> c = linhas[i].mid(dp + 1).simplified().split(' ');
            if (c.size() < 9) continue;
            rx += c[0].toDouble();
            tx += c[8].toDouble();
        }
        if (dt > 0 && m_rx >= 0) { r.rx = std::max(0.0, (rx - m_rx) / dt); r.tx = std::max(0.0, (tx - m_tx) / dt); }
        m_rx = rx;
        m_tx = tx;
    }
    void lerDiscos(Leitura &r, double dt)
    {
        double lidos = 0, escritos = 0;
        for (const QByteArray &l : lerArquivo(QStringLiteral("/proc/diskstats")).split('\n')) {
            const QList<QByteArray> c = l.simplified().split(' ');
            if (c.size() < 10) continue;
            const QString nome = QString::fromLatin1(c[2]);
            // só os discos inteiros (não as partições, nem loop/ram/zram)
            if (!QFile::exists(QStringLiteral("/sys/block/") + nome) || nome.startsWith(QLatin1String("loop")) || nome.startsWith(QLatin1String("ram"))
                || nome.startsWith(QLatin1String("zram")) || nome.startsWith(QLatin1String("dm-")) || nome.startsWith(QLatin1String("sr")))
                continue;
            lidos += c[5].toDouble() * 512.0;
            escritos += c[9].toDouble() * 512.0;
        }
        if (dt > 0 && m_lidos >= 0) { r.leitura = std::max(0.0, (lidos - m_lidos) / dt); r.escrita = std::max(0.0, (escritos - m_escritos) / dt); }
        m_lidos = lidos;
        m_escritos = escritos;
    }
    void lerBateria(Leitura &r)
    {
        if (!m_procurouBateria) {
            m_procurouBateria = true;
            const QDir ps(QStringLiteral("/sys/class/power_supply"));
            for (const QString &d : ps.entryList(QDir::Dirs | QDir::NoDotAndDotDot | QDir::System))
                if (lerArquivo(ps.filePath(d) + QStringLiteral("/type"), 32).trimmed() == "Battery"
                    && lerArquivo(ps.filePath(d) + QStringLiteral("/scope"), 32).trimmed() != "Device") { m_bateria = ps.filePath(d); break; }
        }
        if (m_bateria.isEmpty()) return;
        r.bateria = numero(m_bateria + QStringLiteral("/capacity"));
        r.estadoBateria = QString::fromLatin1(lerArquivo(m_bateria + QStringLiteral("/status"), 32).trimmed());
    }

    QElapsedTimer m_relogio;
    QList<QPair<quint64, quint64>> m_cpu;
    double m_rx = -1, m_tx = -1, m_lidos = -1, m_escritos = -1;
    bool m_procurouSensor = false, m_procurouBateria = false;
    QString m_sensor, m_ventoinha, m_bateria;
};

// ── histórico de 6 h: anel fixo de registros num arquivo da memória ($XDG_RUNTIME_DIR/athena/estatisticas)
#pragma pack(push, 1)
struct Cabecalho { char magia[4]; quint32 versao, capacidade, escritos, intervaloMs; };
struct Registro { qint64 t; float cpu, memUsada, memTotal, temp, rx, tx, leitura, escrita, bateria; };
#pragma pack(pop)
constexpr quint32 CAPACIDADE = 4320;     // 6 h a cada 5 s
constexpr quint32 INTERVALO_MS = 5000;

inline QString caminhoHistorico()
{
    QByteArray d = qgetenv("XDG_RUNTIME_DIR");
    if (d.isEmpty()) d = "/tmp";
    return QString::fromLocal8Bit(d) + QStringLiteral("/athena/estatisticas");
}

inline QList<Registro> lerHistorico()
{
    QList<Registro> r;
    const QByteArray b = lerArquivo(caminhoHistorico(), 1 << 24);
    if (b.size() < int(sizeof(Cabecalho))) return r;
    Cabecalho c;
    std::memcpy(&c, b.constData(), sizeof c);
    if (std::memcmp(c.magia, "ATE1", 4) != 0 || c.capacidade == 0) return r;
    const quint32 n = std::min(c.escritos, c.capacidade);
    const quint32 inicio = c.escritos > c.capacidade ? c.escritos % c.capacidade : 0;
    for (quint32 i = 0; i < n; ++i) {
        const qsizetype pos = qsizetype(sizeof(Cabecalho)) + qsizetype((inicio + i) % c.capacidade) * qsizetype(sizeof(Registro));
        if (pos + qsizetype(sizeof(Registro)) > b.size()) break;
        Registro g;
        std::memcpy(&g, b.constData() + pos, sizeof g);
        r.append(g);
    }
    return r;
}
}
