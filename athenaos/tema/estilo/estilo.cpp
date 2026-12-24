#include "estilo.h"
#include <QAbstractItemView>
#include <QApplication>
#include <QComboBox>
#include <QFrame>
#include <QLineEdit>
#include <QListView>
#include <QTreeView>
#include <QMainWindow>
#include <QMenu>
#include <QPainter>
#include <QPainterPath>
#include <QPushButton>
#include <QScrollBar>
#include <QStyleFactory>
#include <QStyleOption>
#include <QTabBar>
#include <QTabWidget>
#include <QPaintEvent>
#include <QToolBar>
#include <QToolButton>
#include <QTimer>
#include <cstdio>
#include <malloc.h>

namespace
{
// medidas do desenho (px)
constexpr int ALT_BOTAO = 26, RAIO_BOTAO = 7, ALT_CAMPO = 30, RAIO_CAMPO = 8, ALT_FERRAMENTA = 28, ALT_ABA = 34;
constexpr int INDICADOR = 16, RAIO_MENU = 12, RAIO_CARTAO = 10, BORDA_CARTAO = 3,
              // abas de documento (Terminal…): trilho cinza de lado a lado, abas de até 260 px, linha fina embaixo
              MARGEM_ABAS = 12, FOLGA_ABAS = 3, TRILHO_ABAS = 34, ALT_ABAS_DOC = 44, LARG_ABA = 260, ALT_ITEM_MENU = 30, ALT_ROLAGEM = 12;

bool escuro(const QPalette &p) { return p.color(QPalette::Window).lightness() < 128; }
QColor tinta(const QPalette &p, qreal claro, qreal esc) { return escuro(p) ? QColor(255, 255, 255, int(esc * 255)) : QColor(0, 0, 0, int(claro * 255)); }
QColor seg(const QPalette &p) { return tinta(p, .05, .08); }
QColor segPassar(const QPalette &p) { return tinta(p, .08, .12); }
QColor segApertar(const QPalette &p) { return tinta(p, .11, .16); }
QColor desligado(const QPalette &p) { return tinta(p, .14, .18); }
QColor contorno(const QPalette &p) { return tinta(p, .04, .04); }
QColor linha(const QPalette &p) { return escuro(p) ? QColor(255, 255, 255, 15) : QColor(28, 31, 38, 15); }
QColor destaque(const QPalette &p) { return p.color(QPalette::Highlight); }
QColor texto(const QPalette &p, qreal a = 1)
{
    QColor c = p.color(QPalette::WindowText);
    c.setAlphaF(a);
    return c;
}
QColor segAtivo(const QPalette &p) { return escuro(p) ? QColor(0x5B, 0x5E, 0x69) : QColor(Qt::white); }

void pintar(QPainter *p, const QRectF &r, qreal raio, const QColor &fundo, const QColor &borda = Qt::transparent, qreal largura = 1)
{
    p->save();
    p->setRenderHint(QPainter::Antialiasing);
    p->setPen(borda.alpha() ? QPen(borda, largura) : Qt::NoPen);
    p->setBrush(fundo);
    const qreal m = borda.alpha() ? largura / 2 : 0;
    p->drawRoundedRect(r.adjusted(m, m, -m, -m), raio, raio);
    p->restore();
}
void anelDeFoco(QPainter *p, const QRectF &r, qreal raio, const QPalette &pal)
{
    QColor c = destaque(pal);
    c.setAlphaF(.6);
    p->save();
    p->setRenderHint(QPainter::Antialiasing);
    p->setPen(QPen(c, 2));
    p->setBrush(Qt::NoBrush);
    p->drawRoundedRect(r.adjusted(1, 1, -1, -1), raio - 1, raio - 1);
    p->restore();
}
// seta "chevron" fina para baixo (listas de escolha e menus)
void chevron(QPainter *p, const QRectF &r, const QColor &cor, qreal tam = 14)
{
    const QPointF c = r.center();
    const qreal k = tam * .2;
    p->save();
    p->setRenderHint(QPainter::Antialiasing);
    p->setPen(QPen(cor, 1.6, Qt::SolidLine, Qt::RoundCap, Qt::RoundJoin));
    p->setBrush(Qt::NoBrush);
    p->drawPolyline(QPolygonF{QPointF(c.x() - k * 1.4, c.y() - k * .6), QPointF(c.x(), c.y() + k * .8), QPointF(c.x() + k * 1.4, c.y() - k * .6)});
    p->restore();
}
void marca(QPainter *p, const QRectF &r, const QColor &cor)
{
    p->save();
    p->setRenderHint(QPainter::Antialiasing);
    p->setPen(QPen(cor, 1.9, Qt::SolidLine, Qt::RoundCap, Qt::RoundJoin));
    p->setBrush(Qt::NoBrush);
    const qreal s = r.width() / 20.0;
    p->drawPolyline(QPolygonF{r.topLeft() + QPointF(5.5 * s, 10.4 * s), r.topLeft() + QPointF(8.5 * s, 13.4 * s), r.topLeft() + QPointF(14.5 * s, 6.8 * s)});
    p->restore();
}
// abas com botão de fechar, em cima: abas de documento (as do Terminal, por exemplo); as outras são escolhas (segmentos)
bool abasDeDocumento(const QWidget *w)
{
    const auto *t = qobject_cast<const QTabBar *>(w);
    return t && t->tabsClosable() && (t->shape() == QTabBar::RoundedNorth || t->shape() == QTabBar::TriangularNorth);
}
bool primeiraAba(const QStyleOptionTab *t) { return t->position == QStyleOptionTab::Beginning || t->position == QStyleOptionTab::OnlyOneTab; }
bool ultimaAba(const QStyleOptionTab *t) { return t->position == QStyleOptionTab::End || t->position == QStyleOptionTab::OnlyOneTab; }
// a pílula de uma aba de documento dentro do retângulo da aba
QRect pilulaDaAba(const QStyleOptionTab *t)
{
    const QRect r = t->rect;
    const int x = r.left() + (primeiraAba(t) ? MARGEM_ABAS + FOLGA_ABAS : 0);
    const int fim = r.right() - (ultimaAba(t) ? MARGEM_ABAS + FOLGA_ABAS : FOLGA_ABAS);
    return QRect(x, r.top() + FOLGA_ABAS, std::max(0, fim - x + 1), TRILHO_ABAS - 2 * FOLGA_ABAS);
}
QRectF centrado(const QRect &r, qreal w, qreal h) { return QRectF(r.x() + (r.width() - w) / 2.0, r.y() + (r.height() - h) / 2.0, w, h); }
}

Estilo::Estilo() : QProxyStyle(QStyleFactory::create(QStringLiteral("Breeze")))
{
    // o estilo entra em todo programa de janela do KDE (também nos serviços de fundo): o que serviu só para abrir volta para o sistema
    static const bool umaVez = [] { if (qApp) QTimer::singleShot(12000, qApp, [] { malloc_trim(0); }); return true; }();
    Q_UNUSED(umaVez)
}

QStyle *EstiloPlugin::create(const QString &chave)
{
    return chave.compare(QStringLiteral("athena"), Qt::CaseInsensitive) == 0 ? new Estilo : nullptr;
}

void Estilo::polish(QWidget *w)
{
    QProxyStyle::polish(w);
    if (qobject_cast<QPushButton *>(w) || qobject_cast<QComboBox *>(w) || qobject_cast<QToolButton *>(w) || qobject_cast<QTabBar *>(w)
        || qobject_cast<QScrollBar *>(w) || qobject_cast<QAbstractSlider *>(w))
        w->setAttribute(Qt::WA_Hover);
    if (auto *t = qobject_cast<QTabBar *>(w)) {
        t->setDrawBase(false);
        t->installEventFilter(this);
    }
    if (qobject_cast<QTabWidget *>(w)) w->installEventFilter(this);
    // diagnóstico (só com ATHENA_ESTILO_DIAG): quais botões ficam nos cantos das abas
    if (qEnvironmentVariableIsSet("ATHENA_ESTILO_DIAG"))
        if (auto *b = qobject_cast<QToolButton *>(w); b && w->parentWidget() && (w->parentWidget()->inherits("QTabWidget") || w->parentWidget()->inherits("QTabBar")))
            QTimer::singleShot(2000, b, [b] {
                fprintf(stderr, "ATHENA_ESTILO_CANTO classe=%s nome=%s dica=%s icone=%s visivel=%d pai=%s\n", b->metaObject()->className(),
                        qPrintable(b->objectName()), qPrintable(b->toolTip()), qPrintable(b->icon().name()), int(b->isVisible()),
                        b->parentWidget()->metaObject()->className());
            });
    // menus e dicas têm cantos arredondados: o fundo da janela precisa ser transparente fora da curva
    if (qobject_cast<QMenu *>(w) || w->inherits("QTipLabel") || w->inherits("QComboBoxPrivateContainer")) {
        w->setAttribute(Qt::WA_TranslucentBackground);
        w->setAttribute(Qt::WA_NoSystemBackground);
    }
}

// trilho das abas de documento: pintado no fundo, de lado a lado (a barra de abas pode ser mais estreita que a janela)
bool Estilo::eventFilter(QObject *o, QEvent *e)
{
    if (e->type() != QEvent::Paint) return QProxyStyle::eventFilter(o, e);
    auto *w = static_cast<QWidget *>(o);
    const QTabBar *barra = nullptr;
    QRect area;
    if (qobject_cast<QTabWidget *>(w)) {
        barra = w->findChild<QTabBar *>(QString(), Qt::FindDirectChildrenOnly);
        if (barra && barra->isVisible()) area = QRect(0, barra->y(), w->width(), barra->height());
    } else if (auto *t = qobject_cast<QTabBar *>(w); t && !qobject_cast<QTabWidget *>(t->parentWidget())) {
        barra = t;
        area = t->rect();
    }
    if (barra && abasDeDocumento(barra) && area.height() >= ALT_ABAS_DOC - 1) {
        QPainter p(w);
        const QPalette &pal = barra->palette();
        pintar(&p, QRectF(area.left() + MARGEM_ABAS, area.top(), area.width() - 2 * MARGEM_ABAS, TRILHO_ABAS), 9, seg(pal));
        p.fillRect(QRect(area.left(), area.bottom(), area.width(), 1), linha(pal));
    }
    return false;
}

void Estilo::unpolish(QWidget *w)
{
    w->removeEventFilter(this);
    if (qobject_cast<QMenu *>(w) || w->inherits("QTipLabel") || w->inherits("QComboBoxPrivateContainer")) {
        w->setAttribute(Qt::WA_TranslucentBackground, false);
        w->setAttribute(Qt::WA_NoSystemBackground, false);
    }
    QProxyStyle::unpolish(w);
}

void Estilo::drawPrimitive(PrimitiveElement e, const QStyleOption *o, QPainter *p, const QWidget *w) const
{
    const QPalette &pal = o->palette;
    const bool ativo = o->state & State_Enabled;
    const bool passar = ativo && (o->state & State_MouseOver);
    switch (e) {
    case PE_PanelButtonCommand: {
        const auto *b = qstyleoption_cast<const QStyleOptionButton *>(o);
        const bool padrao = b && (b->features & QStyleOptionButton::DefaultButton) && ativo;
        const bool plano = b && (b->features & QStyleOptionButton::Flat);
        const bool apertado = o->state & (State_Sunken | State_On);
        const QRectF r = centrado(o->rect, o->rect.width(), std::min(o->rect.height(), std::max(ALT_BOTAO, o->rect.height())));
        QColor fundo;
        if (padrao) fundo = apertado ? destaque(pal).darker(112) : passar ? destaque(pal).lighter(108) : destaque(pal);
        else if (plano) fundo = apertado ? segApertar(pal) : passar ? segPassar(pal) : Qt::transparent;
        else fundo = apertado ? segApertar(pal) : passar ? segPassar(pal) : seg(pal);
        pintar(p, r, RAIO_BOTAO, fundo);
        if ((o->state & State_HasFocus) && (o->state & State_KeyboardFocusChange)) anelDeFoco(p, r.adjusted(-2, -2, 2, 2), RAIO_BOTAO + 2, pal);
        return;
    }
    case PE_FrameDefaultButton:
    case PE_FrameButtonBevel:
    case PE_FrameLineEdit:
    case PE_FrameMenu:
    case PE_FrameTabBarBase:
    case PE_IndicatorToolBarSeparator:
        return;
    case PE_FrameFocusRect:
        if (qobject_cast<const QAbstractItemView *>(w)) QProxyStyle::drawPrimitive(e, o, p, w);
        return;
    case PE_PanelLineEdit: {
        const auto *f = qstyleoption_cast<const QStyleOptionFrame *>(o);
        if (!f || f->lineWidth <= 0) return;   // campo sem moldura (dentro de lista de escolha, de tabela…)
        const QRectF r(o->rect);
        pintar(p, r, RAIO_CAMPO, seg(pal));
        if (ativo && (o->state & State_HasFocus)) anelDeFoco(p, r, RAIO_CAMPO, pal);
        return;
    }
    case PE_PanelButtonTool: {
        const bool apertado = o->state & (State_Sunken | State_On);
        const bool elevado = o->state & State_AutoRaise;
        QColor fundo = apertado ? segApertar(pal) : passar ? segPassar(pal) : (elevado ? QColor(Qt::transparent) : seg(pal));
        if (fundo.alpha()) pintar(p, centrado(o->rect, o->rect.width(), std::min(o->rect.height(), ALT_FERRAMENTA)), RAIO_BOTAO, fundo);
        return;
    }
    case PE_IndicatorCheckBox:
    case PE_IndicatorItemViewItemCheck: {
        const QRectF r = centrado(o->rect, INDICADOR, INDICADOR);
        const bool marcado = o->state & State_On, meio = o->state & State_NoChange;
        if (marcado || meio) {
            QColor c = destaque(pal);
            if (!ativo) c.setAlphaF(.45);
            pintar(p, r, 5, c);
            if (marcado) marca(p, r.adjusted(-.5, -.5, .5, .5), Qt::white);
            else {
                p->save();
                p->setRenderHint(QPainter::Antialiasing);
                p->setPen(QPen(Qt::white, 1.9, Qt::SolidLine, Qt::RoundCap));
                p->drawLine(QPointF(r.left() + 4.5, r.center().y()), QPointF(r.right() - 4.5, r.center().y()));
                p->restore();
            }
        } else pintar(p, r, 5, pal.color(QPalette::Base), passar ? texto(pal, .32) : desligado(pal), 1.5);
        return;
    }
    case PE_IndicatorRadioButton: {
        const QRectF r = centrado(o->rect, INDICADOR, INDICADOR);
        if (o->state & State_On) {
            QColor c = destaque(pal);
            if (!ativo) c.setAlphaF(.45);
            pintar(p, r, INDICADOR / 2.0, c);
            pintar(p, centrado(r.toRect(), 6, 6), 3, Qt::white);
        } else pintar(p, r, INDICADOR / 2.0, pal.color(QPalette::Base), passar ? texto(pal, .32) : desligado(pal), 1.5);
        return;
    }
    case PE_PanelMenu: {
        const QColor fundo = escuro(pal) ? QColor(44, 46, 56, 250) : QColor(252, 252, 254, 250);
        pintar(p, o->rect, RAIO_MENU, fundo, escuro(pal) ? QColor(255, 255, 255, 18) : QColor(0, 0, 0, 22));
        return;
    }
    case PE_PanelTipLabel:
        pintar(p, o->rect, 6, pal.color(QPalette::ToolTipBase));
        return;
    case PE_IndicatorTabClose: {
        const QRectF r = centrado(o->rect, 16, 16);
        if (passar) pintar(p, r, 8, segPassar(pal));
        p->save();
        p->setRenderHint(QPainter::Antialiasing);
        p->setPen(QPen(texto(pal, passar ? .7 : .42), 1.4, Qt::SolidLine, Qt::RoundCap));
        const qreal k = 3.2;
        p->drawLine(r.center() + QPointF(-k, -k), r.center() + QPointF(k, k));
        p->drawLine(r.center() + QPointF(k, -k), r.center() + QPointF(-k, k));
        p->restore();
        return;
    }
    case PE_PanelItemViewItem: {
        // seleção cinza neutra (sem cor de destaque), como a lista do desenho; passar o mouse é um cinza mais leve
        const auto *v = qstyleoption_cast<const QStyleOptionViewItem *>(o);
        const bool sel = o->state & State_Selected;
        if (!sel && !passar) {
            if (v && v->backgroundBrush.style() != Qt::NoBrush) p->fillRect(o->rect, v->backgroundBrush);
            return;
        }
        QColor c = sel ? tinta(pal, .07, .12) : tinta(pal, .035, .06);
        const bool lista = qobject_cast<const QListView *>(w) && static_cast<const QListView *>(w)->viewMode() == QListView::IconMode;
        if (lista) pintar(p, QRectF(o->rect).adjusted(2, 2, -2, -2), RAIO_BOTAO, c);
        else p->fillRect(o->rect, c);
        return;
    }
    case PE_Frame: {
        // moldura de listas, tabelas e áreas com rolagem: cartão arredondado com contorno fino
        if (!w || !w->inherits("QAbstractScrollArea")) break;
        const auto *f = qstyleoption_cast<const QStyleOptionFrame *>(o);
        if (f && f->lineWidth <= 0) return;
        pintar(p, o->rect, RAIO_CARTAO, pal.color(QPalette::Base), escuro(pal) ? QColor(255, 255, 255, 20) : QColor(0, 0, 0, 22));
        return;
    }
    case PE_PanelToolBar:
        p->fillRect(o->rect, pal.color(QPalette::Window));
        return;
    default:
        break;
    }
    QProxyStyle::drawPrimitive(e, o, p, w);
}

void Estilo::drawControl(ControlElement e, const QStyleOption *o, QPainter *p, const QWidget *w) const
{
    const QPalette &pal = o->palette;
    switch (e) {
    case CE_PushButtonBevel: {
        proxy()->drawPrimitive(PE_PanelButtonCommand, o, p, w);
        const auto *b = qstyleoption_cast<const QStyleOptionButton *>(o);
        if (b && (b->features & QStyleOptionButton::HasMenu))
            chevron(p, QRectF(o->rect.right() - 22, o->rect.top(), 16, o->rect.height()), (b->features & QStyleOptionButton::DefaultButton) ? QColor(Qt::white) : texto(pal, .55), 12);
        return;
    }
    case CE_PushButtonLabel: {
        const auto *b = qstyleoption_cast<const QStyleOptionButton *>(o);
        if (!b) break;
        QStyleOptionButton c(*b);
        if (b->features & QStyleOptionButton::HasMenu) {   // a seta é nossa (no fundo); o texto fica no espaço que sobra
            c.features &= ~QStyleOptionButton::HasMenu;
            c.rect.setRight(c.rect.right() - 16);
        }
        if ((b->features & QStyleOptionButton::DefaultButton) && (o->state & State_Enabled))
            c.palette.setColor(QPalette::ButtonText, Qt::white);
        else c.palette.setColor(QPalette::ButtonText, texto(pal, (o->state & State_Enabled) ? 1 : .42));
        p->save();
        QFont f = p->font();
        f.setWeight(QFont::Medium);
        p->setFont(f);
        QProxyStyle::drawControl(e, &c, p, w);
        p->restore();
        return;
    }
    case CE_ToolButtonLabel: {
        p->save();
        QFont f = p->font();
        f.setWeight(QFont::Medium);
        p->setFont(f);
        QProxyStyle::drawControl(e, o, p, w);
        p->restore();
        return;
    }
    case CE_ToolBar: {
        // a faixa de cima é uma só: a barra de título e a de ferramentas na mesma cor, e uma linha fina embaixo
        p->fillRect(o->rect, pal.color(QPalette::Window));
        const auto *t = qstyleoption_cast<const QStyleOptionToolBar *>(o);
        bool abasLogoAbaixo = false;   // abas de documento logo embaixo: a linha fica embaixo delas, não aqui
        if (w && w->window()) {
            const int baixo = w->mapTo(w->window(), QPoint(0, w->height())).y();
            for (const QTabBar *tb : w->window()->findChildren<QTabBar *>())
                if (tb->isVisible() && abasDeDocumento(tb) && std::abs(tb->mapTo(w->window(), QPoint(0, 0)).y() - baixo) <= 3) {
                    abasLogoAbaixo = true;
                    break;
                }
        }
        if (t && t->toolBarArea == Qt::TopToolBarArea && !abasLogoAbaixo)
            p->fillRect(QRect(o->rect.left(), o->rect.bottom(), o->rect.width(), 1), linha(pal));
        return;
    }
    case CE_MenuItem: {
        const auto *m = qstyleoption_cast<const QStyleOptionMenuItem *>(o);
        if (!m) break;
        if (m->menuItemType == QStyleOptionMenuItem::Separator) {
            p->fillRect(QRect(o->rect.left() + 8, o->rect.center().y(), o->rect.width() - 16, 1), linha(pal));
            return;
        }
        QStyleOptionMenuItem c(*m);
        const bool escolhido = (o->state & State_Selected) && (o->state & State_Enabled);
        if (escolhido) {
            pintar(p, o->rect, RAIO_BOTAO, destaque(pal));
            for (auto papel : {QPalette::WindowText, QPalette::ButtonText, QPalette::Text, QPalette::HighlightedText})
                c.palette.setColor(papel, Qt::white);
        }
        c.state &= ~State_Selected;
        QProxyStyle::drawControl(e, &c, p, w);
        return;
    }
    case CE_TabBarTabShape: {
        const auto *t = qstyleoption_cast<const QStyleOptionTab *>(o);
        if (!t) break;
        if (abasDeDocumento(w)) {
            const QRect pl = pilulaDaAba(t);
            if (t->state & State_Selected) pintar(p, pl, RAIO_BOTAO, segAtivo(pal), contorno(pal));
            else if (o->state & State_MouseOver) pintar(p, pl, RAIO_BOTAO, segPassar(pal));
            return;
        }
        // trilho cinza contínuo por trás de todas as abas; a escolhida é a pílula branca (ou cinza no escuro)
        const QRect r = o->rect;
        p->save();
        p->setRenderHint(QPainter::Antialiasing);
        QPainterPath trilho;
        const bool primeira = t->position == QStyleOptionTab::Beginning || t->position == QStyleOptionTab::OnlyOneTab;
        const bool ultima = t->position == QStyleOptionTab::End || t->position == QStyleOptionTab::OnlyOneTab;
        const QRectF tr = QRectF(r).adjusted(0, 0, ultima ? 0 : 1, 0);
        trilho.addRoundedRect(tr, 9, 9);
        QPainterPath reto;
        if (!primeira) reto.addRect(QRectF(tr.left(), tr.top(), 10, tr.height()));
        if (!ultima) reto.addRect(QRectF(tr.right() - 10, tr.top(), 10, tr.height()));
        p->setPen(Qt::NoPen);
        p->setBrush(seg(pal));
        p->drawPath(trilho.united(reto));
        p->restore();
        const QRectF pilula = QRectF(r).adjusted(primeira ? 3 : 1.5, 3, ultima ? -3 : -1.5, -3);
        if (t->state & State_Selected) pintar(p, pilula, RAIO_BOTAO, segAtivo(pal), contorno(pal));
        else if (o->state & State_MouseOver) pintar(p, pilula, RAIO_BOTAO, segPassar(pal));
        return;
    }
    case CE_TabBarTabLabel: {
        const auto *t = qstyleoption_cast<const QStyleOptionTab *>(o);
        if (!t) break;
        QStyleOptionTab c(*t);
        const bool sel = o->state & State_Selected;
        c.palette.setColor(QPalette::WindowText, texto(pal, sel ? 1 : .55));
        c.palette.setColor(QPalette::ButtonText, texto(pal, sel ? 1 : .55));
        p->save();
        QFont f = p->font();
        f.setWeight(sel ? QFont::DemiBold : QFont::Medium);
        p->setFont(f);
        QProxyStyle::drawControl(e, &c, p, w);
        p->restore();
        return;
    }
    case CE_ItemViewItem: {
        const auto *v = qstyleoption_cast<const QStyleOptionViewItem *>(o);
        if (!v) break;
        QStyleOptionViewItem c(*v);
        c.palette.setColor(QPalette::HighlightedText, pal.color(QPalette::Text));
        QProxyStyle::drawControl(e, &c, p, w);
        return;
    }
    case CE_ShapedFrame: {
        // a moldura de listas e áreas com rolagem é o cartão do desenho (o Breeze às vezes não desenha nada)
        const auto *f = qstyleoption_cast<const QStyleOptionFrame *>(o);
        if (f && w && w->inherits("QAbstractScrollArea") && f->frameShape == QFrame::StyledPanel && f->lineWidth > 0) {
            pintar(p, o->rect, RAIO_CARTAO, pal.color(QPalette::Base), escuro(pal) ? QColor(255, 255, 255, 20) : QColor(0, 0, 0, 22));
            return;
        }
        break;
    }
    case CE_ProgressBarGroove:
        pintar(p, centrado(o->rect, o->rect.width(), 6), 3, desligado(pal));
        return;
    case CE_ProgressBarContents: {
        const auto *b = qstyleoption_cast<const QStyleOptionProgressBar *>(o);
        if (!b) break;
        const QRectF g = centrado(o->rect, o->rect.width(), 6);
        if (b->maximum == b->minimum) {   // sem tamanho conhecido: um pedaço andando
            pintar(p, QRectF(g.left() + g.width() * .3, g.top(), g.width() * .4, g.height()), 3, destaque(pal));
            return;
        }
        const qreal f = std::clamp(qreal(b->progress - b->minimum) / qreal(b->maximum - b->minimum), 0.0, 1.0);
        if (f > 0) pintar(p, QRectF(g.left(), g.top(), std::max(6.0, g.width() * f), g.height()), 3, destaque(pal));
        return;
    }
    default:
        break;
    }
    QProxyStyle::drawControl(e, o, p, w);
}

void Estilo::drawComplexControl(ComplexControl cc, const QStyleOptionComplex *o, QPainter *p, const QWidget *w) const
{
    const QPalette &pal = o->palette;
    const bool ativo = o->state & State_Enabled;
    const bool passar = ativo && (o->state & State_MouseOver);
    switch (cc) {
    case CC_ToolButton: {
        // botão com menu de segurar (Nova aba…): sem a setinha no canto, como no desenho
        const auto *b = qstyleoption_cast<const QStyleOptionToolButton *>(o);
        if (b && (b->features & QStyleOptionToolButton::HasMenu) && !(b->features & QStyleOptionToolButton::MenuButtonPopup)
            && b->features.testFlag(QStyleOptionToolButton::PopupDelay)) {
            QStyleOptionToolButton c(*b);
            c.features &= ~QStyleOptionToolButton::HasMenu;
            QProxyStyle::drawComplexControl(cc, &c, p, w);
            return;
        }
        break;
    }
    case CC_ComboBox: {
        const auto *c = qstyleoption_cast<const QStyleOptionComboBox *>(o);
        if (!c) break;
        const QRectF r(o->rect);
        if (c->editable) {
            pintar(p, r, RAIO_CAMPO, seg(pal));
            if (o->state & State_HasFocus) anelDeFoco(p, r, RAIO_CAMPO, pal);
        } else if (c->frame) {
            const bool aberto = o->state & State_On;
            pintar(p, r, RAIO_BOTAO, aberto ? segApertar(pal) : passar ? segPassar(pal) : seg(pal));
            if ((o->state & State_HasFocus) && (o->state & State_KeyboardFocusChange)) anelDeFoco(p, r.adjusted(-2, -2, 2, 2), RAIO_BOTAO + 2, pal);
        }
        chevron(p, subControlRect(cc, o, SC_ComboBoxArrow, w), texto(pal, ativo ? .55 : .3));
        return;
    }
    case CC_Slider: {
        const auto *s = qstyleoption_cast<const QStyleOptionSlider *>(o);
        if (!s) break;
        const QRect alca = subControlRect(cc, o, SC_SliderHandle, w);
        const QRect trilho = subControlRect(cc, o, SC_SliderGroove, w);
        const bool horizontal = s->orientation == Qt::Horizontal;
        QRectF g = horizontal ? QRectF(trilho.left(), trilho.center().y() - 1.5, trilho.width(), 4) : QRectF(trilho.center().x() - 1.5, trilho.top(), 4, trilho.height());
        pintar(p, g, 2, desligado(pal));
        QRectF cheio = horizontal ? QRectF(g.left(), g.top(), alca.center().x() - g.left(), 4)
                                  : QRectF(g.left(), alca.center().y(), 4, g.bottom() - alca.center().y());
        if (s->upsideDown) cheio = horizontal ? QRectF(alca.center().x(), g.top(), g.right() - alca.center().x(), 4) : QRectF(g.left(), g.top(), 4, alca.center().y() - g.top());
        QColor c = destaque(pal);
        if (!ativo) c.setAlphaF(.45);
        pintar(p, cheio, 2, c);
        // a bolinha: branca, com sombra leve e contorno de meio pixel
        const QRectF b = centrado(alca, 20, 20);
        p->save();
        p->setRenderHint(QPainter::Antialiasing);
        p->setPen(Qt::NoPen);
        p->setBrush(QColor(0, 0, 0, 40));
        p->drawEllipse(b.translated(0, 1).adjusted(-.5, -.5, .5, .5));
        p->setBrush(Qt::white);
        p->setPen(QPen(QColor(0, 0, 0, passar ? 45 : 30), .8));
        p->drawEllipse(b.adjusted(.4, .4, -.4, -.4));
        p->restore();
        return;
    }
    case CC_ScrollBar: {
        const auto *s = qstyleoption_cast<const QStyleOptionSlider *>(o);
        if (!s) break;
        const QRect al = subControlRect(cc, o, SC_ScrollBarSlider, w);
        if (!al.isValid() || s->minimum == s->maximum) return;
        const bool vertical = s->orientation == Qt::Vertical;
        const qreal grossura = passar || (o->state & State_Sunken) ? 8 : 6;
        const QRectF r = vertical ? QRectF(al.center().x() - grossura / 2 + .5, al.top() + 2, grossura, al.height() - 4)
                                  : QRectF(al.left() + 2, al.center().y() - grossura / 2 + .5, al.width() - 4, grossura);
        pintar(p, r, grossura / 2, texto(pal, passar ? .55 : .42));
        return;
    }
    default:
        break;
    }
    QProxyStyle::drawComplexControl(cc, o, p, w);
}

QRect Estilo::subControlRect(ComplexControl cc, const QStyleOptionComplex *o, SubControl sc, const QWidget *w) const
{
    if (cc == CC_ComboBox) {
        const QRect r = o->rect;
        switch (sc) {
        case SC_ComboBoxArrow: return QRect(r.right() - 26, r.top(), 22, r.height());
        case SC_ComboBoxEditField: return QRect(r.left() + 10, r.top() + 1, r.width() - 10 - 28, r.height() - 2);
        case SC_ComboBoxFrame: return r;
        default: break;
        }
    }
    if (cc == CC_ScrollBar) {
        // sem setas: o trilho é a barra inteira
        const auto *s = qstyleoption_cast<const QStyleOptionSlider *>(o);
        if (s && (sc == SC_ScrollBarAddLine || sc == SC_ScrollBarSubLine)) return QRect();
        if (s && sc == SC_ScrollBarGroove) return o->rect;
        if (s && sc == SC_ScrollBarSlider) {
            const bool v = s->orientation == Qt::Vertical;
            const int total = v ? o->rect.height() : o->rect.width();
            const qint64 faixa = qint64(s->maximum) - s->minimum;
            const int tam = faixa <= 0 ? total : std::max(pixelMetric(PM_ScrollBarSliderMin, o, w), int(qint64(total) * s->pageStep / (faixa + s->pageStep)));
            const int pos = sliderPositionFromValue(s->minimum, s->maximum, s->sliderPosition, total - tam, s->upsideDown);
            return v ? QRect(o->rect.left(), o->rect.top() + pos, o->rect.width(), tam) : QRect(o->rect.left() + pos, o->rect.top(), tam, o->rect.height());
        }
        if (s && (sc == SC_ScrollBarAddPage || sc == SC_ScrollBarSubPage)) {
            const QRect al = subControlRect(cc, o, SC_ScrollBarSlider, w);
            const bool v = s->orientation == Qt::Vertical;
            if (sc == SC_ScrollBarSubPage) return v ? QRect(o->rect.left(), o->rect.top(), o->rect.width(), al.top() - o->rect.top()) : QRect(o->rect.left(), o->rect.top(), al.left() - o->rect.left(), o->rect.height());
            return v ? QRect(o->rect.left(), al.bottom() + 1, o->rect.width(), o->rect.bottom() - al.bottom()) : QRect(al.right() + 1, o->rect.top(), o->rect.right() - al.right(), o->rect.height());
        }
    }
    return QProxyStyle::subControlRect(cc, o, sc, w);
}

QRect Estilo::subElementRect(SubElement e, const QStyleOption *o, const QWidget *w) const
{
    if ((e == SE_TabBarTabText || e == SE_TabBarTabRightButton || e == SE_TabBarTabLeftButton) && abasDeDocumento(w)) {
        if (const auto *t = qstyleoption_cast<const QStyleOptionTab *>(o)) {
            const QRect pl = pilulaDaAba(t);
            if (e == SE_TabBarTabText) return pl.adjusted(28, 0, -28, 0);   // centrado, com espaço igual dos dois lados para o x
            const QSize tam = e == SE_TabBarTabRightButton ? t->rightButtonSize : t->leftButtonSize;
            if (tam.isEmpty()) return QRect();
            const int y = pl.top() + (pl.height() - tam.height()) / 2;
            return e == SE_TabBarTabRightButton ? QRect(pl.right() - 6 - tam.width(), y, tam.width(), tam.height())
                                                : QRect(pl.left() + 6, y, tam.width(), tam.height());
        }
    }
    if (e == SE_LineEditContents) {
        const auto *f = qstyleoption_cast<const QStyleOptionFrame *>(o);
        if (f && f->lineWidth > 0) return o->rect.adjusted(10, 0, -10, 0);
        return o->rect;
    }
    return QProxyStyle::subElementRect(e, o, w);
}

QSize Estilo::sizeFromContents(ContentsType t, const QStyleOption *o, const QSize &s, const QWidget *w) const
{
    switch (t) {
    case CT_PushButton: {
        const auto *b = qstyleoption_cast<const QStyleOptionButton *>(o);
        const int extra = b && (b->features & QStyleOptionButton::HasMenu) ? 20 : 0;
        return QSize(std::max(s.width() + 24 + extra, 64), std::max(ALT_BOTAO, s.height() + 8));
    }
    case CT_LineEdit:
        return QSize(s.width() + 20, std::max(ALT_CAMPO, s.height() + 10));
    case CT_ComboBox: {
        const auto *c = qstyleoption_cast<const QStyleOptionComboBox *>(o);
        const bool editavel = c && c->editable;
        return QSize(s.width() + 10 + 32, std::max(editavel ? ALT_CAMPO : ALT_BOTAO, s.height() + 8));
    }
    case CT_ToolButton: {
        const auto *b = qstyleoption_cast<const QStyleOptionToolButton *>(o);
        const bool soIcone = b && (b->toolButtonStyle == Qt::ToolButtonIconOnly || b->text.isEmpty());
        if (soIcone) return QSize(std::max(ALT_FERRAMENTA, s.width() + 12), std::max(ALT_FERRAMENTA, s.height() + 12));
        return QSize(s.width() + 18 + 2, std::max(ALT_FERRAMENTA, s.height() + 8));
    }
    case CT_TabBarTab: {
        const auto *tb = qstyleoption_cast<const QStyleOptionTab *>(o);
        if (tb && abasDeDocumento(w))
            return QSize(LARG_ABA + FOLGA_ABAS + (primeiraAba(tb) ? MARGEM_ABAS + FOLGA_ABAS : 0) + (ultimaAba(tb) ? MARGEM_ABAS : 0), ALT_ABAS_DOC);
        if (tb && (tb->shape == QTabBar::RoundedNorth || tb->shape == QTabBar::TriangularNorth || tb->shape == QTabBar::RoundedSouth || tb->shape == QTabBar::TriangularSouth))
            return QSize(s.width() + 28, ALT_ABA);
        break;
    }
    case CT_ItemViewItem: {
        QSize b = QProxyStyle::sizeFromContents(t, o, s, w);
        const auto *lv = qobject_cast<const QListView *>(w);
        if (lv && lv->viewMode() == QListView::ListMode) return QSize(b.width() + 20, std::max(b.height(), 40));
        if (qobject_cast<const QTreeView *>(w)) return QSize(b.width(), std::max(b.height(), 30));
        return b;
    }
    case CT_MenuItem: {
        const auto *m = qstyleoption_cast<const QStyleOptionMenuItem *>(o);
        if (m && m->menuItemType == QStyleOptionMenuItem::Separator) return QSize(s.width(), 9);
        const QSize b = QProxyStyle::sizeFromContents(t, o, s, w);
        return QSize(b.width() + 8, std::max(ALT_ITEM_MENU, b.height()));
    }
    default:
        break;
    }
    return QProxyStyle::sizeFromContents(t, o, s, w);
}

int Estilo::pixelMetric(PixelMetric m, const QStyleOption *o, const QWidget *w) const
{
    switch (m) {
    case PM_IndicatorWidth:
    case PM_IndicatorHeight:
    case PM_ExclusiveIndicatorWidth:
    case PM_ExclusiveIndicatorHeight: return INDICADOR;
    case PM_CheckBoxLabelSpacing:
    case PM_RadioButtonLabelSpacing: return 8;
    case PM_ScrollBarExtent: return ALT_ROLAGEM;
    case PM_ScrollBarSliderMin: return 40;
    case PM_SliderThickness: return 22;
    case PM_SliderLength:
    case PM_SliderControlThickness: return 20;
    case PM_MenuHMargin:
    case PM_MenuVMargin: return 6;
    case PM_MenuPanelWidth: return 1;
    case PM_ToolBarFrameWidth: return 8;
    case PM_ToolBarItemSpacing: return 4;
    case PM_ToolBarItemMargin: return 0;
    case PM_ToolBarSeparatorExtent: return 8;
    case PM_ToolTipLabelFrameWidth: return 5;
    case PM_TabBarTabOverlap:
    case PM_TabBarBaseOverlap:
    case PM_TabBarBaseHeight: return 0;
    case PM_TabBarTabShiftHorizontal:
    case PM_TabBarTabShiftVertical: return 0;
    case PM_ButtonShiftHorizontal:
    case PM_ButtonShiftVertical: return 0;
    case PM_DefaultFrameWidth:
        if (w && w->inherits("QLineEdit")) return 1;
        // a borda do cartão é larga o bastante para o conteúdo quadrado não cobrir os cantos arredondados
        if (w && w->inherits("QAbstractScrollArea")) return BORDA_CARTAO;
        break;
    case PM_FocusFrameHMargin: return 10;
    default: break;
    }
    return QProxyStyle::pixelMetric(m, o, w);
}

int Estilo::styleHint(StyleHint h, const QStyleOption *o, const QWidget *w, QStyleHintReturn *r) const
{
    switch (h) {
    case SH_DialogButtonBox_ButtonsHaveIcons: return 0;   // botões só com texto, como no desenho
    case SH_ScrollBar_Transient: return 0;
    default: break;
    }
    return QProxyStyle::styleHint(h, o, w, r);
}
