#pragma once
// Quando a pessoa erra (no QML: Uso):
//   Uso.maiusculas  → o Caps Lock está ligado, visto pela letra que chega ("A" sem o Shift): os campos de senha avisam
//   Uso.dedo        → quem está usando agora é o dedo, e não o mouse: nas listas, deslizar rola (com o mouse, arrasta ou escolhe)
//   Uso.repetida    → esta tecla é repetição de uma segurada
//   Uso.desenhando = true → segurar o dedo parado não vira botão direito (toque_longo.h)
//   Uso.folhaFechou = Date.now() → uma folha acabou de fechar: o segundo clique de um clique duplo, no mesmo lugar, não passa para o que
//   estava atrás dela (dois cliques em "Pôr no calendário" abriam outro compromisso na hora que estava por baixo do botão). Vale também para
//   o dedo e para um menu que fechou
#include <QDateTime>
#include <QElapsedTimer>
#include <QGuiApplication>
#include <QKeyEvent>
#include <QMouseEvent>
#include <QPointingDevice>
#include <QQmlContext>
#include <QQmlEngine>
#include <QQmlPropertyMap>
#include <QTouchEvent>
#include "toque_longo.h"

class VigiaUso : public QObject
{
public:
    VigiaUso(QQmlPropertyMap *m, QObject *pai) : QObject(pai), m_mapa(m) { qApp->installEventFilter(this); }
    bool eventFilter(QObject *o, QEvent *e) override
    {
        const auto t = e->type();
        if (t == QEvent::TouchBegin && o->isWindowType()) porDedo(true);
        else if ((t == QEvent::MouseMove || t == QEvent::MouseButtonPress) && m_dedo && o->isWindowType()) { const auto *d = static_cast<QMouseEvent *>(e)->pointingDevice(); if (d && d->type() != QInputDevice::DeviceType::TouchScreen) porDedo(false); }
        if (t == QEvent::KeyPress) {
            const auto *k = static_cast<QKeyEvent *>(e); const QString l = k->text(); bool c = m_caps;
            if (k->key() == Qt::Key_CapsLock) c = false;            // (ligou ou desligou: a próxima letra diz)
            else if (l.size() == 1 && l[0].isLetter() && l[0].isUpper() != l[0].isLower()) c = l[0].isUpper() != bool(k->modifiers() & Qt::ShiftModifier);
            // segurar a tecla: a repetição pode chegar marcada, ou como soltar e apertar no mesmo instante (dedo nenhum faz isso em 15 ms)
            const bool r = k->isAutoRepeat() || (k->key() == m_tecla && m_soltou.isValid() && m_soltou.elapsed() < 15);
            if (r != m_repetida) { m_repetida = r; m_mapa->insert(QStringLiteral("repetida"), r); }
            if (c != m_caps) { m_caps = c; m_mapa->insert(QStringLiteral("maiusculas"), c); }
        } else if (t == QEvent::KeyRelease && o->isWindowType()) {
            m_tecla = static_cast<QKeyEvent *>(e)->key(); m_soltou.start();
        } else if (m_engole && (t == QEvent::TouchUpdate || t == QEvent::TouchEnd || t == QEvent::TouchCancel) && o->isWindowType()) {
            if (t != QEvent::TouchUpdate) m_engole = false;
            e->accept(); return true;
        } else if ((t == QEvent::MouseButtonPress || t == QEvent::MouseButtonDblClick || t == QEvent::TouchBegin) && o->isWindowType()) {
            const bool dedo = t == QEvent::TouchBegin; if (dedo && static_cast<QTouchEvent *>(e)->points().isEmpty()) return false;
            const QPointF p = dedo ? static_cast<QTouchEvent *>(e)->points().first().globalPosition() : static_cast<QMouseEvent *>(e)->globalPosition();
            const double fechou = m_mapa->value(QStringLiteral("folhaFechou")).toDouble();
            const bool repetido = double(QDateTime::currentMSecsSinceEpoch()) - fechou < (dedo ? 450 : 400) && (p - m_antes).manhattanLength() < (dedo ? 60 : 14);
            m_antes = p;
            if (repetido) { m_engole = dedo; e->accept(); return true; }
        }
        return false;
    }

private:
    void porDedo(bool s) { if (s != m_dedo) { m_dedo = s; m_mapa->insert(QStringLiteral("dedo"), s); } }
    QQmlPropertyMap *m_mapa;
    QPointF m_antes;
    bool m_caps = false, m_repetida = false, m_dedo = false, m_engole = false;
    int m_tecla = 0; QElapsedTimer m_soltou;
};

inline void ligarUso(QQmlEngine *e)
{
    auto *m = new QQmlPropertyMap(e); m->insert(QStringLiteral("maiusculas"), false); m->insert(QStringLiteral("folhaFechou"), 0.0); m->insert(QStringLiteral("desenhando"), false); m->insert(QStringLiteral("repetida"), false); m->insert(QStringLiteral("dedo"), false);
    new VigiaUso(m, m); auto *l = new ToqueLongo(m); l->desenhando = [m] { return m->value(QStringLiteral("desenhando")).toBool(); }; l->botaoFica = true;
    e->rootContext()->setContextProperty(QStringLiteral("Uso"), m);
}
