// Arquivos da Athena OS — app nativo (C++/QML), igual ao desenho. As operações são do KIO (as mesmas do KDE).
#include <QApplication>
#include <QCommandLineParser>
#include <QDBusConnection>
#include <QDBusConnectionInterface>
#include <QDBusMessage>
#include <QDir>
#include <QEventLoopLocker>
#include <QFileInfo>
#include <QFont>
#include <QIcon>
#include <QImageReader>
#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>
#include <QMimeDatabase>
#include <QPainter>
#include <QProcess>
#include <QStandardPaths>
#include <QQmlApplicationEngine>
#include "../comum/calendario_vivo.h"
#include "../comum/memoria.h"
#include "../comum/uso.h"
#include "../comum/delegado.h"
#include "../comum/abrir_salvar.h"
#include <QQmlContext>
#include <QQuickAsyncImageProvider>
#include <QQuickImageProvider>
#include <QRunnable>
#include <QThreadPool>
#include <QTimer>
#include <QUrl>

#include "detalhes.h"
#include "icone_exe.h"
#include "midia.h"
#include "pasta.h"
#include "sistema.h"

// ícones do tema pelo nome (image://icone/<nome>), no tamanho em que aparecem
class IconeDoTema : public QQuickImageProvider
{
public:
    IconeDoTema() : QQuickImageProvider(QQuickImageProvider::Pixmap) {}
    QPixmap requestPixmap(const QString &id, QSize *size, const QSize &pedido) override
    {
        const QSize alvo = pedido.isValid() && !pedido.isEmpty() ? pedido : QSize(128, 128);
        if (id.startsWith(QLatin1String("exe:"))) {
            // programa do Windows: o ícone que vem dentro dele; sem ícone, o de programa do Windows do tema
            const QImage img = IconeExe::ler(QUrl::fromPercentEncoding(id.mid(4).toUtf8()), qMax(alvo.width(), alvo.height()));
            if (!img.isNull()) {
                QPixmap p = QPixmap::fromImage(img);
                if (size) *size = p.size();
                return p;
            }
            return requestPixmap(QStringLiteral("application-x-ms-dos-executable"), size, pedido);
        }
        if (CalendarioVivo::ehCalendario(id)) {        // o Calendário mostra o dia de hoje em todo lugar
            const QPixmap c = CalendarioVivo::icone(alvo);
            if (!c.isNull()) { if (size) *size = c.size(); return c; }
        }
        QIcon i = QIcon::fromTheme(id);
        if (i.isNull()) i = QIcon::fromTheme(QStringLiteral("unknown"));
        QPixmap p = i.pixmap(alvo, 1.0);
        if (p.size() != alvo) p = p.scaled(alvo, Qt::KeepAspectRatio, Qt::SmoothTransformation);
        if (size) *size = p.size();
        return p;
    }
};

// símbolos do desenho pintados na cor pedida (image://simbolo/<nome>/<rrggbb ou aarrggbb>)
class SimboloPintado : public QQuickImageProvider
{
public:
    SimboloPintado() : QQuickImageProvider(QQuickImageProvider::Image) {}
    QImage requestImage(const QString &id, QSize *size, const QSize &pedido) override
    {
        const QString nome = id.section(QLatin1Char('/'), 0, 0);
        const QColor cor = QColor::fromString(QLatin1Char('#') + id.section(QLatin1Char('/'), 1, 1));
        const QSize alvo = pedido.isValid() && !pedido.isEmpty() ? pedido : QSize(32, 32);
        QImageReader leitor(QStringLiteral(":/qt/qml/Athena/Arquivos/icones/%1.svg").arg(nome));
        leitor.setScaledSize(alvo);
        QImage img = leitor.read().convertToFormat(QImage::Format_ARGB32_Premultiplied);
        if (img.isNull()) { img = QImage(alvo, QImage::Format_ARGB32_Premultiplied); img.fill(Qt::transparent); }
        QPainter p(&img);
        p.setCompositionMode(QPainter::CompositionMode_SourceIn);
        p.fillRect(img.rect(), cor.isValid() ? cor : QColor(Qt::black));
        p.end();
        if (size) *size = img.size();
        return img;
    }
};

// miniatura de foto (image://miniatura/<caminho>): lida fora da tela principal, já recortada no tamanho pedido
class RespostaMiniatura : public QQuickImageResponse, public QRunnable
{
public:
    RespostaMiniatura(const QString &caminho, const QSize &tamanho) : m_caminho(caminho), m_tamanho(tamanho) { setAutoDelete(false); }
    QQuickTextureFactory *textureFactory() const override { return QQuickTextureFactory::textureFactoryForImage(m_img); }
    QString errorString() const override { return m_img.isNull() ? QStringLiteral("sem miniatura") : QString(); }       // arquivo estragado: fica o ícone comum, não um quadro em branco
    void run() override
    {
        if (m_caminho.startsWith(QLatin1String("video:"))) {       // um quadro do vídeo, também recortado
            const QSize alvo = m_tamanho.isValid() && !m_tamanho.isEmpty() ? m_tamanho : QSize(152, 112);
            m_img = Midia::quadro(m_caminho.mid(6), qMax(alvo.width(), alvo.height()));
            if (!m_img.isNull()) { m_img = m_img.scaled(alvo, Qt::KeepAspectRatioByExpanding, Qt::SmoothTransformation); m_img = m_img.copy((m_img.width() - alvo.width()) / 2, (m_img.height() - alvo.height()) / 2, alvo.width(), alvo.height()); }
            Q_EMIT finished();
            return;
        }
        QImageReader r(m_caminho);
        r.setAutoTransform(true);
        QSize orig = r.size();
        const QSize alvo = m_tamanho.isValid() && !m_tamanho.isEmpty() ? m_tamanho : QSize(152, 112);
        if (orig.isValid()) {
            if (r.transformation() & QImageIOHandler::TransformationRotate90) orig.transpose();
            // preenche o quadro (como "cover") e corta o que sobra, no meio
            const QSize cheio = orig.scaled(alvo, Qt::KeepAspectRatioByExpanding);
            r.setScaledSize(cheio);
            r.setScaledClipRect(QRect((cheio.width() - alvo.width()) / 2, (cheio.height() - alvo.height()) / 2, alvo.width(), alvo.height()));
        }
        m_img = r.read();
        if (!m_img.isNull() && m_img.size() != alvo) m_img = m_img.scaled(alvo, Qt::KeepAspectRatioByExpanding, Qt::SmoothTransformation).copy(QRect(QPoint(0, 0), alvo));
        Q_EMIT finished();
    }
private:
    QString m_caminho;
    QSize m_tamanho;
    QImage m_img;
};
class Miniaturas : public QQuickAsyncImageProvider
{
public:
    Miniaturas() { m_videos.setMaxThreadCount(2); }
    QQuickImageResponse *requestImageResponse(const QString &id, const QSize &tamanho) override
    {
        auto *r = new RespostaMiniatura(QUrl::fromPercentEncoding(id.toUtf8()), tamanho);
        (id.startsWith(QLatin1String("video")) ? m_videos : m_fila).start(r);
        return r;
    }
private:
    QThreadPool m_fila, m_videos;
};

// org.freedesktop.FileManager1: o "mostrar na pasta" dos outros apps e do sistema abre aqui
class GerenteDeArquivos : public QObject
{
    Q_OBJECT
    Q_CLASSINFO("D-Bus Interface", "org.freedesktop.FileManager1")
public:
    explicit GerenteDeArquivos(Sistema *s) : QObject(s), m_s(s) {}
public Q_SLOTS:
    Q_SCRIPTABLE void ShowFolders(const QStringList &uris, const QString &) { m_s->pedir(urls(uris), false); }
    Q_SCRIPTABLE void ShowItems(const QStringList &uris, const QString &) { m_s->pedir(urls(uris), true); }
    Q_SCRIPTABLE void ShowItemProperties(const QStringList &uris, const QString &) { m_s->propriedades(urls(uris)); }
private:
    static QList<QUrl> urls(const QStringList &l) { QList<QUrl> r; for (const QString &u : l) r.append(QUrl(u)); return r; }
    Sistema *m_s;
};

// segunda chamada do app (ícone da doca, outro app): abre a janela no processo que já está aberto
class Instancia : public QObject
{
    Q_OBJECT
    Q_CLASSINFO("D-Bus Interface", "org.athena.Arquivos")
public:
    explicit Instancia(Sistema *s) : QObject(s), m_s(s) {}
public Q_SLOTS:
    Q_SCRIPTABLE void Abrir(const QStringList &uris, bool selecionar)
    {
        QList<QUrl> l;
        for (const QString &u : uris) l.append(QUrl(u));
        m_s->pedir(l, selecionar);
    }
    Q_SCRIPTABLE void AbrirEspecial(const QStringList &uris)
    {
        QList<QUrl> l;
        for (const QString &u : uris) l.append(QUrl(u));
        m_s->pedir(l, true, 1);
    }
    Q_SCRIPTABLE void Compactar(const QStringList &uris)
    {
        QList<QUrl> l;
        for (const QString &u : uris) l.append(QUrl(u));
        m_s->pedir(l, true, 2);
    }
private:
    Sistema *m_s;
};

// o menu dos ícones da área de trabalho (shell/area/MenuAthena.qml) pede por aqui, sem abrir janela. "menu" responde o que o
// menu precisa saber dos arquivos: com que apps abrem e as etiquetas deles
static int daArea(QApplication &app, const QString &o, const QStringList &uris)
{
    QList<QUrl> l; for (const QString &u : uris) l.append(QUrl(u)); if (l.isEmpty()) return 0;
    app.setQuitOnLastWindowClosed(false); auto *s = new Sistema(&app);
    // sem janela para mostrar o recado: ele sai como aviso
    QObject::connect(s, &Sistema::erro, s, [](const QString &t) {
        auto m = QDBusMessage::createMethodCall(QStringLiteral("org.freedesktop.Notifications"), QStringLiteral("/org/freedesktop/Notifications"), QStringLiteral("org.freedesktop.Notifications"), QStringLiteral("Notify"));
        m << QStringLiteral("Arquivos") << 0u << QStringLiteral("athena-arquivos") << t.section(QStringLiteral(". "), 0, 0) << t.section(QStringLiteral(". "), 1) << QStringList() << QVariantMap{{QStringLiteral("desktop-entry"), QStringLiteral("athena-arquivos")}} << 7000; QDBusConnection::sessionBus().call(m, QDBus::Block, 3000);
    });
    const QString resto = o.section(QLatin1Char(':'), 1);
    if (o == QLatin1String("menu")) {
        const QUrl u = l.first(); const QFileInfo f(u.toLocalFile()); const QString mime = f.isDir() ? QString() : QMimeDatabase().mimeTypeForFile(f).name(); QJsonArray apps, ets;
        for (const QVariant &a : f.isDir() ? QVariantList() : s->appsPara(mime)) apps << QJsonObject{{QStringLiteral("id"), a.toMap().value(QStringLiteral("id")).toString()}, {QStringLiteral("nome"), a.toMap().value(QStringLiteral("nome")).toString()}};
        const QVariantMap tem = s->etiquetasDe(l); for (const QString &e : s->etiquetas()) ets << QJsonObject{{QStringLiteral("nome"), e}, {QStringLiteral("cor"), s->corDaEtiqueta(e)}, {QStringLiteral("tem"), tem.value(e).toInt()}};
        puts(QJsonDocument(QJsonObject{{QStringLiteral("imagem"), mime.startsWith(QLatin1String("image/"))}, {QStringLiteral("apps"), apps}, {QStringLiteral("etiquetas"), ets}}).toJson(QJsonDocument::Compact).constData()); return 0;
    }
    if (o == QLatin1String("informacoes")) {
        auto m = QDBusMessage::createMethodCall(QStringLiteral("org.freedesktop.FileManager1"), QStringLiteral("/org/freedesktop/FileManager1"), QStringLiteral("org.freedesktop.FileManager1"), QStringLiteral("ShowItemProperties")); m << uris << QString();
        QDBusConnection::sessionBus().call(m, QDBus::Block, 8000); return 0;
    }
    if (o == QLatin1String("caminho")) {
        QStringList t; for (const QUrl &u : std::as_const(l)) t << u.toLocalFile();
        auto m = QDBusMessage::createMethodCall(QStringLiteral("org.athena.Doca"), QStringLiteral("/org/athena/Copiados"), QStringLiteral("org.athena.Copiados"), QStringLiteral("ColocarTexto")); m << t.join(QLatin1Char('\n'));
        QDBusConnection::sessionBus().call(m, QDBus::Block, 3000); return 0;
    }
    if (o == QLatin1String("papel")) {
        QProcess::execute(QStringLiteral("plasma-apply-wallpaperimage"), {l.first().toLocalFile()});
        QDBusConnection::sessionBus().call(QDBusMessage::createMethodCall(QStringLiteral("org.athena.Barra"), QStringLiteral("/org/athena/Barra"), QStringLiteral("org.athena.Barra"), QStringLiteral("papelMudou")), QDBus::Block, 2000); return 0;       // a barra ajusta a cor do texto ao papel novo
    }
    if (o == QLatin1String("email")) { s->enviarPorEmail(l); return 0; }
    if (o.startsWith(QLatin1String("etiqueta:"))) { s->alternarEtiqueta(l, resto); return 0; }
    // cópias e apps terminam sozinhos: o programa espera por eles e sai
    QTimer::singleShot(0, s, [=] { auto *espera = new QEventLoopLocker; QTimer::singleShot(1500, s, [espera] { delete espera; }); if (o == QLatin1String("duplicar")) s->duplicar(l); else if (o.startsWith(QLatin1String("abrircom:"))) s->abrirCom(l, resto); });
    return app.exec();
}

int main(int argc, char *argv[])
{
    QApplication app(argc, argv);     // QApplication: as perguntas do KIO usam widgets
    aliviarMemoria(app);
    app.setApplicationName(QStringLiteral("athena-arquivos"));
    app.setApplicationDisplayName(QStringLiteral("Arquivos"));
    app.setDesktopFileName(QStringLiteral("athena-arquivos"));
    app.setOrganizationName(QStringLiteral("Athena OS"));
    app.setQuitOnLastWindowClosed(true);
    QFont f(QStringLiteral("Inter"));
    f.setPixelSize(13);
    app.setFont(f);

    QCommandLineParser args;
    args.addHelpOption();
    QCommandLineOption selecionar(QStringLiteral("selecionar"), QStringLiteral("Abre a pasta de cada item com ele selecionado."));
    QCommandLineOption servico(QStringLiteral("servico"), QStringLiteral("Iniciado pelo sistema (FileManager1): sem janela até pedirem."));
    args.addOption(selecionar);
    args.addOption(servico);
    QCommandLineOption especial(QStringLiteral("especial"), QStringLiteral("Arquivo compactado ou programa baixado: abre a pasta dele e já mostra o que fazer."));
    args.addOption(especial);
    QCommandLineOption apagar(QStringLiteral("apagar"), QStringLiteral("Pergunta e apaga de vez os itens (Shift+Delete na área de trabalho)."));
    args.addOption(apagar);
    QCommandLineOption fazer(QStringLiteral("fazer"), QStringLiteral("Menu dos ícones da área de trabalho: menu, informacoes, duplicar, compactar, email, caminho, papel, abrircom:<app>, etiqueta:<nome>."), QStringLiteral("o quê"));
    args.addOption(fazer);
    QCommandLineOption esvaziar(QStringLiteral("esvaziar"), QStringLiteral("Pergunta e esvazia a Lixeira (menu da Lixeira na doca)."));
    args.addOption(esvaziar);
    QCommandLineOption copiarTudo(QStringLiteral("copiar-tudo"), QStringLiteral("Escolhe um disco e copia para ele tudo o que é da pessoa (tela de desligar, no pendrive que não guarda)."));
    args.addOption(copiarTudo);
    args.addPositionalArgument(QStringLiteral("enderecos"), QStringLiteral("Pastas ou arquivos para abrir."), QStringLiteral("[endereço…]"));
    args.process(app);

    QStringList uris;
    for (const QString &a : args.positionalArguments()) {
        QUrl u = QUrl::fromUserInput(a, QDir::currentPath(), QUrl::AssumeLocalFile);
        uris.append(u.toString());
    }

    // os ícones da área de trabalho chegam como desktop:/nome: vale o arquivo de verdade
    if (args.isSet(fazer)) for (QString &u : uris) if (const QUrl d(u); d.scheme() == QLatin1String("desktop")) u = QUrl::fromLocalFile(QStandardPaths::writableLocation(QStandardPaths::DesktopLocation) + d.path()).toString(QUrl::FullyEncoded);
    if (args.isSet(fazer) && args.value(fazer) != QLatin1String("compactar")) return daArea(app, args.value(fazer), uris);
    // (setQuitLockEnabled: quando uma cópia do KIO termina, o Qt encerrava o programa antes da última mensagem)
    if (args.isSet(esvaziar)) {         // sem janela: pergunta, esvazia e sai
        app.setQuitOnLastWindowClosed(false); app.setQuitLockEnabled(false); Sistema sistema;
        QObject::connect(&sistema, &Sistema::apagou, &app, &QCoreApplication::quit, Qt::QueuedConnection);
        QObject::connect(&sistema, &Sistema::erro, &app, [](const QString &t) { Delegado::Delegada::mostrar(QStringLiteral("Não deu certo"), t); });
        QTimer::singleShot(0, &sistema, [&sistema] { sistema.esvaziarLixeira(); });
        return app.exec();
    }
    if (args.isSet(copiarTudo)) {       // sem janela: pergunta para onde, copia e sai
        app.setQuitOnLastWindowClosed(false); app.setQuitLockEnabled(false); Sistema sistema;
        QObject::connect(&sistema, &Sistema::apagou, &app, &QCoreApplication::quit, Qt::QueuedConnection);
        QTimer::singleShot(0, &sistema, &Sistema::copiarTudoMeu);
        return app.exec();
    }
    if (args.isSet(apagar)) {           // sem janela: pergunta, apaga e sai
        app.setQuitOnLastWindowClosed(false); app.setQuitLockEnabled(false);
        Sistema sistema;
        QObject::connect(&sistema, &Sistema::apagou, &app, &QCoreApplication::quit, Qt::QueuedConnection);
        QObject::connect(&sistema, &Sistema::erro, &app, [](const QString &t) { Delegado::Delegada::mostrar(QStringLiteral("Não deu certo"), t); });
        QList<QUrl> l; for (const QString &u : std::as_const(uris)) l.append(QUrl(u));
        if (l.isEmpty()) return 0;
        QTimer::singleShot(0, &sistema, [&sistema, l] { sistema.apagar(l); });
        return app.exec();
    }

    auto bus = QDBusConnection::sessionBus();
    const bool compactar = args.value(fazer) == QLatin1String("compactar");
    // já aberto: passa o pedido para ele e sai
    if (bus.interface() && bus.interface()->isServiceRegistered(QStringLiteral("org.athena.Arquivos"))) {
        if (args.isSet(servico)) return 0;
        auto m = QDBusMessage::createMethodCall(QStringLiteral("org.athena.Arquivos"), QStringLiteral("/Arquivos"),
                                                QStringLiteral("org.athena.Arquivos"), compactar ? QStringLiteral("Compactar") : args.isSet(especial) ? QStringLiteral("AbrirEspecial") : QStringLiteral("Abrir"));
        m << uris;
        if (!args.isSet(especial) && !compactar) m << args.isSet(selecionar);
        bus.call(m, QDBus::Block, 3000);
        return 0;
    }

    Sistema sistema;
    QQmlApplicationEngine engine;
    engine.addImageProvider(QStringLiteral("icone"), new IconeDoTema);
    engine.addImageProvider(QStringLiteral("simbolo"), new SimboloPintado);
    engine.addImageProvider(QStringLiteral("miniatura"), new Miniaturas);
    engine.rootContext()->setContextProperty(QStringLiteral("Sistema"), &sistema);
    engine.rootContext()->setContextProperty(QStringLiteral("AbrirSalvar"), new AbrirSalvar(&engine));
    ligarUso(&engine);
    qmlRegisterType<Pasta>("Athena.Arquivos.Modelo", 1, 0, "Pasta");
    qmlRegisterType<Detalhes>("Athena.Arquivos.Modelo", 1, 0, "Detalhes");
    QObject::connect(&engine, &QQmlApplicationEngine::objectCreationFailed, &app, [] { QCoreApplication::exit(1); }, Qt::QueuedConnection);
    engine.loadFromModule("Athena.Arquivos", "Aplicativo");

    bus.registerObject(QStringLiteral("/Arquivos"), new Instancia(&sistema), QDBusConnection::ExportScriptableSlots);
    bus.registerService(QStringLiteral("org.athena.Arquivos"));
    bus.registerObject(QStringLiteral("/org/freedesktop/FileManager1"), new GerenteDeArquivos(&sistema), QDBusConnection::ExportScriptableSlots);
    bus.registerService(QStringLiteral("org.freedesktop.FileManager1"));

    if (!args.isSet(servico)) {
        QList<QUrl> l;
        for (const QString &u : std::as_const(uris)) l.append(QUrl(u));
        QTimer::singleShot(0, &sistema, [&sistema, l, sel = args.isSet(selecionar), esp = compactar ? 2 : args.isSet(especial) ? 1 : 0] { sistema.pedir(l, sel, esp); });
    }
    return app.exec();
}

#include "main.moc"
