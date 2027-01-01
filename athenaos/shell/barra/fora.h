#pragma once
// Clique ou toque fora de um painel da barra (Central, Wi-Fi, relógio, temperatura, ejetar, teclado, câmera e microfone, gravação) fecha
// o painel. O KWin só avisa quando o clique cai na janela de outro programa; a área de trabalho, os widgets, a doca e a própria barra são
// deste mesmo programa, e o painel ficava preso na tela. O vazio em volta da caixa (o espaço da sombra) também conta como fora.
#include <QDateTime>
#include <QGuiApplication>
#include <QMouseEvent>
#include <QPointer>
#include <QTouchEvent>
#include <QWindow>
#include <functional>
#include "../../apps/comum/toque_longo.h"

class ClicarFora : public QObject
{
public:
    explicit ClicarFora(QObject *pai) : QObject(pai) { qApp->installEventFilter(this); new ToqueLongo(this); }
    std::function<void()> noVazio;          // um clique na área de trabalho, na doca ou na barra (os cartões do sistema também querem saber)

    bool eventFilter(QObject *o, QEvent *e) override
    {
        const auto t = e->type(); const bool baixou = t == QEvent::MouseButtonPress || t == QEvent::TouchBegin, soltou = t == QEvent::MouseButtonRelease || t == QEvent::TouchEnd || t == QEvent::TouchCancel;
        if ((!baixou && !soltou) || !o->isWindowType()) return false;
        auto *onde = static_cast<QWindow *>(o);
        // apertou no ícone do próprio painel, demorou e soltou: para o ícone, o painel fechou agora (senão ele abria de novo)
        if (soltou) { for (const auto &p : std::as_const(m_naBarra)) if (p) p->setProperty("fechadaEm", double(QDateTime::currentMSecsSinceEpoch())); m_naBarra.clear(); return false; }
        QPointF q; if (t == QEvent::TouchBegin) { const auto &l = static_cast<QTouchEvent *>(e)->points(); if (l.isEmpty()) return false; q = l.first().position(); } else q = static_cast<QMouseEvent *>(e)->position();
        // (o mesmo toque chega de novo como clique: o segundo não acha mais nada aberto)
        bool painel = false;
        for (QWindow *w : QGuiApplication::allWindows()) {
            if (!w->isVisible() || !w->property("fechadaEm").isValid()) continue;
            if (double(QDateTime::currentMSecsSinceEpoch()) - w->property("abertaEm").toDouble() < 400) { painel = true; continue; }        // o segundo clique de um clique duplo
            if (w == onde) {
                painel = true; const QRectF m = w->property("miolo").toRectF(); if (m.isEmpty() || m.contains(q)) continue;
                // (o Qt entrega ao painel aberto também o clique que caiu na barra, com a posição fora dele)
                const QWindow *barra = w->transientParent(); if (barra && w->y() + q.y() < barra->y() + barra->height()) m_naBarra << w; w->close();
                continue;
            }
            bool filha = false; for (QWindow *k = onde; k && !filha; k = k->transientParent()) filha = k == w;         // um menu aberto a partir do painel
            if (filha) { painel = true; continue; }
            if (onde->type() == Qt::Popup || onde->type() == Qt::ToolTip) continue;
            if (w->transientParent() == onde) m_naBarra << w;
            w->close();
        }
        if (!painel && noVazio && onde->type() != Qt::Popup) noVazio();
        return false;
    }

private:
    QList<QPointer<QWindow>> m_naBarra;       // fechados por um clique na barra que ainda não soltou
};
