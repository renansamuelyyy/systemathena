// Doca da Athena OS: janela de camada (Wayland) presa embaixo, com desfoque, sombra e área de clique exatas.
// Medidas do desenho (1920 × 1080 a 100%): ícones 54 px, 4 px entre eles, padding 5/6/3, ponto 4 px,
// cantos 22 px, 10 px da borda de baixo, sombra 0 14px 34px rgba(15,20,45,.22).
#include <KWindowEffects>
#include <LayerShellQt/Window>
#include <QGuiApplication>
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
    QQmlApplicationEngine engine;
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
