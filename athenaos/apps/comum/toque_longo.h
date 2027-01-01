#pragma once
// Tela de toque: segurar o dedo parado vale o botão direito (os menus não tinham como abrir sem mouse; na doca, soltar abria o app).
// Passado o tempo, o toque é desfeito para quem estava recebendo e no lugar vai um clique com o botão direito, no mesmo ponto.
#include <QGuiApplication>
#include <QMouseEvent>
#include <QPointer>
#include <QTimer>
#include <QTouchEvent>
#include <QWindow>
#include <functional>

class ToqueLongo : public QObject
{
public:
    explicit ToqueLongo(QObject *pai) : QObject(pai)
    {
        m_tempo.setSingleShot(true); m_tempo.setInterval(520);
        connect(&m_tempo, &QTimer::timeout, this, [this] { virar(); });
        qApp->installEventFilter(this);
    }
    std::function<bool()> desenhando;       // com uma caneta na mão (desenho das Notas, assinatura, retoque), o dedo parado é só o dedo parado
    bool eventFilter(QObject *o, QEvent *e) override
    {
        if (m_mandando || !o->isWindowType()) return false;
        switch (e->type()) {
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
    void virar()
    {
        if (!m_onde || !m_aparelho) return;
        m_virou = true; m_mandando = true; const QPointer<QWindow> w = m_onde;
        QTouchEvent nada(QEvent::TouchCancel, m_aparelho); QCoreApplication::sendEvent(w, &nada);
        if (w) { QMouseEvent a(QEvent::MouseButtonPress, m_p, m_p, m_g, Qt::RightButton, Qt::RightButton, Qt::NoModifier); QCoreApplication::sendEvent(w, &a); }
        if (w) { QMouseEvent s(QEvent::MouseButtonRelease, m_p, m_p, m_g, Qt::RightButton, Qt::NoButton, Qt::NoModifier); QCoreApplication::sendEvent(w, &s); }
        m_mandando = false;
    }
    QTimer m_tempo; QPointer<QWindow> m_onde; const QPointingDevice *m_aparelho = nullptr; QPointF m_p, m_g; bool m_virou = false, m_mandando = false;
};
