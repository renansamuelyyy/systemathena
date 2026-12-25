// Calculadora da Athena OS: a simples e a científica, com as contas anteriores ao lado.
#include <QCommandLineParser>
#include <QGuiApplication>
#include <QQmlApplicationEngine>
#include <QQmlContext>
#include "base.h"
#include "calculo.h"
#include "janela.h"

int main(int argc, char *argv[])
{
    // "--teclas" faz a conta sem abrir a janela (conferências): athena-calculadora --teclas "4 8 0 × 2 5 % ="
    for (int i = 1; i + 1 < argc; ++i) if (!qstrcmp(argv[i], "--teclas")) {
        QCoreApplication::setAttribute(Qt::AA_PluginApplication); qputenv("QT_QPA_PLATFORM", "offscreen");
        QGuiApplication app(argc, argv); Calculo c; if (qEnvironmentVariableIsSet("RADIANOS")) c.definirRadianos(true);
        for (const QString &t : QString::fromUtf8(argv[i + 1]).split(QLatin1Char(' '), Qt::SkipEmptyParts)) c.tecla(t);
        printf("%s | %s\n", qUtf8Printable(c.pequena()), qUtf8Printable(c.grande()));
        return 0;
    }
    QGuiApplication app(argc, argv);
    Aparencia aparencia; Janela janela; Calculo calculo;
    QQmlApplicationEngine engine;       // por último: sai antes do que a interface usa
    prepararApp(app, engine, QStringLiteral("Athena.Calculadora"), &aparencia, QStringLiteral("athena-calculadora"), QStringLiteral("Calculadora"));
    QCommandLineParser args;
    args.addHelpOption();
    args.process(app);
    engine.rootContext()->setContextProperty(QStringLiteral("Janela"), &janela);
    engine.rootContext()->setContextProperty(QStringLiteral("Calculo"), &calculo);
    QObject::connect(&engine, &QQmlApplicationEngine::objectCreationFailed, &app, [] { QCoreApplication::exit(1); }, Qt::QueuedConnection);
    engine.loadFromModule("Athena.Calculadora", "Main");
    return app.exec();
}
