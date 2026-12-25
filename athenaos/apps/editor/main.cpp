// Editor de texto da Athena OS: abas, rascunho que não se perde, palavras erradas sublinhadas, cores para código, achar e trocar, imprimir.
#include <QCommandLineParser>
#include <QDir>
#include <QFileInfo>
#include <QGuiApplication>
#include <QQmlApplicationEngine>
#include <QQmlContext>
#include "../comum/imprimir.h"
#include "../comum/unica.h"
#include "base.h"
#include "editor.h"
#include "janela.h"

int main(int argc, char *argv[])
{
    QGuiApplication app(argc, argv);
    QCommandLineParser args; args.addHelpOption(); QCommandLineOption nova(QStringLiteral("nova"), QStringLiteral("Começa um texto novo.")); args.addOption(nova);
    args.addPositionalArgument(QStringLiteral("arquivos"), QStringLiteral("Arquivos para abrir.")); args.process(app);
    QStringList pedido; for (const QString &a : args.positionalArguments()) pedido << (a.startsWith(QLatin1String("file:")) ? QUrl(a).toLocalFile() : QDir::current().absoluteFilePath(a));
    if (!pedido.isEmpty()) pedido.prepend(QStringLiteral("abrir")); else if (args.isSet(nova)) pedido << QStringLiteral("nova");
    Unica unica(QStringLiteral("org.athena.Editor")); if (!unica.primeira(pedido)) return 0;
    Aparencia aparencia; Janela janela; Editor editor; Imprimir imprimir;
    QQmlApplicationEngine engine;       // por último: sai antes do que a interface usa
    prepararApp(app, engine, QStringLiteral("Athena.Editor"), &aparencia, QStringLiteral("athena-editor"), QStringLiteral("Editor"));
    const int voltaram = editor.trazerRascunhos();
    if (pedido.value(0) == QLatin1String("abrir")) editor.abrir(pedido.mid(1), true);
    if (!editor.quantas() || pedido.value(0) == QLatin1String("nova")) editor.nova();
    engine.rootContext()->setContextProperty(QStringLiteral("Janela"), &janela);
    engine.rootContext()->setContextProperty(QStringLiteral("Editor"), &editor);
    engine.rootContext()->setContextProperty(QStringLiteral("Impressora"), &imprimir);
    engine.rootContext()->setContextProperty(QStringLiteral("Unica"), &unica);
    engine.rootContext()->setContextProperty(QStringLiteral("voltaram"), voltaram);
    QObject::connect(&engine, &QQmlApplicationEngine::objectCreationFailed, &app, [] { QCoreApplication::exit(1); }, Qt::QueuedConnection);
    engine.loadFromModule("Athena.Editor", "Main");
    return app.exec();
}
