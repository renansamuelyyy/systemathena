#include "monitor.h"
#include "../comum/ao_ligar.h"
#include "../dialogos/nomes.h"
#include <KApplicationTrader>
#include <QFile>
#include <QFileInfo>
#include <QIcon>
#include <QImage>
#include <QProcess>
#include <QSet>
#include <algorithm>
#include <pwd.h>
#include <signal.h>
#include <unistd.h>

static QString q(const char *t) { return QString::fromUtf8(t); }
static QString tam(double b) { const auto v = [](double x, int c) { return QString::number(x, 'f', c).replace(QLatin1Char('.'), QLatin1Char(',')); }; b /= 1024 * 1024; return b >= 1000 ? v(b / 1024, 1) + q(" GB") : b >= 1 ? v(b, 0) + q(" MB") : b > 0 ? v(b * 1024, 0) + q(" KB") : q("0 MB"); }

void Linhas::por(const QList<QVariantMap> &n)
{
    const QString k = q("id"); const qsizetype antes = m_l.size();
    for (int i = 0; i < n.size(); ++i) {
        if (i < m_l.size() && m_l[i][k] == n[i][k]) { if (m_l[i] != n[i]) { m_l[i] = n[i]; Q_EMIT dataChanged(index(i), index(i)); } continue; }
        int j = -1; for (int x = i + 1; x < m_l.size(); ++x) if (m_l[x][k] == n[i][k]) { j = x; break; }
        if (j >= 0) { beginMoveRows({}, j, j, {}, i); m_l.move(j, i); endMoveRows(); m_l[i] = n[i]; Q_EMIT dataChanged(index(i), index(i)); } else { beginInsertRows({}, i, i); m_l.insert(i, n[i]); endInsertRows(); }
    }
    if (m_l.size() > n.size()) { beginRemoveRows({}, int(n.size()), int(m_l.size()) - 1); m_l.resize(n.size()); endRemoveRows(); } if (antes != m_l.size()) Q_EMIT mudou();
}

Monitor::Monitor(QObject *pai) : QObject(pai), m_c(new Coletor)
{
    qRegisterMetaType<Retrato>(); m_c->moveToThread(&m_fio); connect(&m_fio, &QThread::finished, m_c, &QObject::deleteLater); connect(this, &Monitor::pedir, m_c, &Coletor::medir);
    connect(m_c, &Coletor::pronto, this, [this](const Retrato &r) { m_medindo = false; m_r = r; montar(); Q_EMIT mediu(); });
    m_t.setInterval(2000); connect(&m_t, &QTimer::timeout, this, [this] { if (!m_medindo) { m_medindo = true; Q_EMIT pedir(); } }); m_espera.setSingleShot(true); m_espera.setInterval(60); connect(&m_espera, &QTimer::timeout, this, [this] { montar(); Q_EMIT mediu(); }); m_fio.start(QThread::LowPriority);
}
Monitor::~Monitor() { m_t.stop(); m_fio.quit(); m_fio.wait(); }
void Monitor::setAtivo(bool a) { if (a == m_t.isActive()) return; if (a) { m_t.start(); if (!m_medindo) { m_medindo = true; Q_EMIT pedir(); QTimer::singleShot(500, this, [this] { if (!m_medindo && m_t.isActive()) { m_medindo = true; Q_EMIT pedir(); } }); } } else m_t.stop(); Q_EMIT ativoMudou(); }

// a cor do app na barra sai do ícone dele: o tom que mais aparece
QColor Monitor::cor(const QString &nome)
{
    if (const auto i = m_cores.constFind(nome); i != m_cores.cend()) return *i; double peso[36] = {}, s[36] = {}, v[36] = {}; const QImage im = QIcon::fromTheme(nome, QIcon(nome)).pixmap(32, 32).toImage().convertToFormat(QImage::Format_ARGB32);
    for (int y = 0; y < im.height(); ++y) for (int x = 0; x < im.width(); ++x) { const QColor c = im.pixelColor(x, y); if (c.alpha() < 160 || c.hsvSaturationF() < .3 || c.valueF() < .25) continue; const int h = qBound(0, c.hsvHue() / 10, 35); const double w = c.hsvSaturationF() * c.valueF(); peso[h] += w; s[h] += c.hsvSaturationF() * w; v[h] += c.valueF() * w; }
    int m = 0; for (int i = 1; i < 36; ++i) if (peso[i] > peso[m]) m = i; QColor c = peso[m] < 12 ? QColor(0x3A, 0x3F, 0x4B) : QColor::fromHsvF((m * 10 + 5) / 360., qBound(.55, s[m] / peso[m], .85), qBound(.72, v[m] / peso[m], .98)); m_cores[nome] = c; return c;
}

// nomes que a pessoa entende para as peças do sistema
QPair<QString, QString> Monitor::apelido(const Proc &p)
{
    static const QHash<QString, QPair<QString, QString>> n = [] { QHash<QString, QPair<QString, QString>> h; const char *t[][3] = {{"kwin_wayland", "Janelas", "Desenha as janelas e os efeitos"}, {"kwin_wayland_wr", "Janelas", "Liga de novo as janelas se elas travarem"}, {"plasmashell", "Barra, doca e área de trabalho", "O que aparece na tela da Athena"}, {"ksmserver", "Sessão", "Cuida de entrar e sair"}, {"plasma_session", "Sessão", "Começa a Athena"}, {"startplasma-way", "Sessão", "Começa a Athena"},
        {"kded6", "Ajudantes da Athena", "Teclado, rede e pendrives"}, {"kglobalacceld", "Atalhos do teclado", ""}, {"kactivitymanage", "Histórico de uso", ""}, {"xdg-desktop-por", "Janelas de abrir e salvar", ""}, {"xdg-document-po", "Arquivos dos apps isolados", ""}, {"xdg-permission-", "Permissões dos apps", ""}, {"Xwayland", "Apps antigos", "Deixa rodar programas feitos para o X11"}, {"pipewire", "Som", "Leva o som e a imagem entre os apps"}, {"pipewire-pulse", "Som", "Som dos apps"}, {"wireplumber", "Som", "Escolhe por onde o som sai"},
        {"NetworkManager", "Rede e Wi-Fi", ""}, {"wpa_supplicant", "Wi-Fi", ""}, {"iwd", "Wi-Fi", ""}, {"bluetoothd", "Bluetooth", ""}, {"obexd", "Bluetooth", "Recebe arquivos"}, {"cupsd", "Impressão", ""}, {"cups-browsed", "Impressão", "Acha impressoras na rede"}, {"systemd", "Base do sistema", "Liga e cuida dos outros"}, {"(sd-pam)", "Base do sistema", ""}, {"systemd-journal", "Registro do sistema", ""}, {"systemd-udevd", "Peças do computador", ""}, {"systemd-logind", "Quem entrou", ""}, {"systemd-timesyn", "Hora certa", ""}, {"systemd-resolve", "Endereços da internet", ""}, {"systemd-oomd", "Proteção da memória", ""},
        {"dbus-daemon", "Recados entre os apps", ""}, {"dbus-broker", "Recados entre os apps", ""}, {"dbus-broker-lau", "Recados entre os apps", ""}, {"polkitd", "Permissões", ""}, {"polkit-kde-auth", "Pedido de senha", ""}, {"udisksd", "Discos e pendrives", ""}, {"upowerd", "Bateria", ""}, {"power-profiles-", "Economia de energia", ""}, {"accounts-daemon", "Contas", ""}, {"packagekitd", "Instalar programas", ""}, {"fwupd", "Atualizar as peças", ""}, {"sddm", "Tela de entrada", ""}, {"sddm-helper", "Tela de entrada", ""}, {"ModemManager", "Internet do celular", ""}, {"avahi-daemon", "Aparelhos na rede", ""}, {"zramctl", "Memória extra", ""},
        {"gmenudbusmenupr", "Menus na barra", ""}, {"org_kde_powerde", "Energia e brilho", ""}, {"baloo_file", "Busca de arquivos", ""}, {"baloorunner", "Busca de arquivos", ""}, {"ksystemstats", "Medidores", ""}, {"kaccess", "Acessibilidade", ""}, {"kscreen_backend", "Telas", ""}, {"gvfsd", "Celular e rede nas pastas", ""}, {"at-spi-bus-laun", "Acessibilidade", ""}, {"at-spi2-registr", "Acessibilidade", ""}, {"rtkit-daemon", "Som sem falhas", ""}, {"cron", "Tarefas com hora", ""}, {"ksecretd", "Senhas guardadas", ""}, {"kwalletd6", "Senhas guardadas", ""}, {"dconf-service", "Ajustes dos apps", ""}, {"kdeconnectd", "Celular", "Liga o celular à Athena"}, {"athena-barra-gt", "Menus na barra", "Para apps de fora"}, {"bash", "Comandos", ""}, {"sh", "Comandos", ""}};
        for (const auto &x : t) h[q(x[0])] = {q(x[1]), q(x[2])}; return h; }();
    if (const auto i = n.constFind(p.nome); i != n.cend()) return *i; return {p.nome, {}};
}
QString Monitor::legenda(const Grupo &g) const
{
    QString t = !g.janelas ? q("Em segundo plano") : g.minimizadas == g.janelas ? (g.janelas == 1 ? q("Minimizado") : q("%1 janelas minimizadas").arg(g.janelas)) : g.janelas == 1 ? q("Aberto") : q("%1 janelas").arg(g.janelas);
    if (g.id.startsWith(q("firefox")) || g.id == q("org.mozilla.firefox")) if (m_r.abas > 0) t = m_r.abas == 1 ? q("1 aba aberta") : q("%1 abas abertas").arg(m_r.abas);
    return g.toca ? t + q(", tocando agora") : t;
}
void Monitor::montar()
{
    if (m_r.procs.isEmpty()) return; QHash<int, const Proc *> por; for (const Proc &p : std::as_const(m_r.procs)) por[p.pid] = &p;
    // 1) dono de cada janela; 2) quem nasceu dele; 3) a gaveta em que o sistema abriu o app
    QHash<int, QString> janela; m_g.clear(); m_doApp.clear(); const auto grupo = [&](const QString &id) -> Grupo & { Grupo &g = m_g[id]; if (g.id.isEmpty()) { g.id = id; if (const auto s = Nomes::servico(id)) { g.nome = s->name(); g.icone = s->icon(); } } return g; };
    for (const QVariant &v : std::as_const(m_jan)) { const QVariantMap m = v.toMap(); const int pid = m[q("pid")].toInt(); QString id = m[q("app")].toString(); if (id.endsWith(q(".desktop"))) id.chop(8); if (id.isEmpty()) id = m[q("nome")].toString(); if (!pid || id.isEmpty()) continue; if (const auto s = Nomes::servico(id)) id = s->desktopEntryName(); janela[pid] = id; Grupo &g = grupo(id); if (g.nome.isEmpty()) g.nome = m[q("nome")].toString(); if (g.icone.isEmpty()) g.icone = id; ++g.janelas; if (m[q("minimizada")].toBool()) ++g.minimizadas; }
    static QHash<QString, QString> visivel;      // gaveta → app do menu ("" = peça do sistema)
    for (const Proc &p : std::as_const(m_r.procs)) {
        QString id; int x = p.pid; for (int k = 0; k < 24 && x > 1; ++k) { if (const auto i = janela.constFind(x); i != janela.cend()) { id = *i; break; } const Proc *a = por.value(x); if (!a) break; x = a->pai; }
        if (id.isEmpty() && !p.unidade.isEmpty()) { auto i = visivel.constFind(p.unidade); if (i == visivel.cend()) { const auto s = Nomes::servico(p.unidade); const bool peca = !s || s->noDisplay() || p.unidade.contains(q("plasma")) || p.unidade.startsWith(q("athena-barra")); i = visivel.insert(p.unidade, peca ? QString() : s->desktopEntryName()); } id = *i; }
        if (id.isEmpty() && p.dono == ::getuid()) {        // aberto por um comando: vale o nome do programa
            static const QHash<QString, QString> deExec = [] { QHash<QString, QString> h; static const QSet<QString> geral{q("sh"), q("bash"), q("env"), q("python3"), q("perl"), q("java"), q("flatpak"), q("electron"), q("gjs")}; for (const KService::Ptr &s : KApplicationTrader::query([](const KService::Ptr &s) { return !s->noDisplay(); })) { const QString e = s->exec().section(QLatin1Char(' '), 0, 0).section(QLatin1Char('/'), -1).remove(QLatin1Char('"')); if (!e.isEmpty() && !geral.contains(e) && !h.contains(e)) h[e] = s->desktopEntryName(); } return h; }();
            int x = p.pid; for (int k = 0; k < 24 && x > 1 && id.isEmpty(); ++k) { const Proc *a = por.value(x); if (!a) break; id = deExec.value(a->comando.section(QLatin1Char(' '), 0, 0).section(QLatin1Char('/'), -1)); x = a->pai; }
        }
        if (id.isEmpty()) continue; Grupo &g = grupo(id); g.cpu += p.cpu; g.mem += p.mem; g.pids << p.pid; m_doApp[p.pid] = id; if (m_r.tocando.contains(p.pid)) g.toca = true;
    }
    const auto acha = [this](const QString &a, const QString &b = {}) { return m_busca.isEmpty() || a.contains(m_busca, Qt::CaseInsensitive) || b.contains(m_busca, Qt::CaseInsensitive); };
    const auto antes = [this](const QVariantMap &a, const QVariantMap &b) {          // valores quase iguais não ficam trocando de lugar
        if (m_ordem != q("nome")) { const double u = m_ordem == q("cpu") ? 1 : 6e6; const qint64 x = qRound64(a[m_ordem].toDouble() / u), y = qRound64(b[m_ordem].toDouble() / u); if (x != y) return x > y; } const int c = QString::localeAwareCompare(a[q("nome")].toString(), b[q("nome")].toString()); return c ? c < 0 : a[q("id")].toString() < b[q("id")].toString(); };
    QList<const Grupo *> gs; for (auto i = m_g.cbegin(); i != m_g.cend(); ++i) if (!i->pids.isEmpty()) gs << &*i; std::sort(gs.begin(), gs.end(), [](auto *a, auto *b) { return a->mem > b->mem; }); const double maior = gs.isEmpty() ? 1 : qMax(1., double(gs.first()->mem) * 1.02);
    // a barra: até 3 apps pesados com a cor deles, o resto junto, a Athena e o livre
    m_partes.clear(); qint64 soma = 0, outros = 0; QHash<QString, QColor> cores; QList<QColor> usadas{QColor(0x34, 0x78, 0xF6), QColor(0x8E, 0x95, 0xA6)};
    for (const Grupo *g : std::as_const(gs)) {
        soma += g->mem; if (m_partes.size() < 3 && g->mem > qMax<qint64>(m_r.total / 16, 120 << 20)) {
            QColor c = cor(g->icone); for (int k = 0; k < 8; ++k) { bool perto = false; for (const QColor &u : std::as_const(usadas)) if (u.hsvSaturationF() > .3 && c.hsvSaturationF() > .3) { const int d = qAbs(u.hsvHue() - c.hsvHue()); if (qMin(d, 360 - d) < 16) perto = true; } if (!perto) break; c = QColor::fromHsv((c.hsvHue() + 24) % 360, c.hsvSaturation(), c.value()); }
            usadas << c; cores[g->id] = c; m_partes << QVariantMap{{q("nome"), g->nome}, {q("cor"), c}, {q("mem"), double(g->mem)}};
        } else outros += g->mem;
    }
    if (outros) m_partes << QVariantMap{{q("nome"), m_partes.isEmpty() ? q("Apps") : q("Outros apps")}, {q("cor"), QColor(0x34, 0x78, 0xF6)}, {q("mem"), double(outros)}}; m_partes << QVariantMap{{q("nome"), q("Athena")}, {q("cor"), QColor(0x8E, 0x95, 0xA6)}, {q("mem"), double(qMax<qint64>(0, m_r.usada - soma))}};
    QList<QVariantMap> l; for (const Grupo *g : std::as_const(gs)) if (acha(g->nome, g->id)) l << QVariantMap{{q("id"), g->id}, {q("nome"), g->nome}, {q("icone"), g->icone}, {q("sub"), legenda(*g)}, {q("cpu"), g->cpu}, {q("mem"), double(g->mem)}, {q("cor"), cores.value(g->id, QColor(0x34, 0x78, 0xF6))}, {q("parte"), g->mem / maior}, {q("janelas"), g->janelas}, {q("o"), Nomes::artigo(g->nome, false)}, {q("pode"), true}}; std::sort(l.begin(), l.end(), antes); m_apps.por(l);
    // tudo que está rodando
    l.clear(); qint64 mp = 1; for (const Proc &p : std::as_const(m_r.procs)) mp = qMax(mp, p.mem); static const QSet<QString> essencial{q("kwin_wayland"), q("kwin_wayland_wr"), q("plasmashell"), q("systemd"), q("(sd-pam)"), q("dbus-daemon"), q("dbus-broker"), q("dbus-broker-lau"), q("ksmserver"), q("plasma_session"), q("startplasma-way"), q("sddm"), q("sddm-helper"), q("systemd-logind"), q("systemd-udevd"), q("systemd-journal"), q("polkitd")};
    for (const Proc &p : std::as_const(m_r.procs)) {
        const QString ap = m_doApp.value(p.pid); auto [nome, sobre] = apelido(p); QString icone = q("athena-peca"), sub; const bool meu = p.dono == ::getuid();
        if (!ap.isEmpty()) { const Grupo &g = m_g[ap]; icone = g.icone; const bool mae = g.pids.value(0) == p.pid || m_doApp.value(p.pai) != ap; if (mae && nome == p.nome) { nome = g.nome; sub = p.nome; } else { static const QHash<QString, QString> parte{{q("Isolated Web Co"), q("Página aberta")}, {q("Web Content"), q("Página aberta")}, {q("Privileged Cont"), q("Página do próprio navegador")}, {q("WebExtensions"), q("Extensões")}, {q("Socket Process"), q("Internet")}, {q("RDD Process"), q("Vídeo e som")}, {q("Utility Process"), q("Vídeo e som")}, {q("forkserver"), q("Ajudante")}, {q("QtWebEngineProc"), q("Página aberta")}}; if (const auto i = parte.constFind(p.nome); i != parte.cend()) nome = *i; sub = q("Parte do app ") + g.nome; } }
        else sub = !sobre.isEmpty() ? sobre : meu ? q("Parte da Athena") : q("Do sistema");
        if (nome != p.nome && ap.isEmpty()) sub = sub + q(" (") + p.nome + q(")"); if (!acha(nome, p.nome + QLatin1Char(' ') + sub + QLatin1Char(' ') + QString::number(p.pid))) continue;
        l << QVariantMap{{q("id"), q("p%1").arg(p.pid)}, {q("nome"), nome}, {q("icone"), icone}, {q("sub"), sub}, {q("cpu"), p.cpu}, {q("mem"), double(p.mem)}, {q("cor"), QColor(ap.isEmpty() ? 0x8E95A6 : 0x3478F6)}, {q("parte"), double(p.mem) / double(mp)}, {q("o"), q("“") + nome + q("”")}, {q("pode"), !essencial.contains(p.nome)}, {q("janelas"), 0}};
    }
    std::sort(l.begin(), l.end(), antes); m_tudo.por(l);
}

QVariantMap Monitor::detalhes(const QString &id) const
{
    QVariantMap r; QList<int> pids; if (m_g.contains(id)) { const Grupo &g = m_g[id]; pids = g.pids; r = {{q("nome"), g.nome}, {q("icone"), g.icone}, {q("sub"), legenda(g)}}; } else if (id.startsWith(QLatin1Char('p'))) pids << id.mid(1).toInt(); if (pids.isEmpty()) return r;
    QList<const Proc *> l; for (const Proc &p : m_r.procs) if (pids.contains(p.pid)) l << &p; if (l.isEmpty()) return {}; std::sort(l.begin(), l.end(), [](auto *a, auto *b) { return a->mem > b->mem; });
    double cpu = 0; qint64 mem = 0, lido = 0, gravado = 0; quint64 desde = ~0ull; bool io = false; for (const Proc *p : std::as_const(l)) { cpu += p->cpu; mem += p->mem; desde = qMin(desde, p->inicio); QFile f(q("/proc/%1/io").arg(p->pid)); if (f.open(QIODevice::ReadOnly)) { io = true; for (const QByteArray &x : f.readAll().split('\n')) { if (x.startsWith("read_bytes:")) lido += x.mid(11).trimmed().toLongLong(); else if (x.startsWith("write_bytes:")) gravado += x.mid(12).trimmed().toLongLong(); } } }
    double ligado = 0; { QFile f(q("/proc/uptime")); if (f.open(QIODevice::ReadOnly)) ligado = f.readAll().split(' ').value(0).toDouble(); } const qint64 s = qMax<qint64>(0, qint64(ligado - double(desde) / double(::sysconf(_SC_CLK_TCK)))); const QString ha = s >= 86400 ? q("%1 d %2 h").arg(s / 86400).arg(s % 86400 / 3600) : s >= 3600 ? q("%1 h %2 min").arg(s / 3600).arg(s % 3600 / 60) : s >= 60 ? q("%1 min").arg(s / 60) : q("menos de 1 minuto");
    if (pids.size() == 1 && !r.contains(q("nome"))) { const auto a = apelido(*l.first()); const QString ap = m_doApp.value(l.first()->pid); r[q("nome")] = a.first; r[q("icone")] = ap.isEmpty() ? q("athena-peca") : m_g[ap].icone; r[q("sub")] = a.second.isEmpty() ? q("Processo %1").arg(l.first()->pid) : a.second; }
    QVariantList f{QVariantList{q("Memória"), tam(double(mem))}, QVariantList{q("Processador"), QString::number(cpu, 'f', 1).replace(QLatin1Char('.'), QLatin1Char(',')) + q("%")}, QVariantList{q("Aberto há"), ha}}; if (io) f << QVariant(QVariantList{q("Leu do disco"), tam(double(lido))}) << QVariant(QVariantList{q("Gravou no disco"), tam(double(gravado))});
    if (pids.size() == 1) { const Proc *p = l.first(); const passwd *u = ::getpwuid(p->dono); f << QVariant(QVariantList{q("Usuário"), u ? QString::fromLocal8Bit(u->pw_name) : QString::number(p->dono)}) << QVariant(QVariantList{q("Número"), QString::number(p->pid)}); r[q("comando")] = p->comando; } r[q("fatos")] = f;
    QVariantList ps; if (pids.size() > 1) for (const Proc *p : std::as_const(l)) { QString n = apelido(*p).first; for (const auto &x : m_tudo.index(0).isValid() ? QList<int>{m_tudo.onde(q("p%1").arg(p->pid))} : QList<int>()) if (x >= 0) n = m_tudo.em(x)[q("nome")].toString(); ps << QVariantMap{{q("nome"), n}, {q("pid"), p->pid}, {q("mem"), tam(double(p->mem))}, {q("cpu"), QString::number(p->cpu, 'f', 0) + q("%")}}; } r[q("processos")] = ps;
    // a página mais pesada de um navegador (ou de um app feito com navegador)
    static const QSet<QString> pagina{q("Isolated Web Co"), q("Web Content"), q("QtWebEngineProc")}; qint64 pesada = 0; for (const Proc *p : std::as_const(l)) if (pagina.contains(p->nome) || p->comando.contains(q("--type=renderer"))) pesada = qMax(pesada, p->mem); r[q("pesada")] = double(pesada); r[q("mem")] = double(mem); return r;
}
bool Monitor::vivo(const QString &id) const { if (id.startsWith(QLatin1Char('p')) && !m_g.contains(id)) return QFile::exists(q("/proc/") + id.mid(1)); return m_g.contains(id) && !m_g[id].pids.isEmpty(); }
void Monitor::terminar(const QString &id, bool forca)
{
    QList<int> l; if (m_g.contains(id)) l = m_g[id].pids; else if (id.startsWith(QLatin1Char('p'))) l << id.mid(1).toInt(); const int s = forca ? SIGKILL : SIGTERM; QStringList deOutro;
    if (m_g.contains(id) && !forca && !l.isEmpty()) { QList<int> maes; for (int p : std::as_const(l)) { bool filho = false; for (const Proc &x : std::as_const(m_r.procs)) if (x.pid == p && l.contains(x.pai)) filho = true; if (!filho) maes << p; } if (!maes.isEmpty()) l = maes; }       // com jeito: avisa só o processo principal
    for (int p : std::as_const(l)) if (p > 1 && ::kill(p, s) != 0 && errno == EPERM) deOutro << QString::number(p);
    if (!deOutro.isEmpty()) { auto *pr = new QProcess(this); connect(pr, &QProcess::finished, this, [this, pr](int c) { pr->deleteLater(); if (c) Q_EMIT aviso(q("Não foi fechado")); }); pr->start(q("pkexec"), QStringList{q("kill"), forca ? q("-KILL") : q("-TERM")} + deOutro); }
    QTimer::singleShot(400, this, [this] { if (!m_medindo) { m_medindo = true; Q_EMIT pedir(); } });
}
void Monitor::abrirGrafico() const { QProcess::startDetached(q("athena-grafico"), {}); }

QVariantList Monitor::aoLigar() const
{
    QVariantList r; for (const QVariant &v : AoLigar::lista()) { QVariantMap m = v.toMap(); QString id = m[q("id")].toString(); id.chop(8); if (!m_busca.isEmpty() && !m[q("nome")].toString().contains(m_busca, Qt::CaseInsensitive)) continue; const auto s = Nomes::servico(id); const auto i = m_g.constFind(s ? s->desktopEntryName() : id); m[q("mem")] = i != m_g.cend() ? double(i->mem) : 0.; r << m; } return r;
}
void Monitor::ligarCom(const QString &id, bool sim) { AoLigar::definir(id, sim); Q_EMIT aoLigarMudou(); }
void Monitor::porAoLigar(const QString &app) { AoLigar::adicionar(app); Q_EMIT aoLigarMudou(); }
void Monitor::tirarAoLigar(const QString &id) { AoLigar::tirar(id); Q_EMIT aoLigarMudou(); }
QVariantList Monitor::instalados(const QString &b) const
{
    QSet<QString> ja; for (const QVariant &v : AoLigar::lista()) ja << v.toMap()[q("nome")].toString(); QVariantList r; for (const KService::Ptr &s : KApplicationTrader::query([&](const KService::Ptr &s) { return !s->noDisplay() && !s->exec().isEmpty() && (b.isEmpty() || s->name().contains(b, Qt::CaseInsensitive)); })) if (!ja.contains(s->name())) { ja << s->name(); r << QVariantMap{{q("id"), s->desktopEntryName()}, {q("nome"), s->name()}, {q("icone"), s->icon()}}; }
    std::sort(r.begin(), r.end(), [](const QVariant &a, const QVariant &c) { return QString::localeAwareCompare(a.toMap()[q("nome")].toString(), c.toMap()[q("nome")].toString()) < 0; }); return r;
}
