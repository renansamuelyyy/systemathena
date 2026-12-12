// Unidades da Athena OS: discos e pendrives (espaço, saúde, abrir, ejetar, formatar) pelo UDisks2.
#include <QGuiApplication>
#include <QCommandLineParser>
#include <QQmlApplicationEngine>
#include <QQmlContext>
#include "base.h"
#include "discos.h"
#include "janela.h"

int main(int argc, char *argv[])
{
    QGuiApplication app(argc, argv);
    QCommandLineParser args;
    args.addHelpOption();
    QCommandLineOption disco(QStringLiteral("disco"), QStringLiteral("Abre neste disco (parte do nome ou do dispositivo)."), QStringLiteral("nome"));
    args.addOption(disco);
    args.process(app);

    QQmlApplicationEngine engine;
    Aparencia aparencia;
    prepararApp(app, engine, QStringLiteral("Athena.Unidades"), &aparencia, QStringLiteral("athena-unidades"), QStringLiteral("Unidades"));
    Janela janela;
    Discos discos;
    engine.rootContext()->setContextProperty(QStringLiteral("Janela"), &janela);
    engine.rootContext()->setContextProperty(QStringLiteral("Discos"), &discos);
    engine.rootContext()->setContextProperty(QStringLiteral("discoInicial"), args.value(disco));
    QObject::connect(&engine, &QQmlApplicationEngine::objectCreationFailed, &app, [] { QCoreApplication::exit(1); }, Qt::QueuedConnection);
    engine.loadFromModule("Athena.Unidades", "Main");
    return app.exec();
}
