#pragma once
// Gravar a tela (Meta+Shift+R): enquanto o athena-gravar-tela existe, a barra mostra o ponto vermelho com o tempo;
// o menu do ponto manda parar, pausar, ligar o microfone ou cancelar (D-Bus org.athena.GravarTela).
#include <QDBusConnection>
#include <QDBusMessage>
#include <QDBusPendingCallWatcher>
#include <QDBusServiceWatcher>
#include <QDBusConnectionInterface>
#include <QObject>

class GravacaoTela : public QObject
{
    Q_OBJECT
    Q_PROPERTY(bool ativa READ ativa NOTIFY mudou)
    Q_PROPERTY(QString estado READ estado NOTIFY mudou)          // comecando, gravando, pausado, salvando
    Q_PROPERTY(int segundos READ segundos NOTIFY mudou)
    Q_PROPERTY(bool microfone READ microfone NOTIFY mudou)
public:
    explicit GravacaoTela(QObject *pai) : QObject(pai)
    {
        auto bus = QDBusConnection::sessionBus();
        m_vigia = new QDBusServiceWatcher(QStringLiteral("org.athena.GravarTela"), bus,
                                          QDBusServiceWatcher::WatchForRegistration | QDBusServiceWatcher::WatchForUnregistration, this);
        connect(m_vigia, &QDBusServiceWatcher::serviceRegistered, this, [this] { m_ativa = true; m_estado = QStringLiteral("comecando"); m_seg = 0; Q_EMIT mudou(); });
        connect(m_vigia, &QDBusServiceWatcher::serviceUnregistered, this, [this] { m_ativa = false; m_estado.clear(); m_seg = 0; m_mic = false; Q_EMIT mudou(); });
        bus.connect(QStringLiteral("org.athena.GravarTela"), QStringLiteral("/"), QStringLiteral("org.athena.GravarTela"), QStringLiteral("Mudou"),
                    this, SLOT(aoMudar(QString, int, bool)));
        m_ativa = bus.interface()->isServiceRegistered(QStringLiteral("org.athena.GravarTela"));
    }
    bool ativa() const { return m_ativa; }
    QString estado() const { return m_estado; }
    int segundos() const { return m_seg; }
    bool microfone() const { return m_mic; }

    Q_INVOKABLE void parar() { chamar(QStringLiteral("Parar")); }
    Q_INVOKABLE void pausar() { chamar(QStringLiteral("Pausar")); }
    Q_INVOKABLE void continuar() { chamar(QStringLiteral("Continuar")); }
    Q_INVOKABLE void cancelar() { chamar(QStringLiteral("Cancelar")); }
    Q_INVOKABLE void microfoneLigado(bool sim) { chamar(QStringLiteral("Microfone"), {sim}); }

Q_SIGNALS:
    void mudou();

private Q_SLOTS:
    void aoMudar(const QString &estado, int segundos, bool mic)
    {
        m_ativa = true; m_estado = estado; m_seg = segundos; m_mic = mic;
        Q_EMIT mudou();
    }

private:
    void chamar(const QString &metodo, const QVariantList &args = {})
    {
        auto m = QDBusMessage::createMethodCall(QStringLiteral("org.athena.GravarTela"), QStringLiteral("/"), QStringLiteral("org.athena.GravarTela"), metodo);
        m.setArguments(args);
        QDBusConnection::sessionBus().call(m, QDBus::NoBlock);
    }
    QDBusServiceWatcher *m_vigia;
    bool m_ativa = false, m_mic = false;
    QString m_estado;
    int m_seg = 0;
};
