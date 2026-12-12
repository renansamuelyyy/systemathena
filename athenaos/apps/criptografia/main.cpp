// Criptografia da Athena OS: cofres de arquivos trancados com senha (gocryptfs).
#include <QGuiApplication>
#include <QQmlApplicationEngine>
#include <QQmlContext>
#include "base.h"
#include "cofres.h"
#include "janela.h"

int main(int argc, char *argv[])
{
    QGuiApplication app(argc, argv);
    QQmlApplicationEngine engine;
    Aparencia aparencia;
    prepararApp(app, engine, QStringLiteral("Athena.Criptografia"), &aparencia, QStringLiteral("athena-criptografia"), QStringLiteral("Criptografia"));
    Janela janela;
    Cofres cofres;
    engine.rootContext()->setContextProperty(QStringLiteral("Janela"), &janela);
    engine.rootContext()->setContextProperty(QStringLiteral("Cofres"), &cofres);
    QObject::connect(&engine, &QQmlApplicationEngine::objectCreationFailed, &app, [] { QCoreApplication::exit(1); }, Qt::QueuedConnection);
    engine.loadFromModule("Athena.Criptografia", "Main");
    return app.exec();
}
