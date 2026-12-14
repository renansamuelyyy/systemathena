/*
    Barra do topo da Athena OS: marca, app ativo, menu global, estado e relógio num só widget.
    A parte do menu global (abrir o QMenu do app, trocar de menu passando o mouse, setas do teclado)
    vem do widget appmenu do Plasma:
    SPDX-FileCopyrightText: 2016 Kai Uwe Broulik <kde@privat.broulik.de>
    SPDX-FileCopyrightText: 2026 Athena OS
    SPDX-License-Identifier: GPL-2.0-only OR GPL-3.0-only OR LicenseRef-KDE-Accepted-GPL
*/
#include <KConfigGroup>
#include <KPluginFactory>
#include <KSharedConfig>
#include <KWindowEffects>
#include <LayerShellQt/Window>
#include <KWindowSystem>
#include <Plasma/Applet>
#include <QAbstractItemModel>
#include <QAction>
#include <QDBusConnection>
#include <QDBusConnectionInterface>
#include <QDBusMessage>
#include <QProcess>
#include <QKeyEvent>
#include <QMenu>
#include <QMouseEvent>
#include <QPainterPath>
#include <QPointer>
#include <QRegion>
#include <QQuickItem>
#include <QQuickWindow>
#include <QScreen>
#include <QTimer>
#include "uso.h"

class Barra : public Plasma::Applet
{
    Q_OBJECT
    Q_PROPERTY(QAbstractItemModel *model MEMBER m_model NOTIFY modelChanged)
    Q_PROPERTY(int currentIndex READ currentIndex NOTIFY currentIndexChanged)
    Q_PROPERTY(QQuickItem *buttonGrid MEMBER m_grade NOTIFY buttonGridChanged)
    // distância entre a borda de baixo da barra e o menu que abre
    Q_PROPERTY(int folgaMenu MEMBER m_folga NOTIFY folgaMenuChanged)
    // câmera e microfone em uso (o ponto verde e o laranja ao lado do Wi-Fi)
    Q_PROPERTY(QObject *uso READ uso CONSTANT)

public:
    Barra(QObject *parent, const KPluginMetaData &data, const QVariantList &args)
        : Plasma::Applet(parent, data, args)
    {
        // avisa os apps que existe menu global (eles escondem a barra de menus da própria janela)
        registrar(true);
        m_uso = new UsoCameraMic(this);
        connect(this, &Applet::destroyedChanged, this, [](bool destruido) { registrar(!destruido); });
    }
    ~Barra() override = default;

    int currentIndex() const { return m_atual; }
    QObject *uso() const { return m_uso; }

    Q_INVOKABLE void trigger(QQuickItem *ctx, int idx)
    {
        if (m_atual == idx || !m_model || !ctx || !ctx->window() || !ctx->window()->screen()) return;
        QAction *acao = m_model->data(m_model->index(idx, 0), Qt::UserRole + 2).value<QAction *>();   // AppMenuModel::ActionRole
        QMenu *menu = acao ? acao->menu() : nullptr;
        if (!menu) {
            if (acao) acao->trigger();
            return;
        }
        QTimer::singleShot(0, ctx, [ctx]() {
            if (ctx && ctx->window() && ctx->window()->mouseGrabberItem()) ctx->window()->mouseGrabberItem()->ungrabMouse();
        });
        const QRect geo = ctx->window()->screen()->availableVirtualGeometry();
        QPoint pos = ctx->window()->mapToGlobal(ctx->mapToScene(QPointF(0, 0)).toPoint());
        pos.setY(ctx->window()->mapToGlobal(QPoint(0, 0)).y() + ctx->window()->height() + m_folga);
        menu->adjustSize();
        pos = QPoint(qBound(geo.x(), pos.x(), geo.x() + geo.width() - menu->width()), qBound(geo.y(), pos.y(), geo.y() + geo.height() - menu->height()));
        menu->installEventFilter(this);
        menu->winId();
        menu->windowHandle()->setTransientParent(ctx->window());
        if (!KWindowSystem::isPlatformWayland()) menu->popup(pos);
        QMenu *antigo = m_menu;
        m_menu = menu;
        if (antigo && antigo != menu) {
            disconnect(antigo, &QMenu::aboutToHide, this, &Barra::fechou);
            antigo->hide();
            if (antigo->windowHandle()) antigo->windowHandle()->destroy();
        }
        if (KWindowSystem::isPlatformWayland()) menu->popup(pos);
        definirAtual(idx);
        connect(menu, &QMenu::aboutToHide, this, &Barra::fechou, Qt::UniqueConnection);
    }

    // janelas da barra (Central, calendário): só a caixa arredondada recebe clique, desfoque e saturação
    Q_INVOKABLE void forma(QQuickWindow *w, const QRectF &caixa, qreal raio, qreal saturacao)
    {
        if (!w) return;
        QPainterPath p;
        p.addRoundedRect(caixa, raio, raio);
        const QRegion r(p.toFillPolygon().toPolygon());
        w->setMask(r);
        KWindowEffects::enableBlurBehind(w, true, r);
        KWindowEffects::enableBackgroundContrast(w, true, 1.0, 1.0, saturacao, r);
    }

    // avisos: camada do Wayland no canto de cima à direita, sem pegar o teclado
    Q_INVOKABLE void prepararAvisos(QQuickWindow *w)
    {
        if (!w) return;
        auto *c = LayerShellQt::Window::get(w);
        c->setLayer(LayerShellQt::Window::LayerTop);
        c->setAnchors(LayerShellQt::Window::Anchors(LayerShellQt::Window::AnchorTop | LayerShellQt::Window::AnchorRight));
        c->setExclusiveZone(-1);
        c->setKeyboardInteractivity(LayerShellQt::Window::KeyboardInteractivityNone);
        c->setScope(QStringLiteral("athena-avisos"));
    }
    // vários cartões: desfoque exatamente nos cantos arredondados; clique numa área 8 px maior (botão de fechar no canto)
    Q_INVOKABLE void formaVarias(QQuickWindow *w, const QVariantList &caixas, qreal raio)
    {
        if (!w) return;
        QRegion vidro, toque;
        for (const QVariant &v : caixas) {
            const QRectF r = v.toRectF();
            QPainterPath p;
            p.addRoundedRect(r, raio, raio);
            vidro += QRegion(p.toFillPolygon().toPolygon());
            toque += r.adjusted(-8, -8, 8, 8).toAlignedRect();
        }
        w->setMask(toque.isEmpty() ? QRegion(0, 0, 1, 1) : toque);
        KWindowEffects::enableBlurBehind(w, true, vidro);
        KWindowEffects::enableBackgroundContrast(w, true, 1.0, 1.0, 1.9, vidro);
    }

    // claro ↔ escuro: esquema de cores e a variante dos ícones (Vidro ou Plano); o papel de parede troca sozinho
    Q_INVOKABLE void alternarTema()
    {
        KSharedConfig::Ptr g = KSharedConfig::openConfig(QStringLiteral("kdeglobals"));
        g->reparseConfiguration();
        const bool escuro = KConfigGroup(g, QStringLiteral("General")).readEntry("ColorScheme") == QLatin1String("AthenaEscuro");
        const QString icones = KConfigGroup(g, QStringLiteral("Icons")).readEntry("Theme", QStringLiteral("Athena"));
        const bool plano = icones.startsWith(QLatin1String("AthenaPlano"));
        const QString novosIcones = plano ? (escuro ? QStringLiteral("AthenaPlano") : QStringLiteral("AthenaPlanoEscuro"))
                                          : (escuro ? QStringLiteral("Athena") : QStringLiteral("AthenaEscuro"));
        QProcess::startDetached(QStringLiteral("plasma-apply-colorscheme"), {escuro ? QStringLiteral("AthenaClaro") : QStringLiteral("AthenaEscuro")});
        QProcess::startDetached(QStringLiteral("/usr/lib/x86_64-linux-gnu/libexec/plasma-changeicons"), {novosIcones});
    }

    // Luz noturna do KWin ligada/desligada na hora (modo constante; horários ficam nas Configurações)
    Q_INVOKABLE void luzNoturna(bool ligar)
    {
        KSharedConfig::Ptr k = KSharedConfig::openConfig(QStringLiteral("kwinrc"));
        KConfigGroup g(k, QStringLiteral("NightColor"));
        g.writeEntry("Active", ligar);
        if (ligar && !g.hasKey("Mode")) g.writeEntry("Mode", QStringLiteral("Constant"));
        k->sync();
        QDBusConnection::sessionBus().call(QDBusMessage::createMethodCall(QStringLiteral("org.kde.KWin"), QStringLiteral("/KWin"),
                                                                          QStringLiteral("org.kde.KWin"), QStringLiteral("reconfigure")), QDBus::NoBlock);
    }

Q_SIGNALS:
    void modelChanged();
    void currentIndexChanged();
    void buttonGridChanged();
    void folgaMenuChanged();
    void requestActivateIndex(int index);

protected:
    bool eventFilter(QObject *obj, QEvent *ev) override
    {
        auto *menu = qobject_cast<QMenu *>(obj);
        if (!menu) return false;
        if (ev->type() == QEvent::KeyPress) {
            auto *e = static_cast<QKeyEvent *>(ev);
            if (e->key() == Qt::Key_Left) {
                Q_EMIT requestActivateIndex(m_atual - 1);
                return true;
            }
            if (e->key() == Qt::Key_Right) {
                if (menu->activeAction() && menu->activeAction()->menu()) return false;
                Q_EMIT requestActivateIndex(m_atual + 1);
                return true;
            }
        } else if (ev->type() == QEvent::MouseMove && m_grade && m_grade->window()) {
            auto *e = static_cast<QMouseEvent *>(ev);
            const QPointF local = m_grade->mapFromScene(m_grade->window()->mapFromGlobal(e->globalPosition()));
            if (QQuickItem *item = m_grade->childAt(local.x(), local.y())) {
                bool ok = false;
                const int i = item->property("buttonIndex").toInt(&ok);
                if (ok) Q_EMIT requestActivateIndex(i);
            }
        }
        return false;
    }

private:
    void fechou() { definirAtual(-1); }
    void definirAtual(int i)
    {
        if (m_atual != i) {
            m_atual = i;
            Q_EMIT currentIndexChanged();
        }
    }
    static void registrar(bool sim)
    {
        static int refs = 0;
        const QString servico = QStringLiteral("org.kde.kappmenuview");
        auto *bus = QDBusConnection::sessionBus().interface();
        if (sim && ++refs == 1) bus->registerService(servico, QDBusConnectionInterface::QueueService, QDBusConnectionInterface::DontAllowReplacement);
        if (!sim && --refs == 0) bus->unregisterService(servico);
    }

    QPointer<QAbstractItemModel> m_model;
    QPointer<QQuickItem> m_grade;
    QPointer<QMenu> m_menu;
    int m_atual = -1;
    int m_folga = 4;
    UsoCameraMic *m_uso = nullptr;
};

K_PLUGIN_CLASS(Barra)

#include "barra.moc"
