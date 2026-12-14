#include "sistema.h"
#include "etiquetas.h"
#include "janela.h"

#include <KApplicationTrader>
#include <KConfigGroup>
#include <KIO/ApplicationLauncherJob>
#include <KIO/AskUserActionInterface>
#include <KIO/CopyJob>
#include <KIO/DeleteOrTrashJob>
#include <KIO/FileUndoManager>
#include <KIO/JobTracker>
#include <KIO/JobUiDelegateFactory>
#include <KIO/MkdirJob>
#include <KIO/OpenUrlJob>
#include <KIO/RestoreJob>
#include <KIO/WidgetsAskUserActionHandler>
#include <KDirNotify>
#include <KJobTrackerInterface>
#include <KPropertiesDialog>
#include <KSharedConfig>
#include <KTerminalLauncherJob>
#include <KUrlMimeData>
#include <Solid/Device>
#include <Solid/DeviceNotifier>
#include <Solid/OpticalDrive>
#include <Solid/StorageAccess>
#include <Solid/StorageDrive>
#include <Solid/StorageVolume>

#include <QClipboard>
#include <QDir>
#include <QFileInfo>
#include <QGuiApplication>
#include <QMimeData>
#include <QProcess>
#include <QStandardPaths>
#include <QWindow>

namespace
{
const QColor AZUL_DO_SISTEMA(52, 120, 246);
const QByteArray CORTE("application/x-kde-cutselection");

KSharedConfig::Ptr athenarc() { return KSharedConfig::openConfig(QStringLiteral("athenarc")); }

// trabalhos do KIO com as perguntas padrão (arquivo já existe, sem permissão…) e o andamento nas notificações
template<typename J> J *preparado(J *job)
{
    job->setUiDelegate(KIO::createDefaultJobUiDelegate(KJobUiDelegate::AutoHandlingEnabled, nullptr));
    if (KJobTrackerInterface *t = KIO::getJobTracker()) t->registerJob(job);
    return job;
}

QString caminhoDe(QStandardPaths::StandardLocation l) { return QStandardPaths::writableLocation(l); }

// sobe até achar o disco do volume (o pendrive), para saber se é removível
Solid::Device discoDe(const Solid::Device &d)
{
    Solid::Device p = d;
    for (int i = 0; i < 4 && p.isValid(); ++i) {
        if (p.is<Solid::StorageDrive>()) return p;
        p = p.parent();
    }
    return {};
}
}

Sistema::Sistema(QObject *pai) : QObject(pai)
{
    lerTema();
    m_globais = KConfigWatcher::create(KSharedConfig::openConfig(QStringLiteral("kdeglobals")));
    connect(m_globais.data(), &KConfigWatcher::configChanged, this, [this] { lerTema(); });
    m_athena = KConfigWatcher::create(athenarc());
    connect(m_athena.data(), &KConfigWatcher::configChanged, this, [this] { lerTema(); });

    connect(QGuiApplication::clipboard(), &QClipboard::dataChanged, this, &Sistema::areaMudou);

    auto *desfazer = KIO::FileUndoManager::self();
    connect(desfazer, &KIO::FileUndoManager::undoAvailable, this, &Sistema::desfazerMudou);
    connect(desfazer, &KIO::FileUndoManager::undoTextChanged, this, &Sistema::desfazerMudou);

    lerDispositivos();
    auto *n = Solid::DeviceNotifier::instance();
    connect(n, &Solid::DeviceNotifier::deviceAdded, this, [this] { lerDispositivos(); });
    connect(n, &Solid::DeviceNotifier::deviceRemoved, this, [this] { lerDispositivos(); });
}

// ───────────────────────── tema (o mesmo das Configurações)

void Sistema::lerTema()
{
    KSharedConfig::openConfig(QStringLiteral("kdeglobals"))->reparseConfiguration();
    athenarc()->reparseConfiguration();
    const KConfigGroup g = KSharedConfig::openConfig(QStringLiteral("kdeglobals"))->group(QStringLiteral("General"));
    const bool escuro = g.readEntry("ColorScheme", QString()).contains(QLatin1String("Escuro"));
    const QString propria = athenarc()->group(QStringLiteral("Aparencia")).readEntry("Destaque", QString());
    const QString a = propria.isEmpty() ? g.readEntry("AccentColor", QString()) : propria;
    QColor c;
    if (a.contains(QLatin1Char(','))) {
        const auto p = a.split(QLatin1Char(','));
        if (p.size() >= 3) c = QColor(p[0].toInt(), p[1].toInt(), p[2].toInt());
    } else if (!a.isEmpty()) c = QColor(a);
    if (!c.isValid()) c = AZUL_DO_SISTEMA;
    if (escuro == m_escuro && c == m_destaque) return;
    m_escuro = escuro;
    m_destaque = c;
    Q_EMIT temaMudou();
    for (auto it = m_janelas.cbegin(); it != m_janelas.cend(); ++it)
        if (it.key()) it.value()->preparar(it.key(), 22, m_escuro);
}

// ───────────────────────── lugares e dispositivos

QVariantMap Sistema::lugares() const
{
    auto u = [](QStandardPaths::StandardLocation l) { return QUrl::fromLocalFile(caminhoDe(l)); };
    return {
        {QStringLiteral("recentes"), QUrl(QStringLiteral("recentlyused:/files"))},
        {QStringLiteral("mesa"), u(QStandardPaths::DesktopLocation)},
        {QStringLiteral("documentos"), u(QStandardPaths::DocumentsLocation)},
        {QStringLiteral("downloads"), u(QStandardPaths::DownloadLocation)},
        {QStringLiteral("imagens"), u(QStandardPaths::PicturesLocation)},
        {QStringLiteral("musicas"), u(QStandardPaths::MusicLocation)},
        {QStringLiteral("videos"), u(QStandardPaths::MoviesLocation)},
        {QStringLiteral("inicio"), QUrl::fromLocalFile(QDir::homePath())},
        {QStringLiteral("computador"), QUrl::fromLocalFile(QStringLiteral("/"))},
        {QStringLiteral("lixeira"), QUrl(QStringLiteral("trash:/"))},
    };
}

QVariantList Sistema::dispositivos() const { return m_dispositivos; }

void Sistema::lerDispositivos()
{
    QVariantList r;
    const auto lista = Solid::Device::listFromType(Solid::DeviceInterface::StorageAccess);
    for (const Solid::Device &d : lista) {
        const Solid::Device disco = discoDe(d);
        const auto *drive = disco.isValid() ? disco.as<Solid::StorageDrive>() : nullptr;
        if (!drive || !(drive->isRemovable() || drive->isHotpluggable())) continue;
        if (const auto *v = d.as<Solid::StorageVolume>(); v && (v->isIgnored() || v->usage() != Solid::StorageVolume::FileSystem)) continue;
        auto *acesso = d.as<Solid::StorageAccess>();
        if (!acesso) continue;
        // avisa quando monta/desmonta (uma conexão por aparelho)
        connect(acesso, &Solid::StorageAccess::accessibilityChanged, this, &Sistema::lerDispositivos, Qt::UniqueConnection);
        QString nome = d.description();
        if (const auto *v = d.as<Solid::StorageVolume>(); v && !v->label().isEmpty()) nome = v->label();
        r.append(QVariantMap{
            {QStringLiteral("udi"), d.udi()},
            {QStringLiteral("nome"), nome.isEmpty() ? QStringLiteral("Pendrive") : nome},
            {QStringLiteral("montado"), acesso->isAccessible()},
            {QStringLiteral("url"), acesso->isAccessible() ? QUrl::fromLocalFile(acesso->filePath()) : QUrl()},
            {QStringLiteral("icone"), disco.is<Solid::OpticalDrive>() ? QStringLiteral("disco") : QStringLiteral("pendrive")},
        });
    }
    if (r == m_dispositivos) return;
    m_dispositivos = r;
    Q_EMIT dispositivosMudou();
}

void Sistema::montar(const QString &udi)
{
    Solid::Device d(udi);
    auto *acesso = d.as<Solid::StorageAccess>();
    if (!acesso) return;
    if (acesso->isAccessible()) { Q_EMIT montado(QUrl::fromLocalFile(acesso->filePath())); return; }
    connect(acesso, &Solid::StorageAccess::setupDone, this, [this, udi](Solid::ErrorType e, const QVariant &info) {
        Solid::Device d(udi);
        auto *a = d.as<Solid::StorageAccess>();
        if (e == Solid::NoError && a) Q_EMIT montado(QUrl::fromLocalFile(a->filePath()));
        else Q_EMIT erro(info.toString().isEmpty() ? QStringLiteral("Não foi possível abrir o aparelho.") : info.toString());
        lerDispositivos();
    }, Qt::SingleShotConnection);
    acesso->setup();
}

void Sistema::ejetar(const QString &udi)
{
    Solid::Device d(udi);
    if (auto *acesso = d.as<Solid::StorageAccess>(); acesso && acesso->isAccessible()) {
        connect(acesso, &Solid::StorageAccess::teardownDone, this, [this, udi](Solid::ErrorType e, const QVariant &info) {
            if (e != Solid::NoError) { Q_EMIT erro(info.toString().isEmpty() ? QStringLiteral("O aparelho está em uso.") : info.toString()); return; }
            Solid::Device d(udi);
            Solid::Device disco = discoDe(d);
            if (auto *o = disco.isValid() ? disco.as<Solid::OpticalDrive>() : nullptr) o->eject();
            lerDispositivos();
        }, Qt::SingleShotConnection);
        acesso->teardown();
    } else {
        Solid::Device disco = discoDe(d);
        if (auto *o = disco.isValid() ? disco.as<Solid::OpticalDrive>() : nullptr) o->eject();
    }
}

// ───────────────────────── abrir

void Sistema::abrir(const QList<QUrl> &urls)
{
    for (const QUrl &u : urls) {
        auto *job = new KIO::OpenUrlJob(u);
        job->setUiDelegate(KIO::createDefaultJobUiDelegate(KJobUiDelegate::AutoHandlingEnabled, nullptr));
        job->setRunExecutables(false);    // programa baixado não roda com dois cliques: abre como arquivo
        job->start();
    }
}

QVariantList Sistema::appsPara(const QString &mime) const
{
    QVariantList r;
    const auto lista = KApplicationTrader::queryByMimeType(mime);
    for (const KService::Ptr &s : lista) {
        if (s->noDisplay()) continue;
        r.append(QVariantMap{{QStringLiteral("id"), s->storageId()}, {QStringLiteral("nome"), s->name()}, {QStringLiteral("icone"), s->icon()}});
        if (r.size() >= 8) break;
    }
    return r;
}

void Sistema::abrirCom(const QList<QUrl> &urls, const QString &app)
{
    KIO::ApplicationLauncherJob *job;
    if (app.isEmpty()) job = new KIO::ApplicationLauncherJob();           // pergunta com qual app
    else {
        const KService::Ptr s = KService::serviceByStorageId(app);
        if (!s) return;
        job = new KIO::ApplicationLauncherJob(s);
    }
    job->setUrls(urls);
    job->setUiDelegate(KIO::createDefaultJobUiDelegate(KJobUiDelegate::AutoHandlingEnabled, nullptr));
    job->start();
}

// ───────────────────────── copiar, recortar, colar, soltar

void Sistema::copiar(const QList<QUrl> &urls, bool recortar)
{
    if (urls.isEmpty()) return;
    auto *m = new QMimeData;
    KUrlMimeData::setUrls(urls, urls, m);
    m->setData(CORTE, recortar ? QByteArrayLiteral("1") : QByteArrayLiteral("0"));
    QGuiApplication::clipboard()->setMimeData(m);
}

bool Sistema::podeColar() const
{
    const QMimeData *m = QGuiApplication::clipboard()->mimeData();
    return m && m->hasUrls();
}

void Sistema::colar(const QUrl &destino)
{
    const QMimeData *m = QGuiApplication::clipboard()->mimeData();
    if (!m || !m->hasUrls()) return;
    const QList<QUrl> urls = KUrlMimeData::urlsFromMimeData(m);
    const bool recortado = m->data(CORTE) == "1";
    if (urls.isEmpty()) return;
    KIO::CopyJob *job = recortado ? KIO::move(urls, destino) : KIO::copy(urls, destino);
    KIO::FileUndoManager::self()->recordCopyJob(preparado(job));
    if (recortado) QGuiApplication::clipboard()->clear();    // recortado só cola uma vez
}

void Sistema::soltar(const QList<QUrl> &urls, const QUrl &destino, bool copiar)
{
    QList<QUrl> validos;
    const QUrl dest = destino.adjusted(QUrl::StripTrailingSlash);
    for (const QUrl &u : urls) {
        if (u.adjusted(QUrl::StripTrailingSlash) == dest) continue;                                  // nela mesma
        if (u.adjusted(QUrl::RemoveFilename | QUrl::StripTrailingSlash) == dest && !copiar) continue; // já está aqui
        validos.append(u);
    }
    if (validos.isEmpty()) return;
    if (dest.scheme() == QLatin1String("trash")) { lixeira(validos); return; }
    KIO::CopyJob *job = copiar ? KIO::copy(validos, dest) : KIO::move(validos, dest);
    KIO::FileUndoManager::self()->recordCopyJob(preparado(job));
}

// ───────────────────────── lixeira e apagar

void Sistema::lixeira(const QList<QUrl> &urls)
{
    if (urls.isEmpty()) return;
    KIO::CopyJob *job = KIO::trash(urls);
    KIO::FileUndoManager::self()->recordJob(KIO::FileUndoManager::Trash, urls, QUrl(QStringLiteral("trash:/")), preparado(job));
}

// "Apagar arquivos de verdade" (Configurações › Privacidade e segurança): ligado, o apagar e o esvaziar da
// lixeira passam pelo athena-apagar, que cobre cada arquivo com dados aleatórios antes de ele sumir.
static bool apagarDeVerdade()
{
    KSharedConfig::Ptr c = KSharedConfig::openConfig(QStringLiteral("athenarc"));
    c->reparseConfiguration();
    return c->group(QStringLiteral("Seguranca")).readEntry("ApagarDeVerdade", true)
        && !QStandardPaths::findExecutable(QStringLiteral("athena-apagar")).isEmpty();
}

// caminho no disco de um item (arquivo comum ou da lixeira da pessoa: trash:/0-nome/...)
static QStringList caminhosNoDisco(const QUrl &u)
{
    if (u.isLocalFile()) return {u.toLocalFile()};
    if (u.scheme() != QLatin1String("trash")) return {};
    const QString caminho = u.path();                       // /0-nome ou /0-nome/dentro/da/pasta
    if (!caminho.startsWith(QLatin1String("/0-"))) return {}; // outra lixeira (pendrive): fica com o KIO
    const QString resto = caminho.mid(3);
    const QString topo = resto.section(QLatin1Char('/'), 0, 0), dentro = resto.section(QLatin1Char('/'), 1);
    const QString lix = QStandardPaths::writableLocation(QStandardPaths::GenericDataLocation) + QStringLiteral("/Trash");
    if (topo.isEmpty() || topo.contains(QLatin1String(".."))) return {};
    if (!dentro.isEmpty()) return {lix + QStringLiteral("/files/") + topo + QLatin1Char('/') + dentro};
    return {lix + QStringLiteral("/files/") + topo, lix + QStringLiteral("/info/") + topo + QStringLiteral(".trashinfo")};
}

static void marcarLixeiraVazia()
{
    KSharedConfig::Ptr t = KSharedConfig::openConfig(QStringLiteral("trashrc"), KConfig::SimpleConfig);
    t->group(QStringLiteral("Status")).writeEntry("Empty", true);
    t->sync();
}

void Sistema::apagarDeVez(const QStringList &caminhos, const QList<QUrl> &avisar, bool lixeiraToda)
{
    auto *p = new QProcess(this);
    p->setProgram(QStringLiteral("athena-apagar"));
    p->setArguments(lixeiraToda ? QStringList{QStringLiteral("--lixeira")} : QStringList{QStringLiteral("--")} + caminhos);
    p->setProcessChannelMode(QProcess::ForwardedErrorChannel);
    connect(p, &QProcess::finished, this, [this, p, avisar, lixeiraToda](int codigo) {
        p->deleteLater();
        if (lixeiraToda) {
            marcarLixeiraVazia();
            org::kde::KDirNotify::emitFilesAdded(QUrl(QStringLiteral("trash:/")));
        }
        if (!avisar.isEmpty()) org::kde::KDirNotify::emitFilesRemoved(avisar);
        if (codigo != 0) Q_EMIT erro(QStringLiteral("Alguns itens não puderam ser apagados de verdade."));
    });
    p->start();
}

void Sistema::apagar(const QList<QUrl> &urls)
{
    if (urls.isEmpty()) return;
    QStringList caminhos;
    bool todos = apagarDeVerdade();
    for (const QUrl &u : urls) {
        const QStringList c = caminhosNoDisco(u);
        if (c.isEmpty()) { todos = false; break; }
        caminhos << c;
    }
    if (!todos) {
        auto *job = new KIO::DeleteOrTrashJob(urls, KIO::AskUserActionInterface::Delete, KIO::AskUserActionInterface::DefaultConfirmation, this);
        job->start();
        return;
    }
    // a mesma pergunta do KIO ("apagar de vez?"); só a forma de apagar muda
    auto *pergunta = new KIO::WidgetsAskUserActionHandler(this);
    connect(pergunta, &KIO::AskUserActionInterface::askUserDeleteResult, this,
            [this, pergunta, caminhos](bool pode, const QList<QUrl> &itens) {
                pergunta->deleteLater();
                if (pode) apagarDeVez(caminhos, itens, false);
            });
    pergunta->askUserDelete(urls, KIO::AskUserActionInterface::Delete, KIO::AskUserActionInterface::DefaultConfirmation, nullptr);
}

void Sistema::esvaziarLixeira()
{
    if (!apagarDeVerdade()) {
        auto *job = new KIO::DeleteOrTrashJob({}, KIO::AskUserActionInterface::EmptyTrash, KIO::AskUserActionInterface::DefaultConfirmation, this);
        job->start();
        return;
    }
    auto *pergunta = new KIO::WidgetsAskUserActionHandler(this);
    connect(pergunta, &KIO::AskUserActionInterface::askUserDeleteResult, this, [this, pergunta](bool pode) {
        pergunta->deleteLater();
        if (pode) apagarDeVez({}, {}, true);
    });
    pergunta->askUserDelete({}, KIO::AskUserActionInterface::EmptyTrash, KIO::AskUserActionInterface::DefaultConfirmation, nullptr);
}

void Sistema::restaurar(const QList<QUrl> &urls)
{
    if (urls.isEmpty()) return;
    preparado(KIO::restoreFromTrash(urls));
}

// ───────────────────────── criar, renomear, duplicar, desfazer

QUrl Sistema::nomeLivre(const QUrl &dentro, const QString &base, const QString &extensao) const
{
    const QString pasta = dentro.toLocalFile();
    auto nome = [&](int n) { return (n <= 1 ? base : QStringLiteral("%1 %2").arg(base).arg(n)) + extensao; };
    int n = 1;
    if (!pasta.isEmpty()) while (QFileInfo::exists(pasta + QLatin1Char('/') + nome(n)) && n < 1000) ++n;
    QUrl u = dentro;
    u.setPath(u.path().endsWith(QLatin1Char('/')) ? u.path() + nome(n) : u.path() + QLatin1Char('/') + nome(n));
    return u;
}

void Sistema::novaPasta(const QUrl &dentro)
{
    const QUrl u = nomeLivre(dentro, QStringLiteral("Nova pasta"), QString());
    KIO::MkdirJob *job = KIO::mkdir(u);
    job->setUiDelegate(KIO::createDefaultJobUiDelegate(KJobUiDelegate::AutoHandlingEnabled, nullptr));
    KIO::FileUndoManager::self()->recordJob(KIO::FileUndoManager::Mkdir, {}, u, job);
    connect(job, &KJob::result, this, [this, u](KJob *j) { if (!j->error()) Q_EMIT criado(u); });
}

bool Sistema::renomear(const QUrl &url, const QString &novoNome)
{
    const QString n = novoNome.trimmed();
    if (n.isEmpty() || n.contains(QLatin1Char('/')) || n == QLatin1String(".") || n == QLatin1String("..")) {
        Q_EMIT erro(QStringLiteral("Esse nome não pode ser usado."));
        return false;
    }
    QUrl destino = url.adjusted(QUrl::RemoveFilename);
    destino.setPath(destino.path() + n);
    if (destino == url) return true;
    if (destino.isLocalFile() && QFileInfo::exists(destino.toLocalFile())) {
        Q_EMIT erro(QStringLiteral("Já existe um item chamado “%1” aqui.").arg(n));
        return false;
    }
    KIO::CopyJob *job = KIO::moveAs(url, destino, KIO::HideProgressInfo);
    job->setUiDelegate(KIO::createDefaultJobUiDelegate(KJobUiDelegate::AutoHandlingEnabled, nullptr));
    KIO::FileUndoManager::self()->recordJob(KIO::FileUndoManager::Rename, {url}, destino, job);
    return true;
}

void Sistema::duplicar(const QList<QUrl> &urls)
{
    for (const QUrl &u : urls) {
        const QFileInfo fi(u.toLocalFile());
        const QString ext = fi.isDir() || fi.completeSuffix().isEmpty() ? QString() : QLatin1Char('.') + fi.completeSuffix();
        const QString base = (fi.isDir() ? fi.fileName() : fi.fileName().chopped(ext.size())) + QStringLiteral(" (cópia)");
        const QUrl destino = nomeLivre(u.adjusted(QUrl::RemoveFilename | QUrl::StripTrailingSlash), base, ext);
        KIO::CopyJob *job = KIO::copyAs(u, destino);
        KIO::FileUndoManager::self()->recordCopyJob(preparado(job));
    }
}

void Sistema::desfazer() { KIO::FileUndoManager::self()->undo(); }
bool Sistema::podeDesfazer() const { return KIO::FileUndoManager::self()->isUndoAvailable(); }
QString Sistema::textoDesfazer() const { return KIO::FileUndoManager::self()->undoText(); }

// ───────────────────────── outros

void Sistema::propriedades(const QList<QUrl> &urls)
{
    if (!urls.isEmpty()) KPropertiesDialog::showDialog(urls, nullptr, false);
}

void Sistema::abrirTerminal(const QUrl &pasta)
{
    auto *job = new KTerminalLauncherJob(QString());
    job->setWorkingDirectory(pasta.isLocalFile() ? pasta.toLocalFile() : QDir::homePath());
    job->start();
}

void Sistema::enviarPorEmail(const QList<QUrl> &urls)
{
    QStringList args;
    for (const QUrl &u : urls) if (u.isLocalFile()) args << QStringLiteral("--attach") << u.toLocalFile();
    if (!args.isEmpty()) QProcess::startDetached(QStringLiteral("xdg-email"), args);
}

void Sistema::copiarCaminho(const QList<QUrl> &urls)
{
    QStringList l;
    for (const QUrl &u : urls) l << (u.isLocalFile() ? u.toLocalFile() : u.toDisplayString());
    QGuiApplication::clipboard()->setText(l.join(QLatin1Char('\n')));
}

QStringList Sistema::etiquetas() const { return Etiquetas::nomes(); }
QString Sistema::corDaEtiqueta(const QString &e) const { return Etiquetas::cor(e); }

void Sistema::alternarEtiqueta(const QList<QUrl> &urls, const QString &etiqueta)
{
    // se todos já têm, tira de todos; senão, põe em todos
    bool todos = !urls.isEmpty();
    for (const QUrl &u : urls) if (!Etiquetas::doArquivo(u.toLocalFile()).contains(etiqueta)) { todos = false; break; }
    for (const QUrl &u : urls) {
        if (!u.isLocalFile()) continue;
        QStringList l = Etiquetas::doArquivo(u.toLocalFile());
        l.removeAll(etiqueta);
        if (!todos) l.append(etiqueta);
        if (!Etiquetas::definir(u.toLocalFile(), l)) Q_EMIT erro(QStringLiteral("Não deu para pôr a etiqueta em “%1”.").arg(u.fileName()));
    }
    Q_EMIT etiquetasMudaram();
}

QUrl Sistema::paraUrl(const QString &texto) const
{
    QString t = texto.trimmed();
    if (t.startsWith(QLatin1Char('~'))) t = QDir::homePath() + t.mid(1);
    if (t.startsWith(QLatin1Char('/'))) return QUrl::fromLocalFile(QDir::cleanPath(t));
    const QUrl u = QUrl::fromUserInput(t, QDir::homePath(), QUrl::AssumeLocalFile);
    return u;
}

bool Sistema::existe(const QUrl &url) const
{
    return !url.isLocalFile() || QFileInfo::exists(url.toLocalFile());
}

void Sistema::preparar(QWindow *janela)
{
    if (!janela) return;
    Janela *&j = m_janelas[janela];
    if (!j) {
        j = new Janela(this);
        connect(janela, &QObject::destroyed, this, [this, janela] { delete m_janelas.take(janela); });
    }
    j->preparar(janela, 22, m_escuro);
}

void Sistema::moverJanela(QWindow *janela) { if (janela) janela->startSystemMove(); }
void Sistema::redimensionar(QWindow *janela, int bordas) { if (janela) janela->startSystemResize(Qt::Edges(bordas)); }

void Sistema::pedir(const QList<QUrl> &urls, bool selecionar)
{
    if (urls.isEmpty()) { Q_EMIT novaJanela(QUrl::fromLocalFile(QDir::homePath()), {}); return; }
    if (!selecionar) { for (const QUrl &u : urls) Q_EMIT novaJanela(u, {}); return; }
    // "mostrar na pasta": abre a pasta de cada um com ele selecionado (agrupados por pasta)
    QHash<QUrl, QList<QUrl>> porPasta;
    QList<QUrl> ordem;
    for (const QUrl &u : urls) {
        const QUrl p = u.adjusted(QUrl::RemoveFilename | QUrl::StripTrailingSlash);
        if (!porPasta.contains(p)) ordem.append(p);
        porPasta[p].append(u);
    }
    for (const QUrl &p : ordem) Q_EMIT novaJanela(p, porPasta.value(p));
}
