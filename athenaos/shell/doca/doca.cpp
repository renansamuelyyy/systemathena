/*
    Doca da Athena OS (widget do Plasma). A janela da doca é uma camada do Wayland presa embaixo,
    criada aqui dentro do plasmashell. Medidas do desenho (1920 × 1080 a 100%): ícones 54 px, 4 px entre eles,
    padding 5/6/3, ponto 4 px, cantos 22 px, 10 px da borda de baixo.
    SPDX-FileCopyrightText: 2026 Athena OS
    SPDX-License-Identifier: GPL-2.0-or-later
*/
#include <KDesktopFile>
#include <KPluginFactory>
#include <KWindowEffects>
#include <LayerShellQt/Window>
#include <Plasma/Applet>
#include <QIcon>
#include <QPainterPath>
#include <QQmlEngine>
#include <QQuickImageProvider>
#include <QQuickItem>
#include <QQuickWindow>
#include <QRegion>
#include <QStandardPaths>

namespace
{
QString arquivoDoApp(const QString &id)
{
    return id.isEmpty() ? QString() : QStandardPaths::locate(QStandardPaths::ApplicationsLocation, id + QStringLiteral(".desktop"));
}
}

// Ícone pelo id do app (.desktop → Icon=). Pede no dobro do tamanho e reduz com filtro suave:
// os 54 px do desenho saem nítidos, sem ampliar o de 48 px.
class IconeApp : public QQuickImageProvider
{
public:
    IconeApp() : QQuickImageProvider(QQuickImageProvider::Pixmap) {}
    QPixmap requestPixmap(const QString &id, QSize *size, const QSize &pedido) override
    {
        const QSize alvo = pedido.isValid() && !pedido.isEmpty() ? pedido : QSize(54, 54);
        QString nome = id;
        const QString arq = arquivoDoApp(id);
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

class Doca : public Plasma::Applet
{
    Q_OBJECT
    Q_PROPERTY(QStringList padrao READ padrao CONSTANT)

public:
    Doca(QObject *parent, const KPluginMetaData &data, const QVariantList &args)
        : Plasma::Applet(parent, data, args)
    {
    }

    // ordem do desenho; entram só os apps instalados (nada de ícone que não abre)
    QStringList padrao() const
    {
        static const char *ordem[] = {"org.kde.dolphin", "org.kde.falkon", "firefox-esr", "firefox", "org.kde.elisa", "org.kde.gwenview",
                                      "org.kde.haruna", "org.kde.merkuro.calendar", "org.kde.knotes", "org.kde.kcalc", "org.kde.konsole",
                                      "org.kde.discover", "org.kde.plasma-systemmonitor", "systemsettings", "discord", "torbrowser",
                                      "athena-downloads", "athena-lixeira"};
        QStringList r;
        for (const char *id : ordem) {
            if (!arquivoDoApp(QString::fromLatin1(id)).isEmpty()) r << QStringLiteral("applications:%1.desktop").arg(QString::fromLatin1(id));
        }
        return r;
    }

    Q_INVOKABLE bool conhecido(const QString &id) const { return !arquivoDoApp(id).isEmpty(); }

    // janela de camada: presa embaixo, acima das janelas, sem pegar o teclado
    Q_INVOKABLE void preparar(QQuickWindow *w, int reserva)
    {
        if (!w) return;
        if (auto *e = qmlEngine(w); e && !e->imageProvider(QStringLiteral("athena-app"))) e->addImageProvider(QStringLiteral("athena-app"), new IconeApp);
        auto *c = LayerShellQt::Window::get(w);
        c->setLayer(LayerShellQt::Window::LayerTop);
        c->setAnchors(LayerShellQt::Window::AnchorBottom);
        c->setExclusiveZone(reserva);
        c->setKeyboardInteractivity(LayerShellQt::Window::KeyboardInteractivityNone);
        c->setScope(QStringLiteral("athena-doca"));
    }

    // só a caixa da doca recebe clique, desfoque e saturação (blur 24 px + saturate 1.8 do desenho);
    // a sombra em volta deixa o clique passar para o que está atrás
    Q_INVOKABLE void forma(QQuickWindow *w, const QRectF &caixa, qreal raio)
    {
        if (!w) return;
        QPainterPath p;
        p.addRoundedRect(caixa, raio, raio);
        const QRegion r(p.toFillPolygon().toPolygon());
        w->setMask(r);
        KWindowEffects::enableBlurBehind(w, true, r);
        KWindowEffects::enableBackgroundContrast(w, true, 1.0, 1.0, 1.8, r);
    }
};

K_PLUGIN_CLASS(Doca)

#include "doca.moc"
