// Leitor de PDF da Athena OS: páginas ao lado, marcador de texto, escrever e assinar em cima, formulários, procurar, imprimir.
#include <QCommandLineParser>
#include <QDir>
#include <QGuiApplication>
#include <QQmlApplicationEngine>
#include <QQmlContext>
#include "../comum/imprimir.h"
#include "../comum/unica.h"
#include "base.h"
#include "documento.h"
#include "janela.h"
#include "pintor.h"

int main(int argc, char *argv[])
{
    QGuiApplication app(argc, argv);
    QCommandLineParser args; args.addHelpOption(); args.addPositionalArgument(QStringLiteral("arquivos"), QStringLiteral("PDFs para abrir.")); args.process(app);
    QStringList pedido; for (const QString &a : args.positionalArguments()) pedido << (a.startsWith(QLatin1String("file:")) ? QUrl(a).toLocalFile() : QDir::current().absoluteFilePath(a));
    Unica unica(QStringLiteral("org.athena.Leitor")); if (!unica.primeira(pedido)) return 0;
    Aparencia aparencia; Janela janela; Leitor leitor; Imprimir imprimir;
    if (pedido.isEmpty()) leitor.vazia(); else leitor.abrir(pedido);
    QQmlApplicationEngine engine;       // por último: sai antes do que a interface usa
    prepararApp(app, engine, QStringLiteral("Athena.Leitor"), &aparencia, QStringLiteral("athena-leitor"), QStringLiteral("Leitor"));
    engine.addImageProvider(QStringLiteral("pdf"), new Pintor);
    engine.rootContext()->setContextProperty(QStringLiteral("Janela"), &janela);
    engine.rootContext()->setContextProperty(QStringLiteral("Leitor"), &leitor);
    engine.rootContext()->setContextProperty(QStringLiteral("Impressora"), &imprimir);
    engine.rootContext()->setContextProperty(QStringLiteral("Unica"), &unica);
    QObject::connect(&engine, &QQmlApplicationEngine::objectCreationFailed, &app, [] { QCoreApplication::exit(1); }, Qt::QueuedConnection);
    engine.loadFromModule("Athena.Leitor", "Main");
    return app.exec();
}
