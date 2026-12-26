// Instalador da Athena OS (desenho "Athena OS · Instalador"): instala no SSD ou HD, sozinha ou ao lado do Windows,
// com o disco trancado por senha (LUKS2). As telas são deste app; quem grava no disco é o athena-instalar.
#include <QGuiApplication>
#include <QCommandLineParser>
#include <QQmlApplicationEngine>
#include <QQmlContext>
#include "base.h"
#include "instalador.h"
#include "janela.h"

int main(int argc, char *argv[])
{
    QGuiApplication app(argc, argv);
    QCommandLineParser args;
    args.addHelpOption();
    QCommandLineOption demo(QStringLiteral("demo"), QStringLiteral("SOMENTE TESTE: abre nesta tela com os discos do desenho, sem mexer em nada."), QStringLiteral("tela"));
    args.addOption(demo);
    QCommandLineOption pen(QStringLiteral("pendrive"), QStringLiteral("Abre com \"Guardar no pendrive\" escolhido."));
    args.addOption(pen);
    args.process(app);

    Aparencia aparencia;
    Janela janela;
    Instalador instalador;
    QQmlApplicationEngine engine;       // por último: sai antes do que a interface usa
    prepararApp(app, engine, QStringLiteral("Athena.Instalador"), &aparencia, QStringLiteral("athena-instalador"), QStringLiteral("Instalar a Athena OS"));
    const QString telaDemo = args.value(demo);
    if (!telaDemo.isEmpty()) {
        instalador.usarDiscosDoDesenho();
        if (telaDemo == QLatin1String("instalando")) instalador.demoAndamento(3, 47);
        if (telaDemo == QLatin1String("pronto")) instalador.demoAndamento(6, 100);
        if (telaDemo == QLatin1String("preparando")) instalador.demoAndamento(2, 62);
    }
    engine.rootContext()->setContextProperty(QStringLiteral("Janela"), &janela);
    engine.rootContext()->setContextProperty(QStringLiteral("Instalador"), &instalador);
    engine.rootContext()->setContextProperty(QStringLiteral("telaDemo"), telaDemo);
    engine.rootContext()->setContextProperty(QStringLiteral("pedidoPendrive"), args.isSet(pen));
    // SOMENTE TESTE: uma foto para a tela da conta
    engine.rootContext()->setContextProperty(QStringLiteral("fotoDemo"), QUrl::fromLocalFile(qEnvironmentVariable("ATHENA_FOTO_DEMO")));
    QObject::connect(&engine, &QQmlApplicationEngine::objectCreationFailed, &app, [] { QCoreApplication::exit(1); }, Qt::QueuedConnection);
    engine.loadFromModule("Athena.Instalador", "Main");
    return app.exec();
}
