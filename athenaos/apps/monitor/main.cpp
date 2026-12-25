// Monitor da Athena OS: quanta memória e processador cada app usa, tudo que está rodando e o que abre ao ligar.
#include <QCommandLineParser>
#include <QGuiApplication>
#include <QQmlApplicationEngine>
#include <QQmlContext>
#include "../comum/unica.h"
#include "base.h"
#include "janela.h"
#include "monitor.h"

int main(int argc, char *argv[])
{
    QGuiApplication app(argc, argv);
    QCommandLineParser args; args.addHelpOption(); QCommandLineOption tudo(QStringLiteral("tudo"), QStringLiteral("Mostra tudo que está rodando.")), ligar(QStringLiteral("ao-ligar"), QStringLiteral("Mostra o que abre ao ligar.")); args.addOptions({tudo, ligar}); args.process(app);
    const QStringList pedido{args.isSet(tudo) ? QStringLiteral("1") : args.isSet(ligar) ? QStringLiteral("2") : QString()};
    Unica unica(QStringLiteral("org.athena.Monitor")); if (!unica.primeira(pedido)) return 0;
    Aparencia aparencia; Janela janela; Monitor monitor;
    QQmlApplicationEngine engine;       // por último: sai antes do que a interface usa
    prepararApp(app, engine, QStringLiteral("Athena.Monitor"), &aparencia, QStringLiteral("athena-monitor"), QStringLiteral("Monitor"));
    engine.rootContext()->setContextProperty(QStringLiteral("Janela"), &janela);
    engine.rootContext()->setContextProperty(QStringLiteral("Monitor"), &monitor);
    engine.rootContext()->setContextProperty(QStringLiteral("Unica"), &unica);
    engine.rootContext()->setContextProperty(QStringLiteral("abaInicial"), pedido[0].toInt());
    QObject::connect(&engine, &QQmlApplicationEngine::objectCreationFailed, &app, [] { QCoreApplication::exit(1); }, Qt::QueuedConnection);
    engine.loadFromModule("Athena.Monitor", "Main");
    return app.exec();
}
