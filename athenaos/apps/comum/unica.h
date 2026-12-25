#pragma once
// Um app só de cada vez (Notas, Calendário, Música…): abrir de novo mostra a janela que já existe e entrega o pedido a ela.
#include <KWindowSystem>
#include <QDBusConnection>
#include <QDBusConnectionInterface>
#include <QDBusMessage>
#include <QObject>
#include <QStringList>
#include <QWindow>

class Unica : public QObject
{
    Q_OBJECT
    Q_CLASSINFO("D-Bus Interface", "org.athena.App")
public:
    explicit Unica(const QString &servico, QObject *pai = nullptr) : QObject(pai), m_servico(servico) {}
    // verdadeiro = este é o primeiro; falso = o pedido foi entregue ao que já estava aberto
    bool primeira(const QStringList &pedido)
    {
        auto b = QDBusConnection::sessionBus();
        if (!b.isConnected()) return true;
        b.registerObject(QStringLiteral("/org/athena/App"), this, QDBusConnection::ExportScriptableSlots);
        if (b.registerService(m_servico)) return true;
        auto m = QDBusMessage::createMethodCall(m_servico, QStringLiteral("/org/athena/App"), QStringLiteral("org.athena.App"), QStringLiteral("Abrir"));
        m << pedido << qEnvironmentVariable("XDG_ACTIVATION_TOKEN");
        return b.call(m, QDBus::Block, 3000).type() == QDBusMessage::ErrorMessage;      // se ele não responde, abre outro
    }
    Q_INVOKABLE void trazer(QWindow *w)
    {
        if (!w) return;
        if (w->windowState() == Qt::WindowMinimized) w->showNormal();
        w->show(); w->raise();
        if (!m_senha.isEmpty()) KWindowSystem::setCurrentXdgActivationToken(m_senha);
        KWindowSystem::activateWindow(w);
    }
public Q_SLOTS:
    Q_SCRIPTABLE void Abrir(const QStringList &pedido, const QString &senha) { m_senha = senha; QMetaObject::invokeMethod(this, [this, pedido] { Q_EMIT pediu(pedido); }, Qt::QueuedConnection); }        // responde já: abrir um arquivo grande não prende quem pediu
Q_SIGNALS:
    void pediu(const QStringList &pedido);
private:
    QString m_servico, m_senha;
};
