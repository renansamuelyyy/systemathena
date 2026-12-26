#pragma once
// Quem está vendo a tela ou mexendo no computador agora: o athena-portal conta por org.athena.Partilha (só existe enquanto
// há alguém) e a barra mostra a pílula vermelha com o que está à vista; o painel dela tem o "Parar".
#include <QDBusConnection>
#include <QDBusConnectionInterface>
#include <QDBusMessage>
#include <QDBusPendingCallWatcher>
#include <QDBusServiceWatcher>
#include <QJsonArray>
#include <QJsonDocument>
#include <QObject>
#include <QVariant>

class PartilhaTela : public QObject
{
    Q_OBJECT
    Q_PROPERTY(QVariantList lista READ lista NOTIFY mudou)      // [{id, nome, icone, o, curto, vendo, controle, desde}]
public:
    explicit PartilhaTela(QObject *pai) : QObject(pai)
    {
        auto bus = QDBusConnection::sessionBus(); const QString s = QStringLiteral("org.athena.Partilha");
        m_vigia = new QDBusServiceWatcher(s, bus, QDBusServiceWatcher::WatchForRegistration | QDBusServiceWatcher::WatchForUnregistration, this);
        connect(m_vigia, &QDBusServiceWatcher::serviceRegistered, this, &PartilhaTela::ler);
        connect(m_vigia, &QDBusServiceWatcher::serviceUnregistered, this, [this] { por({}); });
        bus.connect(s, QStringLiteral("/org/athena/Partilha"), s, QStringLiteral("Mudou"), this, SLOT(ler()));
        if (bus.interface()->isServiceRegistered(s)) ler();
    }
    QVariantList lista() const { return m_lista; }
    Q_INVOKABLE void parar(const QString &id)
    {
        auto m = QDBusMessage::createMethodCall(QStringLiteral("org.athena.Partilha"), QStringLiteral("/org/athena/Partilha"), QStringLiteral("org.athena.Partilha"), QStringLiteral("Parar"));
        m.setAutoStartService(false); m << id; QDBusConnection::sessionBus().call(m, QDBus::NoBlock);
    }
Q_SIGNALS:
    void mudou();
private Q_SLOTS:
    void ler()
    {
        auto m = QDBusMessage::createMethodCall(QStringLiteral("org.athena.Partilha"), QStringLiteral("/org/athena/Partilha"), QStringLiteral("org.athena.Partilha"), QStringLiteral("Lista")); m.setAutoStartService(false);
        auto *w = new QDBusPendingCallWatcher(QDBusConnection::sessionBus().asyncCall(m, 3000), this);
        connect(w, &QDBusPendingCallWatcher::finished, this, [this, w] { w->deleteLater(); const QDBusMessage r = w->reply(); por(r.type() == QDBusMessage::ReplyMessage ? QJsonDocument::fromJson(r.arguments().value(0).toString().toUtf8()).array().toVariantList() : QVariantList()); });
    }
private:
    void por(const QVariantList &l) { if (l == m_lista) return; m_lista = l; Q_EMIT mudou(); }
    QDBusServiceWatcher *m_vigia; QVariantList m_lista;
};
