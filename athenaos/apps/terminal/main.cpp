// Terminal da Athena OS: abas, tela dividida, procurar, e um aviso embaixo quando um comando demora.
#include <QDir>
#include <QGuiApplication>
#include <QQmlApplicationEngine>
#include <QQmlContext>
#include "../comum/unica.h"
#include "base.h"
#include "gerente.h"
#include "janela.h"
#include "tela.h"

int main(int argc, char *argv[])
{
    QGuiApplication app(argc, argv);
    // athena-terminal [--workdir pasta] [--nova-janela] [-e comando args…]: o que vem depois do -e é todo do comando
    QStringList a = app.arguments().mid(1), comando; QString pasta = QDir::currentPath();
    for (int i = 0; i < a.size(); ++i) { const QString &x = a[i]; if (x == QLatin1String("-e") || x == QLatin1String("-x") || x == QLatin1String("--")) { comando = a.mid(i + 1); break; } if ((x == QLatin1String("--workdir") || x == QLatin1String("-w")) && i + 1 < a.size()) pasta = QDir::current().absoluteFilePath(a[++i]); else if (x.startsWith(QLatin1String("--workdir="))) pasta = x.mid(10); else if (QFileInfo(x).isDir()) pasta = QFileInfo(x).absoluteFilePath(); }
    if (pasta.startsWith(QLatin1String("file:"))) pasta = QUrl(pasta).toLocalFile();
    const QStringList pedido = QStringList{pasta} + comando; Unica unica(QStringLiteral("org.athena.Terminal")); if (!unica.primeira(pedido)) return 0;
    Aparencia aparencia; Janela janela; Gerente gerente; qmlRegisterType<Tela>("Athena.Terminal.Pecas", 1, 0, "Tela");
    QQmlApplicationEngine engine;       // por último: sai antes do que a interface usa
    prepararApp(app, engine, QStringLiteral("Athena.Terminal"), &aparencia, QStringLiteral("athena-terminal"), QStringLiteral("Terminal"));
    engine.rootContext()->setContextProperty(QStringLiteral("Janela"), &janela);
    engine.rootContext()->setContextProperty(QStringLiteral("Terminal"), &gerente);
    engine.rootContext()->setContextProperty(QStringLiteral("Unica"), &unica);
    engine.rootContext()->setContextProperty(QStringLiteral("pedidoInicial"), pedido);
    QObject::connect(&engine, &QQmlApplicationEngine::objectCreationFailed, &app, [] { QCoreApplication::exit(1); }, Qt::QueuedConnection);
    engine.loadFromModule("Athena.Terminal", "Main");
    return app.exec();
}
