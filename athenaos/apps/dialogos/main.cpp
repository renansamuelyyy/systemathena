// Janelas do sistema da Athena: athena-dialogo <abrir|salvar|abrircom|senha|existe|pergunta|travou|desligar|compartilhar|permitir|wifi|trabalho|parear|receber>
// O pedido chega em JSON pela entrada e a resposta sai em JSON pela saída.
#include "abrir_salvar.h"
#include "aplicativos.h"
#include "base.h"
#include "capturas.h"
#include "escolher.h"
#include "janela.h"
#include "midia.h"
#include "nomes.h"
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
#include <QSocketNotifier>
#include <QThreadPool>
#include <csignal>
#include <sys/signalfd.h>
#include <cstdio>
#include <fcntl.h>
#include <unistd.h>

// miniatura de foto já cortada no tamanho pedido (lida fora da linha principal)
class RespostaMiniatura : public QQuickImageResponse, public QRunnable
{
public:
    RespostaMiniatura(const QString &c, const QSize &t, int raio) : m_c(c), m_raio(raio), m_t(t.isValid() && !t.isEmpty() ? t : QSize(256, 176)) { setAutoDelete(false); }
    QQuickTextureFactory *textureFactory() const override { return QQuickTextureFactory::textureFactoryForImage(m_img); }
    QString errorString() const override { return m_img.isNull() ? QStringLiteral("sem miniatura") : QString(); }       // arquivo estragado: fica o ícone comum, não um quadro em branco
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
    Q_PROPERTY(int digitados MEMBER m_digitados NOTIFY digitadosMudou)      // parear: quantos números já foram digitados no teclado novo
    Q_PROPERTY(bool teclado MEMBER m_teclado NOTIFY tecladoMudou)       // já andou pelos botões com o teclado: mostra o contorno
public:
    QString m_modo; QVariantMap m_pedido; bool m_teclado = false; int m_digitados = 0;
    Dialogo()
    {
        qApp->installEventFilter(this);
        // clicaram na janela de trás enquanto a pergunta espera (comum/delegado.h): ela treme e vem para a frente
        sigset_t s; sigemptyset(&s); sigaddset(&s, SIGUSR1);        // (já bloqueado no começo do main, antes das outras linhas de execução)
        const int d = ::signalfd(-1, &s, SFD_CLOEXEC | SFD_NONBLOCK);
        if (d >= 0) connect(new QSocketNotifier(d, QSocketNotifier::Read, this), &QSocketNotifier::activated, this, [this, d] { signalfd_siginfo i; bool veio = false; while (::read(d, &i, sizeof i) == ssize_t(sizeof i)) veio = true; if (veio) Q_EMIT insistiram(); });
    }
    bool eventFilter(QObject *o, QEvent *e) override
    {
        if (!m_teclado && e->type() == QEvent::KeyPress) { const int k = static_cast<QKeyEvent *>(e)->key(); if (k == Qt::Key_Tab || k == Qt::Key_Backtab || k == Qt::Key_Left || k == Qt::Key_Right) { m_teclado = true; Q_EMIT tecladoMudou(); } }
        return QObject::eventFilter(o, e);
    }
    // cartão que continua ouvindo depois do pedido (parear): uma linha por novidade, {"digitados": 3} ou {"fim": true}; a entrada fechada também é o fim
    void ouvir()
    {
        ::fcntl(0, F_SETFL, ::fcntl(0, F_GETFL) | O_NONBLOCK);
        connect(new QSocketNotifier(0, QSocketNotifier::Read, this), &QSocketNotifier::activated, this, [this](QSocketDescriptor, QSocketNotifier::Type) {
            char b[512]; const ssize_t n = ::read(0, b, sizeof b); if (n < 0) return;
            if (n == 0) { sender()->deleteLater(); return QCoreApplication::exit(1); }
            m_resto += QByteArray(b, int(n));
            for (int i; (i = int(m_resto.indexOf('\n'))) >= 0; m_resto.remove(0, i + 1)) {
                const QJsonObject o = QJsonDocument::fromJson(m_resto.left(i)).object();
                if (o.contains(QStringLiteral("digitados"))) { m_digitados = o.value(QStringLiteral("digitados")).toInt(); Q_EMIT digitadosMudou(); }
                if (o.value(QStringLiteral("fim")).toBool()) { m_digitados = 99; Q_EMIT digitadosMudou(); QTimer::singleShot(450, this, [this] { responder({{QStringLiteral("ok"), true}}); }); }
            }
        });
    }
    static QByteArray umaLinha() { QByteArray l; char c; while (l.size() < 65536 && ::read(0, &c, 1) == 1 && c != '\n') l += c; return l; }
    Q_INVOKABLE QString artigo(const QString &aparelho, bool maiusculo) const { return Nomes::doAparelho(aparelho, maiusculo); }
    // é mesmo um certificado? (texto PEM ou binário DER; o .p12 também é DER)
    Q_INVOKABLE bool certificado(const QString &c) const { QFile f(c); if (!f.open(QIODevice::ReadOnly) || f.size() > 4 * 1024 * 1024) return false; const QByteArray b = f.readAll(); return b.contains("-----BEGIN CERTIFICATE-----") || b.contains("-----BEGIN TRUSTED CERTIFICATE-----") || (b.size() > 64 && uchar(b[0]) == 0x30 && uchar(b[1]) >= 0x80); }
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
    // uma senha está pela metade: o KWin (athena_posicao) devolve o teclado para cá e a busca não abre com letras digitadas na mesa
    Q_INVOKABLE void segredo(bool sim) const { auto m = QDBusMessage::createMethodCall(QStringLiteral("org.athena.Barra"), QStringLiteral("/org/athena/Barra"), QStringLiteral("org.athena.Barra"), QStringLiteral("Segredo")); m << sim; m.setAutoStartService(false); QDBusConnection::sessionBus().send(m); }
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
    void digitadosMudou();
    void insistiram();          // clicaram na janela de trás
    void noVazio();              // clicaram na área de trabalho, na barra ou na doca
private:
    bool m_feito = false; QByteArray m_resto;
};

int main(int argc, char *argv[])
{
    { sigset_t s; sigemptyset(&s); sigaddset(&s, SIGUSR1); ::pthread_sigmask(SIG_BLOCK, &s, nullptr); }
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
    } else if (d.m_modo == QLatin1String("parear")) {
        d.m_pedido = QJsonDocument::fromJson(Dialogo::umaLinha()).object().toVariantMap(); d.ouvir();
    } else if (d.m_modo != QLatin1String("desligar") && !isatty(0)) {
        QFile f; if (f.open(stdin, QIODevice::ReadOnly)) d.m_pedido = QJsonDocument::fromJson(f.readAll()).object().toVariantMap();
    }
    Aparencia aparencia; Janela janela; Escolher escolher; Aplicativos aplicativos; Saida saida; Partilha partilha; AbrirSalvar abrirSalvar;
    std::unique_ptr<Senha> senha;
    QQmlApplicationEngine engine;           // por último: some antes dos objetos que as telas usam
    QDBusConnection::sessionBus().connect(QStringLiteral("org.athena.Barra"), QStringLiteral("/org/athena/Barra"), QStringLiteral("org.athena.Barra"), QStringLiteral("NoVazio"), &d, SIGNAL(noVazio()));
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
    c->setContextProperty(QStringLiteral("AbrirSalvar"), &abrirSalvar);
    qmlRegisterType<Pasta>("Athena.Dialogos.Modelo", 1, 0, "Pasta");
    QObject::connect(&engine, &QQmlApplicationEngine::objectCreationFailed, &app, [] { QCoreApplication::exit(3); }, Qt::QueuedConnection);
    static const QHash<QString, QString> telas{{"abrir", "Abrir"}, {"salvar", "Salvar"}, {"abrircom", "AbrirCom"}, {"senha", "PedirSenha"}, {"existe", "JaExiste"}, {"pergunta", "Pergunta"}, {"travou", "Travou"}, {"desligar", "Desligar"}, {"compartilhar", "Compartilhar"}, {"permitir", "Permitir"}, {"wifi", "SenhaWifi"}, {"trabalho", "WifiTrabalho"}, {"parear", "Parear"}, {"receber", "ReceberBluetooth"}};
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
