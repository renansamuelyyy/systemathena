// Relógio da Athena OS: relógio mundial, alarmes, timer e cronômetro. "--tocar" abre só o aviso do alarme
// tocando (quem chama é a área de trabalho, na hora certa).
#include <QGuiApplication>
#include <QCommandLineParser>
#include <QDebug>
#include <QLibrary>
#include <QQmlApplicationEngine>
#include <QQmlContext>
#include "base.h"
#include "janela.h"
#include "relogio.h"

int main(int argc, char *argv[])
{
    QGuiApplication app(argc, argv);
    QCommandLineParser args;
    args.addHelpOption();
    QCommandLineOption aba(QStringLiteral("aba"), QStringLiteral("Aba que abre primeiro (mundial, alarmes, timer, cronometro)."), QStringLiteral("nome"));
    QCommandLineOption tocar(QStringLiteral("tocar"), QStringLiteral("Mostra o alarme ou o timer tocando."), QStringLiteral("alarme|timer"));
    QCommandLineOption id(QStringLiteral("id"), QStringLiteral("Alarme que tocou."), QStringLiteral("id"));
    QCommandLineOption nome(QStringLiteral("nome"), QStringLiteral("Nome do alarme."), QStringLiteral("nome"));
    QCommandLineOption hora(QStringLiteral("hora"), QStringLiteral("Hora do alarme."), QStringLiteral("HH:mm"));
    args.addOptions({aba, tocar, id, nome, hora});
    args.process(app);

    Aparencia aparencia;
    Janela janela;
    Relogio relogio;
    QQmlApplicationEngine engine;       // por último: sai antes do que a interface usa
    prepararApp(app, engine, QStringLiteral("Athena.Relogio"), &aparencia, QStringLiteral("athena-relogio"), QStringLiteral("Relógio"));
    engine.rootContext()->setContextProperty(QStringLiteral("Janela"), &janela);
    engine.rootContext()->setContextProperty(QStringLiteral("Relogio"), &relogio);
    engine.rootContext()->setContextProperty(QStringLiteral("abaInicial"), args.value(aba));
    QObject::connect(&engine, &QQmlApplicationEngine::objectCreationFailed, &app, [] { QCoreApplication::exit(1); }, Qt::QueuedConnection);
    if (args.isSet(tocar)) {
        // o som vem de uma biblioteca à parte (Qt Multimedia só quando toca)
        QLibrary lib(QStringLiteral(ATHENA_LIB) + QStringLiteral("/libathena-relogio-toque"));
        using Criar = QObject *(*)(QObject *);
        auto criar = reinterpret_cast<Criar>(lib.resolve("athena_relogio_toque"));
        QObject *toque = criar ? criar(&app) : new QObject(&app);
        if (!criar) qWarning() << "athena-relogio: sem o som do alarme:" << lib.errorString();
        engine.rootContext()->setContextProperty(QStringLiteral("Toque"), toque);
        engine.rootContext()->setContextProperty(QStringLiteral("tocando"), QVariantMap{
            {QStringLiteral("tipo"), args.value(tocar)}, {QStringLiteral("id"), args.value(id)},
            {QStringLiteral("nome"), args.value(nome)}, {QStringLiteral("hora"), args.value(hora)}});
        engine.loadFromModule("Athena.Relogio", "Tocando");
    } else {
        engine.loadFromModule("Athena.Relogio", "Main");
    }
    return app.exec();
}
