// Janelas do sistema da Athena: athena-dialogo <abrir|salvar|abrircom|senha|existe|pergunta|travou|desligar|compartilhar|permitir|wifi>
// O pedido chega em JSON pela entrada e a resposta sai em JSON pela saída.
#include "aplicativos.h"
#include "base.h"
#include "capturas.h"
#include "escolher.h"
#include "janela.h"
#include "midia.h"
#include "pasta.h"
#include "saida.h"
#include "senha.h"
#include <KWindowEffects>
#include <KWindowSystem>
#include <LayerShellQt/Window>
#include <QScreen>
#include <QQuickWindow>
#include <QCommandLineParser>
#include <QFile>
#include <QKeyEvent>
#include <QJsonDocument>
#include <QJsonObject>
#include <QPainterPath>
#include <QQuickAsyncImageProvider>
#include <QRunnable>
#include <QThreadPool>
#include <csignal>
#include <cstdio>
#include <unistd.h>

// miniatura de foto já cortada no tamanho pedido (lida fora da linha principal)
class RespostaMiniatura : public QQuickImageResponse, public QRunnable
{
public:
    RespostaMiniatura(const QString &c, const QSize &t, int raio) : m_c(c), m_raio(raio), m_t(t.isValid() && !t.isEmpty() ? t : QSize(256, 176)) { setAutoDelete(false); }
    QQuickTextureFactory *textureFactory() const override { return QQuickTextureFactory::textureFactoryForImage(m_img); }
    void run() override
    {
        const bool video = m_c.startsWith(QLatin1String("video:"));
        QImageReader r; if (!video) r.setFileName(m_c); r.setAutoTransform(true); QSize o = r.size();
        if (o.isValid()) {
            const bool deitada = r.transformation() & QImageIOHandler::TransformationRotate90;
            if (deitada) o.transpose();
            QSize cheio = o.scaled(m_t, Qt::KeepAspectRatioByExpanding); if (cheio.width() < o.width()) r.setScaledSize(deitada ? cheio.transposed() : cheio);
        }
        QImage i = video ? Midia::quadro(m_c.mid(6), qMax(m_t.width(), m_t.height())) : r.read();
        if (!i.isNull()) { if (i.size() != m_t) { i = i.scaled(m_t, Qt::KeepAspectRatioByExpanding, Qt::SmoothTransformation); i = i.copy((i.width() - m_t.width()) / 2, (i.height() - m_t.height()) / 2, m_t.width(), m_t.height()); } }
        if (!i.isNull() && m_raio > 0) {           // cantos redondos já na foto
            QImage r2(i.size(), QImage::Format_ARGB32_Premultiplied); r2.fill(Qt::transparent);
            QPainter p(&r2); p.setRenderHint(QPainter::Antialiasing); p.setPen(Qt::NoPen); p.setBrush(QBrush(i)); p.drawRoundedRect(QRectF(QPointF(), QSizeF(i.size())), m_raio, m_raio); p.end();
            i = r2;
        }
        m_img = i;
        Q_EMIT finished();
    }
private:
    QString m_c; int m_raio; QSize m_t; QImage m_img;
};
class Miniaturas : public QQuickAsyncImageProvider
{
public:
    Miniaturas() { m_fila.setMaxThreadCount(2); }
    QQuickImageResponse *requestImageResponse(const QString &id, const QSize &t) override { auto *r = new RespostaMiniatura(QUrl::fromPercentEncoding(id.section(QLatin1Char('/'), 1).toUtf8()), t, id.section(QLatin1Char('/'), 0, 0).toInt()); m_fila.start(r); return r; }
private:
    QThreadPool m_fila;
};

class Dialogo : public QObject
{
    Q_OBJECT
    Q_PROPERTY(QString modo MEMBER m_modo CONSTANT)
    Q_PROPERTY(QVariantMap pedido MEMBER m_pedido CONSTANT)
    Q_PROPERTY(bool teclado MEMBER m_teclado NOTIFY tecladoMudou)       // já andou pelos botões com o teclado: mostra o contorno
public:
    QString m_modo; QVariantMap m_pedido; bool m_teclado = false;
    Dialogo() { qApp->installEventFilter(this); }
    bool eventFilter(QObject *o, QEvent *e) override
    {
        if (!m_teclado && e->type() == QEvent::KeyPress) { const int k = static_cast<QKeyEvent *>(e)->key(); if (k == Qt::Key_Tab || k == Qt::Key_Backtab || k == Qt::Key_Left || k == Qt::Key_Right) { m_teclado = true; Q_EMIT tecladoMudou(); } }
        return QObject::eventFilter(o, e);
    }
    Q_INVOKABLE void usouTeclado() { if (!m_teclado) { m_teclado = true; Q_EMIT tecladoMudou(); } }
    Q_INVOKABLE void responder(const QVariantMap &r)
    {
        if (m_feito) return;
        m_feito = true;
        const QByteArray j = QJsonDocument(QJsonObject::fromVariantMap(r)).toJson(QJsonDocument::Compact);
        fwrite(j.constData(), 1, size_t(j.size()), stdout); fputc('\n', stdout); fflush(stdout);
        QCoreApplication::exit(r.value(QStringLiteral("ok")).toBool() ? 0 : 1);
    }
    // vidro nos cantos redondos do cartão e, se o app disse qual é a janela dele, presa nela
    Q_INVOKABLE void vestir(QQuickWindow *w, qreal raio)
    {
        if (!w) return;
        QPainterPath p; p.addRoundedRect(QRectF(0, 0, w->width(), w->height()), raio, raio);
        KWindowEffects::enableBlurBehind(w, true, QRegion(p.toFillPolygon().toPolygon()));
    }
    // tela inteira por cima de tudo (senha e desligar): o teclado é só dela até responder
    Q_INVOKABLE void camada(QQuickWindow *w, const QString &nome)
    {
        if (!w) return;
        if (w->screen()) w->resize(w->screen()->size());
        auto *c = LayerShellQt::Window::get(w);
        c->setLayer(LayerShellQt::Window::LayerOverlay);
        c->setAnchors(LayerShellQt::Window::Anchors(LayerShellQt::Window::AnchorTop | LayerShellQt::Window::AnchorBottom | LayerShellQt::Window::AnchorLeft | LayerShellQt::Window::AnchorRight));
        c->setExclusiveZone(-1);
        c->setKeyboardInteractivity(LayerShellQt::Window::KeyboardInteractivityExclusive);
        c->setScope(nome);
    }
    Q_INVOKABLE void vidroEm(QQuickWindow *w, qreal x, qreal y, qreal lar, qreal alt, qreal raio)
    {
        if (!w) return;
        QPainterPath p; p.addRoundedRect(QRectF(x, y, lar, alt), raio, raio);
        KWindowEffects::enableBlurBehind(w, true, raio > 0 ? QRegion(p.toFillPolygon().toPolygon()) : QRegion());
    }
    Q_INVOKABLE bool temVidro() const { return KWindowEffects::isEffectAvailable(KWindowEffects::BlurBehind); }
    Q_INVOKABLE void prender(QQuickWindow *w)
    {
        const QString pai = m_pedido.value(QStringLiteral("pai")).toString();
        if (w && pai.startsWith(QLatin1String("wayland:"))) KWindowSystem::setMainWindow(w, pai.mid(8));
    }
    Q_INVOKABLE void matar(qint64 pid)
    {
        if (pid <= 1) return;
        ::kill(pid_t(pid), SIGTERM);
        QTimer::singleShot(1500, this, [this, pid] { if (::kill(pid_t(pid), 0) == 0) ::kill(pid_t(pid), SIGKILL); responder({{QStringLiteral("ok"), true}}); });
    }
    Q_INVOKABLE QVariantMap appDoProcesso(qint64 pid) const { return Nomes::mapa(Nomes::doProcesso(pid)); }
    Q_INVOKABLE void lembrar(const QString &grupo, const QString &chave, const QVariant &v) const { KConfigGroup g(KSharedConfig::openConfig(QStringLiteral("athenarc")), grupo); g.writeEntry(chave, v); g.sync(); }
    Q_INVOKABLE QString lembrado(const QString &grupo, const QString &chave, const QString &padrao) const { return KSharedConfig::openConfig(QStringLiteral("athenarc"))->group(grupo).readEntry(chave, padrao); }
Q_SIGNALS:
    void tecladoMudou();
private:
    bool m_feito = false;
};

int main(int argc, char *argv[])
{
    // o KWin chama o aviso de "parou de responder" com as opções dele (kwin_killer_helper)
    QStringList cru; for (int i = 0; i < argc; ++i) cru << QString::fromLocal8Bit(argv[i]);
    const bool doKwin = QFileInfo(cru.value(0)).fileName() == QLatin1String("kwin_killer_helper") || cru.contains(QStringLiteral("--windowname"));
    if (doKwin && qEnvironmentVariableIsSet("WAYLAND_DISPLAY")) qputenv("QT_QPA_PLATFORM", "wayland");
    if (doKwin) { static char *so[] = {argv[0], nullptr}; argc = 1; argv = so; }
    QGuiApplication app(argc, argv);
    app.setQuitOnLastWindowClosed(false);
    // a barra do topo segura o nome do app enquanto esta janela existir
    { auto m = QDBusMessage::createMethodCall(QStringLiteral("org.athena.Barra"), QStringLiteral("/org/athena/Barra"), QStringLiteral("org.athena.Barra"), QStringLiteral("Dialogo")); m.setAutoStartService(false); QDBusConnection::sessionBus().send(m); }
    Dialogo d;
    d.m_modo = doKwin ? QStringLiteral("travou") : app.arguments().value(1);
    if (doKwin) {
        const auto o = [&](const char *n) { const int i = cru.indexOf(QLatin1String(n)); return i < 0 ? QString() : cru.value(i + 1); };
        d.m_pedido = {{QStringLiteral("pid"), o("--pid").toLongLong()}, {QStringLiteral("janela"), o("--windowname")}, {QStringLiteral("app"), o("--applicationname")}, {QStringLiteral("pai"), o("--wid").isEmpty() || cru.contains(QStringLiteral("xcb")) ? QString() : QStringLiteral("wayland:") + o("--wid")}};
    } else if (d.m_modo != QLatin1String("desligar") && !isatty(0)) {
        QFile f; if (f.open(stdin, QIODevice::ReadOnly)) d.m_pedido = QJsonDocument::fromJson(f.readAll()).object().toVariantMap();
    }
    Aparencia aparencia; Janela janela; Escolher escolher; Aplicativos aplicativos; Saida saida; Partilha partilha;
    std::unique_ptr<Senha> senha;
    QQmlApplicationEngine engine;           // por último: some antes dos objetos que as telas usam
    prepararApp(app, engine, QStringLiteral("Athena.Dialogos"), &aparencia, QStringLiteral("athena-dialogo"), QStringLiteral("Athena"));
    engine.addImageProvider(QStringLiteral("miniatura"), new Miniaturas);
    engine.addImageProvider(QStringLiteral("captura"), new ImagemCaptura);
    if (d.m_modo == QLatin1String("senha")) senha = std::make_unique<Senha>(d.m_pedido);
    auto *c = engine.rootContext();
    c->setContextProperty(QStringLiteral("Janela"), &janela);
    c->setContextProperty(QStringLiteral("Dialogo"), &d);
    c->setContextProperty(QStringLiteral("Escolher"), &escolher);
    c->setContextProperty(QStringLiteral("Aplicativos"), &aplicativos);
    c->setContextProperty(QStringLiteral("Senha"), senha.get());
    c->setContextProperty(QStringLiteral("Saida"), &saida);
    c->setContextProperty(QStringLiteral("Partilha"), &partilha);
    qmlRegisterType<Pasta>("Athena.Dialogos.Modelo", 1, 0, "Pasta");
    QObject::connect(&engine, &QQmlApplicationEngine::objectCreationFailed, &app, [] { QCoreApplication::exit(3); }, Qt::QueuedConnection);
    static const QHash<QString, QString> telas{{"abrir", "Abrir"}, {"salvar", "Salvar"}, {"abrircom", "AbrirCom"}, {"senha", "PedirSenha"}, {"existe", "JaExiste"}, {"pergunta", "Pergunta"}, {"travou", "Travou"}, {"desligar", "Desligar"}, {"compartilhar", "Compartilhar"}, {"permitir", "Permitir"}, {"wifi", "SenhaWifi"}};
    const QString tela = telas.value(d.m_modo);
    if (tela.isEmpty()) { fprintf(stderr, "athena-dialogo: modo desconhecido\n"); return 2; }
    if (d.m_modo == QLatin1String("desligar")) {
        if (!saida.registrar()) return 1;
        QTimer::singleShot(15000, &app, [&] { if (saida.qual().isEmpty()) app.exit(0); });       // chamado pelo sistema e ninguém pediu nada
        const QString q = app.arguments().value(2);
        if (!q.isEmpty()) QTimer::singleShot(0, &saida, [&saida, q] { q == QLatin1String("reiniciar") ? saida.promptReboot() : q == QLatin1String("sair") ? saida.promptLogout() : q == QLatin1String("desligar") ? saida.promptShutDown() : saida.promptAll(); });
    }
    engine.loadFromModule("Athena.Dialogos", tela);
    return app.exec();
}
#include "main.moc"
