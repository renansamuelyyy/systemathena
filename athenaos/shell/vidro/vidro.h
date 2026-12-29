#pragma once
// Desfoque do que está atrás deste item, com cantos redondos, seguindo o tamanho e o lugar dele na janela
#include <KConfigGroup>
#include <KConfigWatcher>
#include <KSharedConfig>
#include <KWindowEffects>
#include <QUrl>
#include <QFileInfo>
#include <QQmlEngine>
#include <QDateTime>
#include <QPainterPath>
#include <QQuickItem>
#include <QQuickWindow>
#include <QRegion>
#include <QTimer>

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
        connect(this, &QQuickItem::windowChanged, this, [this](QQuickWindow *w) {
            polish(); if (!w) return;
            // o diálogo do Plasma limpa o desfoque dele ao aparecer e ao mudar de tamanho: o nosso volta logo depois
            for (auto sinal : {&QWindow::widthChanged, &QWindow::heightChanged}) connect(w, sinal, this, &Desfoque::deNovo);
            connect(w, &QWindow::visibleChanged, this, &Desfoque::deNovo);
        });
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
    void deNovo() { for (int t : {0, 60}) QTimer::singleShot(t, this, [this] { m_antes = {}; polish(); if (window()) window()->update(); }); }
    qreal m_raio = 28, m_saturacao = 1.6;
    QRegion m_antes; QQuickWindow *m_janela = nullptr;
};

// Relógio de 24 horas e começo da semana (Configurações › Idioma, formatos e fuso), para os widgets, a barra e a tela de bloqueio
class Formatos : public QObject
{
    Q_OBJECT
    QML_ELEMENT
    QML_SINGLETON
    Q_PROPERTY(bool vinteQuatro READ vinteQuatro NOTIFY mudou)
    Q_PROPERTY(bool semanaSegunda READ semanaSegunda NOTIFY mudou)
public:
    explicit Formatos(QObject *pai = nullptr) : QObject(pai)
    {
        m_rc = KConfigWatcher::create(KSharedConfig::openConfig(QStringLiteral("athenarc")));
        connect(m_rc.data(), &KConfigWatcher::configChanged, this, [this](const KConfigGroup &g) { if (g.name() == QLatin1String("Formatos")) Q_EMIT mudou(); });
    }
    bool vinteQuatro() const { return m_rc->config()->group(QStringLiteral("Formatos")).readEntry("Relogio24", true); }
    bool semanaSegunda() const { return m_rc->config()->group(QStringLiteral("Formatos")).readEntry("SemanaSegunda", false); }
    // "tamanho-data" de um arquivo que já terminou de chegar; vazio enquanto ele ainda está sendo copiado
    Q_INVOKABLE QString pronto(const QUrl &u) const { const QFileInfo f(u.toLocalFile()); if (!f.isFile() || f.size() == 0) return {}; const qint64 m = f.lastModified().toMSecsSinceEpoch(), i = qMax(m, f.metadataChangeTime().toMSecsSinceEpoch()), ha = QDateTime::currentMSecsSinceEpoch() - i; return ha >= 0 && ha < 2500 ? QString() : QString::number(f.size()) + QLatin1Char('-') + QString::number(m); }
    Q_INVOKABLE QString hora(const QDateTime &d) const { return d.time().toString(vinteQuatro() ? QStringLiteral("HH:mm") : QStringLiteral("h:mm AP")); }
Q_SIGNALS:
    void mudou();
private:
    KConfigWatcher::Ptr m_rc;
};
