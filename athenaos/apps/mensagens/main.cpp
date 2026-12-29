// Mensagens da Athena OS: o histórico de todos os avisos (apps, sites do navegador e celular via KDE Connect),
// com Não perturbe e as escolhas de cada app. Quem recebe os avisos é a área de trabalho; este app só lê o
// histórico e não deixa nada rodando depois de fechado.
#include <QGuiApplication>
#include <QCommandLineParser>
#include <QQmlApplicationEngine>
#include <QQmlContext>
#include "base.h"
#include "historico.h"
#include "janela.h"

int main(int argc, char *argv[])
{
    QGuiApplication app(argc, argv);
    QCommandLineParser args;
    args.addHelpOption();
    QCommandLineOption filtro(QStringLiteral("filtro"), QStringLiteral("Abre neste filtro (todas, naolidas, hoje ou a chave de um app)."), QStringLiteral("filtro"));
    QCommandLineOption abrir(QStringLiteral("abrir"), QStringLiteral("Vai ao arquivo, à página ou ao app deste aviso, sem abrir janela."), QStringLiteral("id"));
    args.addOptions({filtro, abrir});
    args.process(app);
    if (args.isSet(abrir)) { Historico h; h.abrir(args.value(abrir)); return 0; }        // pedido pelo relógio da barra ou pelo widget

    Aparencia aparencia;
    Janela janela;
    Historico historico;
    QQmlApplicationEngine engine;       // por último: sai antes do que a interface usa
    prepararApp(app, engine, QStringLiteral("Athena.Mensagens"), &aparencia, QStringLiteral("athena-mensagens"), QStringLiteral("Mensagens"));
    if (args.isSet(filtro)) historico.setFiltro(args.value(filtro));
    engine.rootContext()->setContextProperty(QStringLiteral("Janela"), &janela);
    engine.rootContext()->setContextProperty(QStringLiteral("Historico"), &historico);
    QObject::connect(&engine, &QQmlApplicationEngine::objectCreationFailed, &app, [] { QCoreApplication::exit(1); }, Qt::QueuedConnection);
    engine.loadFromModule("Athena.Mensagens", "Main");
    return app.exec();
}
