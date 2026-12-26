// Gravador da Athena OS: grava do microfone, lista as gravações com a onda e toca (com velocidade).
#include <QGuiApplication>
#include <QCommandLineParser>
#include <QQmlApplicationEngine>
#include <QQmlContext>
#include "base.h"
#include "gravador.h"
#include "janela.h"

int main(int argc, char *argv[])
{
    QGuiApplication app(argc, argv);
    QCommandLineParser args;
    args.addHelpOption();
    // só para o teste da Athena: cria gravações de exemplo quando a máquina não tem microfone
    QCommandLineOption exemplo(QStringLiteral("exemplo"), QStringLiteral("Cria uma gravação de exemplo com este nome (teste)."), QStringLiteral("nome"));
    args.addOption(exemplo);
    args.process(app);

    Aparencia aparencia;
    Janela janela;
    Gravador gravador;
    QQmlApplicationEngine engine;       // por último: sai antes do que a interface usa
    prepararApp(app, engine, QStringLiteral("Athena.Gravador"), &aparencia, QStringLiteral("athena-gravador"), QStringLiteral("Gravador"));
    for (const QString &n : args.values(exemplo)) {
        const QStringList p = n.split(QLatin1Char('@'));
        gravador.criarExemplo(p.value(0), p.value(1, QStringLiteral("20")).toDouble());
    }
    engine.rootContext()->setContextProperty(QStringLiteral("Janela"), &janela);
    engine.rootContext()->setContextProperty(QStringLiteral("Gravador"), &gravador);
    QObject::connect(&engine, &QQmlApplicationEngine::objectCreationFailed, &app, [] { QCoreApplication::exit(1); }, Qt::QueuedConnection);
    engine.loadFromModule("Athena.Gravador", "Main");
    return app.exec();
}
