#pragma once
// Tela de toque: segurar o dedo parado vale o botão direito (os menus não tinham como abrir sem mouse; na doca, soltar abria o app).
// Também conserta o toque ou clique que se perdia depois de fechar um menu com o dedo: o Qt guardava o menu fechado como dono do próximo
// toque, e o plasmashell (DismissPopupEventFilter) ficava armado para engolir o próximo clique. Os dois só se soltam quando um botão do
// mouse solta, e com o dedo isso não acontece.
// Passado o tempo, o toque é desfeito para quem estava recebendo e no lugar vai um clique com o botão direito, no mesmo ponto.
#include <QCursor>
#include <QGuiApplication>
#include <QMouseEvent>
#include <QPointer>
#include <QQuickItem>
#include <QQuickWindow>
#include <QTimer>
#include <QTouchEvent>
#include <QWindow>
#include <dlfcn.h>
#include <algorithm>
#include <functional>

class ToqueLongo : public QObject
{
public:
    explicit ToqueLongo(QObject *pai) : QObject(pai)
    {
        m_tempo.setSingleShot(true); m_tempo.setInterval(520);
        connect(&m_tempo, &QTimer::timeout, this, [this] { virar(); });
        m_preso = static_cast<const QWindow **>(dlsym(RTLD_DEFAULT, "_ZN22QGuiApplicationPrivate21active_popup_on_pressE"));       // (se um Qt novo não tiver isso, fica como era)
        m_soltar.setInterval(120); connect(&m_soltar, &QTimer::timeout, this, [this] { soltarPreso(); });
        qApp->installEventFilter(this);
    }
    bool botaoFica = false;                 // nos apps: um botão sem menu, apertado com calma, continua sendo um clique (ao soltar)
    std::function<bool()> desenhando;       // com uma caneta na mão (desenho das Notas, assinatura, retoque), o dedo parado é só o dedo parado
    bool eventFilter(QObject *o, QEvent *e) override
    {
        if (m_mandando || !o->isWindowType()) return false;
        switch (e->type()) {
        case QEvent::Hide: if (static_cast<QWindow *>(o)->type() == Qt::Popup) m_soltar.start(); return false;
        case QEvent::TouchBegin: {
            const auto *t = static_cast<QTouchEvent *>(e); m_virou = false; m_tempo.stop();
            if (t->points().size() != 1 || (desenhando && desenhando())) return false;
            m_onde = static_cast<QWindow *>(o); m_aparelho = t->pointingDevice(); m_p = t->points().first().position(); m_g = t->points().first().globalPosition(); m_tempo.start();
            return false;
        }
        case QEvent::TouchUpdate: {
            if (m_virou) { e->accept(); return true; }
            const auto *t = static_cast<QTouchEvent *>(e);
            if (t->points().size() != 1 || (t->points().first().globalPosition() - m_g).manhattanLength() > 14) m_tempo.stop();
            return false;
        }
        case QEvent::TouchEnd: case QEvent::TouchCancel:
            m_tempo.stop();
            if (m_virou) { m_virou = false; e->accept(); return true; }        // o dedo saiu: o menu já está aberto
            return false;
        default: return false;
        }
    }

private:
    // quem está na frente, no ponto p da janela, e trata o clique ou o botão direito (a mesma ordem em que o Qt entrega o toque)
    static const QQuickItem *naFrente(const QQuickItem *i, const QPointF &p)
    {
        if (!i || !i->isVisible() || !i->isEnabled()) return nullptr;
        const QPointF aqui = i->mapFromScene(p); if (i->clip() && !i->contains(aqui)) return nullptr;
        auto filhos = i->childItems(); std::stable_sort(filhos.begin(), filhos.end(), [](const QQuickItem *a, const QQuickItem *b) { return a->z() < b->z(); });
        int k = int(filhos.size()) - 1;
        for (; k >= 0 && filhos.at(k)->z() >= 0; --k) if (const QQuickItem *a = naFrente(filhos.at(k), p)) return a;
        if (const auto b = i->acceptedMouseButtons(); ((b & Qt::RightButton) || (b && i->inherits("QQuickMouseArea"))) && i->contains(aqui)) return i;
        for (; k >= 0; --k) if (const QQuickItem *a = naFrente(filhos.at(k), p)) return a;
        return nullptr;
    }
    void soltarPreso()
    {
        if (QGuiApplication::mouseButtons() != Qt::NoButton) return;        // ainda no meio do clique que fechou o menu
        m_soltar.stop();
        QObject ninguem; const QPointF c = QCursor::pos(); QMouseEvent s(QEvent::MouseButtonRelease, c, c, c, Qt::LeftButton, Qt::NoButton, Qt::NoModifier); QCoreApplication::sendEvent(&ninguem, &s);
        if (!m_preso || !*m_preso) return;
        for (const QWindow *w : QGuiApplication::allWindows()) if (w == *m_preso && w->isVisible()) return;       // outro menu, aberto de verdade
        *m_preso = nullptr;
    }
    void virar()
    {
        if (!m_onde || !m_aparelho) return;
        if (botaoFica) if (auto *q = qobject_cast<QQuickWindow *>(m_onde.data())) if (const QQuickItem *i = naFrente(q->contentItem(), m_p)) if (!(i->acceptedMouseButtons() & Qt::RightButton)) return;
        m_virou = true; m_mandando = true; const QPointer<QWindow> w = m_onde;
        QTouchEvent nada(QEvent::TouchCancel, m_aparelho); QCoreApplication::sendEvent(w, &nada);
        if (w) { QMouseEvent a(QEvent::MouseButtonPress, m_p, m_p, m_g, Qt::RightButton, Qt::RightButton, Qt::NoModifier); QCoreApplication::sendEvent(w, &a); }
        if (w) { QMouseEvent s(QEvent::MouseButtonRelease, m_p, m_p, m_g, Qt::RightButton, Qt::NoButton, Qt::NoModifier); QCoreApplication::sendEvent(w, &s); }
        m_mandando = false;
    }
    QTimer m_soltar; const QWindow **m_preso = nullptr;
    QTimer m_tempo; QPointer<QWindow> m_onde; const QPointingDevice *m_aparelho = nullptr; QPointF m_p, m_g; bool m_virou = false, m_mandando = false;
};
