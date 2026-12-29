// Captura da Athena (desenho 26). Sem argumentos: a tela congela, a pessoa escolhe e marca. --tela-inteira ARQUIVO: direto (tecla Print).
#include "base.h"
#include "captura.h"
#include <KWindowEffects>
#include <LayerShellQt/Window>
#include <QCommandLineParser>
#include <QDBusConnectionInterface>
#include <QPainterPath>
#include <QQuickWindow>

class Camada : public QObject
{
    Q_OBJECT
public:
    using QObject::QObject;
    Q_INVOKABLE void cobrir(QQuickWindow *w)
    {
        if (!w) return; if (w->screen()) w->resize(w->screen()->size());
        auto *c = LayerShellQt::Window::get(w); c->setLayer(LayerShellQt::Window::LayerOverlay); c->setExclusiveZone(-1); c->setScope(QStringLiteral("athena-captura"));
        c->setAnchors(LayerShellQt::Window::Anchors(LayerShellQt::Window::AnchorTop | LayerShellQt::Window::AnchorBottom | LayerShellQt::Window::AnchorLeft | LayerShellQt::Window::AnchorRight));
        c->setKeyboardInteractivity(LayerShellQt::Window::KeyboardInteractivityExclusive);
    }
    Q_INVOKABLE void contagem(QQuickWindow *w)       // a contagem não pega o teclado: o menu que a pessoa quer fotografar continua aberto
    {
        if (!w) return; auto *c = LayerShellQt::Window::get(w); c->setLayer(LayerShellQt::Window::LayerOverlay); c->setExclusiveZone(-1); c->setScope(QStringLiteral("athena-captura-contagem"));
        c->setAnchors(LayerShellQt::Window::Anchors(LayerShellQt::Window::AnchorTop)); c->setMargins(QMargins(0, 44, 0, 0)); c->setKeyboardInteractivity(LayerShellQt::Window::KeyboardInteractivityNone);
    }
};

int main(int argc, char *argv[])
{
    QGuiApplication app(argc, argv); app.setQuitOnLastWindowClosed(false);
    QCommandLineParser args; args.addHelpOption();
    QCommandLineOption inteira(QStringLiteral("tela-inteira"), QStringLiteral("Guarda a tela inteira neste arquivo, sem perguntar nada."), QStringLiteral("arquivo"));
    QCommandLineOption modo(QStringLiteral("modo"), QStringLiteral("Começa em: area, janela ou tela."), QStringLiteral("modo"), QStringLiteral("area"));
    args.addOptions({inteira, modo}); args.process(app);
    Captura captura;
    if (args.isSet(inteira)) { QTimer::singleShot(0, &captura, [&] { captura.telaInteira(args.value(inteira)); }); return app.exec(); }
    // uma de cada vez: a segunda sai sem fazer nada
    if (QDBusConnection::sessionBus().isConnected() && !QDBusConnection::sessionBus().registerService(QStringLiteral("org.athena.Captura"))) return 0;
    Aparencia aparencia; Camada camada;
    QQmlApplicationEngine engine;
    prepararApp(app, engine, QStringLiteral("Athena.Captura"), &aparencia, QStringLiteral("athena-captura"), QStringLiteral("Captura"));
    engine.addImageProvider(QStringLiteral("foto"), new FotoDaTela);
    engine.rootContext()->setContextProperty(QStringLiteral("Captura"), &captura);
    engine.rootContext()->setContextProperty(QStringLiteral("Camada"), &camada);
    engine.rootContext()->setContextProperty(QStringLiteral("modoInicial"), args.value(modo));
    QObject::connect(&engine, &QQmlApplicationEngine::objectCreationFailed, &app, [] { QCoreApplication::exit(1); }, Qt::QueuedConnection);
    engine.loadFromModule("Athena.Captura", "Main");
    return app.exec();
}
#include "main.moc"
