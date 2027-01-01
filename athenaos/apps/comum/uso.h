#pragma once
// Quando a pessoa erra (no QML: Uso):
//   Uso.maiusculas  → o Caps Lock está ligado, visto pela letra que chega ("A" sem o Shift): os campos de senha avisam
//   Uso.desenhando = true → segurar o dedo parado não vira botão direito (toque_longo.h)
//   Uso.folhaFechou = Date.now() → uma folha acabou de fechar: o segundo clique de um clique duplo, no mesmo lugar, não passa para o que
//   estava atrás dela (dois cliques em "Pôr no calendário" abriam outro compromisso na hora que estava por baixo do botão)
#include <QDateTime>
#include <QGuiApplication>
#include <QKeyEvent>
#include <QMouseEvent>
#include <QQmlContext>
#include <QQmlEngine>
#include <QQmlPropertyMap>
#include "toque_longo.h"

class VigiaUso : public QObject
{
public:
    VigiaUso(QQmlPropertyMap *m, QObject *pai) : QObject(pai), m_mapa(m) { qApp->installEventFilter(this); }
    bool eventFilter(QObject *o, QEvent *e) override
    {
        const auto t = e->type();
        if (t == QEvent::KeyPress) {
            const auto *k = static_cast<QKeyEvent *>(e); const QString l = k->text(); bool c = m_caps;
            if (k->key() == Qt::Key_CapsLock) c = false;            // (ligou ou desligou: a próxima letra diz)
            else if (l.size() == 1 && l[0].isLetter() && l[0].isUpper() != l[0].isLower()) c = l[0].isUpper() != bool(k->modifiers() & Qt::ShiftModifier);
            if (c != m_caps) { m_caps = c; m_mapa->insert(QStringLiteral("maiusculas"), c); }
        } else if ((t == QEvent::MouseButtonPress || t == QEvent::MouseButtonDblClick) && o->isWindowType()) {
            const QPointF p = static_cast<QMouseEvent *>(e)->globalPosition();
            const double fechou = m_mapa->value(QStringLiteral("folhaFechou")).toDouble();
            const bool repetido = double(QDateTime::currentMSecsSinceEpoch()) - fechou < 400 && (p - m_antes).manhattanLength() < 14;
            m_antes = p;
            if (repetido) return true;
        }
        return false;
    }

private:
    QQmlPropertyMap *m_mapa;
    QPointF m_antes;
    bool m_caps = false;
};

inline void ligarUso(QQmlEngine *e)
{
    auto *m = new QQmlPropertyMap(e); m->insert(QStringLiteral("maiusculas"), false); m->insert(QStringLiteral("folhaFechou"), 0.0); m->insert(QStringLiteral("desenhando"), false);
    new VigiaUso(m, m); (new ToqueLongo(m))->desenhando = [m] { return m->value(QStringLiteral("desenhando")).toBool(); };
    e->rootContext()->setContextProperty(QStringLiteral("Uso"), m);
}
