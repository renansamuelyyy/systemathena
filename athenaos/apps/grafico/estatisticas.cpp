#include "estatisticas.h"
#include <algorithm>
#include <QDir>
#include <QFileInfo>
#include <QSysInfo>
#include <array>
#include <QSet>
#include <sys/statvfs.h>
#include <unistd.h>

using namespace Amostra;

namespace
{
double ou(double v, double padrao = -1) { return std::isnan(v) ? padrao : v; }

QVariantMap mapa(const Leitura &l)
{
    QVariantList nucleos;
    for (double n : l.nucleos) nucleos.append(n);
    return {{QStringLiteral("cpu"), ou(l.cpu, 0)}, {QStringLiteral("nucleos"), nucleos},
            {QStringLiteral("memTotal"), l.memTotal}, {QStringLiteral("memUsada"), l.memUsada}, {QStringLiteral("memCache"), l.memCache},
            {QStringLiteral("swapTotal"), l.swapTotal}, {QStringLiteral("swapUsada"), l.swapUsada},
            {QStringLiteral("temp"), ou(l.temp)}, {QStringLiteral("ventoinha"), ou(l.ventoinha)},
            {QStringLiteral("rx"), ou(l.rx, 0)}, {QStringLiteral("tx"), ou(l.tx, 0)},
            {QStringLiteral("leitura"), ou(l.leitura, 0)}, {QStringLiteral("escrita"), ou(l.escrita, 0)},
            {QStringLiteral("bateria"), ou(l.bateria)}, {QStringLiteral("estadoBateria"), l.estadoBateria}};
}

double frequenciaMedia()
{
    const QDir d(QStringLiteral("/sys/devices/system/cpu"));
    double soma = 0;
    int n = 0;
    for (const QString &c : d.entryList({QStringLiteral("cpu[0-9]*")}, QDir::Dirs)) {
        const double f = numero(d.filePath(c) + QStringLiteral("/cpufreq/scaling_cur_freq"));
        if (!std::isnan(f)) { soma += f; ++n; }
    }
    if (n) return soma / n / 1e6;   // GHz
    // sem cpufreq (máquina virtual): o "cpu MHz" do /proc/cpuinfo
    for (const QByteArray &l : lerArquivo(QStringLiteral("/proc/cpuinfo")).split('\n'))
        if (l.startsWith("cpu MHz")) return l.mid(l.indexOf(':') + 1).trimmed().toDouble() / 1000.0;
    return 0;
}
}

Estatisticas::Estatisticas(QObject *pai) : QObject(pai)
{
    lerInfo();
    m_leitor.ler();
    m_timer.setInterval(1000);
    connect(&m_timer, &QTimer::timeout, this, &Estatisticas::ler);
    m_timer.start();
    montarSeries();
    QTimer::singleShot(250, this, &Estatisticas::ler);   // a primeira taxa sai da diferença entre duas leituras
}

void Estatisticas::setPeriodo(int s)
{
    if (s == m_periodo || s <= 0) return;
    m_periodo = s;
    montarSeries();
}

void Estatisticas::setVerProcessos(bool v)
{
    if (v == m_verProcessos) return;
    m_verProcessos = v;
    m_cpuProc.clear();
    m_cpuTotalAnterior = 0;
    if (v) lerProcessos();
    Q_EMIT processosMudou();
}

void Estatisticas::ler()
{
    const Leitura l = m_leitor.ler();
    m_agora = mapa(l);
    m_agora.insert(QStringLiteral("frequencia"), frequenciaMedia());
    Registro g{};
    g.t = l.t;
    g.cpu = float(l.cpu); g.memUsada = float(l.memUsada); g.memTotal = float(l.memTotal); g.temp = float(l.temp);
    g.rx = float(l.rx); g.tx = float(l.tx); g.leitura = float(l.leitura); g.escrita = float(l.escrita); g.bateria = float(l.bateria);
    m_recentes.append(g);
    while (m_recentes.size() > 6 * 3600) m_recentes.removeFirst();
    Q_EMIT agoraMudou();
    ++m_ciclo;
    // as séries andam a cada 2 s no período de 5 min e a cada 5 s nos outros
    if (m_ciclo % (m_periodo <= 300 ? 2 : 5) == 0 || m_ciclo < 3) montarSeries();
    if (m_verProcessos && m_ciclo % 2 == 0) lerProcessos();
}

void Estatisticas::montarSeries()
{
    QList<Registro> todos = lerHistorico();
    const qint64 ultimo = todos.isEmpty() ? 0 : todos.last().t;
    for (const Registro &r : std::as_const(m_recentes))
        if (r.t > ultimo) todos.append(r);

    const qint64 agoraMs = QDateTime::currentMSecsSinceEpoch();
    const qint64 inicio = agoraMs - qint64(m_periodo) * 1000;
    const int N = 90;
    const double passo = double(agoraMs - inicio) / N;
    struct Soma { double v = 0; int n = 0; };
    const int campos = 9;
    QList<std::array<Soma, campos>> baldes(N);
    for (const Registro &r : std::as_const(todos)) {
        if (r.t < inicio || r.t > agoraMs) continue;
        const int b = std::clamp(int((r.t - inicio) / passo), 0, N - 1);
        const float v[campos] = {r.cpu, r.memUsada, r.temp, r.rx, r.tx, r.leitura, r.escrita, r.bateria, r.memTotal};
        for (int k = 0; k < campos; ++k)
            if (!std::isnan(v[k])) { baldes[b][k].v += v[k]; ++baldes[b][k].n; }
    }
    int primeiro = -1;
    for (int b = 0; b < N && primeiro < 0; ++b)
        if (baldes[b][0].n) primeiro = b;
    static const char *nomes[campos] = {"cpu", "mem", "temp", "rx", "tx", "leitura", "escrita", "bateria", "memTotal"};
    QVariantMap s;
    double maximos[campos] = {};
    for (int k = 0; k < campos; ++k) {
        QVariantList l;
        if (primeiro >= 0) {
            double anterior = NAN;
            for (int b = primeiro; b < N; ++b) {
                double v = baldes[b][k].n ? baldes[b][k].v / baldes[b][k].n : anterior;
                if (std::isnan(v)) continue;
                anterior = v;
                maximos[k] = std::max(maximos[k], v);
                l.append(v);
            }
            if (l.size() == 1) l.append(l.first());
        }
        s.insert(QLatin1String(nomes[k]), l);
    }
    s.insert(QStringLiteral("inicio"), primeiro < 0 ? 1.0 : double(primeiro) / N);
    s.insert(QStringLiteral("maxRede"), std::max({maximos[3], maximos[4], 50.0 * 1024}) * 1.15);
    s.insert(QStringLiteral("maxDisco"), std::max({maximos[5], maximos[6], 1024.0 * 1024}) * 1.15);
    s.insert(QStringLiteral("maxTemp"), std::max(100.0, maximos[2] * 1.1));
    m_series = s;
    Q_EMIT seriesMudou();
}

void Estatisticas::lerInfo()
{
    QVariantMap i;
    // processador
    QString modelo;
    int nucleos = 0;
    for (const QByteArray &l : lerArquivo(QStringLiteral("/proc/cpuinfo")).split('\n')) {
        if (l.startsWith("model name") && modelo.isEmpty()) modelo = QString::fromUtf8(l.mid(l.indexOf(':') + 1)).simplified();
        if (l.startsWith("processor")) ++nucleos;
    }
    modelo.replace(QStringLiteral("(R)"), QString()).replace(QStringLiteral("(TM)"), QString()).replace(QStringLiteral(" CPU"), QString());
    i.insert(QStringLiteral("modelo"), modelo.simplified());
    i.insert(QStringLiteral("nucleos"), nucleos);
    i.insert(QStringLiteral("ligadoHa"), lerArquivo(QStringLiteral("/proc/uptime"), 64).split(' ').value(0).toDouble());
    i.insert(QStringLiteral("nome"), QSysInfo::machineHostName());

    // sensores de temperatura (todos, com o nome que o kernel dá)
    QVariantList sensores;
    const QDir hw(QStringLiteral("/sys/class/hwmon"));
    for (const QString &d : hw.entryList(QDir::Dirs | QDir::NoDotAndDotDot | QDir::System)) {
        const QString base = hw.filePath(d);
        const QString chip = QString::fromLatin1(lerArquivo(base + QStringLiteral("/name"), 64).trimmed());
        for (int k = 1; k <= 16; ++k) {
            const double v = numero(base + QStringLiteral("/temp%1_input").arg(k));
            if (std::isnan(v) || v <= 0) continue;
            QString rotulo = QString::fromLatin1(lerArquivo(base + QStringLiteral("/temp%1_label").arg(k), 64).trimmed());
            if (rotulo.isEmpty()) rotulo = chip;
            else rotulo = chip + QStringLiteral(" · ") + rotulo;
            sensores.append(QVariantMap{{QStringLiteral("nome"), rotulo}, {QStringLiteral("arquivo"), base + QStringLiteral("/temp%1_input").arg(k)}});
        }
    }
    i.insert(QStringLiteral("sensores"), sensores);

    // discos montados
    QVariantList discos;
    QSet<QString> vistos;
    static const QStringList tipos = {QStringLiteral("ext4"), QStringLiteral("btrfs"), QStringLiteral("xfs"), QStringLiteral("vfat"), QStringLiteral("exfat"),
                                      QStringLiteral("ntfs3"), QStringLiteral("ntfs"), QStringLiteral("fuseblk"), QStringLiteral("f2fs")};
    for (const QByteArray &l : lerArquivo(QStringLiteral("/proc/mounts")).split('\n')) {
        const QList<QByteArray> c = l.split(' ');
        if (c.size() < 3 || !c[0].startsWith("/dev/") || c[0].startsWith("/dev/loop")) continue;
        const QString onde = QString::fromUtf8(c[1]).replace(QStringLiteral("\\040"), QStringLiteral(" "));
        if (!tipos.contains(QString::fromLatin1(c[2])) || onde.startsWith(QLatin1String("/boot")) || vistos.contains(QString::fromLatin1(c[0]))) continue;
        vistos.insert(QString::fromLatin1(c[0]));
        struct statvfs s{};
        if (statvfs(QFile::encodeName(onde).constData(), &s) != 0 || s.f_blocks == 0) continue;
        const double total = double(s.f_blocks) * s.f_frsize, livre = double(s.f_bavail) * s.f_frsize;
        QString nome = onde == QLatin1String("/") ? QStringLiteral("Sistema") : onde == QLatin1String("/home") ? QStringLiteral("Pasta pessoal") : QFileInfo(onde).fileName();
        discos.append(QVariantMap{{QStringLiteral("nome"), nome}, {QStringLiteral("onde"), onde}, {QStringLiteral("total"), total},
                                  {QStringLiteral("livre"), livre}, {QStringLiteral("usado"), total - livre}, {QStringLiteral("tipo"), QString::fromLatin1(c[2])}});
    }
    i.insert(QStringLiteral("discos"), discos);

    // rede: a conexão da rota padrão e o que passou por ela desde que o computador ligou
    QString iface;
    for (const QByteArray &l : lerArquivo(QStringLiteral("/proc/net/route")).split('\n')) {
        const QList<QByteArray> c = l.simplified().split(' ');
        if (c.size() > 2 && c[1] == "00000000") { iface = QString::fromLatin1(c[0]); break; }
    }
    double rx = 0, tx = 0;
    if (!iface.isEmpty()) {
        rx = numero(QStringLiteral("/sys/class/net/%1/statistics/rx_bytes").arg(iface), 0);
        tx = numero(QStringLiteral("/sys/class/net/%1/statistics/tx_bytes").arg(iface), 0);
    }
    const bool semFio = QFile::exists(QStringLiteral("/sys/class/net/%1/wireless").arg(iface)) || QFile::exists(QStringLiteral("/sys/class/net/%1/phy80211").arg(iface));
    i.insert(QStringLiteral("rede"), QVariantMap{{QStringLiteral("interface"), iface}, {QStringLiteral("semFio"), semFio},
                                                 {QStringLiteral("recebido"), rx}, {QStringLiteral("enviado"), tx}});

    // bateria
    const QDir ps(QStringLiteral("/sys/class/power_supply"));
    for (const QString &d : ps.entryList(QDir::Dirs | QDir::NoDotAndDotDot | QDir::System)) {
        const QString b = ps.filePath(d);
        if (lerArquivo(b + QStringLiteral("/type"), 32).trimmed() != "Battery" || lerArquivo(b + QStringLiteral("/scope"), 32).trimmed() == "Device") continue;
        double cheia = numero(b + QStringLiteral("/energy_full")), projeto = numero(b + QStringLiteral("/energy_full_design"));
        if (std::isnan(cheia)) { cheia = numero(b + QStringLiteral("/charge_full")); projeto = numero(b + QStringLiteral("/charge_full_design")); }
        i.insert(QStringLiteral("bateria"), QVariantMap{
            {QStringLiteral("saude"), !std::isnan(cheia) && projeto > 0 ? std::min(100.0, 100.0 * cheia / projeto) : -1.0},
            {QStringLiteral("ciclos"), ou(numero(b + QStringLiteral("/cycle_count")))},
            {QStringLiteral("modelo"), QString::fromUtf8(lerArquivo(b + QStringLiteral("/model_name"), 128).trimmed())}});
        break;
    }
    m_info = i;
    Q_EMIT infoMudou();
}

void Estatisticas::lerProcessos()
{
    // tempo de processador de cada programa desde a última leitura (somando os processos de mesmo nome)
    quint64 total = 0;
    {
        const QList<QByteArray> c = lerArquivo(QStringLiteral("/proc/stat"), 512).split('\n').value(0).simplified().split(' ');
        for (int k = 1; k < c.size() && k <= 8; ++k) total += c[k].toULongLong();
    }
    const long pagina = sysconf(_SC_PAGESIZE);
    struct Prog { double cpu = 0, mem = 0; };
    QHash<QString, Prog> progs;
    QHash<int, quint64> agora;
    const QDir proc(QStringLiteral("/proc"));
    const quint64 dt = m_cpuTotalAnterior && total > m_cpuTotalAnterior ? total - m_cpuTotalAnterior : 0;
    for (const QString &p : proc.entryList(QDir::Dirs | QDir::NoDotAndDotDot)) {
        bool ok = false;
        const int pid = p.toInt(&ok);
        if (!ok) continue;
        const QByteArray st = lerArquivo(QStringLiteral("/proc/%1/stat").arg(pid), 1024);
        const int a = st.indexOf('('), b = st.lastIndexOf(')');
        if (a < 0 || b < 0) continue;
        QString nome = QString::fromUtf8(st.mid(a + 1, b - a - 1));
        const QList<QByteArray> c = st.mid(b + 2).split(' ');
        if (c.size() < 22) continue;
        const quint64 t = c[11].toULongLong() + c[12].toULongLong();
        agora.insert(pid, t);
        const double rss = c[21].toDouble() * pagina;
        if (rss <= 0) continue;   // linhas do kernel
        // nomes de programas mais conhecidos
        if (nome.startsWith(QLatin1String("Isolated")) || nome == QLatin1String("Web Content") || nome == QLatin1String("WebExtensions")
            || nome == QLatin1String("Socket Process") || nome == QLatin1String("RDD Process") || nome == QLatin1String("Privileged Cont"))
            nome = QStringLiteral("firefox");
        Prog &g = progs[nome];
        g.mem += rss;
        if (dt && m_cpuProc.contains(pid)) g.cpu += 100.0 * double(t - std::min(t, m_cpuProc.value(pid))) / double(dt);
    }
    m_cpuProc = agora;
    m_cpuTotalAnterior = total;
    static const QHash<QString, QString> amigaveis = {
        {QStringLiteral("plasmashell"), QStringLiteral("Barra, doca e área de trabalho")}, {QStringLiteral("kwin_wayland"), QStringLiteral("Janelas")},
        {QStringLiteral("Xwayland"), QStringLiteral("Apps X11 (Xwayland)")}, {QStringLiteral("pipewire"), QStringLiteral("Som (PipeWire)")},
        {QStringLiteral("wireplumber"), QStringLiteral("Som (WirePlumber)")}, {QStringLiteral("firefox"), QStringLiteral("Firefox")},
        {QStringLiteral("firefox-esr"), QStringLiteral("Firefox")}, {QStringLiteral("Discord"), QStringLiteral("Discord")},
        {QStringLiteral("athena-grafico"), QStringLiteral("Gráfico")}, {QStringLiteral("athena-arquivo"), QStringLiteral("Arquivos")},
        {QStringLiteral("athena-configur"), QStringLiteral("Configurações")}, {QStringLiteral("athena-mensage"), QStringLiteral("Mensagens")},
        {QStringLiteral("athena-relogio"), QStringLiteral("Relógio")}, {QStringLiteral("athena-gravado"), QStringLiteral("Gravador")},
        {QStringLiteral("wineserver"), QStringLiteral("Programas do Windows")}, {QStringLiteral("kded6"), QStringLiteral("Serviços do KDE")}};
    QVariantList l;
    for (auto it = progs.cbegin(); it != progs.cend(); ++it)
        l.append(QVariantMap{{QStringLiteral("nome"), amigaveis.value(it.key(), it.key())}, {QStringLiteral("cpu"), it.value().cpu},
                             {QStringLiteral("mem"), it.value().mem}});
    m_processos = l;
    Q_EMIT processosMudou();
}

double Estatisticas::lerSensor(const QString &arquivo) const
{
    if (!arquivo.startsWith(QLatin1String("/sys/class/hwmon/"))) return -1;
    const double v = numero(arquivo);
    return std::isnan(v) ? -1 : v / 1000.0;
}
