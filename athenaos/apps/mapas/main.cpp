// Mapas da Athena OS: o Google Maps numa janela própria (a moldura da Athena por fora, o site por dentro),
// com o mesmo motor do navegador (Qt WebEngine). O login e as preferências ficam guardados só para ele.
#include <QGuiApplication>
#include <QCommandLineParser>
#include <QQmlApplicationEngine>
#include <QQmlContext>
#include <QUrl>
#include "base.h"
#include "janela.h"

int main(int argc, char *argv[])
{
    // o Qt WebEngine pede o contexto OpenGL compartilhado antes de o app existir
    QCoreApplication::setAttribute(Qt::AA_ShareOpenGLContexts);
    // Memória do motor do navegador (Chromium), sem mudar o que aparece na tela:
    // • um processo de site só (o Mapas só abre o Google; links de fora vão para o navegador);
    // • sem o processo de reserva que o Chromium deixa pronto "para a próxima aba" (aqui não tem próxima aba);
    // • sem guardar a página anterior inteira na memória para o "Voltar" (ela recarrega, rápido);
    // • sem os serviços de navegador que o Mapas não usa (tradutor, transmitir para TV, dicas de otimização).
    QByteArray flags = qgetenv("QTWEBENGINE_CHROMIUM_FLAGS");
    flags += " --renderer-process-limit=1 --process-per-site --disable-site-isolation-trials"
             " --disable-features=SpareRendererForSitePerProcess,BackForwardCache,Translate,MediaRouter,OptimizationHints,InterestFeedContentSuggestions"
             " --disable-extensions --disable-sync --no-first-run";
    qputenv("QTWEBENGINE_CHROMIUM_FLAGS", flags.trimmed());
    QGuiApplication app(argc, argv);
    QCommandLineParser args;
    args.addHelpOption();
    args.addPositionalArgument(QStringLiteral("endereco"), QStringLiteral("Lugar, endereço ou link do Google Maps."));
    args.process(app);

    // um lugar ou link passado (ex.: "geo:" de outro app, ou "Recife") abre direto nele
    QString inicial = QStringLiteral("https://www.google.com/maps?hl=pt-BR");
    const QString pedido = args.positionalArguments().value(0);
    if (pedido.startsWith(QLatin1String("https://www.google.com/maps")) || pedido.startsWith(QLatin1String("https://maps.google.com")))
        inicial = pedido;
    else if (pedido.startsWith(QLatin1String("geo:")))
        inicial = QStringLiteral("https://www.google.com/maps/search/?api=1&hl=pt-BR&query=") + QString::fromUtf8(QUrl::toPercentEncoding(pedido.mid(4).section(QLatin1Char('?'), 0, 0)));
    else if (!pedido.isEmpty())
        inicial = QStringLiteral("https://www.google.com/maps/search/?api=1&hl=pt-BR&query=") + QString::fromUtf8(QUrl::toPercentEncoding(pedido));

    Aparencia aparencia;
    Janela janela;
    QQmlApplicationEngine engine;       // por último: sai antes do que a interface usa
    prepararApp(app, engine, QStringLiteral("Athena.Mapas"), &aparencia, QStringLiteral("athena-mapas"), QStringLiteral("Mapas"));
    engine.rootContext()->setContextProperty(QStringLiteral("Janela"), &janela);
    engine.rootContext()->setContextProperty(QStringLiteral("enderecoInicial"), inicial);
    QObject::connect(&engine, &QQmlApplicationEngine::objectCreationFailed, &app, [] { QCoreApplication::exit(1); }, Qt::QueuedConnection);
    engine.loadFromModule("Athena.Mapas", "Main");
    return app.exec();
}
