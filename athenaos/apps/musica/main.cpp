// Música da Athena OS: as músicas da pessoa por álbum, artista, pasta e lista, tocando sem pausa entre uma e outra.
#include <QCommandLineParser>
#include <QDBusConnection>
#include <QFileInfo>
#include <QGuiApplication>
#include <QQmlApplicationEngine>
#include <QQmlContext>
#include <clocale>
#include "../comum/unica.h"
#include "acervo.h"
#include "base.h"
#include "capas.h"
#include "janela.h"
#include "mpris.h"
#include "tocador.h"

int main(int argc, char *argv[])
{
    QGuiApplication app(argc, argv); std::setlocale(LC_NUMERIC, "C");      // o mpv exige ponto nos números
    QCommandLineParser args; args.addHelpOption(); QCommandLineOption comando(QStringLiteral("comando"), QStringLiteral("tocar, proxima ou anterior, sem abrir a janela."), QStringLiteral("nome")); args.addOption(comando);
    args.addPositionalArgument(QStringLiteral("arquivos"), QStringLiteral("Músicas para tocar.")); args.process(app);
    QStringList pedido; if (args.isSet(comando)) pedido = {QStringLiteral("comando"), args.value(comando)}; else if (!args.positionalArguments().isEmpty()) { pedido << QStringLiteral("tocar"); for (const QString &a : args.positionalArguments()) pedido << (a.startsWith(QLatin1String("file:")) ? QUrl(a).toLocalFile() : QFileInfo(a).absoluteFilePath()); }
    Unica unica(QStringLiteral("org.athena.Musica")); if (!unica.primeira(pedido)) return 0;
    Aparencia aparencia; Janela janela; Acervo acervo; Capas::acervo = &acervo; Tocador tocador(&acervo); Faixas::acervo = &acervo; Faixas::tocador = &tocador;
    new MprisRaiz(&tocador); new MprisTocador(&tocador);
    auto b = QDBusConnection::sessionBus(); b.registerObject(QStringLiteral("/org/mpris/MediaPlayer2"), &tocador, QDBusConnection::ExportAdaptors); b.registerService(QStringLiteral("org.mpris.MediaPlayer2.athena-musica"));
    QObject::connect(&tocador, &Tocador::sair, &app, &QCoreApplication::quit);
    qmlRegisterType<Faixas>("Athena.Musica.Pecas", 1, 0, "Faixas");
    QQmlApplicationEngine engine;       // por último: sai antes do que a interface usa
    prepararApp(app, engine, QStringLiteral("Athena.Musica"), &aparencia, QStringLiteral("athena-musica"), QStringLiteral("Música"));
    engine.addImageProvider(QStringLiteral("capa"), new Capas);
    engine.rootContext()->setContextProperty(QStringLiteral("Janela"), &janela);
    engine.rootContext()->setContextProperty(QStringLiteral("Acervo"), &acervo);
    engine.rootContext()->setContextProperty(QStringLiteral("Tocador"), &tocador);
    engine.rootContext()->setContextProperty(QStringLiteral("Unica"), &unica);
    engine.rootContext()->setContextProperty(QStringLiteral("pedidoInicial"), pedido);
    QObject::connect(&engine, &QQmlApplicationEngine::objectCreationFailed, &app, [] { QCoreApplication::exit(1); }, Qt::QueuedConnection);
    engine.loadFromModule("Athena.Musica", "Main");
    return app.exec();
}
