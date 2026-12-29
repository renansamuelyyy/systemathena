#pragma once
// Um menu só no sistema: os menus da barra de cima (os de cada app) e os da doca são QMenu, desenhados pelo Breeze (cantos quase
// retos e caixinha de marcar do KDE). Aqui eles ganham a mesma caixa do menu da área de trabalho: cantos 14, itens de 30 px,
// o item escolhido na cor de destaque e um sinal de certo no lugar da caixinha. O item cuja ação se chama "desenho:nome" ganha
// o traço /usr/share/athena/menus/acoes/nome.svg, na cor do texto e branco quando escolhido, como no menu da área de trabalho.
#include <KAcceleratorManager>
#include <KConfigGroup>
#include <KSharedConfig>
#include <KWindowEffects>
#include <QApplication>
#include <QEvent>
#include <QRegularExpression>
#include <QStyle>
#include <QMenu>
#include <QIcon>
#include <QPainter>
#include <QPainterPath>
#include <QPalette>
#include <QWindow>

class EstiloMenus : public QObject
{
public:
    // um por programa: a barra e a doca moram no mesmo
    static void ligar() { if (!qApp || qApp->property("_athena_menus").toBool()) return; qApp->setProperty("_athena_menus", true); qApp->installEventFilter(new EstiloMenus(qApp)); }
protected:
    explicit EstiloMenus(QObject *pai) : QObject(pai) {}
    bool eventFilter(QObject *o, QEvent *e) override
    {
        if (e->type() != QEvent::Polish && e->type() != QEvent::Show && e->type() != QEvent::Resize) return false;
        auto *m = qobject_cast<QMenu *>(o); if (!m) return false;
        if (e->type() == QEvent::Polish) { KAcceleratorManager::setNoAccel(m); vestir(m); return false; }
        if (e->type() == QEvent::Show && m->style()->styleHint(QStyle::SH_UnderlineShortcut, nullptr, m)) semSublinhado(m);
        if (e->type() == QEvent::Show) vestir(m);
        if (m->isVisible() || e->type() == QEvent::Show) if (QWindow *w = m->windowHandle()) { QPainterPath p; p.addRoundedRect(QRectF(m->rect()).adjusted(1, 1, -1, -1), 14, 14); KWindowEffects::enableBlurBehind(w, true, QRegion(p.toFillPolygon().toPolygon())); }
        return false;
    }
private:
    // o KDE sublinha uma letra de cada item (atalho com Alt): num menu aberto pelo mouse é só sujeira
    static void semSublinhado(QMenu *m) { static const QRegularExpression um(QStringLiteral("&(?!&)")); for (QAction *a : m->actions()) if (QString t = a->text(); t.contains(QLatin1Char('&')) && !t.contains(QLatin1String("&&"))) { t.remove(um); a->setText(t); } }
    static bool escuro() { return qApp->palette().color(QPalette::Window).lightnessF() < .5; }
    static QString destaque() { const auto c = KSharedConfig::openConfig(QStringLiteral("athenarc")); c->reparseConfiguration(); const QColor d(c->group(QStringLiteral("Aparencia")).readEntry("Destaque", QStringLiteral("#3478F6"))); return d.isValid() ? d.name() : QStringLiteral("#3478F6"); }
    static QString chave() { return destaque() + (escuro() ? QLatin1Char('e') : QLatin1Char('c')); }
    static bool comDesenho(const QMenu *m) { for (const QAction *a : m->actions()) if (a->isVisible() && a->objectName().startsWith(QLatin1String("desenho:"))) return true; return false; }
    static QPixmap tracado(const QString &nome, const QColor &cor)
    {
        QPixmap p = QIcon(QStringLiteral("/usr/share/athena/menus/acoes/%1.svg").arg(nome)).pixmap(QSize(32, 32)); if (p.isNull()) return {};
        p.setDevicePixelRatio(1); QPainter t(&p); t.setCompositionMode(QPainter::CompositionMode_SourceIn); t.fillRect(p.rect(), cor); t.end(); p.setDevicePixelRatio(p.width() / 16.0); return p;
    }
    static void vestir(QMenu *m)
    {
        const bool e = escuro(), d = comDesenho(m); const QString q = chave() + (d ? QLatin1Char('d') : QLatin1Char('-')), cor = chave();
        if (d) for (QAction *a : m->actions()) {       // sempre: o mesmo menu pode voltar com itens novos
            if (a->property("_athena_cor").toString() == cor) continue; a->setProperty("_athena_cor", cor);
            if (a->objectName().startsWith(QLatin1String("desenho:"))) {
                const QString n = a->objectName().mid(8); const QColor tx = e ? QColor(242, 244, 248) : QColor(28, 31, 38); QColor fraco = tx; fraco.setAlphaF(.45f);
                QIcon ic; ic.addPixmap(tracado(n, tx), QIcon::Normal); ic.addPixmap(tracado(n, fraco), QIcon::Disabled); for (auto modo : {QIcon::Active, QIcon::Selected}) ic.addPixmap(tracado(n, Qt::white), modo);
                a->setIcon(ic); a->setIconVisibleInMenu(true);
            } else if (!a->isSeparator() && !a->isCheckable() && a->icon().isNull()) { QPixmap v(16, 16); v.fill(Qt::transparent); a->setIcon(QIcon(v)); a->setIconVisibleInMenu(true); }     // o texto de todos na mesma linha
        }
        if (m->property("_athena_folha").toString() == q) return; m->setProperty("_athena_folha", q);
        m->setAttribute(Qt::WA_TranslucentBackground);
        m->setStyleSheet(QStringLiteral(
            "QMenu { background: %1; border: 1px solid %2; border-radius: 14px; padding: 6px; font: 500 13px 'Inter'; color: %3; }"
            "QMenu::item { min-height: 18px; padding: 6px 14px 6px 12px; border-radius: 8px; background: transparent; color: %3; }"
            "QMenu::item:selected { background: %4; color: #FFFFFF; }"
            "QMenu::item:disabled { background: transparent; color: %5; }"
            "QMenu::separator { height: 1px; margin: 5px 10px; background: %6; }"
            "QMenu::indicator { width: 15px; height: 15px; left: 9px; }"
            "QMenu::indicator:checked { image: url(/usr/share/athena/menus/certo-%7.svg); }"
            "QMenu::indicator:checked:selected { image: url(/usr/share/athena/menus/certo-escuro.svg); }"
            "QMenu::indicator:unchecked { image: none; }"
            "QMenu::right-arrow { image: url(/usr/share/athena/menus/seta-%7.svg); width: 13px; height: 13px; right: 8px; }"
            "QMenu::right-arrow:selected { image: url(/usr/share/athena/menus/seta-escuro.svg); }")
            .arg(e ? QStringLiteral("rgba(38,40,50,235)") : QStringLiteral("rgba(248,248,251,238)"), e ? QStringLiteral("rgba(255,255,255,26)") : QStringLiteral("rgba(0,0,0,26)"), e ? QStringLiteral("#F2F4F8") : QStringLiteral("#1C1F26"), destaque(),
                 e ? QStringLiteral("rgba(242,244,248,110)") : QStringLiteral("rgba(28,31,38,115)"), e ? QStringLiteral("rgba(255,255,255,26)") : QStringLiteral("rgba(28,31,38,26)"), e ? QStringLiteral("escuro") : QStringLiteral("claro"))
            + (d ? QStringLiteral("QMenu { icon-size: 16px; } QMenu::icon { left: 10px; } QMenu::item { padding-left: 17px; } QMenu::indicator { left: 11px; }") : QString()));
    }
};
