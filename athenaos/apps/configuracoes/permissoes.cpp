#include "permissoes.h"
#include "../comum/ao_ligar.h"
#include <KConfig>
#include <QDBusArgument>
#include <QDBusConnection>
#include <QDBusMessage>
#include <QProcess>

namespace {
QString minhas() { return QStandardPaths::writableLocation(QStandardPaths::GenericDataLocation) + QStringLiteral("/flatpak"); }
const QString SIS = QStringLiteral("/var/lib/flatpak");
struct Contexto { QSet<QString> rede, soquetes, aparelhos; QMap<QString, QString> pastas; };   // pasta → ro, rw ou create
// um arquivo por cima do outro: "!coisa" tira o que o anterior deu
void juntar(Contexto &c, const QString &arq)
{
    QFile f(arq); if (!f.open(QIODevice::ReadOnly)) return; QString grupo;
    for (const QString &l : QString::fromUtf8(f.readAll()).split(QLatin1Char('\n'))) {
        const QString t = l.trimmed(); if (t.startsWith(QLatin1Char('['))) { grupo = t; continue; } if (grupo != QLatin1String("[Context]")) continue;
        const QString k = t.section(QLatin1Char('='), 0, 0); const QStringList v = t.section(QLatin1Char('='), 1).split(QLatin1Char(';'), Qt::SkipEmptyParts);
        const auto por = [&](QSet<QString> &s) { for (const QString &x : v) if (x.startsWith(QLatin1Char('!'))) s.remove(x.mid(1)); else s.insert(x.section(QLatin1Char(':'), 0, 0)); };
        if (k == QLatin1String("shared")) por(c.rede); else if (k == QLatin1String("sockets")) por(c.soquetes); else if (k == QLatin1String("devices")) por(c.aparelhos);
        else if (k == QLatin1String("filesystems")) for (QString x : v) { const bool tira = x.startsWith(QLatin1Char('!')); if (tira) x = x.mid(1); QString modo = QStringLiteral("rw"); for (const char *m : {":ro", ":rw", ":create", ":reset"}) if (x.endsWith(QLatin1String(m))) { modo = QString::fromLatin1(m + 1); x.chop(qstrlen(m)); } if (tira && modo == QLatin1String("reset")) c.pastas.clear(); if (tira) c.pastas.remove(x); else c.pastas[x] = modo; }
    }
}
QString instalado(const QString &id) { for (const QString &b : {minhas(), SIS}) if (const QString m = b + QStringLiteral("/app/") + id + QStringLiteral("/current/active/metadata"); QFile::exists(m)) return m; return {}; }
Contexto de(const QString &id)
{
    Contexto c; juntar(c, instalado(id));
    for (const QString &b : {SIS, minhas()}) { juntar(c, b + QStringLiteral("/overrides/global")); juntar(c, b + QStringLiteral("/overrides/") + id); }
    return c;
}
struct Pasta { QString nome, icone; };
// o nome que a pessoa conhece. As pastas técnicas (configuração do próprio app, soquetes) ficam de fora: vazio
Pasta comum(const QString &k)
{
    static const QMap<QString, std::pair<QStandardPaths::StandardLocation, const char *>> x{{QStringLiteral("xdg-download"), {QStandardPaths::DownloadLocation, "folder-downloads"}}, {QStringLiteral("xdg-documents"), {QStandardPaths::DocumentsLocation, "folder-documents"}}, {QStringLiteral("xdg-pictures"), {QStandardPaths::PicturesLocation, "folder-pictures"}}, {QStringLiteral("xdg-videos"), {QStandardPaths::MoviesLocation, "folder-videos"}}, {QStringLiteral("xdg-music"), {QStandardPaths::MusicLocation, "folder-music"}}, {QStringLiteral("xdg-desktop"), {QStandardPaths::DesktopLocation, "user-desktop"}}};
    if (k == QLatin1String("home") || k == QLatin1String("~")) return {QStringLiteral("Pasta pessoal inteira"), QStringLiteral("user-home")};
    if (k == QLatin1String("host")) return {QStringLiteral("Quase tudo no computador"), QStringLiteral("computer")};
    if (k == QLatin1String("host-os") || k == QLatin1String("host-etc") || k == QLatin1String("host-root")) return {};
    const QString base = k.section(QLatin1Char('/'), 0, 0), resto = k.section(QLatin1Char('/'), 1);
    if (const auto i = x.constFind(base); i != x.cend()) { const QString n = QFileInfo(QStandardPaths::writableLocation(i->first)).fileName(); return {resto.isEmpty() ? n : n + QStringLiteral(" › ") + resto, resto.isEmpty() ? QLatin1String(i->second) : QStringLiteral("folder")}; }
    if (k.startsWith(QLatin1String("xdg-"))) return {};
    if (k.startsWith(QLatin1String("~/"))) return k.mid(2).startsWith(QLatin1Char('.')) ? Pasta{} : Pasta{k.mid(2), QStringLiteral("folder")};
    if (k.startsWith(QLatin1String("/run/media")) || k.startsWith(QLatin1String("/media")) || k.startsWith(QLatin1String("/mnt"))) return {QString(k).count(QLatin1Char('/')) < 3 ? QStringLiteral("Pendrives e outros discos") : k.section(QLatin1Char('/'), -1), QStringLiteral("drive-removable-media")};
    if (k.startsWith(QDir::homePath() + QLatin1Char('/'))) return k.mid(QDir::homePath().size() + 1).startsWith(QLatin1Char('.')) ? Pasta{} : Pasta{k.mid(QDir::homePath().size() + 1), QStringLiteral("folder")};
    return k.startsWith(QLatin1Char('/')) && !k.startsWith(QLatin1String("/run")) && !k.startsWith(QLatin1String("/sys")) && !k.startsWith(QLatin1String("/proc")) && !k.startsWith(QLatin1String("/tmp")) ? Pasta{k, QStringLiteral("folder")} : Pasta{};
}
bool avisosLigados(const QString &id) { const KConfig c(QStringLiteral("plasmanotifyrc"), KConfig::NoGlobals); return c.group(QStringLiteral("Applications")).group(id).readEntry("ShowPopups", true); }
bool sozinhoLigado(const QString &id) { const QString a = AoLigar::minha() + id + QStringLiteral(".desktop"); if (!QFile::exists(a)) return false; const KDesktopFile d(a); return !d.desktopGroup().readEntry("Hidden", false); }
// o que o app já pediu pelas janelinhas (câmera, abrir sozinho): a resposta guardada tem que concordar com a chave
void portal(const QString &tabela, const QString &item, const QString &app, const QStringList &valor)
{
    auto m = QDBusMessage::createMethodCall(QStringLiteral("org.freedesktop.impl.portal.PermissionStore"), QStringLiteral("/org/freedesktop/impl/portal/PermissionStore"), QStringLiteral("org.freedesktop.impl.portal.PermissionStore"), valor.isEmpty() ? QStringLiteral("DeletePermission") : QStringLiteral("SetPermission"));
    if (valor.isEmpty()) m << tabela << item << app; else m << tabela << true << item << app << valor;
    QDBusConnection::sessionBus().call(m, QDBus::Block, 3000);
}
}

QVariantList Permissoes::apps() const
{
    QSet<QString> ids; for (const QString &b : {minhas(), SIS}) for (const QString &d : QDir(b + QStringLiteral("/app")).entryList(QDir::Dirs | QDir::NoDotAndDotDot)) if (!instalado(d).isEmpty()) ids << d;
    QVariantList l;
    for (const QString &id : std::as_const(ids)) {
        const KService::Ptr s = KService::serviceByDesktopName(id); const QVariantMap m = app(id); int n = 0; for (const char *k : {"internet", "som", "aparelhos", "avisos", "sozinho"}) n += m.value(QLatin1String(k)).toBool();
        l << QVariantMap{{QStringLiteral("id"), id}, {QStringLiteral("nome"), s ? s->name() : id.section(QLatin1Char('.'), -1)}, {QStringLiteral("icone"), s ? s->icon() : id}, {QStringLiteral("quantas"), n}};
    }
    std::sort(l.begin(), l.end(), [](const QVariant &a, const QVariant &b) { return QString::localeAwareCompare(a.toMap().value(QStringLiteral("nome")).toString(), b.toMap().value(QStringLiteral("nome")).toString()) < 0; });
    return l;
}
QVariantMap Permissoes::app(const QString &id) const
{
    if (instalado(id).isEmpty()) return {};
    const Contexto c = de(id); QVariantList ps;
    for (auto i = c.pastas.cbegin(); i != c.pastas.cend(); ++i) { const Pasta p = comum(i.key()); if (!p.nome.isEmpty()) ps << QVariantMap{{QStringLiteral("chave"), i.key()}, {QStringLiteral("nome"), p.nome}, {QStringLiteral("icone"), p.icone}, {QStringLiteral("mudar"), i.value() != QLatin1String("ro")}}; }
    return {{QStringLiteral("internet"), c.rede.contains(QStringLiteral("network"))}, {QStringLiteral("som"), c.soquetes.contains(QStringLiteral("pulseaudio"))}, {QStringLiteral("aparelhos"), c.aparelhos.contains(QStringLiteral("all"))}, {QStringLiteral("avisos"), avisosLigados(id)}, {QStringLiteral("sozinho"), sozinhoLigado(id)},
        {QStringLiteral("pastas"), ps}, {QStringLiteral("mexido"), QFileInfo(minhas() + QStringLiteral("/overrides/") + id).size() > 0 || !avisosLigados(id)}};
}
void Permissoes::override(const QString &id, const QStringList &args)
{
    QProcess p; p.start(QStringLiteral("flatpak"), QStringList{QStringLiteral("override"), QStringLiteral("--user")} + args + QStringList{id}); p.waitForFinished(8000);
    if (p.exitCode()) qWarning("permissoes: %s", p.readAllStandardError().constData());
}
void Permissoes::ligar(const QString &id, const QString &q, bool sim)
{
    if (instalado(id).isEmpty()) return;
    if (q == QLatin1String("internet")) override(id, {sim ? QStringLiteral("--share=network") : QStringLiteral("--unshare=network")});
    else if (q == QLatin1String("som")) override(id, {sim ? QStringLiteral("--socket=pulseaudio") : QStringLiteral("--nosocket=pulseaudio")});
    else if (q == QLatin1String("aparelhos")) { override(id, sim ? QStringList{QStringLiteral("--device=all")} : QStringList{QStringLiteral("--nodevice=all"), QStringLiteral("--device=dri")}); portal(QStringLiteral("devices"), QStringLiteral("camera"), id, sim ? QStringList{} : QStringList{QStringLiteral("no")}); }     // sem "all", a placa de vídeo continua: senão o app nem abre
    else if (q == QLatin1String("avisos")) { KConfig c(QStringLiteral("plasmanotifyrc"), KConfig::NoGlobals); KConfigGroup g = c.group(QStringLiteral("Applications")).group(id); if (sim) g.deleteEntry("ShowPopups", KConfig::Notify); else g.writeEntry("ShowPopups", false, KConfig::Notify); c.sync(); }
    else if (q == QLatin1String("sozinho")) { if (sim) AoLigar::adicionar(id); else AoLigar::tirar(id + QStringLiteral(".desktop")); portal(QStringLiteral("background"), QStringLiteral("background"), id, {sim ? QStringLiteral("yes") : QStringLiteral("no")}); }
    Q_EMIT mudou();
}
void Permissoes::pasta(const QString &id, const QString &k, bool mudar) { override(id, {QStringLiteral("--filesystem=") + k + (mudar ? QString() : QStringLiteral(":ro"))}); Q_EMIT mudou(); }
void Permissoes::adicionarPasta(const QString &id, const QUrl &u)
{
    QString p = QDir::cleanPath(u.toLocalFile()); if (p.isEmpty()) return;
    if (p == QDir::homePath()) p = QStringLiteral("home"); else if (p.startsWith(QDir::homePath() + QLatin1Char('/'))) p = QLatin1Char('~') + p.mid(QDir::homePath().size());
    override(id, {QStringLiteral("--filesystem=") + p}); Q_EMIT mudou();
}
void Permissoes::tirarPasta(const QString &id, const QString &k) { override(id, {QStringLiteral("--nofilesystem=") + k}); Q_EMIT mudou(); }
void Permissoes::voltar(const QString &id)
{
    override(id, {QStringLiteral("--reset")}); QFile::remove(minhas() + QStringLiteral("/overrides/") + id);
    { KConfig c(QStringLiteral("plasmanotifyrc"), KConfig::NoGlobals); KConfigGroup g = c.group(QStringLiteral("Applications")).group(id); g.deleteEntry("ShowPopups", KConfig::Notify); c.sync(); }
    portal(QStringLiteral("devices"), QStringLiteral("camera"), id, {}); portal(QStringLiteral("background"), QStringLiteral("background"), id, {});
    Q_EMIT mudou();
}
namespace {
struct Pergunta { const char *o, *tabela, *item, *texto; };
constexpr Pergunta PERGUNTAS[] = {{"camera", "devices", "camera", "Usar a câmera"}, {"microfone", "devices", "microphone", "Usar o microfone"}, {"local", "location", "location", "Saber onde você está"}, {"foto", "screenshot", "screenshot", "Fotografar a tela"}, {"papel", "wallpaper", "wallpaper", "Trocar o papel de parede"}};
}
QVariantList Permissoes::respostas() const
{
    QVariantList l;
    const auto por = [&](const QString &app, const QString &o, const QString &texto, bool sim) {
        const KService::Ptr s = KService::serviceByDesktopName(app); if (app.isEmpty()) return;
        l << QVariantMap{{QStringLiteral("app"), app}, {QStringLiteral("nome"), s ? s->name() : app.section(QLatin1Char('.'), -1)}, {QStringLiteral("icone"), s ? s->icon() : QStringLiteral("application-x-executable")}, {QStringLiteral("o"), o}, {QStringLiteral("texto"), texto}, {QStringLiteral("sim"), sim}};
    };
    const KConfig c(QStringLiteral("athenarc"), KConfig::NoGlobals); const KConfigGroup telas = c.group(QStringLiteral("Partilha"));
    for (const QString &a : telas.groupList()) if (const KConfigGroup g = telas.group(a); g.hasKey("chave")) por(a, QStringLiteral("tela"), g.readEntry("escolha", QString()).contains(QLatin1String("\"controle\":true")) ? QStringLiteral("Ver a tela e mexer no computador sem perguntar") : QStringLiteral("Ver a tela sem perguntar"), true);
    for (const Pergunta &p : PERGUNTAS) {
        auto m = QDBusMessage::createMethodCall(QStringLiteral("org.freedesktop.impl.portal.PermissionStore"), QStringLiteral("/org/freedesktop/impl/portal/PermissionStore"), QStringLiteral("org.freedesktop.impl.portal.PermissionStore"), QStringLiteral("Lookup")); m << QLatin1String(p.tabela) << QLatin1String(p.item);
        const QDBusMessage r = QDBusConnection::sessionBus().call(m, QDBus::Block, 2000); if (r.type() != QDBusMessage::ReplyMessage || r.arguments().isEmpty()) continue;       // ninguém perguntou ainda
        const auto quem = qdbus_cast<QMap<QString, QStringList>>(r.arguments().at(0).value<QDBusArgument>());
        for (auto i = quem.cbegin(); i != quem.cend(); ++i) if (!i.value().isEmpty()) { const QString v = i.value().first(); if (v != QLatin1String("ask")) por(i.key(), QLatin1String(p.o), QString::fromUtf8(p.texto), v != QLatin1String("no") && v != QLatin1String("NONE")); }
    }
    std::stable_sort(l.begin(), l.end(), [](const QVariant &a, const QVariant &b) { return QString::localeAwareCompare(a.toMap().value(QStringLiteral("nome")).toString(), b.toMap().value(QStringLiteral("nome")).toString()) < 0; });
    return l;
}
void Permissoes::perguntarDeNovo(const QString &app, const QString &o)
{
    if (o == QLatin1String("tela")) { KConfig c(QStringLiteral("athenarc"), KConfig::NoGlobals); KConfigGroup g = c.group(QStringLiteral("Partilha")); g.deleteGroup(app); c.sync(); }
    for (const Pergunta &p : PERGUNTAS) if (o == QLatin1String(p.o)) portal(QLatin1String(p.tabela), QLatin1String(p.item), app, {});
    Q_EMIT mudou();
}
