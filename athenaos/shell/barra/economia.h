#pragma once
// "Ligar a economia sozinho" (Configurações › Energia): fora da tomada e com a bateria abaixo do escolhido, segura o modo Economia; ao
// ligar na tomada (ou passar 3% do limite) solta, e volta o modo que a pessoa usava. Quem muda o modo é o PowerDevil.
#include <KConfigGroup>
#include <KConfigWatcher>
#include <KSharedConfig>
#include <QDBusConnection>
#include <QDBusMessage>
#include <QDBusPendingCallWatcher>
#include <QDBusReply>
#include <QObject>

class EconomiaSozinha : public QObject
{
    Q_OBJECT
public:
    explicit EconomiaSozinha(QObject *pai) : QObject(pai)
    {
        m_rc = KConfigWatcher::create(KSharedConfig::openConfig(QStringLiteral("athenarc")));
        connect(m_rc.data(), &KConfigWatcher::configChanged, this, [this](const KConfigGroup &g) { if (g.name() == QLatin1String("Energia")) decidir(); });
        QDBusConnection::systemBus().connect(QStringLiteral("org.freedesktop.UPower"), QStringLiteral("/org/freedesktop/UPower/devices/DisplayDevice"), QStringLiteral("org.freedesktop.DBus.Properties"), QStringLiteral("PropertiesChanged"), this, SLOT(ler()));
        ler();
    }
public Q_SLOTS:
    void ler()
    {
        auto m = QDBusMessage::createMethodCall(QStringLiteral("org.freedesktop.UPower"), QStringLiteral("/org/freedesktop/UPower/devices/DisplayDevice"), QStringLiteral("org.freedesktop.DBus.Properties"), QStringLiteral("GetAll"));
        m << QStringLiteral("org.freedesktop.UPower.Device");
        auto *w = new QDBusPendingCallWatcher(QDBusConnection::systemBus().asyncCall(m), this);
        connect(w, &QDBusPendingCallWatcher::finished, this, [this, w] {
            w->deleteLater(); const QDBusReply<QVariantMap> r = *w; if (!r.isValid()) return;
            m_tem = r.value().value(QStringLiteral("IsPresent")).toBool() && r.value().value(QStringLiteral("Type")).toUInt() == 2;
            m_gastando = r.value().value(QStringLiteral("State")).toUInt() == 2;
            m_carga = r.value().value(QStringLiteral("Percentage")).toDouble();
            decidir();
        });
    }
private:
    static QDBusMessage chamada(const char *metodo) { return QDBusMessage::createMethodCall(QStringLiteral("org.kde.Solid.PowerManagement"), QStringLiteral("/org/kde/Solid/PowerManagement/Actions/PowerProfile"), QStringLiteral("org.kde.Solid.PowerManagement.Actions.PowerProfile"), QLatin1String(metodo)); }
    void decidir()
    {
        const int abaixo = m_rc->config()->group(QStringLiteral("Energia")).readEntry("EconomiaAbaixo", 20);
        const bool quer = m_tem && m_gastando && abaixo > 0 && m_carga <= (m_segura ? abaixo + 3 : abaixo);
        if (quer == m_segura || m_pedindo) return;
        m_segura = quer; m_pedindo = true;
        auto m = chamada(quer ? "holdProfile" : "releaseProfile");
        if (quer) m << QStringLiteral("power-saver") << QStringLiteral("Bateria abaixo de %1%").arg(abaixo) << QStringLiteral("athena"); else m << m_cookie;
        auto *w = new QDBusPendingCallWatcher(QDBusConnection::sessionBus().asyncCall(m), this);
        connect(w, &QDBusPendingCallWatcher::finished, this, [this, w, quer] {
            w->deleteLater(); m_pedindo = false; const QDBusReply<uint> r = *w;
            if (quer) { if (r.isValid()) m_cookie = r.value(); else m_segura = false; }        // PowerDevil ainda subindo: tenta na próxima mudança
        });
    }
    KConfigWatcher::Ptr m_rc;
    bool m_tem = false, m_gastando = false, m_segura = false, m_pedindo = false;
    double m_carga = 100; uint m_cookie = 0;
};
