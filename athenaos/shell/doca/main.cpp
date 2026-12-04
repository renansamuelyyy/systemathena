// Doca da Athena OS: janela de camada (Wayland) presa embaixo, com desfoque, sombra e área de clique exatas.
// Medidas do desenho (1920 × 1080 a 100%): ícones 54 px, 4 px entre eles, padding 5/6/3, ponto 4 px,
// cantos 22 px, 10 px da borda de baixo, sombra 0 14px 34px rgba(15,20,45,.22).
#include <KConfigGroup>
#include <KConfigWatcher>
#include <KDesktopFile>
#include <KSharedConfig>
#include <KWindowEffects>
#include <LayerShellQt/Window>
#include <QGuiApplication>
#include <QColor>
#include <QIcon>
#include <QQuickImageProvider>
#include <QPainterPath>
#include <QQmlApplicationEngine>
#include <QQmlContext>
#include <QQuickWindow>
#include <QRegion>
#include <QStandardPaths>

class Forma : public QObject
{
    Q_OBJECT
public:
    // só a caixa da doca recebe clique e desfoque; a sombra em volta deixa o clique passar
    Q_INVOKABLE void aplicar(QQuickWindow *w, const QRectF &caixa, qreal raio)
    {
        if (!w) return;
        QPainterPath p;
        p.addRoundedRect(caixa, raio, raio);
        const QRegion r(p.toFillPolygon().toPolygon());
        w->setMask(r);
        KWindowEffects::enableBlurBehind(w, true, r);
        // backdrop-filter do desenho: blur(24px) saturate(1.8)
        KWindowEffects::enableBackgroundContrast(w, true, 1.0, 1.0, 1.8, r);
    }
};

// Ícone do app pelo id (arquivo .desktop → Icon=). Pede o ícone no dobro do tamanho e reduz com
// filtro suave: os 54 px do desenho saem nítidos em vez de ampliados a partir do de 48 px.
class IconeApp : public QQuickImageProvider
{
public:
    IconeApp() : QQuickImageProvider(QQuickImageProvider::Pixmap) {}
    QPixmap requestPixmap(const QString &id, QSize *size, const QSize &pedido) override
    {
        const QSize alvo = pedido.isValid() && !pedido.isEmpty() ? pedido : QSize(54, 54);
        QString nome = id;
        const QString arq = QStandardPaths::locate(QStandardPaths::ApplicationsLocation, id + QStringLiteral(".desktop"));
        if (!arq.isEmpty()) {
            const QString i = KDesktopFile(arq).readIcon();
            if (!i.isEmpty()) nome = i;
        }
        QIcon icone = nome.startsWith(QLatin1Char('/')) ? QIcon(nome) : QIcon::fromTheme(nome);
        if (icone.isNull()) icone = QIcon::fromTheme(QStringLiteral("application-x-executable"));
        QPixmap p = icone.pixmap(alvo * 2, 1.0);
        if (p.size() != alvo) p = p.scaled(alvo, Qt::KeepAspectRatio, Qt::SmoothTransformation);
        if (size) *size = p.size();
        return p;
    }
};

// Claro ou escuro, lido do esquema de cores do sistema e atualizado na hora em que ele muda
class Tema : public QObject
{
    Q_OBJECT
    Q_PROPERTY(bool escuro READ escuro NOTIFY mudou)
public:
    Tema()
        : m_cfg(KSharedConfig::openConfig(QStringLiteral("kdeglobals")))
        , m_vigia(KConfigWatcher::create(m_cfg))
    {
        connect(m_vigia.data(), &KConfigWatcher::configChanged, this, [this]() { ler(); });
        ler();
    }
    bool escuro() const { return m_escuro; }
Q_SIGNALS:
    void mudou();
private:
    void ler()
    {
        m_cfg->reparseConfiguration();
        const QStringList p = KConfigGroup(m_cfg, QStringLiteral("Colors:Window")).readEntry("BackgroundNormal", QStringLiteral("255,255,255")).split(QLatin1Char(','));
        const bool e = p.size() >= 3 && QColor(p[0].toInt(), p[1].toInt(), p[2].toInt()).lightnessF() < 0.5;
        if (e != m_escuro) {
            m_escuro = e;
            Q_EMIT mudou();
        }
    }
    KSharedConfigPtr m_cfg;
    KConfigWatcher::Ptr m_vigia;
    bool m_escuro = false;
};

class Apps : public QObject
{
    Q_OBJECT
public:
    // o app tem arquivo .desktop? (senão a doca usa o ícone que a própria janela manda)
    Q_INVOKABLE bool conhecido(const QString &id) const
    {
        return !id.isEmpty() && !QStandardPaths::locate(QStandardPaths::ApplicationsLocation, id + QStringLiteral(".desktop")).isEmpty();
    }
};

int main(int argc, char **argv)
{
    QGuiApplication::setDesktopFileName(QStringLiteral("org.athena.doca"));
    QGuiApplication app(argc, argv);
    app.setQuitOnLastWindowClosed(false);

    // ordem do desenho; entram só os apps instalados (nada de ícone que não abre)
    const QStringList ordem = {
        QStringLiteral("org.kde.dolphin"), QStringLiteral("org.kde.falkon"), QStringLiteral("firefox-esr"), QStringLiteral("firefox"),
        QStringLiteral("org.kde.elisa"), QStringLiteral("org.kde.gwenview"), QStringLiteral("org.kde.haruna"),
        QStringLiteral("org.kde.merkuro.calendar"), QStringLiteral("org.kde.knotes"), QStringLiteral("org.kde.kcalc"),
        QStringLiteral("org.kde.konsole"), QStringLiteral("org.kde.discover"), QStringLiteral("org.kde.plasma-systemmonitor"),
        QStringLiteral("systemsettings"), QStringLiteral("discord"), QStringLiteral("torbrowser"),
        QStringLiteral("athena-downloads"), QStringLiteral("athena-lixeira")};
    QStringList lancadores;
    for (const auto &id : ordem) {
        if (!QStandardPaths::locate(QStandardPaths::ApplicationsLocation, id + QStringLiteral(".desktop")).isEmpty())
            lancadores << QStringLiteral("applications:") + id + QStringLiteral(".desktop");
    }

    Forma forma;
    Apps apps;
    Tema tema;
    QQmlApplicationEngine engine;
    engine.addImageProvider(QStringLiteral("app"), new IconeApp);
    engine.rootContext()->setContextProperty(QStringLiteral("Apps"), &apps);
    engine.rootContext()->setContextProperty(QStringLiteral("Tema"), &tema);
    engine.rootContext()->setContextProperty(QStringLiteral("Forma"), &forma);
    engine.rootContext()->setContextProperty(QStringLiteral("lancadores"), lancadores);
    engine.load(QUrl(QStringLiteral("qrc:/Doca.qml")));
    if (engine.rootObjects().isEmpty()) return 1;
    auto *w = qobject_cast<QQuickWindow *>(engine.rootObjects().constFirst());

    auto *camada = LayerShellQt::Window::get(w);
    camada->setLayer(LayerShellQt::Window::LayerTop);
    camada->setAnchors(LayerShellQt::Window::AnchorBottom);
    camada->setExclusiveZone(79);   // 69 da doca + 10 de folga: janelas maximizadas param acima da doca
    camada->setKeyboardInteractivity(LayerShellQt::Window::KeyboardInteractivityNone);
    camada->setScope(QStringLiteral("athena-doca"));
    w->show();
    return app.exec();
}

#include "main.moc"
