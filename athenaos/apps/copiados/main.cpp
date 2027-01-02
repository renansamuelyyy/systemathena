// O que foi copiado (Meta+V) da Athena OS — desenho "O que faltava", pranchas 7 e 8. A lista mora na doca
// (dentro do Plasma, só na memória); aqui é só a janela: busca, ↑↓, Enter cola onde o cursor estava, estrela fixa.
#include <QGuiApplication>
#include <QDBusConnection>
#include <QDBusConnectionInterface>
#include <QDBusMessage>
#include <QDBusReply>
#include <QJsonDocument>
#include <QQuickImageProvider>
#include <QMutex>
#include <QProcess>
#include <QQmlApplicationEngine>
#include <QQmlContext>
#include <QTimer>
#include <QWindow>
#include "base.h"
#include "sair.h"
#include "janela.h"

// miniaturas das imagens copiadas (image://copiado/<id>): a doca manda em JPEG base64 junto da lista
class Miniaturas : public QQuickImageProvider
{
public:
    Miniaturas() : QQuickImageProvider(QQuickImageProvider::Image) {}
    void guardar(const QString &id, const QString &dataUrl)
    {
        const int v = dataUrl.indexOf(QLatin1Char(','));
        QMutexLocker l(&m_trava);
        m_imagens.insert(id, QImage::fromData(QByteArray::fromBase64(dataUrl.mid(v + 1).toLatin1())));
    }
    QImage requestImage(const QString &id, QSize *size, const QSize &) override
    {
        QMutexLocker l(&m_trava);
        const QImage i = m_imagens.value(id);
        if (size) *size = i.size();
        return i;
    }
private:
    QMutex m_trava;
    QHash<QString, QImage> m_imagens;
};

class Copiados : public QObject
{
    Q_OBJECT
public:
    explicit Copiados(Miniaturas *m) : m_mini(m) {}
    Q_INVOKABLE QVariantList lista() const
    {
        const QDBusReply<QString> r = chamar(QStringLiteral("Lista"), {});
        if (!r.isValid()) return {};
        QVariantList l = QJsonDocument::fromJson(r.value().toUtf8()).toVariant().toList();
        for (QVariant &v : l) {
            QVariantMap m = v.toMap();
            if (!m.contains(QStringLiteral("miniatura"))) continue;
            const QString id = QString::number(qint64(m.value(QStringLiteral("id")).toDouble()));
            m_mini->guardar(id, m.value(QStringLiteral("miniatura")).toString());
            m.insert(QStringLiteral("miniatura"), QStringLiteral("image://copiado/") + id);
            v = m;
        }
        return l;
    }
    Q_INVOKABLE bool doca() const { return QDBusConnection::sessionBus().interface()->isServiceRegistered(QStringLiteral("org.athena.Doca")); }
    Q_INVOKABLE void fixar(double id, bool sim) const { chamar(QStringLiteral("Fixar"), {qlonglong(id), sim}); }
    Q_INVOKABLE void apagar(double id) const { chamar(QStringLiteral("Apagar"), {qlonglong(id)}); }
    Q_INVOKABLE void desfazerApagar() const { chamar(QStringLiteral("DesfazerApagar"), {}); }
    Q_INVOKABLE void limpar() const { chamar(QStringLiteral("Limpar"), {}); }
    // a doca põe o item na área de transferência; a janela some e o Ctrl+V vai para o app que estava na frente
    Q_INVOKABLE void colar(double id, QWindow *janela)
    {
        const QDBusReply<bool> r = chamar(QStringLiteral("Colar"), {qlonglong(id)});
        if (!r.isValid() || !r.value()) return;
        janela->hide();
        auto *p = new QProcess(this);
        p->setProcessChannelMode(QProcess::ForwardedChannels);
        // sai depois de colar (ou se o athena-colar não rodar ou demorar demais)
        auto sair = [] { QTimer::singleShot(200, qApp, [] { sairDeVez("athena-copiados", "colou"); }); };
        connect(p, &QProcess::finished, this, sair);
        connect(p, &QProcess::errorOccurred, this, [sair](QProcess::ProcessError e) { qWarning("athena-copiados: athena-colar falhou (%d)", int(e)); sair(); });
        QTimer::singleShot(2500, this, sair);
        p->start(QStringLiteral("/usr/libexec/athena/athena-colar"), {QStringLiteral("150")});
    }
private:
    Miniaturas *m_mini;
    QDBusMessage chamar(const QString &metodo, const QVariantList &args) const
    {
        auto m = QDBusMessage::createMethodCall(QStringLiteral("org.athena.Doca"), QStringLiteral("/org/athena/Copiados"),
                                                QStringLiteral("org.athena.Copiados"), metodo);
        m.setArguments(args);
        return QDBusConnection::sessionBus().call(m, QDBus::Block, 2000);
    }
};

class Fechador : public QObject
{
    Q_OBJECT
    Q_CLASSINFO("D-Bus Interface", "org.athena.CopiadosJanela")
public Q_SLOTS:
    void Fechar() { sairDeVez("athena-copiados", "o atalho de novo fecha"); }
};

int main(int argc, char *argv[])
{
    QGuiApplication app(argc, argv);
    app.setQuitOnLastWindowClosed(false);
    // um só: Meta+V de novo com ele aberto fecha
    auto sessao = QDBusConnection::sessionBus();
    if (!sessao.registerService(QStringLiteral("org.athena.CopiadosJanela"))) {
        sessao.call(QDBusMessage::createMethodCall(QStringLiteral("org.athena.CopiadosJanela"), QStringLiteral("/"),
                                                   QStringLiteral("org.athena.CopiadosJanela"), QStringLiteral("Fechar")), QDBus::Block, 2000);
        return 0;
    }
    Fechador fechador;
    sessao.registerObject(QStringLiteral("/"), &fechador, QDBusConnection::ExportAllSlots);
    Aparencia aparencia;
    Janela janela;
    QQmlApplicationEngine engine;       // por último: sai antes do que a interface usa
    prepararApp(app, engine, QStringLiteral("Athena.Copiados"), &aparencia, QStringLiteral("athena-copiados"), QStringLiteral("Copiados"));
    auto *miniaturas = new Miniaturas;
    engine.addImageProvider(QStringLiteral("copiado"), miniaturas);
    Copiados copiados(miniaturas);
    engine.rootContext()->setContextProperty(QStringLiteral("Janela"), &janela);
    engine.rootContext()->setContextProperty(QStringLiteral("Copiados"), &copiados);
    QObject::connect(&engine, &QQmlApplicationEngine::objectCreationFailed, &app, [] { QCoreApplication::exit(1); }, Qt::QueuedConnection);
    QObject::connect(&engine, &QQmlEngine::quit, &app, [] { sairDeVez("athena-copiados", "Esc ou clique fora"); });
    engine.loadFromModule("Athena.Copiados", "Main");
    const int r = app.exec();
    fprintf(stderr, "athena-copiados: laço terminou\n");
    return r;
}
#include "main.moc"
