#pragma once
// Desenho à mão: { "l": 1200, "a": 520, "tracos": [ { "cor": "#1C1F26", "g": 3, "p": [x,y,x,y…] } ] }. Fica guardado em
// traços, não em pontos de tela: abre de novo para continuar e aparece nítido em qualquer tamanho.
#include <QImage>
#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>
#include <QPainter>
#include <QPainterPath>
#include <QQuickPaintedItem>

namespace Desenho
{
inline QPainterPath caminho(const QJsonArray &p)
{
    QPainterPath c; if (p.size() < 2) return c;
    const auto pt = [&](int i) { return QPointF(p[i * 2].toDouble(), p[i * 2 + 1].toDouble()); };
    const int n = int(p.size() / 2); c.moveTo(pt(0));
    if (n == 1) { c.lineTo(pt(0) + QPointF(.01, 0)); return c; }
    for (int i = 1; i < n - 1; ++i) c.quadTo(pt(i), (pt(i) + pt(i + 1)) / 2);      // curva suave entre os pontos
    c.lineTo(pt(n - 1)); return c;
}
// no escuro a folha também é escura, e a tinta preta aparece clara; no arquivo (e no papel) a cor é sempre a mesma
inline QColor folha(bool escuro) { return escuro ? QColor(0x26, 0x28, 0x31) : QColor(Qt::white); }
inline QColor tinta(const QColor &c, bool escuro) { return escuro && c.lightnessF() < .2 ? QColor(0xF1, 0xF2, 0xF5) : escuro ? QColor::fromHslF(c.hslHueF(), c.hslSaturationF(), qMax(c.lightnessF(), .56f)) : c; }
inline void tracos(QPainter &p, const QJsonArray &l, bool escuro = false)
{
    p.setRenderHint(QPainter::Antialiasing);
    for (const auto &v : l) { const auto t = v.toObject(); p.setPen(QPen(tinta(QColor(t.value(QLatin1String("cor")).toString()), escuro), t.value(QLatin1String("g")).toDouble(3), Qt::SolidLine, Qt::RoundCap, Qt::RoundJoin)); p.setBrush(Qt::NoBrush); p.drawPath(caminho(t.value(QLatin1String("p")).toArray())); }
}
inline QImage pintar(const QByteArray &json, const QSize &alvo, bool escuro = false)
{
    const auto o = QJsonDocument::fromJson(json).object(); const QSizeF t(o.value(QLatin1String("l")).toDouble(1200), o.value(QLatin1String("a")).toDouble(520)); const QSize s = alvo.isEmpty() ? t.toSize() : t.scaled(alvo, Qt::KeepAspectRatio).toSize();
    QImage i(s, QImage::Format_ARGB32_Premultiplied); i.fill(folha(escuro)); QPainter p(&i); p.scale(s.width() / t.width(), s.height() / t.height()); tracos(p, o.value(QLatin1String("tracos")).toArray(), escuro); return i;
}
}

// a folha de desenhar
class Folheto : public QQuickPaintedItem
{
    Q_OBJECT
    Q_PROPERTY(QColor cor MEMBER m_cor NOTIFY mudou)
    Q_PROPERTY(double grossura MEMBER m_g NOTIFY mudou)
    Q_PROPERTY(bool borracha MEMBER m_borracha NOTIFY mudou)
    Q_PROPERTY(bool escuro READ escuro WRITE porEscuro NOTIFY mudou)
    Q_PROPERTY(bool temDesfazer READ temDesfazer NOTIFY mudou)
    Q_PROPERTY(bool temRefazer READ temRefazer NOTIFY mudou)
    Q_PROPERTY(bool vazio READ vazio NOTIFY mudou)
public:
    explicit Folheto(QQuickItem *pai = nullptr) : QQuickPaintedItem(pai) { setAcceptedMouseButtons(Qt::LeftButton); setAntialiasing(true); setOpaquePainting(false); }
    bool temDesfazer() const { return !m_antes.isEmpty(); }
    bool temRefazer() const { return !m_depois.isEmpty(); }
    bool vazio() const { return m_l.isEmpty(); }
    void paint(QPainter *p) override { const double k = escala(); p->scale(k, k); Desenho::tracos(*p, m_l, m_escuro); if (!m_p.isEmpty() && !m_borracha) Desenho::tracos(*p, QJsonArray{atual()}, m_escuro); }
    bool escuro() const { return m_escuro; }
    void porEscuro(bool e) { if (e == m_escuro) return; m_escuro = e; update(); Q_EMIT mudou(); }
    Q_INVOKABLE static QColor tinta(const QColor &c, bool escuro) { return Desenho::tinta(c, escuro); }
    Q_INVOKABLE void abrir(const QString &json) { m_l = QJsonDocument::fromJson(json.toUtf8()).object().value(QLatin1String("tracos")).toArray(); m_antes.clear(); m_depois.clear(); m_p = {}; update(); Q_EMIT mudou(); }
    Q_INVOKABLE QString json() const { return QString::fromUtf8(QJsonDocument(QJsonObject{{QStringLiteral("l"), 1200}, {QStringLiteral("a"), 1200 * height() / qMax(1., width())}, {QStringLiteral("tracos"), m_l}}).toJson(QJsonDocument::Compact)); }
    Q_INVOKABLE void desfazer() { if (m_antes.isEmpty()) return; m_depois << m_l; m_l = m_antes.takeLast(); update(); Q_EMIT mudou(); }
    Q_INVOKABLE void refazer() { if (m_depois.isEmpty()) return; m_antes << m_l; m_l = m_depois.takeLast(); update(); Q_EMIT mudou(); }
    Q_INVOKABLE void limpar() { if (m_l.isEmpty()) return; guardar(); m_l = {}; update(); Q_EMIT mudou(); }
Q_SIGNALS:
    void mudou();
protected:
    void mousePressEvent(QMouseEvent *e) override { m_p = {}; m_apagou = false; if (m_borracha) apagarEm(e->position() / escala()); else { por(e->position()); update(); } e->accept(); }
    void mouseMoveEvent(QMouseEvent *e) override { if (m_borracha) apagarEm(e->position() / escala()); else { por(e->position()); update(); } }
    void mouseReleaseEvent(QMouseEvent *) override { if (!m_borracha && !m_p.isEmpty()) { guardar(); m_l.append(atual()); } m_p = {}; update(); Q_EMIT mudou(); }
private:
    double escala() const { return qMax(.01, width() / 1200); }
    QJsonObject atual() const { return {{QStringLiteral("cor"), m_cor.name()}, {QStringLiteral("g"), m_g}, {QStringLiteral("p"), m_p}}; }
    void guardar() { m_antes << m_l; if (m_antes.size() > 100) m_antes.removeFirst(); m_depois.clear(); }
    void por(const QPointF &tela)
    {
        const QPointF q = tela / escala(); const int n = int(m_p.size());
        if (n >= 2 && qAbs(m_p[n - 2].toDouble() - q.x()) + qAbs(m_p[n - 1].toDouble() - q.y()) < 1.5) return;
        m_p.append(qRound(q.x() * 10) / 10.); m_p.append(qRound(q.y() * 10) / 10.);
    }
    void apagarEm(const QPointF &q)      // a borracha tira o traço inteiro que ela toca
    {
        for (int i = int(m_l.size()) - 1; i >= 0; --i) {
            const auto t = m_l[i].toObject(); QPainterPathStroker s; s.setWidth(t.value(QLatin1String("g")).toDouble() + 14); s.setCapStyle(Qt::RoundCap);
            if (s.createStroke(Desenho::caminho(t.value(QLatin1String("p")).toArray())).contains(q)) { if (!m_apagou) { guardar(); m_apagou = true; } m_l.removeAt(i); update(); Q_EMIT mudou(); return; }
        }
    }
    QJsonArray m_l, m_p; QList<QJsonArray> m_antes, m_depois; QColor m_cor = QColor(0x1C, 0x1F, 0x26); double m_g = 5; bool m_borracha = false, m_apagou = false, m_escuro = false;
};
