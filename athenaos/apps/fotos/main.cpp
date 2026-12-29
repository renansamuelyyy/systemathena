// Fotos da Athena OS: biblioteca, lembranças, álbuns e edição, tudo no próprio computador.
#include <QCommandLineParser>
#include <QDBusConnection>
#include <QDBusConnectionInterface>
#include <QDBusMessage>
#include <QDir>
#include <QGuiApplication>
#include <QImageReader>
#include <QQmlApplicationEngine>
#include <QQmlContext>
#include <QWindow>
#include "../comum/imprimir.h"
#include "base.h"
#include "biblioteca.h"
#include "editor.h"
#include "grade.h"
#include "imagens.h"
#include "janela.h"

// as miniaturas dos filtros, feitas com a própria foto que está sendo editada
class Filtros : public QQuickImageProvider
{
public:
    explicit Filtros(Editor *e) : QQuickImageProvider(QQuickImageProvider::Image), m_e(e) {}
    QImage requestImage(const QString &id, QSize *t, const QSize &) override
    {
        QImage i = m_e->comFiltro(id.section(QLatin1Char('/'), 1, 1).toInt());
        if (i.isNull()) { i = QImage(98, 98, QImage::Format_RGB32); i.fill(QColor(60, 62, 72)); }
        if (t) *t = i.size();
        return i;
    }
private:
    Editor *m_e;
};

// segunda chamada do app: a janela que já está aberta é que atende
class Porta : public QObject
{
    Q_OBJECT
    Q_CLASSINFO("D-Bus Interface", "org.athena.Fotos")
public:
    using QObject::QObject;
public Q_SLOTS:
    Q_SCRIPTABLE void Abrir(const QStringList &oque) { Q_EMIT pedido(oque); }
Q_SIGNALS:
    void pedido(const QStringList &oque);
};

int main(int argc, char *argv[])
{
    QGuiApplication app(argc, argv);
    QCommandLineParser args;
    args.addHelpOption();
    args.addPositionalArgument(QStringLiteral("arquivo"), QStringLiteral("Foto ou vídeo para abrir (vazio: a biblioteca)."), QStringLiteral("[arquivo]"));
    QCommandLineOption atualizar(QStringLiteral("atualizar-lembrancas"), QStringLiteral("Só atualiza as lembranças do widget da área de trabalho e sai (sem janela)."));
    args.addOption(atualizar);
    args.process(app);
    QImageReader::setAllocationLimit(1024);

    if (args.isSet(atualizar)) {
        Biblioteca b;
        QObject::connect(&b, &Biblioteca::leuTudo, &app, [&] { b.exportarLembrancas(); app.quit(); });
        QMetaObject::invokeMethod(&b, &Biblioteca::comecar, Qt::QueuedConnection);
        return app.exec();
    }

    QStringList oque;
    for (const QString &a : args.positionalArguments()) {
        const QUrl u(a);
        oque << (u.scheme() == QLatin1String("athena-fotos") ? a : u.isLocalFile() ? u.toLocalFile() : QFileInfo(a).absoluteFilePath());
    }
    auto bus = QDBusConnection::sessionBus();
    if (bus.isConnected() && !bus.registerService(QStringLiteral("org.athena.Fotos"))) {
        auto m = QDBusMessage::createMethodCall(QStringLiteral("org.athena.Fotos"), QStringLiteral("/org/athena/Fotos"), QStringLiteral("org.athena.Fotos"), QStringLiteral("Abrir"));
        m << oque;
        if (bus.call(m, QDBus::Block, 4000).type() != QDBusMessage::ErrorMessage) return 0;
    }

    Aparencia aparencia;
    Janela janela;
    Biblioteca fotos;
    Grade grade(&fotos);
    Editor editor(&fotos);
    Porta porta;
    QQmlApplicationEngine engine;
    prepararApp(app, engine, QStringLiteral("Athena.Fotos"), &aparencia, QStringLiteral("athena-fotos"), QStringLiteral("Fotos"));
    engine.addImageProvider(QStringLiteral("mini"), new Imagens(Imagens::Mini));
    engine.addImageProvider(QStringLiteral("foto"), new Imagens(Imagens::Grande));
    engine.addImageProvider(QStringLiteral("luz"), new Imagens(Imagens::Luz));
    engine.addImageProvider(QStringLiteral("cantos"), new Cantos);
    engine.addImageProvider(QStringLiteral("filtro"), new Filtros(&editor));
    auto *c = engine.rootContext();
    c->setContextProperty(QStringLiteral("Janela"), &janela);
    c->setContextProperty(QStringLiteral("Fotos"), &fotos);
    c->setContextProperty(QStringLiteral("Impressora"), new Imprimir(&app));
    c->setContextProperty(QStringLiteral("Grade"), &grade);
    c->setContextProperty(QStringLiteral("Edicao"), &editor);

    // o que abrir: um arquivo, uma lembrança (athena-fotos:lembranca/…) ou a biblioteca
    int primeira = -1; QString lembranca;
    const auto entender = [&](const QStringList &l) {
        primeira = -1; lembranca.clear();
        for (const QString &a : l) {
            if (a.startsWith(QLatin1String("athena-fotos:"))) { QString k = a.mid(13); while (k.startsWith(QLatin1Char('/'))) k.remove(0, 1); lembranca = QUrl::fromPercentEncoding(k.section(QLatin1Char('/'), 1).toUtf8()); if (lembranca.isEmpty()) lembranca = QStringLiteral("todas"); }
            else if (QFileInfo(a).isFile()) { primeira = fotos.abrirArquivo(a); break; }
        }
    };
    entender(oque);
    c->setContextProperty(QStringLiteral("ABRIR_FOTO"), primeira);
    c->setContextProperty(QStringLiteral("ABRIR_LEMBRANCA"), lembranca);
    QObject::connect(&engine, &QQmlApplicationEngine::objectCreationFailed, &app, [] { QCoreApplication::exit(1); }, Qt::QueuedConnection);
    engine.loadFromModule("Athena.Fotos", "Main");
    if (engine.rootObjects().isEmpty()) return 1;
    QObject *raiz = engine.rootObjects().first();
    QObject::connect(&porta, &Porta::pedido, &app, [&, raiz](const QStringList &l) {
        entender(l);
        QMetaObject::invokeMethod(raiz, "atender", Q_ARG(QVariant, primeira), Q_ARG(QVariant, lembranca));
    });
    bus.registerObject(QStringLiteral("/org/athena/Fotos"), &porta, QDBusConnection::ExportScriptableSlots);
    return app.exec();
}
#include "main.moc"
