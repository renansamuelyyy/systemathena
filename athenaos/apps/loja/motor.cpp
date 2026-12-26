#include "motor.h"
#include "catalogo.h"
#include "pacotes.h"
#include <QDBusPendingReply>
#include <QDBusPendingCallWatcher>
#include <QCoreApplication>
#include <QDBusConnection>
#include <QDBusMessage>
#include <QDir>
#include <QDirIterator>
#include <QFile>
#include <QFileInfo>
#include <QNetworkAccessManager>
#include <QNetworkInformation>
#include <QNetworkInterface>
#include <QNetworkReply>
#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>
#include <QProcess>
#include <QSaveFile>
#include <QSettings>
#include <QStandardPaths>
#include <QUrl>
#undef signals
#include <flatpak.h>
#define signals Q_SIGNALS
#include <sys/statvfs.h>
#include <atomic>
#include <utility>

using namespace Qt::StringLiterals;
static const QString CASA_FP = u"/var/lib/flatpak"_s;
static QString conf() { return QStandardPaths::writableLocation(QStandardPaths::GenericConfigLocation) + u"/athena-lojarc"_s; }
static QString cache() { return QStandardPaths::writableLocation(QStandardPaths::GenericCacheLocation) + u"/athena/loja"_s; }
static double livreEm(const QString &p, double *cabe = nullptr) { struct statvfs s; if (statvfs(QFile::encodeName(p).constData(), &s)) return 0; if (cabe) *cabe = double(s.f_blocks) * s.f_frsize; return double(s.f_bavail) * s.f_frsize; }
static QString tamanho(double b) { const double m = b / 1048576; return m >= 1000 ? QString::number(m / 1024, 'f', 1).replace(u'.', u',') + u" GB"_s : QString::number(qRound(m)) + u" MB"_s; }

namespace {      // ── GLib com dono ──
struct Contexto { GMainContext *c = g_main_context_new(); Contexto() { g_main_context_push_thread_default(c); } ~Contexto() { g_main_context_pop_thread_default(c); g_main_context_unref(c); } };
template<class T> struct G { T *p = nullptr; G(T *q = nullptr) : p(q) {} ~G() { if (p) g_object_unref(p); } G(const G &) = delete; operator T *() const { return p; } };
struct Erro { GError *e = nullptr; ~Erro() { g_clear_error(&e); } GError **operator&() { g_clear_error(&e); return &e; } explicit operator bool() const { return e; } };
}
static std::atomic<bool> temInternet{true};      // o último estado da rede, para as linhas que baixam
static QString emPortugues(const GError *e)      // o que deu errado, do jeito que dá para resolver
{
    if (!e) return u"Não deu certo desta vez. Tente de novo"_s;
    if (g_error_matches(e, G_IO_ERROR, G_IO_ERROR_CANCELLED) || g_error_matches(e, FLATPAK_ERROR, FLATPAK_ERROR_ABORTED)) return u"parou"_s;
    if (g_error_matches(e, FLATPAK_ERROR, FLATPAK_ERROR_OUT_OF_SPACE) || g_error_matches(e, G_IO_ERROR, G_IO_ERROR_NO_SPACE)) return u"Não coube no disco. Libere espaço e tente de novo"_s;
    if (g_error_matches(e, FLATPAK_ERROR, FLATPAK_ERROR_PERMISSION_DENIED) || g_error_matches(e, G_IO_ERROR, G_IO_ERROR_PERMISSION_DENIED) || g_error_matches(e, G_DBUS_ERROR, G_DBUS_ERROR_ACCESS_DENIED) || g_error_matches(e, G_DBUS_ERROR, G_DBUS_ERROR_AUTH_FAILED)) return u"A permissão não foi dada"_s;
    const QString m = QString::fromUtf8(e->message); if (m.contains("not allowed"_L1, Qt::CaseInsensitive) || m.contains("Not authorized"_L1, Qt::CaseInsensitive)) return u"A permissão não foi dada"_s;
    if (g_error_matches(e, G_IO_ERROR, G_IO_ERROR_HOST_NOT_FOUND) || g_error_matches(e, G_IO_ERROR, G_IO_ERROR_HOST_UNREACHABLE) || g_error_matches(e, G_IO_ERROR, G_IO_ERROR_NETWORK_UNREACHABLE) || g_error_matches(e, G_IO_ERROR, G_IO_ERROR_TIMED_OUT) || g_error_matches(e, G_IO_ERROR, G_IO_ERROR_CONNECTION_REFUSED) || g_error_matches(e, G_IO_ERROR, G_IO_ERROR_CONNECTION_CLOSED) || e->domain == G_RESOLVER_ERROR || m.contains("resolve host"_L1, Qt::CaseInsensitive) || m.contains("Could not connect"_L1, Qt::CaseInsensitive) || m.contains("Timeout"_L1, Qt::CaseInsensitive)) return temInternet ? u"A internet caiu no meio. Tente de novo"_s : u"Sem internet agora"_s;
    // sem rede o flatpak também diz "não encontrei": só é verdade que o app falta quando há internet
    if (g_error_matches(e, FLATPAK_ERROR, FLATPAK_ERROR_REF_NOT_FOUND) || g_error_matches(e, FLATPAK_ERROR, FLATPAK_ERROR_RUNTIME_NOT_FOUND)) return temInternet ? u"O Flathub não está oferecendo este app agora"_s : u"Sem internet agora"_s;
    if (g_error_matches(e, FLATPAK_ERROR, FLATPAK_ERROR_NEED_NEW_FLATPAK)) return u"Este app pede uma versão mais nova do sistema"_s;
    return u"Não deu certo desta vez ("_s + m.left(160) + u")"_s;
}

Motor::Motor(Catalogo *c, QObject *pai) : QObject(pai), m_cat(c)
{
    m_um.setMaxThreadCount(1); m_vista.setMaxThreadCount(2);
    { QFile f(u"/usr/share/athena/loja/de-fabrica.txt"_s); if (f.open(QIODevice::ReadOnly)) for (const QByteArray &l : f.readAll().split('\n')) if (!l.isEmpty()) m_deFabrica.insert(QString::fromUtf8(l)); }
    { QFile f(u"/proc/mounts"_s); bool guarda = false; if (f.open(QIODevice::ReadOnly)) guarda = f.readAll().contains(" /run/live/persistence"); const bool vivo = QFile::exists(u"/etc/athena/ao-vivo"_s); m_aoVivo = vivo && !guarda; m_onde = m_aoVivo ? u"nesta sessão"_s : vivo ? u"no pendrive"_s : u"no SSD"_s; if (!vivo) { bool ssd = true; for (const QString &d : QDir(u"/sys/block"_s).entryList(QDir::Dirs | QDir::NoDotAndDotDot)) if (!d.startsWith("loop"_L1) && !d.startsWith("zram"_L1) && !d.startsWith("sr"_L1) && !d.startsWith("dm-"_L1)) { QFile r(u"/sys/block/%1/queue/rotational"_s.arg(d)), m(u"/sys/block/%1/removable"_s.arg(d)); if (m.open(QIODevice::ReadOnly) && m.readAll().trimmed() == "1") continue; if (r.open(QIODevice::ReadOnly)) { ssd = r.readAll().trimmed() == "0"; break; } } if (!ssd) m_onde = u"no disco"_s; } }
    QSettings s(conf(), QSettings::IniFormat); m_guardadas = s.value("Atualizacoes"_L1, 0).toInt(); m_procurouEm = s.value("Procurou"_L1).toDateTime();
    // (o que sabe também se a internet é limitada; se não houver, o padrão)
    if (!QNetworkInformation::loadBackendByFeatures(QNetworkInformation::Feature::Reachability | QNetworkInformation::Feature::Metered)) QNetworkInformation::loadDefaultBackend();
    if (auto *n = QNetworkInformation::instance()) connect(n, &QNetworkInformation::isMeteredChanged, this, [this](bool limite) { if (!limite && m_esperandoRede) { renovarCatalogo(false); procurarAtualizacoes(false); } });
    if (auto *n = QNetworkInformation::instance()) connect(n, &QNetworkInformation::reachabilityChanged, this, [this] {
        temInternet = ligado(); Q_EMIT discoMudou(); if (!temInternet) return;
        const QString sem = u"Sem internet agora"_s; if (m_erros.removeIf([&](auto i) { return i.value() == sem; })) { ++m_mudancas; Q_EMIT mudou(); }      // voltou: o recado antigo já não é verdade
        if (m_erroProcura == sem) { m_erroProcura.clear(); procurarAtualizacoes(true); }
    });
    temInternet = ligado();
    m_espera.setSingleShot(true); m_espera.setInterval(350); connect(&m_espera, &QTimer::timeout, this, &Motor::rever);
    for (const QString &p : {CASA_FP + u"/.changed"_s, QDir::homePath() + u"/.local/share/flatpak/.changed"_s, u"/usr/share/applications"_s, QDir::homePath() + u"/.local/share/applications"_s}) if (QFileInfo::exists(p)) m_vigia.addPath(p);
    connect(&m_vigia, &QFileSystemWatcher::directoryChanged, &m_espera, qOverload<>(&QTimer::start)); connect(&m_vigia, &QFileSystemWatcher::fileChanged, this, [this](const QString &p) { m_espera.start(); QTimer::singleShot(500, this, [this, p] { if (!m_vigia.files().contains(p) && QFile::exists(p)) m_vigia.addPath(p); }); });
    connect(&m_disco, &QTimer::timeout, this, &Motor::medirDisco); m_disco.start(20000); medirDisco(); rever();
}
Motor::~Motor() { m_saindo = true; for (const auto &t : std::as_const(m_fila)) if (t->parar) g_cancellable_cancel(t->parar); m_linhaPk.quit(); m_um.waitForDone(8000); m_vista.waitForDone(2000); if (!m_linhaPk.wait(1500)) m_linhaPk.terminate(); }
static bool temRede()      // alguma placa ligada e com endereço
{
    for (const QNetworkInterface &i : QNetworkInterface::allInterfaces()) if (const auto f = i.flags(); f.testFlag(QNetworkInterface::IsUp) && f.testFlag(QNetworkInterface::IsRunning) && !f.testFlag(QNetworkInterface::IsLoopBack)) for (const QNetworkAddressEntry &e : i.addressEntries()) if (!e.ip().isLinkLocal()) return true;
    return false;
}
// no modo avião o NetworkManager está "dormindo" e o Qt responde "não sei": aí quem diz são as placas
// marcada em Rede como "Internet limitada", ou o celular dividindo a dele: nada desce sem alguém pedir
bool Motor::limitada() const { auto *n = QNetworkInformation::instance(); return n && n->isMetered(); }
bool Motor::ligado() const { auto *n = QNetworkInformation::instance(); if (!n || n->reachability() == QNetworkInformation::Reachability::Unknown) return temRede(); return n->reachability() >= QNetworkInformation::Reachability::Site; }
void Motor::medirDisco() { double c = 0; const double l = livreEm(QFile::exists(CASA_FP) ? CASA_FP : u"/"_s, &c); if (qAbs(l - m_livre) > 4e6 || c != m_cabe) { m_livre = l; m_cabe = c; Q_EMIT discoMudou(); } }

// ── o que está instalado ──
static void apps(FlatpakInstallation *in, bool pessoa, QHash<QString, Instalado> &h)
{
    if (!in) return; Erro e; GPtrArray *l = flatpak_installation_list_installed_refs_by_kind(in, FLATPAK_REF_KIND_APP, nullptr, &e); if (!l) return;
    for (guint i = 0; i < l->len; ++i) { auto *r = static_cast<FlatpakInstalledRef *>(g_ptr_array_index(l, i)); Instalado x; x.id = QString::fromUtf8(flatpak_ref_get_name(FLATPAK_REF(r))); char *f = flatpak_ref_format_ref(FLATPAK_REF(r)); x.ref = QString::fromUtf8(f); g_free(f); x.versao = QString::fromUtf8(flatpak_installed_ref_get_appdata_version(r)); x.nome = QString::fromUtf8(flatpak_installed_ref_get_appdata_name(r)); x.tamanho = qint64(flatpak_installed_ref_get_installed_size(r)); x.dePessoa = pessoa; x.de = u"flathub"_s; x.desktop = x.id + u".desktop"_s; if (!h.contains(x.id)) h.insert(x.id, x); }
    g_ptr_array_unref(l);
}
static QHash<QString, QString> desktop(const QString &c) { QHash<QString, QString> m; QFile f(c); if (!f.open(QIODevice::ReadOnly)) return m; bool nele = false; while (!f.atEnd()) { const QString l = QString::fromUtf8(f.readLine()).trimmed(); if (l.startsWith(u'[')) { if (nele) break; nele = l == "[Desktop Entry]"_L1; continue; } if (!nele) continue; const int i = l.indexOf(u'='); if (i > 0) m.insert(l.left(i).trimmed(), l.mid(i + 1).trimmed()); } return m; }
void Motor::rever()
{
    const auto fabrica = m_deFabrica;
    m_vista.start([this, fabrica] {
        Contexto cx; QHash<QString, Instalado> h; { Erro e; G<FlatpakInstallation> s(flatpak_installation_new_system(nullptr, &e)); apps(s, false, h); } if (QFile::exists(QDir::homePath() + u"/.local/share/flatpak/repo"_s)) { Erro e; G<FlatpakInstallation> u(flatpak_installation_new_user(nullptr, &e)); apps(u, true, h); }
        auto pasta = [&](const QString &p, bool pessoa) {
            for (const QFileInfo &f : QDir(p).entryInfoList({u"*.desktop"_s}, QDir::Files)) {
                if (!pessoa && (fabrica.isEmpty() || fabrica.contains(f.fileName()))) continue; const auto d = desktop(f.filePath()); if (d.value(u"NoDisplay"_s) == "true"_L1 || d.value(u"Hidden"_s) == "true"_L1 || d.value(u"Type"_s, u"Application"_s) != "Application"_L1) continue;
                if (pessoa && !d.contains(u"X-Athena-Programa"_s) && !d.contains(u"X-Athena-Registrado"_s)) continue;
                Instalado x; x.desktop = f.fileName(); x.id = f.completeBaseName(); x.nome = d.value(u"Name[pt_BR]"_s, d.value(u"Name[pt]"_s, d.value(u"Name"_s))); const QString ic = d.value(u"Icon"_s); x.icone = ic.startsWith(u'/') ? QUrl::fromLocalFile(ic).toString() : u"image://icone/"_s + ic; x.de = pessoa ? u"programa"_s : u"debian"_s; if (!h.contains(x.id)) h.insert(x.id, x);
            }
        };
        pasta(u"/usr/share/applications"_s, false); pasta(QDir::homePath() + u"/.local/share/applications"_s, true);
        QMetaObject::invokeMethod(this, [this, h] { if (m_saindo) return; m_inst = h; for (Instalado &x : m_inst) if (x.de == "debian"_L1) { const QString c = m_cat->idDoDesktop(x.desktop); if (!c.isEmpty() && c != x.id && !m_inst.contains(c)) x.ref = c; } ++m_mudancas; medirDisco(); Q_EMIT mudou(); }, Qt::QueuedConnection);
    });
}
QVariantList Motor::instalados() const
{
    QVariantList l; for (const Instalado &x : m_inst) { const QVariantMap c = m_cat->linha(x.de == "debian"_L1 && !x.ref.isEmpty() ? x.ref : x.id); l << QVariantMap{{u"id"_s, x.id}, {u"cat"_s, c.value(u"id"_s)}, {u"nome"_s, c.isEmpty() || x.de == "programa"_L1 ? (x.nome.isEmpty() ? x.id.section(u'.', -1) : x.nome) : c.value(u"nome"_s)}, {u"resumo"_s, c.value(u"resumo"_s)}, {u"icone"_s, !c.value(u"icone"_s).toString().isEmpty() && x.de != "programa"_L1 ? c.value(u"icone"_s) : QVariant(x.icone.isEmpty() ? u"image://icone/"_s + x.id : x.icone)}, {u"versao"_s, x.versao}, {u"tamanho"_s, double(x.tamanho)}, {u"de"_s, x.de}}; }
    std::sort(l.begin(), l.end(), [](const QVariant &a, const QVariant &b) { return QString::localeAwareCompare(a.toMap().value(u"nome"_s).toString().toLower(), b.toMap().value(u"nome"_s).toString().toLower()) < 0; }); return l;
}

// ── fila ──
std::shared_ptr<Trabalho> Motor::achar(const QString &id) const { for (const auto &t : m_fila) if (t->id == id) return t; return nullptr; }
QVariantMap Motor::estado(const QString &id) const
{
    QVariantMap m; const auto i = m_inst.constFind(id); bool tem = i != m_inst.constEnd(); if (!tem) for (const Instalado &x : m_inst) if (x.de == "debian"_L1 && x.ref == id) tem = true;
    m[u"instalado"_s] = tem; m[u"versao"_s] = tem && i != m_inst.constEnd() ? i->versao : QString(); m[u"ocupa"_s] = tem && i != m_inst.constEnd() ? double(i->tamanho) : 0.; m[u"erro"_s] = m_erros.value(id); m[u"estado"_s] = QString();
    if (const auto t = achar(id)) { m[u"estado"_s] = t->cancelado ? u"parando"_s : t->estado; m[u"tipo"_s] = t->tipo; m[u"parte"_s] = t->cancelado ? 0. : t->parte; m[u"baixado"_s] = double(t->baixado); m[u"total"_s] = double(t->total); m[u"falta"_s] = t->estado == "baixando"_L1 && t->porSegundo > 1000 && t->total > t->baixado ? qRound((t->total - t->baixado) / t->porSegundo) : 0; m[u"cancela"_s] = !t->cancelado && t->estado != "tirando"_L1 && !(t->estado == "instalando"_L1 && t->debian); }
    return m;
}
QVariantList Motor::trabalhos() const { QVariantList l; for (const auto &t : m_fila) l << QVariantMap{{u"id"_s, t->id}, {u"nome"_s, t->nome}, {u"icone"_s, t->icone}, {u"tipo"_s, t->tipo}}; return l; }
void Motor::entrar(std::shared_ptr<Trabalho> t) { if (achar(t->id)) return; m_erros.remove(t->id); t->parar = g_cancellable_new(); m_fila << t; ++m_mudancas; Q_EMIT mudou(); if (m_fila.size() == 1) proximo(); }
void Motor::instalar(const QString &id)
{
    const QVariantMap c = m_cat->linha(id); if (c.isEmpty()) return; auto t = std::make_shared<Trabalho>(); t->id = id; t->nome = c[u"nome"_s].toString(); t->icone = c[u"icone"_s].toString(); t->tipo = u"instalar"_s; t->debian = c[u"debian"_s].toBool(); t->refs << c[u"ref"_s].toString(); entrar(t);
}
void Motor::tirar(const QString &id, bool dados)
{
    auto i = m_inst.constFind(id); if (i == m_inst.constEnd()) for (auto k = m_inst.constBegin(); k != m_inst.constEnd(); ++k) if (k->de == "debian"_L1 && k->ref == id) i = k; if (i == m_inst.constEnd()) return;
    auto t = std::make_shared<Trabalho>(); t->id = i->id; const QVariantMap c = m_cat->linha(id); t->nome = c.isEmpty() ? i->nome : c[u"nome"_s].toString(); t->icone = c.isEmpty() ? i->icone : c[u"icone"_s].toString(); t->tipo = u"tirar"_s; t->dados = dados; t->debian = i->de != "flathub"_L1; t->refs << (i->de == "flathub"_L1 ? i->ref : i->desktop) << (i->dePessoa ? u"pessoa"_s : i->de); entrar(t);
}
void Motor::cancelar(const QString &id)
{
    const auto t = achar(id); if (!t || t->cancelado) return; t->cancelado = true; if (t != m_fila.first()) { m_fila.removeOne(t); if (t->parar) g_object_unref(t->parar); t->parar = nullptr; ++m_mudancas; Q_EMIT mudou(); return; }
    g_cancellable_cancel(t->parar); if (t == m_doPk && m_pk) { Pacotes *p = m_pk; QMetaObject::invokeMethod(p, [p] { p->parar(); }); } ++m_pulso; Q_EMIT andou();
}
void Motor::acordado(bool sim)      // enquanto instala, o computador não dorme sozinho (a tela apaga, e fechar a tampa continua valendo)
{
    static const auto chama = [](const QString &m) { return QDBusMessage::createMethodCall(u"org.freedesktop.PowerManagement"_s, u"/org/freedesktop/PowerManagement/Inhibit"_s, u"org.freedesktop.PowerManagement.Inhibit"_s, m); };
    const auto solta = [](uint c) { auto m = chama(u"UnInhibit"_s); m << c; QDBusConnection::sessionBus().call(m, QDBus::NoBlock); };
    m_acordar = sim; if (!sim) { if (m_acordado) solta(std::exchange(m_acordado, 0)); return; } if (m_acordado || m_pedindo) return; m_pedindo = true;
    auto m = chama(u"Inhibit"_s); m << u"Loja"_s << u"Instalando apps"_s; auto *w = new QDBusPendingCallWatcher(QDBusConnection::sessionBus().asyncCall(m, 5000), this);
    connect(w, &QDBusPendingCallWatcher::finished, this, [this, w, solta] { w->deleteLater(); m_pedindo = false; const QDBusPendingReply<uint> r = *w; if (r.isError()) return; if (m_acordar) m_acordado = r.value(); else solta(r.value()); });
}
void Motor::proximo() { acordado(!m_fila.isEmpty()); if (m_fila.isEmpty()) { Q_EMIT vazia(); return; } const auto t = m_fila.first(); t->estado = t->tipo == "tirar"_L1 ? u"tirando"_s : u"preparando"_s; ++m_pulso; Q_EMIT andou(); if (t->debian && t->tipo == "tirar"_L1) rodarPrograma(t); else if (t->debian || t->tipo == "sistema"_L1) rodarDebian(t); else rodarFlatpak(t); }
void Motor::fim(std::shared_ptr<Trabalho> t, const QString &erro)
{
    if (m_saindo) return; m_fila.removeOne(t); if (t->parar) { g_object_unref(t->parar); t->parar = nullptr; } const bool parou = t->cancelado || erro == "parou"_L1; if (!erro.isEmpty() && !parou) m_erros.insert(t->id, erro);
    if (erro.isEmpty() && (t->tipo == "atualizar"_L1 || t->tipo == "sistema"_L1)) { const QStringList feitos = t->refs; auto sai = [&](QVariantList &l) { l.removeIf([&](const QVariant &v) { return v.toMap().value(u"id"_s) == t->id; }); }; sai(m_attFlatpak); sai(m_attSistema); juntarAtualizacoes(); }
    m_olhados.remove(t->id); ++m_mudancas; rever(); Q_EMIT mudou(); Q_EMIT terminou(t->id, t->nome, t->tipo, erro.isEmpty(), parou ? QString() : erro); proximo();
}

// ── Flathub ──
struct Andamento {      // o que os avisos do libflatpak precisam saber
    std::function<void(const QString &estado, double parte, qint64 baixado, qint64 total)> conta; qint64 total = 0, antes = 0, atual = 0; int ops = 0, feitas = 0; bool sóOlhar = false; QString recusa; QVariantMap olhado; GError *erro = nullptr; QString id; bool tirando = false;
    ~Andamento() { g_clear_error(&erro); }
};
static QVariantList permissoes(GKeyFile *k)      // o que o app pode fazer, em português
{
    QVariantList l; auto tem = [&](const char *g, const char *c, const char *v) { gsize n = 0; char **a = g_key_file_get_string_list(k, g, c, &n, nullptr); bool r = false; for (gsize i = 0; i < n; ++i) if (!strcmp(a[i], v)) r = true; g_strfreev(a); return r; };
    auto por = [&](const char *tipo, const char *simb, const QString &t, const QString &s) { l << QVariantMap{{u"tipo"_s, QLatin1String(tipo)}, {u"simbolo"_s, QLatin1String(simb)}, {u"titulo"_s, t}, {u"sub"_s, s}}; };
    QStringList pastas; int alcance = 0; gsize n = 0; char **a = g_key_file_get_string_list(k, "Context", "filesystems", &n, nullptr);       // alcance: 1 = algumas pastas, 2 = a pasta pessoal, 3 = tudo
    static const QHash<QString, QString> NOMES{{u"xdg-download"_s, u"Downloads"_s}, {u"xdg-documents"_s, u"Documentos"_s}, {u"xdg-pictures"_s, u"Imagens"_s}, {u"xdg-music"_s, u"Músicas"_s}, {u"xdg-videos"_s, u"Vídeos"_s}, {u"xdg-desktop"_s, u"Área de trabalho"_s}, {u"xdg-public-share"_s, u"Público"_s}, {u"xdg-templates"_s, u"Modelos"_s}};
    bool soLe = true; for (gsize i = 0; i < n; ++i) { QString p = QString::fromUtf8(a[i]); if (p.startsWith(u'!')) continue; const bool ro = p.endsWith(":ro"_L1); const QString b = p.section(u':', 0, 0); if (b == "host"_L1) { alcance = 3; soLe = soLe && ro; } else if (b == "home"_L1 || b == "~"_L1 || b == "~/"_L1) { alcance = qMax(alcance, 2); soLe = soLe && ro; } else if (const QString nn = NOMES.value(b.section(u'/', 0, 0)); !nn.isEmpty() && !b.contains(u'/')) { alcance = qMax(alcance, 1); if (!pastas.contains(nn)) pastas << nn; soLe = soLe && ro; } } g_strfreev(a);
    if (alcance == 3) por("cuidado", "pasta", soLe ? u"Lê todos os seus arquivos"_s : u"Vê e muda todos os seus arquivos"_s, u"Também os de discos e pendrives"_s); else if (alcance == 2) por("cuidado", "pasta", soLe ? u"Lê os arquivos da sua pasta"_s : u"Vê e muda os arquivos da sua pasta"_s, u"Documentos, Imagens, Downloads e o resto"_s);
    else if (alcance == 1) { const QString u = pastas.size() > 1 ? pastas.mid(0, pastas.size() - 1).join(u", "_s) + u" e "_s + pastas.last() : pastas.value(0); por("atencao", "pasta", pastas.size() > 1 ? u"Vê só algumas pastas"_s : u"Vê só uma pasta"_s, u); } else por("bom", "escudo", u"Não vê os seus arquivos"_s, u"Só abre o que você escolher"_s);
    if (tem("Context", "shared", "network")) por("atencao", "wifi", u"Usa a internet"_s, u"Pode mandar e receber dados"_s); else por("bom", "wifi", u"Não usa a internet"_s, u"Nada sai do seu computador por ele"_s);
    const bool tudo = tem("Context", "devices", "all"); if (tudo) por("atencao", "camera", u"Alcança a câmera e os aparelhos"_s, u"Webcam, controles e o que estiver ligado por USB"_s); else if (tem("Context", "devices", "input")) por("neutro", "jogo", u"Usa controles de jogo"_s, u"E outros aparelhos de comando"_s);
    if (tem("Context", "sockets", "pulseaudio")) por("neutro", "som", u"Usa o som"_s, u"Toca e pode ouvir o microfone"_s);
    char *v = g_key_file_get_string(k, "Session Bus Policy", "org.freedesktop.Flatpak", nullptr); if (v && strcmp(v, "none")) por("cuidado", "terminal", u"Roda programas do sistema"_s, u"Não fica preso na caixa dele"_s); g_free(v);
    return l;
}
static gboolean pronta(FlatpakTransaction *t, gpointer d)      // tudo resolvido, nada baixado ainda
{
    auto *a = static_cast<Andamento *>(d); GList *l = flatpak_transaction_get_operations(t); double instalar = 0, doApp = 0, baixaApp = 0; QVariantList ops;
    for (GList *i = l; i; i = i->next) {
        auto *op = static_cast<FlatpakTransactionOperation *>(i->data); const auto tipo = flatpak_transaction_operation_get_operation_type(op); if (tipo == FLATPAK_TRANSACTION_OPERATION_UNINSTALL) { ++a->ops; continue; } const char *ref = flatpak_transaction_operation_get_ref(op); const qint64 b = qint64(flatpak_transaction_operation_get_download_size(op)), s = qint64(flatpak_transaction_operation_get_installed_size(op)); ++a->ops; a->total += b; if (tipo == FLATPAK_TRANSACTION_OPERATION_INSTALL) instalar += s; const QString r = QString::fromUtf8(ref); ops << QVariantMap{{u"ref"_s, r}, {u"baixa"_s, double(b)}, {u"ocupa"_s, double(s)}, {u"novo"_s, tipo == FLATPAK_TRANSACTION_OPERATION_INSTALL}};
        if (r.startsWith("app/"_L1) && r.section(u'/', 1, 1) == a->id) { doApp = s; baixaApp = b; if (GKeyFile *k = flatpak_transaction_operation_get_metadata(op)) { a->olhado[u"permissoes"_s] = permissoes(k); char *base = g_key_file_get_string(k, "Application", "base", nullptr); a->olhado[u"electron"_s] = base && strstr(base, "Electron"); g_free(base); } }
    }
    g_list_free_full(l, g_object_unref); a->olhado[u"baixa"_s] = double(a->total); a->olhado[u"ocupa"_s] = instalar; a->olhado[u"doApp"_s] = doApp; a->olhado[u"baixaApp"_s] = baixaApp; a->olhado[u"ops"_s] = ops; if (a->sóOlhar) return FALSE;
    const double livre = livreEm(CASA_FP), precisa = instalar + a->total * .15 + 100e6; if (!a->tirando && livre > 0 && precisa > livre) { a->recusa = u"Não cabe: precisa de %1 e tem %2 livres"_s.arg(tamanho(precisa), tamanho(livre)); return FALSE; }
    a->conta(u"baixando"_s, 0, 0, a->total); return TRUE;
}
static void conferir(FlatpakTransactionProgress *p, gpointer d)
{
    auto *a = static_cast<Andamento *>(d); a->atual = qint64(flatpak_transaction_progress_get_bytes_transferred(p)); const int pc = flatpak_transaction_progress_get_progress(p); const qint64 feito = qMin(a->total, a->antes + a->atual); const double porOp = a->ops ? (a->feitas + pc / 100.) / a->ops : 0;
    if (a->tirando) a->conta(u"tirando"_s, porOp, 0, 0); else a->conta(pc >= 98 && a->feitas + 1 >= a->ops ? u"instalando"_s : u"baixando"_s, a->total > 0 ? qMax(double(feito) / a->total * .97, porOp * .5) : porOp, feito, a->total);
}
static void ligarSinais(FlatpakTransaction *t, Andamento *a)
{
    g_signal_connect(t, "ready", G_CALLBACK(pronta), a);
    g_signal_connect(t, "new-operation", G_CALLBACK(+[](FlatpakTransaction *, FlatpakTransactionOperation *, FlatpakTransactionProgress *p, gpointer d) { static_cast<Andamento *>(d)->atual = 0; flatpak_transaction_progress_set_update_frequency(p, 250); g_signal_connect(p, "changed", G_CALLBACK(conferir), d); }), a);
    g_signal_connect(t, "operation-done", G_CALLBACK(+[](FlatpakTransaction *, FlatpakTransactionOperation *op, const char *, FlatpakTransactionResult, gpointer d) { auto *a = static_cast<Andamento *>(d); if (flatpak_transaction_operation_get_operation_type(op) != FLATPAK_TRANSACTION_OPERATION_UNINSTALL) a->antes += qint64(flatpak_transaction_operation_get_download_size(op)); a->atual = 0; ++a->feitas; if (!a->tirando) a->conta(a->feitas >= a->ops ? u"instalando"_s : u"baixando"_s, a->total > 0 ? qMin(1., double(a->antes) / a->total) * .98 : double(a->feitas) / qMax(1, a->ops), a->antes, a->total); }), a);
    g_signal_connect(t, "operation-error", G_CALLBACK(+[](FlatpakTransaction *, FlatpakTransactionOperation *op, GError *e, FlatpakTransactionErrorDetails det, gpointer d) -> gboolean { auto *a = static_cast<Andamento *>(d); if (g_error_matches(e, FLATPAK_ERROR, FLATPAK_ERROR_SKIPPED) || g_error_matches(e, FLATPAK_ERROR, FLATPAK_ERROR_ALREADY_INSTALLED)) return TRUE; qWarning("loja: %s: %s", flatpak_transaction_operation_get_ref(op), e->message); if (det & FLATPAK_TRANSACTION_ERROR_DETAILS_NON_FATAL) return TRUE; if (!a->erro) a->erro = g_error_copy(e); return FALSE; }), a);
    g_signal_connect(t, "end-of-lifed-with-rebase", G_CALLBACK(+[](FlatpakTransaction *, const char *, const char *, const char *, const char *, const char **, gpointer) -> gboolean { return FALSE; }), a);
}
void Motor::rodarFlatpak(std::shared_ptr<Trabalho> t)
{
    m_um.start([this, t] {
        Contexto cx; Erro e; Andamento a; a.id = t->id; a.tirando = t->tipo == "tirar"_L1; qint64 ultimo = 0; QString estado; QString erro;
        a.conta = [&](const QString &est, double parte, qint64 b, qint64 tot) { const qint64 agora = QDateTime::currentMSecsSinceEpoch(); if (est == estado && agora - ultimo < 180) return; ultimo = agora; estado = est; QMetaObject::invokeMethod(this, [this, t, est, parte, b, tot, agora] { if (m_saindo) return; t->estado = est; t->parte = qBound(t->parte, parte, 1.); t->baixado = b; t->total = tot; if (!t->marca) { t->marca = agora; t->baixadoMarca = b; } else if (agora - t->marca > 1500) { const double v = (b - t->baixadoMarca) * 1000. / (agora - t->marca); t->porSegundo = t->porSegundo > 0 ? t->porSegundo * .7 + v * .3 : v; t->marca = agora; t->baixadoMarca = b; } ++m_pulso; Q_EMIT andou(); }, Qt::QueuedConnection); };
        const bool pessoa = t->tipo == "tirar"_L1 ? t->refs.value(1) == "pessoa"_L1 : t->tipo == "atualizar"_L1 && t->refs.value(0).startsWith("pessoa:"_L1);
        G<FlatpakInstallation> in(pessoa ? flatpak_installation_new_user(t->parar, &e) : flatpak_installation_new_system(t->parar, &e));
        // tirar: as bases que só este app usava saem junto (as que vieram com a Athena ficam: estão presas)
        QSet<QString> semUso; auto bases = [&] { QSet<QString> s; Erro x; if (GPtrArray *l = flatpak_installation_list_unused_refs(in, nullptr, nullptr, &x)) { for (guint i = 0; i < l->len; ++i) { char *r = flatpak_ref_format_ref(static_cast<FlatpakRef *>(g_ptr_array_index(l, i))); s.insert(QString::fromUtf8(r)); g_free(r); } g_ptr_array_unref(l); } return s; };
        if (in && a.tirando) semUso = bases();
        auto roda = [&](std::function<bool(FlatpakTransaction *)> por) { G<FlatpakTransaction> tr(flatpak_transaction_new_for_installation(in, t->parar, &e)); if (!tr.p) return false; flatpak_transaction_add_default_dependency_sources(tr); ligarSinais(tr, &a); return por(tr) && flatpak_transaction_run(tr, t->parar, &e); };
        bool ok = in && roda([&](FlatpakTransaction *tr) {
            if (a.tirando) return bool(flatpak_transaction_add_uninstall(tr, t->refs[0].toUtf8().constData(), &e));
            if (t->tipo == "instalar"_L1) { if (!flatpak_transaction_add_install(tr, "flathub", t->refs[0].toUtf8().constData(), nullptr, &e)) { if (g_error_matches(e.e, FLATPAK_ERROR, FLATPAK_ERROR_ALREADY_INSTALLED)) return bool(flatpak_transaction_add_update(tr, t->refs[0].toUtf8().constData(), nullptr, nullptr, &e)); return false; } return true; }
            for (QString r : t->refs) { r.remove(u"pessoa:"_s); if (!flatpak_transaction_add_update(tr, r.toUtf8().constData(), nullptr, nullptr, &e) && !g_error_matches(e.e, FLATPAK_ERROR, FLATPAK_ERROR_NOT_INSTALLED)) return false; } return true; });
        if (!ok) { if (!a.recusa.isEmpty()) erro = a.recusa; else erro = emPortugues(a.erro ? a.erro : e.e); if (t->cancelado || g_cancellable_is_cancelled(t->parar)) erro = u"parou"_s; if (e.e) qWarning("loja: %s: %s", qPrintable(t->id), e.e->message); }
        else if (a.tirando) { const QSet<QString> sobra = bases() - semUso; if (!sobra.isEmpty()) { Andamento b; b.tirando = true; b.conta = [](const QString &, double, qint64, qint64) {}; G<FlatpakTransaction> tr(flatpak_transaction_new_for_installation(in, nullptr, &e)); if (tr.p) { ligarSinais(tr, &b); for (const QString &r : sobra) flatpak_transaction_add_uninstall(tr, r.toUtf8().constData(), &e); flatpak_transaction_run(tr, nullptr, &e); } } if (t->dados) { const QString p = QDir::homePath() + u"/.var/app/"_s + t->id; if (t->id.count(u'.') >= 2 && QFileInfo(p).isDir() && !QFileInfo(p).isSymLink()) QDir(p).removeRecursively(); } }
        QMetaObject::invokeMethod(this, [this, t, erro] { fim(t, erro); }, Qt::QueuedConnection);
    });
}
void Motor::olhar(const QString &id)
{
    if (m_olhados.contains(id)) { Q_EMIT olhou(id, m_olhados[id]); return; } const QVariantMap c = m_cat->linha(id); if (c.isEmpty() || c[u"debian"_s].toBool()) { Q_EMIT olhou(id, {{u"permissoes"_s, QVariantList{QVariantMap{{u"tipo"_s, u"cuidado"_s}, {u"simbolo"_s, u"pasta"_s}, {u"titulo"_s, u"Vê e muda os seus arquivos"_s}, {u"sub"_s, u"Vem do Debian: roda solto, como uma parte do sistema"_s}}}}}); return; }
    temInternet = ligado();
    const QString ref = c[u"ref"_s].toString();
    m_vista.start([this, id, ref] {
        Contexto cx; Erro e; QVariantMap o; G<FlatpakInstallation> in(flatpak_installation_new_system(nullptr, &e));
        if (in) for (int u = 0; u < 2 && o.isEmpty(); ++u) { G<FlatpakInstallation> ou(u ? flatpak_installation_new_user(nullptr, &e) : nullptr); G<FlatpakInstalledRef> r(flatpak_installation_get_installed_ref(u ? ou : in, FLATPAK_REF_KIND_APP, id.toUtf8().constData(), nullptr, ref.section(u'/', 3, 3).toUtf8().constData(), nullptr, &e)); if (!r.p) continue; o[u"doApp"_s] = double(flatpak_installed_ref_get_installed_size(r)); if (GBytes *b = flatpak_installed_ref_load_metadata(r, nullptr, &e)) { GKeyFile *k = g_key_file_new(); if (g_key_file_load_from_bytes(k, b, G_KEY_FILE_NONE, nullptr)) { o[u"permissoes"_s] = permissoes(k); char *base = g_key_file_get_string(k, "Application", "base", nullptr); o[u"electron"_s] = base && strstr(base, "Electron"); g_free(base); } g_key_file_unref(k); g_bytes_unref(b); } }
        if (in && o.isEmpty()) { Andamento a; a.sóOlhar = true; a.id = id; G<FlatpakTransaction> tr(flatpak_transaction_new_for_installation(in, nullptr, &e)); if (tr.p) { flatpak_transaction_add_default_dependency_sources(tr); ligarSinais(tr, &a); if (flatpak_transaction_add_install(tr, "flathub", ref.toUtf8().constData(), nullptr, &e)) flatpak_transaction_run(tr, nullptr, &e); } o = a.olhado; o.remove(u"ops"_s); if (o.isEmpty()) o[u"erro"_s] = emPortugues(e.e); }
        QMetaObject::invokeMethod(this, [this, id, o] { if (m_saindo) return; if (!o.contains(u"erro"_s) && !o.isEmpty()) m_olhados.insert(id, o); Q_EMIT olhou(id, o); }, Qt::QueuedConnection);
    });
}

// ── Debian (PackageKit) e programas baixados à mão ──
void Motor::ligarPacotes()      // só acorda o PackageKit quando precisa dele
{
    if (m_pk) return; m_pk = new Pacotes; m_pk->moveToThread(&m_linhaPk); connect(&m_linhaPk, &QThread::finished, m_pk, &QObject::deleteLater); m_linhaPk.start();
    connect(m_pk, &Pacotes::andou, this, [this](const QString &e, double p) { if (!m_doPk) return; m_doPk->estado = e; m_doPk->parte = qMax(m_doPk->parte, p); ++m_pulso; Q_EMIT andou(); });
    connect(m_pk, &Pacotes::pedeReiniciar, this, [this] { m_reiniciar = true; Q_EMIT atualizacoesMudaram(); });
    connect(m_pk, &Pacotes::acabou, this, [this](const QString &e) { const auto t = m_doPk; m_doPk = nullptr; if (!t) return; if (e.isEmpty() && t->tipo == "sistema"_L1) m_pacotesNovos.clear(); fim(t, e); });
    connect(m_pk, &Pacotes::achou, this, [this](bool deu, const QStringList &l, int seg, const QString &erro) {
        if (deu) { m_pacotesNovos = l; m_attSistema.clear(); if (!l.isEmpty()) m_attSistema << QVariantMap{{u"id"_s, u"sistema"_s}, {u"tipo"_s, u"sistema"_s}, {u"nome"_s, u"Sistema"_s}, {u"icone"_s, u"image://icone/athena-configuracoes"_s}, {u"sub"_s, (l.size() == 1 ? u"1 parte nova"_s : u"%1 partes novas"_s.arg(l.size())) + (seg ? (seg == 1 ? u", 1 de segurança"_s : u", %1 de segurança"_s.arg(seg)) : QString())}, {u"quantas"_s, l.size()}, {u"seguranca"_s, seg}}; }
        if (!erro.isEmpty() && m_erroProcura.isEmpty()) m_erroProcura = erro; if (m_procurando > 0) --m_procurando; juntarAtualizacoes(); });
}
void Motor::rodarDebian(std::shared_ptr<Trabalho> t)
{
    ligarPacotes(); m_doPk = t; const QStringList l = m_pacotesNovos; const QString nome = t->refs.value(0); Pacotes *p = m_pk; if (t->tipo == "sistema"_L1) QMetaObject::invokeMethod(p, [p, l] { p->atualizar(l); }); else QMetaObject::invokeMethod(p, [p, nome] { p->instalar(nome); });
}
void Motor::rodarPrograma(std::shared_ptr<Trabalho> t)      // .deb e programas da pasta Programas: o mesmo caminho do menu de apps
{
    auto *p = new QProcess(this); p->setProcessChannelMode(QProcess::MergedChannels); connect(p, &QProcess::finished, this, [this, p, t](int c) { const QString s = QString::fromUtf8(p->readAll()); p->deleteLater(); fim(t, c == 0 ? QString() : s.contains("ERRO"_L1) ? s.section(u"ERRO "_s, 1).section(u'\n', 0, 0) : u"Não deu para tirar"_s); }); connect(p, &QProcess::errorOccurred, this, [this, p, t](QProcess::ProcessError e) { if (e == QProcess::FailedToStart) { p->deleteLater(); fim(t, u"Não deu para tirar"_s); } });
    auto amb = QProcessEnvironment::systemEnvironment(); amb.insert(u"ATHENA_QUIETO"_s, u"1"_s); p->setProcessEnvironment(amb); p->start(u"athena-programas"_s, {u"remover"_s, (t->refs.value(1) == "programa"_L1 ? QDir::homePath() + u"/.local/share/applications/"_s : u"/usr/share/applications/"_s) + t->refs[0]});
}

// ── atualizações ──
void Motor::procurarAtualizacoes(bool agora)
{
    if (!agora && !m_procurando && !m_procurouAgora && limitada()) { if (!m_esperandoRede) { m_esperandoRede = true; Q_EMIT atualizacoesMudaram(); } return; }
    if (m_procurando || (!agora && m_procurouAgora)) return; m_esperandoRede = false; if (!ligado()) { m_erroProcura = u"Sem internet agora"_s; Q_EMIT atualizacoesMudaram(); return; } m_procurando = 2; m_erroProcura.clear(); Q_EMIT atualizacoesMudaram();
    m_vista.start([this] {
        Contexto cx; QVariantMap porApp; QStringList bases; double baixaBases = 0; QString erro;
        for (int u = 0; u < 2; ++u) {
            if (u && !QFile::exists(QDir::homePath() + u"/.local/share/flatpak/repo"_s)) break; Erro e; G<FlatpakInstallation> in(u ? flatpak_installation_new_user(nullptr, &e) : flatpak_installation_new_system(nullptr, &e)); if (!in.p) continue; GPtrArray *l = flatpak_installation_list_installed_refs_for_update(in, nullptr, &e); if (!l) { erro = emPortugues(e.e); continue; } if (!l->len) { g_ptr_array_unref(l); continue; }
            Andamento a; a.sóOlhar = true; G<FlatpakTransaction> tr(flatpak_transaction_new_for_installation(in, nullptr, &e)); if (tr.p) { flatpak_transaction_add_default_dependency_sources(tr); ligarSinais(tr, &a); for (guint i = 0; i < l->len; ++i) { char *r = flatpak_ref_format_ref(static_cast<FlatpakRef *>(g_ptr_array_index(l, i))); flatpak_transaction_add_update(tr, r, nullptr, nullptr, &e); g_free(r); } flatpak_transaction_run(tr, nullptr, &e); } g_ptr_array_unref(l);
            const QString marca = u ? u"pessoa:"_s : QString();
            for (const QVariant &v : a.olhado.value(u"ops"_s).toList()) { const QVariantMap o = v.toMap(); const QString r = o[u"ref"_s].toString(), n = r.section(u'/', 1, 1); if (r.startsWith("app/"_L1)) porApp[n] = QVariantMap{{u"id"_s, n}, {u"refs"_s, QStringList{marca + r}}, {u"baixa"_s, o[u"baixa"_s]}}; else { bases << marca + r; baixaBases += o[u"baixa"_s].toDouble(); } }
        }
        for (auto i = porApp.begin(); i != porApp.end(); ++i) { QVariantMap m = i->toMap(); QStringList meus = m[u"refs"_s].toStringList(); for (qsizetype k = 0; k < bases.size();) if (bases[k].section(u'/', 1, 1).startsWith(i.key() + u'.')) meus << bases.takeAt(k); else ++k; m[u"refs"_s] = meus; *i = m; }      // a tradução do app vai com o app
        QMetaObject::invokeMethod(this, [this, porApp, bases, baixaBases, erro] {
            if (m_saindo) return; m_attFlatpak.clear(); for (QVariant v : porApp) { QVariantMap m = v.toMap(); const QVariantMap c = m_cat->ficha(m[u"id"_s].toString()); const Instalado x = m_inst.value(m[u"id"_s].toString()); m[u"tipo"_s] = u"app"_s; m[u"nome"_s] = c.isEmpty() ? x.nome : c[u"nome"_s].toString(); m[u"icone"_s] = c.isEmpty() ? u"image://icone/"_s + x.id : c[u"icone"_s].toString(); const QString nova = c[u"versao"_s].toString(); m[u"sub"_s] = nova.isEmpty() || nova == x.versao ? u"Consertos e melhorias"_s : x.versao.isEmpty() ? u"Versão %1"_s.arg(nova) : u"Da versão %1 para a %2"_s.arg(x.versao, nova); m[u"novidades"_s] = c[u"novidades"_s]; m_attFlatpak << m; }
            if (!bases.isEmpty()) m_attFlatpak << QVariantMap{{u"id"_s, u"bases"_s}, {u"tipo"_s, u"bases"_s}, {u"nome"_s, u"Bases dos apps"_s}, {u"icone"_s, u"image://icone/athena-peca"_s}, {u"sub"_s, bases.size() == 1 ? u"1 peça que os apps dividem"_s : u"%1 peças que os apps dividem"_s.arg(bases.size())}, {u"refs"_s, bases}, {u"baixa"_s, baixaBases}};
            if (!erro.isEmpty()) m_erroProcura = erro; if (m_procurando > 0) --m_procurando; juntarAtualizacoes(); }, Qt::QueuedConnection);
    });
    ligarPacotes(); Pacotes *p = m_pk; QMetaObject::invokeMethod(p, [p] { p->procurar(); });
    const int vez = ++m_vez; QTimer::singleShot(90000, this, [this, vez] { if (m_procurando > 0 && vez == m_vez) { m_procurando = 0; if (m_erroProcura.isEmpty()) m_erroProcura = u"O sistema demorou para responder. Tente de novo"_s; juntarAtualizacoes(); } });      // ninguém fica em "Procurando…" para sempre
}
void Motor::juntarAtualizacoes()
{
    m_atualizacoes = m_attSistema + m_attFlatpak; if (!m_procurando) { m_procurouAgora = true; if (m_erroProcura.isEmpty()) { m_procurouEm = QDateTime::currentDateTime(); m_guardadas = int(m_atualizacoes.size()); QSettings s(conf(), QSettings::IniFormat); s.setValue("Atualizacoes"_L1, m_guardadas); s.setValue("Procurou"_L1, m_procurouEm.toString(Qt::ISODate)); } } Q_EMIT atualizacoesMudaram();
}
void Motor::atualizar(const QString &id) { for (const QVariant &v : std::as_const(m_atualizacoes)) { const QVariantMap m = v.toMap(); if (m[u"id"_s] != id) continue; auto t = std::make_shared<Trabalho>(); t->id = id; t->nome = m[u"nome"_s].toString(); t->icone = m[u"icone"_s].toString(); t->tipo = id == "sistema"_L1 ? u"sistema"_s : u"atualizar"_s; t->debian = id == "sistema"_L1; t->refs = m[u"refs"_s].toStringList(); entrar(t); return; } }
void Motor::atualizarTudo() { const QVariantList l = m_atualizacoes; for (const QVariant &v : l) atualizar(v.toMap()[u"id"_s].toString()); }

// ── catálogo novo ──
void Motor::renovarCatalogo(bool agora)
{
    if (m_catalogoAndando || !ligado() || (!agora && m_cat->pronto() && limitada())) return; QSettings s(conf(), QSettings::IniFormat); const QDateTime u = QDateTime::fromString(s.value("Catalogo"_L1).toString(), Qt::ISODate); if (!agora && m_cat->pronto() && u.isValid() && u.secsTo(QDateTime::currentDateTime()) < 20 * 3600) return; m_catalogoAndando = true; Q_EMIT catalogoAndou(); baixarListas();
}
void Motor::baixarListas()      // mais baixados e notas (uma vez por semana), depois o catálogo e o índice
{
    auto *rede = new QNetworkAccessManager(this); auto pop = std::make_shared<QJsonObject>(); auto segue = std::make_shared<std::function<void(int)>>(); QDir().mkpath(cache());
    auto indice = [this, rede] {
        rede->deleteLater(); m_vista.start([this] {
            Contexto cx; Erro e; G<FlatpakInstallation> in(flatpak_installation_new_system(nullptr, &e)); gboolean trocou = FALSE; const bool ok = in.p && flatpak_installation_update_appstream_full_sync(in, "flathub", nullptr, nullptr, nullptr, &trocou, nullptr, &e); if (!ok && e.e) qWarning("loja: catálogo: %s", e.e->message);
            const QString noDisco = QDir(QFileInfo(CASA_FP + u"/appstream/flathub/x86_64/active"_s).canonicalFilePath()).dirName(); QMetaObject::invokeMethod(this, [this, ok, noDisco] {
                if (m_saindo) return; auto acaba = [this, ok] { m_catalogoAndando = false; if (ok) { QSettings s(conf(), QSettings::IniFormat); s.setValue("Catalogo"_L1, QDateTime::currentDateTime().toString(Qt::ISODate)); } Q_EMIT catalogoAndou(); };
                const bool listas = QFileInfo(cache() + u"/populares.json"_s).lastModified() > QFileInfo(Catalogo::daPessoa()).lastModified(); if ((noDisco.isEmpty() || noDisco == m_cat->edicaoDoFlathub()) && m_cat->pronto() && !listas) return acaba();
                auto *p = new QProcess(this); p->setStandardOutputFile(QProcess::nullDevice()); p->setProcessChannelMode(QProcess::ForwardedErrorChannel); connect(p, &QProcess::finished, this, [this, p, acaba](int c) { p->deleteLater(); if (c == 0) { m_cat->abrir(); ++m_mudancas; Q_EMIT mudou(); } acaba(); });
                QStringList a{u"-n"_s, u"10"_s, u"athena-loja-indice"_s, u"--saida"_s, Catalogo::daPessoa()}; for (const char *n : {"populares", "notas"}) if (const QString c = cache() + u"/%1.json"_s.arg(QLatin1String(n)); QFile::exists(c)) a << u"--%1"_s.arg(QLatin1String(n)) << c; p->start(u"nice"_s, a); }, Qt::QueuedConnection);
        });
    };
    const QFileInfo velho(cache() + u"/populares.json"_s), veio(u"/usr/share/athena/loja/populares.json"_s); const QDateTime nova = qMax(velho.lastModified(), veio.lastModified()); if (nova.isValid() && nova.daysTo(QDateTime::currentDateTime()) < 7) { indice(); return; }
    auto pega = [rede](const QString &u, std::function<void(QByteArray)> f) { QNetworkRequest r{QUrl(u)}; r.setHeader(QNetworkRequest::UserAgentHeader, u"Athena-Loja/1.0"_s); r.setTransferTimeout(40000); QNetworkReply *n = rede->get(r); connect(n, &QNetworkReply::finished, n, [n, f] { n->deleteLater(); f(n->error() == QNetworkReply::NoError ? n->readAll() : QByteArray()); }); };
    auto grava = [](const QString &c, const QByteArray &b) { QSaveFile f(c); if (f.open(QIODevice::WriteOnly)) { f.write(b); f.commit(); } };
    *segue = [this, pop, segue, pega, grava, indice](int pg) { pega(u"https://flathub.org/api/v2/collection/popular?page=%1&per_page=250"_s.arg(pg), [=, this](const QByteArray &b) { const QJsonArray h = QJsonDocument::fromJson(b).object().value("hits"_L1).toArray(); for (const auto &v : h) { const QJsonObject o = v.toObject(); if (const int n = o.value("installs_last_month"_L1).toInt(); n > 0) pop->insert(o.value("app_id"_L1).toString(), n); }
        if (h.size() == 250 && pg < 16) { (*segue)(pg + 1); return; } if (pop->size() > 500) grava(cache() + u"/populares.json"_s, QJsonDocument(*pop).toJson(QJsonDocument::Compact)); pega(u"https://odrs.gnome.org/1.0/reviews/api/ratings"_s, [=](const QByteArray &n) { if (n.size() > 100000) grava(cache() + u"/notas.json"_s, n); indice(); *segue = nullptr; }); }); };
    (*segue)(1);
}

// ── abrir e o resto ──
void Motor::abrir(const QString &id)
{
    QString d; if (m_inst.contains(id)) d = m_inst.value(id).desktop; else for (const Instalado &x : m_inst) if (x.ref == id) d = x.desktop; if (d.isEmpty()) d = m_cat->linha(id).value(u"desktop"_s).toString(); if (d.isEmpty()) d = id + u".desktop"_s;
    if (!QProcess::startDetached(u"kstart"_s, {u"--application"_s, d.endsWith(".desktop"_L1) ? d.chopped(8) : d})) QProcess::startDetached(u"gtk-launch"_s, {d}); Q_EMIT aviso(u"Abrindo %1"_s.arg(m_cat->linha(id).value(u"nome"_s, m_inst.value(id).nome).toString()));
}
void Motor::tamanhoDosDados(const QString &id) { m_vista.start([this, id] { qint64 t = 0; const QString p = QDir::homePath() + u"/.var/app/"_s + id; if (QFileInfo(p).isDir()) { QDirIterator i(p, QDir::Files | QDir::Hidden | QDir::NoSymLinks, QDirIterator::Subdirectories); while (i.hasNext()) { i.next(); t += i.fileInfo().size(); } } QMetaObject::invokeMethod(this, [this, id, t] { Q_EMIT dadosDe(id, double(t)); }, Qt::QueuedConnection); }); }
void Motor::reiniciar() { QDBusConnection::sessionBus().asyncCall(QDBusMessage::createMethodCall(u"org.kde.LogoutPrompt"_s, u"/LogoutPrompt"_s, u"org.kde.LogoutPrompt"_s, u"promptReboot"_s)); }
void Motor::abrirPermissoes() { QProcess::startDetached(u"athena-configuracoes"_s, {u"--pagina"_s, u"privacidade"_s}); }
void Motor::guardarNoPendrive() { QProcess::startDetached(u"athena-instalador"_s, {u"--pendrive"_s}); }
void Motor::abrirSite(const QString &u) { if (u.startsWith("http"_L1)) QProcess::startDetached(u"xdg-open"_s, {u}); }
