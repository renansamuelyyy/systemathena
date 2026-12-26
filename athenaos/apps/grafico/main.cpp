// Gráfico da Athena OS: estatísticas do computador (processador, memória, temperatura, disco, rede, bateria).
// Lê /proc e /sys direto; o histórico de 6 h vem da área de trabalho. Fechou a janela, não sobra nada rodando.
#include <QGuiApplication>
#include <QCommandLineParser>
#include <QQmlApplicationEngine>
#include <QQmlContext>
#include "base.h"
#include "estatisticas.h"
#include "janela.h"

int main(int argc, char *argv[])
{
    QGuiApplication app(argc, argv);
    QCommandLineParser args;
    args.addHelpOption();
    QCommandLineOption pagina(QStringLiteral("pagina"), QStringLiteral("Página que abre primeiro (geral, processador, memoria, temperatura, disco, rede, bateria)."), QStringLiteral("nome"));
    args.addOption(pagina);
    args.process(app);

    Aparencia aparencia;
    Janela janela;
    Estatisticas estatisticas;
    QQmlApplicationEngine engine;       // por último: sai antes do que a interface usa
    prepararApp(app, engine, QStringLiteral("Athena.Grafico"), &aparencia, QStringLiteral("athena-grafico"), QStringLiteral("Gráfico"));
    engine.rootContext()->setContextProperty(QStringLiteral("Janela"), &janela);
    engine.rootContext()->setContextProperty(QStringLiteral("Estatisticas"), &estatisticas);
    engine.rootContext()->setContextProperty(QStringLiteral("paginaInicial"), args.value(pagina));
    QObject::connect(&engine, &QQmlApplicationEngine::objectCreationFailed, &app, [] { QCoreApplication::exit(1); }, Qt::QueuedConnection);
    engine.loadFromModule("Athena.Grafico", "Main");
    return app.exec();
}
