// Emoji (Meta+.) da Athena OS (desenho "O que faltava", pranchas 9 e 10): busca em português, abas por grupo,
// usados há pouco; Enter ou clique coloca o emoji onde o cursor estava (copia e aperta Ctrl+V no app de trás).
#include <QGuiApplication>
#include <QClipboard>
#include <QFile>
#include <QJsonDocument>
#include <QProcess>
#include <QQmlApplicationEngine>
#include <QQmlContext>
#include <QStandardPaths>
#include <QDir>
#include <QFileInfo>
#include <QWindow>
#include <QTimer>
#include <QMimeData>
#include <memory>
#include <QDBusConnection>
#include <QDBusMessage>
#include "base.h"
#include "sair.h"
#include "janela.h"

class Emojis : public QObject
{
    Q_OBJECT
    Q_PROPERTY(QVariantList grupos READ grupos CONSTANT)
    Q_PROPERTY(QStringList recentes READ recentes NOTIFY recentesMudou)
public:
    explicit Emojis(QObject *p = nullptr) : QObject(p)
    {
        QFile f(QStringLiteral(":/emojis.json"));
        if (f.open(QIODevice::ReadOnly)) m_grupos = QJsonDocument::fromJson(f.readAll()).toVariant().toList();
        QFile r(arquivoRecentes());
        if (r.open(QIODevice::ReadOnly)) m_recentes = QString::fromUtf8(r.readAll()).split(QLatin1Char('\n'), Qt::SkipEmptyParts);
    }
    QVariantList grupos() const { return m_grupos; }
    QStringList recentes() const { return m_recentes; }

    // copia, some, aperta Ctrl+V no app de trás e (se pedirem) volta a aparecer
    Q_INVOKABLE void inserir(const QString &e, QWindow *janela, bool continuar)
    {
        m_recentes.removeAll(e); m_recentes.prepend(e);
        while (m_recentes.size() > 27) m_recentes.removeLast();
        QDir().mkpath(QFileInfo(arquivoRecentes()).absolutePath());
        QFile r(arquivoRecentes()); if (r.open(QIODevice::WriteOnly)) r.write(m_recentes.join(QLatin1Char('\n')).toUtf8());
        Q_EMIT recentesMudou();
        // a doca segura o texto (ela fica; esta janela sai logo depois de colar); sem a doca, a própria janela segura
        auto m = QDBusMessage::createMethodCall(QStringLiteral("org.athena.Doca"), QStringLiteral("/org/athena/Copiados"),
                                                QStringLiteral("org.athena.Copiados"), QStringLiteral("ColocarTexto"));
        m.setArguments({e});
        const QDBusMessage resp = QDBusConnection::sessionBus().call(m, QDBus::Block, 1500);
        if (resp.type() != QDBusMessage::ReplyMessage || resp.arguments().value(0).toBool() != true) QGuiApplication::clipboard()->setText(e);
        janela->hide();
        auto *p = new QProcess(this);
        p->setProcessChannelMode(QProcess::ForwardedChannels);
        // depois de colar: o app de trás pede o texto ao Emoji, então ele fica vivo um pouco e só então sai
        // (ou volta a aparecer, no clique). Vale também se o athena-colar não rodar ou demorar demais.
        auto feito = std::make_shared<bool>(false);
        auto depois = [this, p, janela, continuar, feito] {
            if (*feito) return;
            *feito = true;
            qInfo("athena-emoji: colado (athena-colar %s, código %d)", p->state() == QProcess::NotRunning ? "terminou" : "ainda rodando", p->exitCode());
            // a doca já segura o emoji: sem esperar mais nada, sai (ou volta a aparecer, no clique)
            if (continuar) { janela->show(); janela->requestActivate(); }
            else sairDeVez("athena-emoji", "colou");
        };
        connect(p, &QProcess::finished, this, depois);
        connect(p, &QProcess::errorOccurred, this, [depois](QProcess::ProcessError e) { qWarning("athena-emoji: athena-colar falhou (%d)", int(e)); depois(); });
        QTimer::singleShot(2500, this, depois);
        p->start(QStringLiteral("/usr/libexec/athena/athena-colar"), {QStringLiteral("150")});
    }
Q_SIGNALS:
    void recentesMudou();
private:
    static QString arquivoRecentes() { return QStandardPaths::writableLocation(QStandardPaths::GenericDataLocation) + QStringLiteral("/athena/emoji-recentes"); }
    QVariantList m_grupos;
    QStringList m_recentes;
};

class Fechador : public QObject
{
    Q_OBJECT
    Q_CLASSINFO("D-Bus Interface", "org.athena.Emoji")
public Q_SLOTS:
    void Fechar() { sairDeVez("athena-emoji", "o atalho de novo fecha"); }
};

int main(int argc, char *argv[])
{
    QGuiApplication app(argc, argv);
    app.setQuitOnLastWindowClosed(false);
    // um só: apertar Meta+. de novo com ele aberto fecha (como o Meta+Espaço)
    auto sessao = QDBusConnection::sessionBus();
    if (!sessao.registerService(QStringLiteral("org.athena.Emoji"))) {
        sessao.call(QDBusMessage::createMethodCall(QStringLiteral("org.athena.Emoji"), QStringLiteral("/"),
                                                   QStringLiteral("org.athena.Emoji"), QStringLiteral("Fechar")), QDBus::Block, 2000);
        return 0;
    }
    Aparencia aparencia;
    Janela janela;
    Emojis emojis;
    QQmlApplicationEngine engine;       // por último: sai antes do que a interface usa
    prepararApp(app, engine, QStringLiteral("Athena.Emoji"), &aparencia, QStringLiteral("athena-emoji"), QStringLiteral("Emoji"));
    engine.rootContext()->setContextProperty(QStringLiteral("Janela"), &janela);
    engine.rootContext()->setContextProperty(QStringLiteral("Emojis"), &emojis);
    QObject::connect(&engine, &QQmlApplicationEngine::objectCreationFailed, &app, [] { QCoreApplication::exit(1); }, Qt::QueuedConnection);
    Fechador fechador;
    sessao.registerObject(QStringLiteral("/"), &fechador, QDBusConnection::ExportAllSlots);
    QObject::connect(&engine, &QQmlEngine::quit, &app, [] { sairDeVez("athena-emoji", "Esc ou clique fora"); });
    engine.loadFromModule("Athena.Emoji", "Main");
    const int r = app.exec();
    fprintf(stderr, "athena-emoji: laço terminou\n");
    return r;
}
#include "main.moc"
