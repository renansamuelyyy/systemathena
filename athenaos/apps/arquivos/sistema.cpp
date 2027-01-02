#include "sistema.h"
#include "etiquetas.h"
#include "janela.h"

#include <KApplicationTrader>
#include <KConfigGroup>
#include <KDesktopFile>
#include "../comum/nuvens.h"
#include <KIO/ApplicationLauncherJob>
#include <KIO/AskUserActionInterface>
#include <KIO/CopyJob>
#include <KIO/DeleteJob>
#include <KIO/EmptyTrashJob>
#include <KIO/FileUndoManager>
#include <KIO/JobTracker>
#include <KIO/JobUiDelegateFactory>
#include <KIO/MkdirJob>
#include <KIO/OpenUrlJob>
#include <KIO/RestoreJob>
#include "../comum/delegado.h"
#include <KDirNotify>
#include <KJobTrackerInterface>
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
#include <QDBusConnection>
#include <QDBusMessage>
#include <QDir>
#include <QFileInfo>
#include <QGuiApplication>
#include <QMimeData>
#include <QDBusPendingCallWatcher>
#include <QDBusPendingReply>
#include <QProcess>
#include <QStandardPaths>
#include <QRegularExpression>
#include <QStorageInfo>
#include "../comum/email.h"
#include "../comum/so_aqui.h"
#include "../comum/tamanho.h"
#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>
#include <QWindow>
#include <QCryptographicHash>
#include <QLocale>
#include <memory>
#include <sys/xattr.h>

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
    Delegado::instalar();           // já existe, apagar de vez, abrir com: as janelas da Athena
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
        {QStringLiteral("computador"), QUrl(QStringLiteral("computador:/"))},
        {QStringLiteral("lixeira"), QUrl(QStringLiteral("trash:/"))},
    };
}

void Sistema::lerNuvens() { const QVariantList l = Nuvens::lista(); if (l != m_nuvens) { m_nuvens = l; Q_EMIT nuvensMudou(); } }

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
        if (!acesso || acesso->filePath().startsWith(QLatin1String("/run/live/"))) continue;   // o pendrive da própria Athena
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
    lerDiscos();
    if (r == m_dispositivos) return;
    m_dispositivos = r;
    Q_EMIT dispositivosMudou();
}

static const QString UDISKS = QStringLiteral("org.freedesktop.UDisks2");
// o disco aberto de dentro de um trancado ("" = ainda trancado)
static QString pedacoAberto(const QString &udi)
{
    auto m = QDBusMessage::createMethodCall(UDISKS, udi, QStringLiteral("org.freedesktop.DBus.Properties"), QStringLiteral("Get")); m << UDISKS + QStringLiteral(".Encrypted") << QStringLiteral("CleartextDevice");
    const QString p = QDBusConnection::systemBus().call(m, QDBus::Block, 1500).arguments().value(0).value<QDBusVariant>().variant().value<QDBusObjectPath>().path(); return p == QLatin1String("/") ? QString() : p;
}
void Sistema::destrancar(const QString &udi, const QString &senha)
{
    auto m = QDBusMessage::createMethodCall(UDISKS, udi, UDISKS + QStringLiteral(".Encrypted"), QStringLiteral("Unlock")); m << senha << QVariantMap(); m.setInteractiveAuthorizationAllowed(true);
    auto *w = new QDBusPendingCallWatcher(QDBusConnection::systemBus().asyncCall(m, 60000), this);
    connect(w, &QDBusPendingCallWatcher::finished, this, [this, w, udi] {
        w->deleteLater(); const QDBusPendingReply<QDBusObjectPath> r = *w; if (r.isError()) { if (r.error().name().contains(QLatin1String("NotAuthorized"))) Q_EMIT erro(QStringLiteral("Sem permissão para abrir este disco")); else Q_EMIT senhaErrada(udi); return; }
        const QString claro = r.value().path(); QTimer::singleShot(700, this, [this, claro] { lerDispositivos(); montar(claro); });       // o sistema leva um instante para reconhecer o que há dentro
    });
}

// os discos de "Este computador": o do sistema, os outros do computador (o Windows, por exemplo) e os que estão na USB
void Sistema::lerDiscos()
{
    QVariantList r;
    const auto por = [&r](const QString &udi, const QString &nome, const QString &tipo, qint64 total, qint64 livre, const QString &onde, const char *cor, const char *icone, bool ejetavel, const QString &nota = {}) {
        const bool m = !onde.isEmpty(); QString sub = m ? QStringLiteral("%1 livres de %2").arg(Tamanho::disco(double(livre)), Tamanho::disco(double(total))) : total > 0 ? Tamanho::disco(double(total)) : QString();
        if (!tipo.isEmpty()) sub = sub.isEmpty() ? tipo : tipo + QStringLiteral(", ") + sub; if (!nota.isEmpty()) sub = nota;
        r << QVariantMap{{QStringLiteral("udi"), udi}, {QStringLiteral("nome"), nome}, {QStringLiteral("sub"), sub}, {QStringLiteral("total"), double(total)}, {QStringLiteral("livre"), double(livre)}, {QStringLiteral("montado"), m}, {QStringLiteral("url"), m ? QUrl::fromLocalFile(onde) : QUrl()},
                         {QStringLiteral("cor"), QString::fromLatin1(cor)}, {QStringLiteral("icone"), QString::fromLatin1(icone)}, {QStringLiteral("ejetavel"), ejetavel}};
    };
    const QStorageInfo raiz(QStringLiteral("/"));
    por({}, QStringLiteral("Athena"), {}, raiz.bytesTotal(), raiz.bytesAvailable(), QStringLiteral("/"), "#5E5CE6", "disco", false,
        SoAqui::vivoSemGuardar() ? QStringLiteral("%1 livres. Some tudo ao desligar").arg(Tamanho::disco(double(raiz.bytesAvailable()))) : QString());
    if (!r.isEmpty()) { QVariantMap m = r[0].toMap(); m[QStringLiteral("url")] = QUrl::fromLocalFile(QDir::homePath()); r[0] = m; }       // o disco da Athena abre onde estão as coisas da pessoa
    QVariantList fora;
    for (const Solid::Device &d : Solid::Device::listFromType(Solid::DeviceInterface::StorageAccess)) {
        const Solid::Device disco = discoDe(d); const auto *drive = disco.isValid() ? disco.as<Solid::StorageDrive>() : nullptr;
        const auto *v = d.as<Solid::StorageVolume>(); const auto *a = d.as<Solid::StorageAccess>(); if (!a || !drive) continue;
        // disco de fora trancado com senha (LUKS, BitLocker): aparece fechado até a pessoa destrancar
        if (v && !v->isIgnored() && v->usage() == Solid::StorageVolume::Encrypted) {
            if (!drive->isRemovable() && !drive->isHotpluggable()) continue;
            if (const QString claro = pedacoAberto(d.udi()); !claro.isEmpty()) continue;
            const qsizetype antes = r.size(); por(d.udi(), v->label().trimmed().isEmpty() ? QStringLiteral("Disco trancado") : v->label().trimmed(), {}, qint64(v->size()), 0, {}, "#8E8E93", "cadeado", false, QStringLiteral("%1, trancado com senha").arg(Tamanho::disco(double(v->size()))));
            QVariantMap m = r[antes].toMap(); m[QStringLiteral("trancado")] = true; r.removeAt(antes); fora << m; continue;
        }
        if (v && (v->isIgnored() || v->usage() != Solid::StorageVolume::FileSystem)) continue;
        const QString onde = a->isAccessible() ? a->filePath() : QString();
        if (onde == QLatin1String("/") || onde.startsWith(QLatin1String("/run/live/")) || onde.startsWith(QLatin1String("/boot")) || onde == QLatin1String("/home")) continue;
        const bool solto = drive->isRemovable() || drive->isHotpluggable(), cd = disco.is<Solid::OpticalDrive>();
        const QString fs = v ? v->fsType() : QString(), rotulo = v ? v->label().trimmed() : QString(); const qint64 tam = v ? qint64(v->size()) : 0;
        // pedaços que o Windows e os fabricantes escondem: recuperação, reservado
        static const QRegularExpression escondido(QStringLiteral("^(recovery|recupera[cç][aã]o|winre.*|system reserved|reservado.*|efi|sysvol|esp)$"), QRegularExpression::CaseInsensitiveOption);
        if (!solto && (escondido.match(rotulo).hasMatch() || (tam > 0 && tam < 2000000000LL))) continue;
        QString nome = rotulo, tipo; const char *cor = "#0A84FF", *icone = "disco";
        if (cd) { tipo = QStringLiteral("CD ou DVD"); cor = "#8E8E93"; }
        else if (solto) {
            const bool cartao = drive->driveType() == Solid::StorageDrive::SdMmc || drive->driveType() == Solid::StorageDrive::MemoryStick; const bool hd = !drive->isRemovable() || (tam > 0 && tam > 300000000000LL && drive->driveType() == Solid::StorageDrive::HardDisk);
            tipo = cartao ? QStringLiteral("Cartão de memória") : hd ? QStringLiteral("HD externo") : QStringLiteral("Pendrive"); cor = cartao || hd ? "#30B0C7" : "#FF9500"; icone = cartao || hd ? "disco" : "usb";
            if (nome.isEmpty()) nome = disco.product().trimmed().isEmpty() ? tipo : disco.product().trimmed();
        } else if (nome.isEmpty() || nome == QLatin1String("OS") || nome == QLatin1String("Windows")) {
            nome = fs == QLatin1String("ntfs") || fs == QLatin1String("ntfs3") ? QStringLiteral("Windows") : QStringLiteral("Disco de %1").arg(Tamanho::disco(double(tam)));
        }
        qint64 total = tam, livre = 0; if (!onde.isEmpty()) { const QStorageInfo s(onde); total = s.bytesTotal(); livre = s.bytesAvailable(); }
        const qsizetype antes = r.size(); por(d.udi(), nome, tipo, total, livre, onde, cor, icone, solto); if (solto && r.size() > antes) fora << r.takeLast();
    }
    r += fora; if (r == m_discos) return;
    m_discos = r; Q_EMIT discosMudou();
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

static QString ajudante(const QString &nome);
static QVariantMap linhasParaMapa(const QByteArray &b);

void Sistema::abrir(const QList<QUrl> &urls)
{
    for (const QUrl &u : urls) {
        // atalho de um programa extraído (ex.: o Tor): entra no menu de apps e abre por lá, como qualquer app
        if (u.isLocalFile() && u.path().endsWith(QLatin1String(".desktop")) && podeVirarApp(u) && KDesktopFile(u.toLocalFile()).hasApplicationType()) {
            auto *p = new QProcess(this);
            connect(p, &QProcess::finished, this, [this, p] {
                const QVariantMap m = linhasParaMapa(p->readAllStandardOutput());
                const QString id = m.value(QStringLiteral("pronto")).toString();
                if (id.isEmpty()) Q_EMIT erro(m.value(QStringLiteral("erro"), QStringLiteral("Este atalho não abre nenhum programa.")).toString());
                else {
                    abrirCom({}, id);
                    Q_EMIT recado(QStringLiteral("%1 está no menu de apps. Para deixar na doca, arraste até ela.").arg(m.value(QStringLiteral("nome")).toString()));
                }
                p->deleteLater();
            });
            p->start(ajudante(QStringLiteral("athena-programas")), {QStringLiteral("registrar"), u.toLocalFile()});
            continue;
        }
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
        KService::Ptr s = KService::serviceByStorageId(app);
        if (!s) {   // instalado agora (o cache do KDE ainda não sabe dele): lê o .desktop direto
            const QString d = QStandardPaths::locate(QStandardPaths::ApplicationsLocation, app.endsWith(QLatin1String(".desktop")) ? app : app + QStringLiteral(".desktop"));
            if (!d.isEmpty()) s = KService::Ptr(new KService(d));
        }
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

// A tela de desligar do pendrive que não guarda: escolhe um disco de verdade e copia para uma pasta nova tudo o que é da pessoa
void Sistema::copiarTudoMeu()
{
    // sem um disco de fora não há para onde copiar: diz isso antes, em vez de abrir uma pasta vazia
    lerDiscos(); QStringList fora; QString fechado;
    for (const QVariant &x : std::as_const(m_discos)) {
        const QVariantMap m = x.toMap(); const QString udi = m.value(QStringLiteral("udi")).toString(); if (udi.isEmpty() || m.value(QStringLiteral("trancado")).toBool()) continue;
        if (m.value(QStringLiteral("montado")).toBool()) { const QString q = m.value(QStringLiteral("url")).toUrl().toLocalFile(); if (!QStorageInfo(q).isReadOnly()) { if (m.value(QStringLiteral("ejetavel")).toBool()) fora.prepend(q); else fora << q; } }
        else if (m.value(QStringLiteral("ejetavel")).toBool() && !m_tentei.contains(udi)) fechado = udi;
    }
    if (const QString t = qEnvironmentVariable("ATHENA_TESTE_DISCO"); !t.isEmpty()) fora << t;       // SOMENTE TESTE: uma pasta faz de conta que é o pendrive
    // o pendrive está ligado, mas ainda não foi aberto: abre
    if (!fechado.isEmpty()) {
        m_tentei << fechado; Solid::Device d(fechado);
        if (auto *a = d.as<Solid::StorageAccess>()) { connect(a, &Solid::StorageAccess::setupDone, this, [this] { QTimer::singleShot(200, this, &Sistema::copiarTudoMeu); }, Qt::SingleShotConnection); a->setup(); return; }
    }
    if (fora.isEmpty()) {
        const bool denovo = m_pediDisco; m_pediDisco = true;
        Delegado::perguntar(this, QStringLiteral("pergunta"), {{QStringLiteral("titulo"), denovo ? QStringLiteral("Ainda não achei nenhum disco") : QStringLiteral("Conecte um HD ou outro pendrive")},
                            {QStringLiteral("texto"), denovo ? QStringLiteral("Confira o encaixe, ou troque de entrada USB. Se aparecer um aviso perguntando se pode liberar o aparelho, aceite") : QStringLiteral("Seus arquivos vão para ele. O pendrive da Athena não serve: ele não guarda nada")}, {QStringLiteral("icone"), QStringLiteral("athena-pendrive")},
                            {QStringLiteral("botoes"), QJsonArray{Delegado::botao("cancelar", QStringLiteral("Cancelar")), Delegado::botao("sim", denovo ? QStringLiteral("Tentar de novo") : QStringLiteral("Já conectei"), "azul", true)}}}, [this](const QJsonObject &r) {
            if (r.value(QStringLiteral("fazer")).toString() == QLatin1String("sim")) { m_tentei.clear(); QTimer::singleShot(600, this, &Sistema::copiarTudoMeu); } else Q_EMIT apagou();
        });
        return;
    }
    auto *p = new QProcess(this); p->setProcessChannelMode(QProcess::ForwardedErrorChannel);
    connect(p, &QProcess::errorOccurred, this, [this](QProcess::ProcessError e) { if (e == QProcess::FailedToStart) Q_EMIT apagou(); });
    connect(p, &QProcess::finished, this, [this, p] {
        const QJsonObject r = QJsonDocument::fromJson(p->readAllStandardOutput()).object(); p->deleteLater();
        const QString onde = r.value(QStringLiteral("arquivos")).toArray().at(0).toString();
        if (!r.value(QStringLiteral("ok")).toBool() || onde.isEmpty()) { Q_EMIT apagou(); return; }
        const QStorageInfo disco(onde); const QByteArray tipo = disco.fileSystemType();
        // o próprio sistema ao vivo mora na memória: copiar para dentro dele não salva nada
        if (!qEnvironmentVariableIsSet("ATHENA_TESTE_VIVO") && (disco.rootPath() == QLatin1String("/") || tipo == "tmpfs" || tipo == "overlay")) {
            Delegado::perguntar(this, QStringLiteral("pergunta"), {{QStringLiteral("titulo"), QStringLiteral("Essa pasta também some ao desligar")}, {QStringLiteral("texto"), QStringLiteral("Escolha um lugar num HD, em outro pendrive ou no disco do computador. Eles ficam na lateral, em Locais.")}, {QStringLiteral("icone"), QStringLiteral("dialog-warning")}}, [this](const QJsonObject &) { copiarTudoMeu(); });
            return;
        }
        const SoAqui::Conta c = SoAqui::contar(); if (c.vazia()) { Delegado::perguntar(this, QStringLiteral("pergunta"), {{QStringLiteral("titulo"), QStringLiteral("Não há nada novo para copiar")}, {QStringLiteral("texto"), QStringLiteral("Você ainda não criou nem baixou arquivos nesta sessão")}, {QStringLiteral("icone"), QStringLiteral("folder")}}, [this](const QJsonObject &) { Q_EMIT apagou(); }); return; }
        if (disco.isValid() && disco.bytesAvailable() < c.bytes) { Delegado::perguntar(this, QStringLiteral("pergunta"), {{QStringLiteral("titulo"), QStringLiteral("Não cabe aí")}, {QStringLiteral("texto"), QStringLiteral("Seus arquivos ocupam %1 e esse disco tem %2 livres.").arg(Tamanho::disco(double(c.bytes)), Tamanho::disco(double(disco.bytesAvailable())))}, {QStringLiteral("icone"), QStringLiteral("dialog-warning")}}, [this](const QJsonObject &) { copiarTudoMeu(); }); return; }
        const QString base = onde + QStringLiteral("/Arquivos da Athena ") + QDate::currentDate().toString(QStringLiteral("dd-MM-yyyy")); QString pasta = base;
        for (int i = 2; QFileInfo::exists(pasta); ++i) pasta = base + QStringLiteral(" (%1)").arg(i);
        if (!QDir().mkpath(pasta)) { Delegado::perguntar(this, QStringLiteral("pergunta"), {{QStringLiteral("titulo"), QStringLiteral("Não consegui gravar aí")}, {QStringLiteral("texto"), QStringLiteral("Esse disco não deixa gravar. Escolha outro lugar.")}, {QStringLiteral("icone"), QStringLiteral("dialog-warning")}}, [this](const QJsonObject &) { copiarTudoMeu(); }); return; }
        const int falhou = SoAqui::copiarDosApps(c, pasta);         // Notas, Calendário, Cofres, Lembretes: poucos e pequenos
        const auto fim = [this, pasta, c, falhou] {
            QProcess::execute(QStringLiteral("sync"), {QStringLiteral("-f"), pasta});                      // no pendrive de verdade, não só na memória
            const QString f = c.frase(false, Tamanho::disco(double(c.bytes))), nome = QFileInfo(pasta).fileName();
            Delegado::perguntar(this, QStringLiteral("pergunta"), {{QStringLiteral("titulo"), falhou ? QStringLiteral("Quase tudo copiado") : QStringLiteral("Tudo copiado")},
                                {QStringLiteral("texto"), falhou ? QStringLiteral("%1 não foram. O resto está em “%2”. Veja se há espaço no disco antes de desligar.").arg(falhou == 1 ? QStringLiteral("1 arquivo dos apps") : QStringLiteral("%1 arquivos dos apps").arg(falhou), nome)
                                                                 : QStringLiteral("Em “%1”: %2. Já pode desligar.").arg(nome, f)}, {QStringLiteral("icone"), falhou ? QStringLiteral("dialog-warning") : QStringLiteral("athena-pendrive")}}, [this](const QJsonObject &) { Q_EMIT apagou(); });
        };
        if (c.pastas.isEmpty()) { fim(); return; }
        QList<QUrl> l; for (const QString &f : c.pastas) l << QUrl::fromLocalFile(f);
        KIO::CopyJob *job = preparado(KIO::copy(l, QUrl::fromLocalFile(pasta)));
        connect(job, &KJob::result, this, [this, job, fim] { if (job->error()) { QTimer::singleShot(0, this, [this] { Q_EMIT apagou(); }); return; } fim(); });       // (no erro, a pergunta já apareceu)
    });
    p->start(QStringLiteral("/usr/libexec/athena/athena-dialogo"), {QStringLiteral("abrir")});
    p->write(QJsonDocument(QJsonObject{{QStringLiteral("app"), QStringLiteral("athena-arquivos")}, {QStringLiteral("titulo"), QStringLiteral("Onde guardar seus arquivos?")}, {QStringLiteral("soPasta"), true}, {QStringLiteral("aceitar"), QStringLiteral("Copiar aqui")}, {QStringLiteral("filtros"), QJsonArray()}, {QStringLiteral("pasta"), fora.first()}}).toJson(QJsonDocument::Compact)); p->closeWriteChannel();
}

// A pasta onde se vai pôr ainda existe? Se ela sumiu (apagada noutra janela, pendrive tirado), o KIO dava o nome dela ao primeiro arquivo,
// e o segundo perguntava "Já existe": trocar apagava o primeiro de vez.
bool Sistema::pastaExiste(const QUrl &d, const QString &fim)
{
    if (!d.isLocalFile() || QFileInfo(d.toLocalFile()).isDir()) return true;
    Q_EMIT erro(QStringLiteral("A pasta “%1” não existe mais. %2").arg(d.adjusted(QUrl::StripTrailingSlash).fileName(), fim));
    return false;
}

void Sistema::colar(const QUrl &destino)
{
    const QMimeData *m = QGuiApplication::clipboard()->mimeData();
    if (!m || !m->hasUrls()) return;
    const QList<QUrl> urls = KUrlMimeData::urlsFromMimeData(m);
    const bool recortado = m->data(CORTE) == "1";
    if (urls.isEmpty() || !pastaExiste(destino)) return;
    KIO::CopyJob *job = recortado ? KIO::move(urls, destino) : KIO::copy(urls, destino);
    KIO::FileUndoManager::self()->recordCopyJob(preparado(job));
    if (recortado) {                                         // recortado só cola uma vez
        QDBusConnection::sessionBus().call(QDBusMessage::createMethodCall(QStringLiteral("org.athena.Doca"), QStringLiteral("/org/athena/Copiados"),
                                                                          QStringLiteral("org.athena.Copiados"), QStringLiteral("Esquecer")), QDBus::Block, 500);
        QGuiApplication::clipboard()->clear();
    }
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
    if (!pastaExiste(dest)) return;
    // de um disco para outro (pendrive, celular), soltar copia; no mesmo disco, move
    if (!copiar && dest.isLocalFile() && validos.first().isLocalFile()
        && QStorageInfo(QFileInfo(validos.first().toLocalFile()).absolutePath()).device() != QStorageInfo(dest.toLocalFile()).device()) copiar = true;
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
        Q_EMIT apagou();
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
    // a mesma pergunta dos dois jeitos ("Apagar de vez?"); só a forma de apagar muda
    auto *pergunta = new Delegado::Perguntas(this);
    connect(pergunta, &KIO::AskUserActionInterface::askUserDeleteResult, this,
            [this, pergunta, caminhos, todos](bool pode, const QList<QUrl> &itens) {
                pergunta->deleteLater();
                if (!pode) { Q_EMIT apagou(); return; }
                if (todos) { apagarDeVez(caminhos, itens, false); return; }
                connect(preparado(KIO::del(itens)), &KJob::result, this, [this] { Q_EMIT apagou(); });
            });
    pergunta->askUserDelete(urls, KIO::AskUserActionInterface::Delete, KIO::AskUserActionInterface::DefaultConfirmation, nullptr);
}

void Sistema::esvaziarLixeira()
{
    auto *pergunta = new Delegado::Perguntas(this);
    connect(pergunta, &KIO::AskUserActionInterface::askUserDeleteResult, this, [this, pergunta](bool pode) {
        pergunta->deleteLater();
        if (!pode) { Q_EMIT apagou(); return; }
        if (apagarDeVerdade()) apagarDeVez({}, {}, true);
        else connect(preparado(KIO::emptyTrash()), &KJob::result, this, [this] { Q_EMIT apagou(); });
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
    if (!pastaExiste(dentro, QStringLiteral("Nada foi criado."))) return;
    const QUrl u = nomeLivre(dentro, QStringLiteral("Nova pasta"), QString());
    KIO::MkdirJob *job = KIO::mkdir(u);
    job->setUiDelegate(KIO::createDefaultJobUiDelegate(KJobUiDelegate::AutoHandlingEnabled, nullptr));
    KIO::FileUndoManager::self()->recordJob(KIO::FileUndoManager::Mkdir, {}, u, job);
    connect(job, &KJob::result, this, [this, u](KJob *j) { if (!j->error()) Q_EMIT criado(u); });
}

void Sistema::novoDocumento(const QUrl &dentro, const QString &tipo)
{
    if (!pastaExiste(dentro, QStringLiteral("Nada foi criado."))) return;
    auto *p = new QProcess(this);
    connect(p, &QProcess::finished, this, [this, p] {
        const QString l = QString::fromUtf8(p->readAllStandardOutput()).trimmed();
        if (l.startsWith(QLatin1String("PRONTO "))) Q_EMIT criado(QUrl::fromLocalFile(l.mid(7)));
        else Q_EMIT erro(l.startsWith(QLatin1String("ERRO ")) ? l.mid(5) : QStringLiteral("Não deu para criar o arquivo aqui."));
        p->deleteLater();
    });
    p->start(ajudante(QStringLiteral("athena-novo")), {tipo, dentro.toLocalFile()});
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

// sem nada para desfazer, o undo() do KIO lê uma lista vazia e derruba o programa
void Sistema::desfazer() { if (podeDesfazer()) KIO::FileUndoManager::self()->undo(); }
bool Sistema::podeDesfazer() const { return KIO::FileUndoManager::self()->isUndoAvailable(); }
QString Sistema::textoDesfazer() const { QString t = KIO::FileUndoManager::self()->undoText(); return t.remove(QLatin1Char('&')); }       // (o KDE marca a letra do atalho com &)

// ───────────────────────── outros

void Sistema::propriedades(const QList<QUrl> &urls)
{
    if (!urls.isEmpty()) Q_EMIT informacoes(urls);
}

QVariantMap Sistema::etiquetasDe(const QList<QUrl> &urls) const
{
    QHash<QString, int> n;
    for (const QUrl &u : urls) if (u.isLocalFile()) for (const QString &e : Etiquetas::doArquivo(u.toLocalFile())) ++n[e];
    QVariantMap r;
    for (auto i = n.cbegin(); i != n.cend(); ++i) r[i.key()] = i.value() == urls.size() ? 2 : 1;
    return r;
}

void Sistema::abrirTerminal(const QUrl &pasta)
{
    auto *job = new KTerminalLauncherJob(QString());
    job->setWorkingDirectory(pasta.isLocalFile() ? pasta.toLocalFile() : QDir::homePath());
    job->start();
}

void Sistema::enviarPorEmail(const QList<QUrl> &urls)
{
    QStringList l; for (const QUrl &u : urls) if (u.isLocalFile()) l << u.toLocalFile();
    if (const QString e = Email::enviar(l); !e.isEmpty()) Q_EMIT erro(e);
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

// a pasta de "ver por dentro" só vale se alguma coisa chegou a ser aberta ali (uma senha cancelada deixava a pasta vazia)
bool Sistema::temAlgo(const QUrl &url) const { return !QDir(url.toLocalFile()).isEmpty(QDir::AllEntries | QDir::Hidden | QDir::NoDotAndDotDot); }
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

void Sistema::pedir(const QList<QUrl> &urls, bool selecionar, int especial)
{
    if (urls.isEmpty()) { Q_EMIT novaJanela(QUrl::fromLocalFile(QDir::homePath()), {}, false); return; }
    // arquivo compactado ou programa aberto de fora (área de trabalho, navegador): a pasta dele, com ele escolhido, e já abrindo
    if (especial == 2 && !urls.isEmpty()) { Q_EMIT novaJanela(urls.first().adjusted(QUrl::RemoveFilename | QUrl::StripTrailingSlash), urls, 2); return; }
    if (especial) { for (const QUrl &u : urls) Q_EMIT novaJanela(u.adjusted(QUrl::RemoveFilename | QUrl::StripTrailingSlash), {u}, 1); return; }
    if (!selecionar) { for (const QUrl &u : urls) Q_EMIT novaJanela(u, {}, false); return; }
    // "mostrar na pasta": abre a pasta de cada um com ele selecionado (agrupados por pasta)
    QHash<QUrl, QList<QUrl>> porPasta;
    QList<QUrl> ordem;
    for (const QUrl &u : urls) {
        const QUrl p = u.adjusted(QUrl::RemoveFilename | QUrl::StripTrailingSlash);
        if (!porPasta.contains(p)) ordem.append(p);
        porPasta[p].append(u);
    }
    for (const QUrl &p : ordem) Q_EMIT novaJanela(p, porPasta.value(p), false);
}

// ───────────────────────── compactados e programas baixados

static QString ajudante(const QString &nome)
{
    const QString p = QStandardPaths::findExecutable(nome);
    return p.isEmpty() ? QStringLiteral("/usr/bin/") + nome : p;
}

static QVariantMap linhasParaMapa(const QByteArray &saida)
{
    QVariantMap m;
    for (const QByteArray &l : saida.split('\n')) {
        const int i = l.indexOf(' ');
        if (i > 0) m.insert(QString::fromUtf8(l.left(i)).toLower(), QString::fromUtf8(l.mid(i + 1)));
    }
    return m;
}

void Sistema::analisar(const QUrl &url)
{
    if (!url.isLocalFile()) { Q_EMIT analisado(url, {{QStringLiteral("tipo"), QStringLiteral("nada")}}); return; }
    auto *p = new QProcess(this);
    connect(p, &QProcess::finished, this, [this, p, url] {
        Q_EMIT analisado(url, linhasParaMapa(p->readAllStandardOutput()));
        p->deleteLater();
    });
    p->start(ajudante(QStringLiteral("athena-compactados")), {QStringLiteral("tipo"), url.toLocalFile()});
}

void Sistema::infoPrograma(const QUrl &url)
{
    auto *p = new QProcess(this);
    auto saida = std::make_shared<QByteArray>();
    connect(p, &QProcess::readyReadStandardOutput, this, [this, p, url, saida] {   // nome e tipo primeiro; tamanho e ícone depois
        saida->append(p->readAllStandardOutput());
        QVariantMap m = linhasParaMapa(*saida);
        if (!m.contains(QStringLiteral("forma")) || m.contains(QStringLiteral("tamanho"))) return;
        m.insert(QStringLiteral("arquivo"), url.fileName());
        m.insert(QStringLiteral("data"), QFileInfo(url.toLocalFile()).lastModified());
        Q_EMIT programaInfo(url, m);
    });
    connect(p, &QProcess::finished, this, [this, p, url, saida] {
        saida->append(p->readAllStandardOutput());
        QVariantMap m = linhasParaMapa(*saida);
        // de onde veio: o navegador anota o endereço no próprio arquivo (atributo user.xdg.origin.url)
        QByteArray origem(2048, 0);
        const ssize_t n = getxattr(QFile::encodeName(url.toLocalFile()).constData(), "user.xdg.origin.url", origem.data(), origem.size());
        if (n > 0) m.insert(QStringLiteral("origem"), QUrl(QString::fromUtf8(origem.left(n))).host());
        m.insert(QStringLiteral("data"), QFileInfo(url.toLocalFile()).lastModified());
        m.insert(QStringLiteral("arquivo"), url.fileName());
        Q_EMIT programaInfo(url, m);
        p->deleteLater();
        // depois, sem segurar o botão Instalar: o mesmo app na Loja
        auto *q = new QProcess(this);
        connect(q, &QProcess::finished, this, [this, q, url, m]() mutable {
            const QVariantMap l = linhasParaMapa(q->readAllStandardOutput());
            if (l.contains(QStringLiteral("loja"))) { m.insert(QStringLiteral("loja"), l.value(QStringLiteral("loja"))); Q_EMIT programaInfo(url, m); }
            q->deleteLater();
        });
        q->start(ajudante(QStringLiteral("athena-programas")), {QStringLiteral("loja"), m.value(QStringLiteral("nome")).toString()});
    });
    p->start(ajudante(QStringLiteral("athena-programas")), {QStringLiteral("info"), url.toLocalFile()});
}

int Sistema::rodar(const QString &tipo, const QString &titulo, const QStringList &args, const QString &senha)
{
    const int id = m_proximaTarefa++;
    auto *p = new QProcess(this);
    m_tarefas.insert(id, p);
    auto estado = std::make_shared<QVariantMap>();
    (*estado)[QStringLiteral("pct")] = 0; (*estado)[QStringLiteral("passo")] = 0;
    connect(p, &QProcess::readyReadStandardOutput, this, [this, p, id, tipo, titulo, estado] {
        while (p->canReadLine()) {
            const QString l = QString::fromUtf8(p->readLine()).trimmed();
            if (l.startsWith(QLatin1String("PCT "))) (*estado)[QStringLiteral("pct")] = l.mid(4).toInt();
            else if (l.startsWith(QLatin1String("PASSO "))) (*estado)[QStringLiteral("passo")] = l.mid(6).toInt();
            else if (l.startsWith(QLatin1String("PASTA ")) || l.startsWith(QLatin1String("PRONTO"))) (*estado)[QStringLiteral("resultado")] = l.section(QLatin1Char(' '), 1);
            else if (l == QLatin1String("SENHA") || l == QLatin1String("SENHA_ERRADA")) (*estado)[QStringLiteral("estado")] = l.toLower();
            else if (l.startsWith(QLatin1String("ERRO "))) (*estado)[QStringLiteral("erro")] = l.mid(5);
            else continue;
            Q_EMIT tarefa(id, tipo, titulo, estado->value(QStringLiteral("pct")).toInt(), estado->value(QStringLiteral("passo")).toInt(), QStringLiteral("rodando"), QString());
        }
    });
    connect(p, &QProcess::finished, this, [this, p, id, tipo, titulo, estado](int codigo, QProcess::ExitStatus st) {
        QString e = estado->value(QStringLiteral("estado")).toString();
        if (e.isEmpty()) e = (codigo == 0 && st == QProcess::NormalExit) ? QStringLiteral("pronto") : QStringLiteral("erro");
        const QString r = e == QLatin1String("erro") ? estado->value(QStringLiteral("erro"), QStringLiteral("Não deu certo.")).toString()
                                                     : estado->value(QStringLiteral("resultado")).toString();
        if (!m_tarefas.contains(id)) e = QStringLiteral("cancelado");
        m_tarefas.remove(id);
        Q_EMIT tarefa(id, tipo, titulo, 100, estado->value(QStringLiteral("passo")).toInt(), e, r);
        p->deleteLater();
    });
    p->start(ajudante(tipo == QLatin1String("instalar") ? QStringLiteral("athena-programas") : QStringLiteral("athena-compactados")), args);
    // a senha vai pela entrada (nunca na linha de comando nem no registro)
    p->write(senha.toUtf8() + '\n');
    p->closeWriteChannel();
    Q_EMIT tarefa(id, tipo, titulo, 0, 0, QStringLiteral("rodando"), QString());
    return id;
}

QUrl Sistema::pastaDentro(const QUrl &arquivo) const
{
    const QByteArray h = QCryptographicHash::hash(arquivo.toLocalFile().toUtf8() + QByteArray::number(QFileInfo(arquivo.toLocalFile()).lastModified().toSecsSinceEpoch()),
                                                  QCryptographicHash::Sha1).toHex().left(10);
    return QUrl::fromLocalFile(QStandardPaths::writableLocation(QStandardPaths::GenericCacheLocation)
                               + QStringLiteral("/athena/dentro/") + QString::fromLatin1(h) + QLatin1Char('/') + arquivo.fileName());
}

int Sistema::extrair(const QUrl &arquivo, const QUrl &destino, const QString &senha, bool dentro)
{
    QStringList a{QStringLiteral("extrair"), arquivo.toLocalFile(), destino.toLocalFile()};
    if (dentro) a << QStringLiteral("dentro");
    return rodar(dentro ? QStringLiteral("dentro") : QStringLiteral("extrair"), arquivo.fileName(), a, senha);
}

int Sistema::compactar(const QList<QUrl> &urls, const QString &nome, const QString &forma, const QString &senha)
{
    if (urls.isEmpty()) return 0;
    const QString pasta = urls.first().adjusted(QUrl::RemoveFilename | QUrl::StripTrailingSlash).toLocalFile();
    QString n = nome.trimmed().isEmpty() ? QStringLiteral("Arquivos") : nome.trimmed();
    const QString ext = forma == QLatin1String("7z") ? QStringLiteral(".7z") : QStringLiteral(".zip");
    if (!n.endsWith(ext, Qt::CaseInsensitive)) n += ext;
    QStringList a{QStringLiteral("compactar"), pasta + QLatin1Char('/') + n, forma};
    for (const QUrl &u : urls) a << u.toLocalFile();
    return rodar(QStringLiteral("compactar"), n, a, senha);
}

int Sistema::instalarPrograma(const QUrl &url)
{
    return rodar(QStringLiteral("instalar"), url.fileName(), {QStringLiteral("instalar"), url.toLocalFile()}, QString());
}

void Sistema::abrirPrograma(const QUrl &url)
{
    QProcess::startDetached(ajudante(QStringLiteral("athena-programas")), {QStringLiteral("abrir"), url.toLocalFile()});
}

bool Sistema::podeVirarApp(const QUrl &url) const
{
    if (!url.isLocalFile()) return false;
    const QFileInfo f(url.toLocalFile());
    for (const QString &d : QStandardPaths::standardLocations(QStandardPaths::ApplicationsLocation))
        if (f.absoluteFilePath().startsWith(d + QLatin1Char('/')) || f.canonicalFilePath().startsWith(d + QLatin1Char('/'))) return false;   // já é um app do menu (ou um atalho para ele)
    if (f.isDir()) {
        const QDir d(f.absoluteFilePath());
        if (!d.entryList({QStringLiteral("*.desktop")}, QDir::Files).isEmpty()) return true;
        const QFileInfo e(d.filePath(d.dirName()));
        return e.isFile() && e.isExecutable();
    }
    if (f.suffix() == QLatin1String("desktop")) return true;
    if (!f.isExecutable()) return false;
    QFile q(f.absoluteFilePath());
    return q.open(QIODevice::ReadOnly) && q.read(4) == QByteArray("\x7f" "ELF", 4) && !f.fileName().contains(QLatin1String(".so"));
}

void Sistema::adicionarAosApps(const QUrl &url)
{
    auto *p = new QProcess(this);
    connect(p, &QProcess::finished, this, [this, p] {
        const QVariantMap m = linhasParaMapa(p->readAllStandardOutput());
        if (m.contains(QStringLiteral("pronto")))
            Q_EMIT recado(QStringLiteral("%1 está no menu de apps. Para deixar na doca, arraste até ela.").arg(m.value(QStringLiteral("nome")).toString()));
        else Q_EMIT recado(m.value(QStringLiteral("erro"), QStringLiteral("Não achei um programa aqui.")).toString());
        p->deleteLater();
    });
    p->start(ajudante(QStringLiteral("athena-programas")), {QStringLiteral("registrar"), url.toLocalFile()});
}

void Sistema::abrirNaLoja(const QString &appId)
{
    QProcess::startDetached(QStringLiteral("athena-loja"), {QStringLiteral("appstream://") + appId});
}

void Sistema::cancelar(int id)
{
    if (QProcess *p = m_tarefas.take(id)) p->kill();
}

QVariant Sistema::lembrado(const QString &chave, const QVariant &padrao) const { return athenarc()->group(QStringLiteral("Arquivos")).readEntry(chave, padrao); }
void Sistema::lembrar(const QString &chave, const QVariant &valor) { auto c = athenarc(); c->group(QStringLiteral("Arquivos")).writeEntry(chave, valor); c->sync(); }

QString Sistema::tamanhoBonito(qint64 bytes) const
{
    return Tamanho::disco(double(bytes));
}
