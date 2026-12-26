// Unidades da Athena OS: discos e pendrives (espaço, saúde, abrir, ejetar, formatar) pelo UDisks2.
#include <QGuiApplication>
#include <QCommandLineParser>
#include <QQmlApplicationEngine>
#include <QQmlContext>
#include "base.h"
#include "discos.h"
#include "apagamento.h"
#include "espaco.h"
#include "janela.h"

int main(int argc, char *argv[])
{
    QGuiApplication app(argc, argv);
    QCommandLineParser args;
    args.addHelpOption();
    QCommandLineOption disco(QStringLiteral("disco"), QStringLiteral("Abre neste disco (parte do nome ou do dispositivo)."), QStringLiteral("nome"));
    args.addOption(disco);
    QCommandLineOption demo(QStringLiteral("demo-apagar"), QStringLiteral("SOMENTE TESTE: mostra a folha de apagar neste passo."), QStringLiteral("passo"));
    args.addOption(demo);
    QCommandLineOption espacoOp(QStringLiteral("espaco"), QStringLiteral("Abre direto em \"o que ocupa espaço\"."));
    args.addOption(espacoOp);
    args.process(app);

    Aparencia aparencia;
    Janela janela;
    Discos discos;
    Apagamento apagamento;
    Espaco espaco;
    QQmlApplicationEngine engine;       // por último: sai antes do que a interface usa
    prepararApp(app, engine, QStringLiteral("Athena.Unidades"), &aparencia, QStringLiteral("athena-unidades"), QStringLiteral("Unidades"));
    engine.rootContext()->setContextProperty(QStringLiteral("Janela"), &janela);
    engine.rootContext()->setContextProperty(QStringLiteral("Discos"), &discos);
    engine.rootContext()->setContextProperty(QStringLiteral("Apagamento"), &apagamento);
    engine.rootContext()->setContextProperty(QStringLiteral("Espaco"), &espaco);
    engine.rootContext()->setContextProperty(QStringLiteral("discoInicial"), args.value(disco));
    engine.rootContext()->setContextProperty(QStringLiteral("demoApagar"), args.value(demo));
    engine.rootContext()->setContextProperty(QStringLiteral("abrirEspaco"), args.isSet(espacoOp));
    QObject::connect(&engine, &QQmlApplicationEngine::objectCreationFailed, &app, [] { QCoreApplication::exit(1); }, Qt::QueuedConnection);
    engine.loadFromModule("Athena.Unidades", "Main");
    return app.exec();
}
