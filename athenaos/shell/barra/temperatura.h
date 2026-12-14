#pragma once
// Temperatura do processador e da placa de vídeo na barra (desenho "Athena OS · Barra e doca", prancha 3).
// Lê os sensores do núcleo (hwmon) a cada 3 s: dois arquivos pequenos, sem processo à parte.
// Processador: k10temp (AMD, Tctl), zenpower, coretemp (Intel, "Package id 0"), cpu_thermal (ARM); acpitz em último caso.
// Placa de vídeo: amdgpu, radeon, nouveau, i915/xe. (O driver fechado da NVIDIA não publica em hwmon: aí só o processador.)
// ATHENA_HWMON troca a pasta /sys/class/hwmon (o teste na máquina virtual, que não tem sensores, usa arquivos de mentira).
#include <QDir>
#include <QFile>
#include <QFileInfo>
#include <QObject>
#include <QRegularExpression>
#include <QTimer>

class Temperatura : public QObject
{
    Q_OBJECT
    Q_PROPERTY(int cpu READ cpu NOTIFY mudou)              // °C, -1 se não há sensor
    Q_PROPERTY(int gpu READ gpu NOTIFY mudou)
    Q_PROPERTY(QString nomeCpu READ nomeCpu NOTIFY mudou)
    Q_PROPERTY(QString nomeGpu READ nomeGpu NOTIFY mudou)
public:
    explicit Temperatura(QObject *pai = nullptr) : QObject(pai)
    {
        const QByteArray b = qgetenv("ATHENA_HWMON");
        m_base = b.isEmpty() ? QStringLiteral("/sys/class/hwmon") : QString::fromLocal8Bit(b);
        procurar();
        m_nomeCpu = lerNomeCpu();
        m_relogio.setInterval(3000);
        connect(&m_relogio, &QTimer::timeout, this, &Temperatura::ler);
        if (!m_arqCpu.isEmpty() || !m_arqGpu.isEmpty()) {
            ler();
            m_relogio.start();
        }
    }
    int cpu() const { return m_cpu; }
    int gpu() const { return m_gpu; }
    QString nomeCpu() const { return m_nomeCpu; }
    QString nomeGpu() const { return m_nomeGpu; }

Q_SIGNALS:
    void mudou();

private:
    static QString texto(const QString &arq)
    {
        QFile f(arq);
        return f.open(QIODevice::ReadOnly) ? QString::fromUtf8(f.readAll()).trimmed() : QString();
    }
    // o sensor de temp<N>_input cujo rótulo é um dos preferidos (ou o temp1)
    static QString entrada(const QString &pasta, const QStringList &rotulos)
    {
        const QStringList arqs = QDir(pasta).entryList({QStringLiteral("temp*_input")}, QDir::Files | QDir::System, QDir::Name);
        for (const QString &r : rotulos)
            for (const QString &a : arqs) {
                const QString rot = texto(pasta + QLatin1Char('/') + QString(a).replace(QLatin1String("_input"), QLatin1String("_label")));
                if (rot.compare(r, Qt::CaseInsensitive) == 0) return pasta + QLatin1Char('/') + a;
            }
        if (arqs.contains(QStringLiteral("temp1_input"))) return pasta + QStringLiteral("/temp1_input");
        return arqs.isEmpty() ? QString() : pasta + QLatin1Char('/') + arqs.first();
    }
    void procurar()
    {
        static const QStringList cpus = {QStringLiteral("k10temp"), QStringLiteral("zenpower"), QStringLiteral("coretemp"), QStringLiteral("cpu_thermal"), QStringLiteral("acpitz")};
        static const QStringList gpus = {QStringLiteral("amdgpu"), QStringLiteral("radeon"), QStringLiteral("nouveau"), QStringLiteral("i915"), QStringLiteral("xe")};
        int melhorCpu = 99;
        const QFileInfoList pastas = QDir(m_base).entryInfoList(QDir::Dirs | QDir::NoDotAndDotDot | QDir::System, QDir::Name);
        for (const QFileInfo &p : pastas) {
            const QString pasta = p.absoluteFilePath();
            const QString nome = texto(pasta + QStringLiteral("/name"));
            const int i = cpus.indexOf(nome);
            if (i >= 0 && i < melhorCpu) {
                const QString e = entrada(pasta, {QStringLiteral("Tctl"), QStringLiteral("Tdie"), QStringLiteral("Package id 0")});
                if (!e.isEmpty()) { m_arqCpu = e; melhorCpu = i; }
            }
            if (m_arqGpu.isEmpty() && gpus.contains(nome)) {
                m_arqGpu = entrada(pasta, {QStringLiteral("edge"), QStringLiteral("junction")});
                if (!m_arqGpu.isEmpty()) m_nomeGpu = nomeDaPlaca(pasta + QStringLiteral("/device"));
            }
        }
    }
    void ler()
    {
        const auto graus = [](const QString &arq) {
            if (arq.isEmpty()) return -1;
            bool ok = false;
            const int v = texto(arq).toInt(&ok);
            return ok ? qRound(v / 1000.0) : -1;
        };
        const int c = graus(m_arqCpu), g = graus(m_arqGpu);
        if (c != m_cpu || g != m_gpu) {
            m_cpu = c; m_gpu = g;
            Q_EMIT mudou();
        }
    }
    // "AMD Ryzen 5 5600 6-Core Processor" → "Ryzen 5 5600"; "Intel(R) Core(TM) i5-12400F" → "Core i5-12400F"
    static QString lerNomeCpu()
    {
        const QString info = texto(QStringLiteral("/proc/cpuinfo"));
        const QRegularExpressionMatch m = QRegularExpression(QStringLiteral("^model name\\s*:\\s*(.+)$"), QRegularExpression::MultilineOption).match(info);
        QString n = m.hasMatch() ? m.captured(1) : QString();
        n.remove(QRegularExpression(QStringLiteral("\\((R|TM|tm|r)\\)")));
        n.remove(QRegularExpression(QStringLiteral("^(AMD|Intel)\\s+")));
        n.remove(QRegularExpression(QStringLiteral("\\s+(\\d+-Core|Six-Core|Eight-Core|Quad-Core)?\\s*Processor.*$"), QRegularExpression::CaseInsensitiveOption));
        n.remove(QRegularExpression(QStringLiteral("\\s+(CPU\\s+)?@.*$")));
        n.remove(QRegularExpression(QStringLiteral("\\s+with Radeon.*$"), QRegularExpression::CaseInsensitiveOption));
        return n.simplified();
    }
    // nome da placa pelo banco de nomes do PCI: "Ellesmere [Radeon RX 470/480/570/570X/580/580X/590]" → o que está entre colchetes
    static QString nomeDaPlaca(const QString &dispositivo)
    {
        // as placas AMD mais novas dizem o nome exato (da BIOS da placa)
        const QString exato = texto(dispositivo + QStringLiteral("/product_name"));
        if (!exato.isEmpty()) return exato.simplified();
        const QString vend = texto(dispositivo + QStringLiteral("/vendor")).remove(QStringLiteral("0x"));
        const QString dev = texto(dispositivo + QStringLiteral("/device")).remove(QStringLiteral("0x"));
        if (vend.isEmpty() || dev.isEmpty()) return {};
        for (const QString &banco : {QStringLiteral("/usr/share/misc/pci.ids"), QStringLiteral("/usr/share/hwdata/pci.ids")}) {
            QFile f(banco);
            if (!f.open(QIODevice::ReadOnly)) continue;
            bool noFabricante = false;
            while (!f.atEnd()) {
                const QByteArray l = f.readLine();
                if (l.isEmpty() || l.startsWith('#')) continue;
                if (!l.startsWith('\t')) { noFabricante = l.startsWith(vend.toLatin1()); continue; }
                if (noFabricante && !l.startsWith("\t\t") && l.mid(1, 4) == dev.toLatin1()) {
                    QString n = QString::fromUtf8(l.mid(5)).trimmed();
                    const int a = n.indexOf(QLatin1Char('[')), b = n.lastIndexOf(QLatin1Char(']'));
                    if (a >= 0 && b > a) n = n.mid(a + 1, b - a - 1);
                    // (várias placas com o mesmo chip aparecem juntas, "RX 470/480/570/580": não dá para saber qual é, fica a lista)
                    return n.simplified();
                }
            }
        }
        return {};
    }

    QString m_base, m_arqCpu, m_arqGpu, m_nomeCpu, m_nomeGpu;
    int m_cpu = -1, m_gpu = -1;
    QTimer m_relogio;
};
