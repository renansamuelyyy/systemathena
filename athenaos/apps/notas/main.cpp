// Notas da Athena OS: texto com tarefas, listas, tabelas, fotos, desenhos e voz; guarda sozinha, em Markdown.
#include <QCommandLineParser>
#include <QGuiApplication>
#include <QQmlApplicationEngine>
#include <QQmlContext>
#include <QTextStream>
#include "../comum/unica.h"
#include "../comum/imprimir.h"
#include "base.h"
#include "desenho.h"
#include "documento.h"
#include "janela.h"
#include "notas.h"
#include "voz.h"

// fotos e desenhos das notas: image://nota/<anexo>
class FotosDaNota : public QQuickImageProvider
{
public:
    explicit FotosDaNota(Notas *n) : QQuickImageProvider(QQuickImageProvider::Image, QQmlImageProviderBase::ForceAsynchronousImageLoading), m_n(n) {}
    QImage requestImage(const QString &id, QSize *t, const QSize &pedido) override
    {
        QImage i = m_n->foto(QUrl::fromPercentEncoding(id.section(QLatin1Char('?'), 0, 0).toUtf8()), pedido, id.endsWith(QLatin1String("?escuro"))); if (t) *t = i.size();
        if (i.isNull()) { i = QImage(2, 2, QImage::Format_ARGB32_Premultiplied); i.fill(Qt::transparent); }
        return i;
    }
private:
    Notas *m_n;
};

int main(int argc, char *argv[])
{
    QGuiApplication app(argc, argv);
    QCommandLineParser args; args.addHelpOption();
    QCommandLineOption mostrar(QStringLiteral("mostrar"), QStringLiteral("Abre esta nota."), QStringLiteral("arquivo")), nova(QStringLiteral("nova"), QStringLiteral("Começa uma nota."));
    QCommandLineOption volta(QStringLiteral("ida-e-volta"), QStringLiteral("Lê um Markdown e mostra como a nota guardaria (conferência)."), QStringLiteral("arquivo"));
    args.addOptions({mostrar, nova, volta}); args.process(app);

    Unica unica(QStringLiteral("org.athena.Notas"));
    if (!args.isSet(volta)) {
        const QStringList pedido = args.isSet(mostrar) ? QStringList{QStringLiteral("mostrar"), args.value(mostrar)} : args.isSet(nova) ? QStringList{QStringLiteral("nova")} : QStringList();
        if (!unica.primeira(pedido)) return 0;
    }
    Aparencia aparencia; Janela janela; Notas notas; Voz voz;
    QQmlApplicationEngine engine;       // por último: sai antes do que a interface usa
    prepararApp(app, engine, QStringLiteral("Athena.Notas"), &aparencia, QStringLiteral("athena-notas"), QStringLiteral("Notas"));
    qmlRegisterType<Documento>("Athena.Notas.Pecas", 1, 0, "Documento");
    qmlRegisterType<Folheto>("Athena.Notas.Pecas", 1, 0, "Folheto");
    engine.addImageProvider(QStringLiteral("nota"), new FotosDaNota(&notas));
    engine.rootContext()->setContextProperty(QStringLiteral("Janela"), &janela);
    engine.rootContext()->setContextProperty(QStringLiteral("Notas"), &notas);
    engine.rootContext()->setContextProperty(QStringLiteral("Impressora"), new Imprimir(&app));
    engine.rootContext()->setContextProperty(QStringLiteral("Voz"), &voz);
    engine.rootContext()->setContextProperty(QStringLiteral("Unica"), &unica);
    engine.rootContext()->setContextProperty(QStringLiteral("pedidoInicial"), args.isSet(mostrar) ? QStringList{QStringLiteral("mostrar"), args.value(mostrar)} : args.isSet(nova) ? QStringList{QStringLiteral("nova")} : args.isSet(volta) ? QStringList{QStringLiteral("volta"), [&] { QFile f(args.value(volta)); return f.open(QIODevice::ReadOnly) ? QString::fromUtf8(f.readAll()) : QString(); }()} : QStringList());
    QObject::connect(&engine, &QQmlApplicationEngine::objectCreationFailed, &app, [] { QCoreApplication::exit(1); }, Qt::QueuedConnection);
    engine.loadFromModule("Athena.Notas", "Main");
    return app.exec();
}
