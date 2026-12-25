#pragma once
// O que vale para todas as janelas do Terminal: tamanho da letra, transparência e o aviso de comando terminado
#include <QDBusConnection>
#include <QDBusMessage>
#include <QObject>
#include <QSettings>
#include <QStandardPaths>
#include <QVariantMap>

class Gerente : public QObject
{
    Q_OBJECT
    Q_PROPERTY(int tamanho READ tamanho WRITE setTamanho NOTIFY mudou)
    Q_PROPERTY(bool vidro READ vidro WRITE setVidro NOTIFY mudou)
public:
    explicit Gerente(QObject *pai = nullptr) : QObject(pai) { QSettings s(conf(), QSettings::IniFormat); m_t = qBound(8, s.value(QStringLiteral("Tamanho"), 15).toInt(), 40); m_v = s.value(QStringLiteral("Transparente"), true).toBool(); }
    int tamanho() const { return m_t; } void setTamanho(int t) { t = qBound(8, t, 40); if (t == m_t) return; m_t = t; guardar(); } bool vidro() const { return m_v; } void setVidro(bool v) { if (v == m_v) return; m_v = v; guardar(); }
    Q_INVOKABLE void avisar(const QString &titulo, const QString &texto) const
    {
        auto m = QDBusMessage::createMethodCall(QStringLiteral("org.freedesktop.Notifications"), QStringLiteral("/org/freedesktop/Notifications"), QStringLiteral("org.freedesktop.Notifications"), QStringLiteral("Notify"));
        m << QStringLiteral("Terminal") << 0u << QStringLiteral("org.kde.konsole") << titulo << texto << QStringList() << QVariantMap{{QStringLiteral("desktop-entry"), QStringLiteral("athena-terminal")}} << 6000; QDBusConnection::sessionBus().send(m);
    }
Q_SIGNALS:
    void mudou();
private:
    static QString conf() { return QStandardPaths::writableLocation(QStandardPaths::GenericConfigLocation) + QStringLiteral("/athena-terminalrc"); }
    void guardar() { QSettings s(conf(), QSettings::IniFormat); s.setValue(QStringLiteral("Tamanho"), m_t); s.setValue(QStringLiteral("Transparente"), m_v); Q_EMIT mudou(); }
    int m_t = 15; bool m_v = true;
};
