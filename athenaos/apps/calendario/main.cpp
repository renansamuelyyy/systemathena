// Calendário da Athena OS: dia, semana, mês e ano; compromissos que se repetem, avisos, calendários por cor e feriados do Brasil.
#include <QCommandLineParser>
#include <QFileInfo>
#include <QGuiApplication>
#include <QQmlApplicationEngine>
#include <QQmlContext>
#include "../comum/unica.h"
#include "agenda.h"
#include "base.h"
#include "janela.h"

int main(int argc, char *argv[])
{
    // só refaz o índice dos avisos e da Busca (o despertador pede de tempos em tempos): sem janela
    for (int i = 1; i < argc; ++i) if (qstrcmp(argv[i], "--indice") == 0) {
        QCoreApplication app(argc, argv); Agenda a(nullptr, true); a.gravarIndice();
        QObject::connect(&a, &Agenda::buscandoMudou, &app, [&] { if (!a.buscando()) { a.gravarIndice(); app.quit(); } });
        a.atualizarAssinados(false); return a.buscando() ? app.exec() : 0;
    }
    QGuiApplication app(argc, argv);
    QCommandLineParser args; args.addHelpOption();
    QCommandLineOption mostrar(QStringLiteral("mostrar"), QStringLiteral("Mostra este compromisso."), QStringLiteral("uid")), quando(QStringLiteral("quando"), QStringLiteral("Qual das vezes, se ele se repete."), QStringLiteral("ms")), novo(QStringLiteral("novo"), QStringLiteral("Começa um compromisso.")), dia(QStringLiteral("dia"), QStringLiteral("Mostra este dia."), QStringLiteral("aaaa-mm-dd"));
    args.addOptions({mostrar, quando, novo, dia}); args.addPositionalArgument(QStringLiteral("arquivo"), QStringLiteral("Arquivo .ics para pôr no calendário.")); args.process(app);
    QStringList pedido;
    if (args.isSet(mostrar)) pedido = {QStringLiteral("mostrar"), args.value(mostrar), args.value(quando)};
    else if (args.isSet(novo)) pedido = {QStringLiteral("novo")};
    else if (args.isSet(dia)) pedido = {QStringLiteral("dia"), args.value(dia)};
    else if (const QString a = args.positionalArguments().value(0); !a.isEmpty()) pedido = a.startsWith(QLatin1String("webcal:")) ? QStringList{QStringLiteral("assinar"), a} : QStringList{QStringLiteral("arquivo"), a.contains(QLatin1String("://")) ? a : QUrl::fromLocalFile(QFileInfo(a).absoluteFilePath()).toString()};
    Unica unica(QStringLiteral("org.athena.Calendario")); if (!unica.primeira(pedido)) return 0;
    Aparencia aparencia; Janela janela; Agenda agenda;
    QQmlApplicationEngine engine;       // por último: sai antes do que a interface usa
    prepararApp(app, engine, QStringLiteral("Athena.Calendario"), &aparencia, QStringLiteral("athena-calendario"), QStringLiteral("Calendário"));
    engine.rootContext()->setContextProperty(QStringLiteral("Janela"), &janela);
    engine.rootContext()->setContextProperty(QStringLiteral("Agenda"), &agenda);
    engine.rootContext()->setContextProperty(QStringLiteral("Unica"), &unica);
    engine.rootContext()->setContextProperty(QStringLiteral("pedidoInicial"), pedido);
    QObject::connect(&engine, &QQmlApplicationEngine::objectCreationFailed, &app, [] { QCoreApplication::exit(1); }, Qt::QueuedConnection);
    engine.loadFromModule("Athena.Calendario", "Main");
    return app.exec();
}
