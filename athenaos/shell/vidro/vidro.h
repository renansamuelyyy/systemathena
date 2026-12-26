#pragma once
// Desfoque do que está atrás deste item, com cantos redondos, seguindo o tamanho e o lugar dele na janela
#include <KWindowEffects>
#include <QPainterPath>
#include <QQuickItem>
#include <QQuickWindow>
#include <QRegion>

class Desfoque : public QQuickItem
{
    Q_OBJECT
    QML_ELEMENT
    Q_PROPERTY(qreal raio MEMBER m_raio NOTIFY raioMudou)
    Q_PROPERTY(qreal saturacao MEMBER m_saturacao NOTIFY raioMudou)
public:
    explicit Desfoque(QQuickItem *pai = nullptr) : QQuickItem(pai)
    {
        connect(this, &Desfoque::raioMudou, this, &QQuickItem::polish);
        connect(this, &QQuickItem::windowChanged, this, &QQuickItem::polish);
    }
Q_SIGNALS:
    void raioMudou();
protected:
    void geometryChange(const QRectF &n, const QRectF &a) override { QQuickItem::geometryChange(n, a); polish(); }
    void componentComplete() override { QQuickItem::componentComplete(); polish(); }
    void updatePolish() override
    {
        QQuickWindow *w = window();
        if (!w || width() < 1) return;
        QPainterPath p;
        p.addRoundedRect(QRectF(mapToScene(QPointF(0, 0)), QSizeF(width(), height())), m_raio, m_raio);
        const QRegion r(p.toFillPolygon().toPolygon());
        if (r == m_antes && w == m_janela) return;
        m_antes = r; m_janela = w;
        KWindowEffects::enableBlurBehind(w, true, r);
        KWindowEffects::enableBackgroundContrast(w, true, 1.0, 1.0, m_saturacao, r);
    }
private:
    qreal m_raio = 28, m_saturacao = 1.6;
    QRegion m_antes; QQuickWindow *m_janela = nullptr;
};
