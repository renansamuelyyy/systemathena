// Loja da Athena OS: procurar, instalar, atualizar e tirar apps (Flathub e Debian), com as contas certas de tamanho e de permissão.
#include <QCommandLineParser>
#include <QDBusConnection>
#include <QDBusMessage>
#include <QDir>
#include <QFile>
#include <QGuiApplication>
#include <QNetworkAccessManager>
#include <QNetworkDiskCache>
#include <QNetworkRequest>
#include <QQmlApplicationEngine>
#include <QQmlContext>
#include <QQmlNetworkAccessManagerFactory>
#include <QStandardPaths>
#include <QUrl>
#include "../comum/unica.h"
#include "base.h"
#include "catalogo.h"
#include "janela.h"
#include "motor.h"

class Rede : public QQmlNetworkAccessManagerFactory      // as fotos dos apps ficam guardadas: voltar numa página não baixa de novo
{
public:
    QNetworkAccessManager *create(QObject *pai) override
    {
        class Com : public QNetworkAccessManager { public: using QNetworkAccessManager::QNetworkAccessManager; protected: QNetworkReply *createRequest(Operation o, const QNetworkRequest &r, QIODevice *d) override { QNetworkRequest n(r); n.setAttribute(QNetworkRequest::CacheLoadControlAttribute, QNetworkRequest::PreferCache); n.setHeader(QNetworkRequest::UserAgentHeader, QStringLiteral("Athena-Loja/1.0")); return QNetworkAccessManager::createRequest(o, n, d); } };
        auto *r = new Com(pai); auto *c = new QNetworkDiskCache(r); c->setCacheDirectory(QStandardPaths::writableLocation(QStandardPaths::GenericCacheLocation) + QStringLiteral("/athena/loja/telas")); c->setMaximumCacheSize(80 * 1024 * 1024); r->setCache(c); return r;
    }
};

static QStringList lerPedido(const QStringList &a)      // appstream://id, flatpak+https://…/id.flatpakref, arquivo .flatpakref ou o próprio id
{
    if (a.isEmpty()) return {}; QString p = a.first(); if (p.startsWith(QLatin1String("appstream:"))) { p = p.mid(10); while (p.startsWith(QLatin1Char('/'))) p.remove(0, 1); return {QStringLiteral("app"), p.section(QLatin1Char('/'), 0, 0).section(QLatin1Char('?'), 0, 0)}; }
    if (p.startsWith(QLatin1String("flatpak+"))) return {QStringLiteral("app"), QUrl(p.mid(8)).fileName().remove(QStringLiteral(".flatpakref"))};
    const QString c = p.startsWith(QLatin1String("file:")) ? QUrl(p).toLocalFile() : p; if (c.endsWith(QLatin1String(".flatpakref"))) { QFile f(c); if (f.open(QIODevice::ReadOnly)) for (const QByteArray &l : f.readAll().split('\n')) if (l.startsWith("Name=")) return {QStringLiteral("app"), QString::fromUtf8(l.mid(5)).trimmed()}; return {QStringLiteral("app"), QFileInfo(c).completeBaseName()}; }
    return {p.count(QLatin1Char('.')) >= 2 && !p.contains(QLatin1Char(' ')) ? QStringLiteral("app") : QStringLiteral("busca"), a.join(QLatin1Char(' '))};
}

int main(int argc, char *argv[])
{
    QGuiApplication app(argc, argv); QCommandLineParser args; args.addHelpOption();
    const QCommandLineOption att(QStringLiteral("atualizacoes"), QStringLiteral("Mostra as atualizações.")), ins(QStringLiteral("instalados"), QStringLiteral("Mostra os apps instalados.")), mime(QStringLiteral("mime"), QStringLiteral("Apps que abrem um tipo de arquivo."), QStringLiteral("tipo")), busca(QStringLiteral("procurar"), QStringLiteral("Procura um app."), QStringLiteral("texto")), modo(QStringLiteral("mode"), QString(), QStringLiteral("modo"));
    args.addOptions({att, ins, mime, busca, modo}); args.addPositionalArgument(QStringLiteral("app"), QStringLiteral("App para mostrar.")); args.process(app);
    const QStringList pedido = args.isSet(att) || args.value(modo) == QLatin1String("update") ? QStringList{QStringLiteral("pagina"), QStringLiteral("atualizacoes")} : args.isSet(ins) || args.value(modo) == QLatin1String("installed") ? QStringList{QStringLiteral("pagina"), QStringLiteral("instalados")} : args.isSet(mime) ? QStringList{QStringLiteral("tipo"), args.value(mime)} : args.isSet(busca) ? QStringList{QStringLiteral("busca"), args.value(busca)} : lerPedido(args.positionalArguments());
    Unica unica(QStringLiteral("org.athena.Loja")); if (!unica.primeira(pedido)) return 0;
    app.setQuitOnLastWindowClosed(false);      // com um app sendo instalado, fechar a janela não interrompe
    Aparencia aparencia; Janela janela; Catalogo catalogo; Motor motor(&catalogo); Rede rede;
    QQmlApplicationEngine engine; engine.setNetworkAccessManagerFactory(&rede);      // por último: sai antes do que a interface usa
    prepararApp(app, engine, QStringLiteral("Athena.Loja"), &aparencia, QStringLiteral("athena-loja"), QStringLiteral("Loja"));
    auto *c = engine.rootContext(); c->setContextProperty(QStringLiteral("Janela"), &janela); c->setContextProperty(QStringLiteral("Catalogo"), &catalogo); c->setContextProperty(QStringLiteral("Motor"), &motor); c->setContextProperty(QStringLiteral("Unica"), &unica); c->setContextProperty(QStringLiteral("pedidoInicial"), pedido);
    bool escondida = false; auto visivel = [&engine] { auto *w = engine.rootObjects().isEmpty() ? nullptr : qobject_cast<QWindow *>(engine.rootObjects().first()); return w && w->isVisible(); };
    QObject::connect(&app, &QGuiApplication::lastWindowClosed, &app, [&] { if (motor.trabalhando()) escondida = true; else app.quit(); });
    QObject::connect(&unica, &Unica::pediu, &app, [&] { escondida = false; });
    QObject::connect(&motor, &Motor::vazia, &app, [&] { if (escondida && !visivel()) QTimer::singleShot(1500, &app, [&] { if (escondida && !motor.trabalhando()) app.quit(); }); });
    QObject::connect(&motor, &Motor::terminou, &app, [&](const QString &id, const QString &nome, const QString &tipo, bool certo, const QString &erro) {      // fora da vista: um aviso do sistema conta como foi
        if (visivel() && app.applicationState() == Qt::ApplicationActive) return; if (!certo && erro.isEmpty()) return; if (tipo == QLatin1String("atualizar") && certo) return;
        auto m = QDBusMessage::createMethodCall(QStringLiteral("org.freedesktop.Notifications"), QStringLiteral("/org/freedesktop/Notifications"), QStringLiteral("org.freedesktop.Notifications"), QStringLiteral("Notify"));
        m << QStringLiteral("Loja") << 0u << (certo && tipo == QLatin1String("instalar") ? id : QStringLiteral("athena-loja")) << (certo ? tipo == QLatin1String("instalar") ? nome + QStringLiteral(" está pronto") : tipo == QLatin1String("tirar") ? nome + QStringLiteral(" foi tirado") : QStringLiteral("Sistema atualizado") : tipo == QLatin1String("instalar") ? nome + QStringLiteral(" não foi instalado") : nome + QStringLiteral(": não deu certo")) << (certo ? tipo == QLatin1String("instalar") ? QStringLiteral("Está no menu de apps.") : QString() : erro) << QStringList() << QVariantMap{{QStringLiteral("desktop-entry"), QStringLiteral("athena-loja")}} << -1; QDBusConnection::sessionBus().asyncCall(m); });
    QObject::connect(&engine, &QQmlApplicationEngine::objectCreationFailed, &app, [] { QCoreApplication::exit(1); }, Qt::QueuedConnection);
    engine.loadFromModule("Athena.Loja", "Main");
    return app.exec();
}
