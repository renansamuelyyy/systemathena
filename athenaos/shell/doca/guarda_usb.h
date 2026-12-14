#pragma once
// Pendrives e aparelhos USB (Configurações › Privacidade e segurança › Pedir permissão para aparelhos novos):
// quando o USBGuard segura um aparelho novo, aparece o aviso "Liberar?". O núcleo avisa pelo udev (nada perguntando
// de tempos em tempos); liberar pede a senha uma vez (polkit) e fica valendo para aquele aparelho.
#include <QDBusConnection>
#include <QDBusMessage>
#include <QFile>
#include <QHash>
#include <QObject>
#include <QSocketNotifier>
#include <QTimer>
#include <libudev.h>

class GuardaUsb : public QObject
{
    Q_OBJECT
public:
    explicit GuardaUsb(QObject *pai) : QObject(pai)
    {
        m_udev = udev_new();
        if (!m_udev) return;
        m_mon = udev_monitor_new_from_netlink(m_udev, "udev");
        udev_monitor_filter_add_match_subsystem_devtype(m_mon, "usb", "usb_device");
        udev_monitor_enable_receiving(m_mon);
        auto *n = new QSocketNotifier(udev_monitor_get_fd(m_mon), QSocketNotifier::Read, this);
        connect(n, &QSocketNotifier::activated, this, &GuardaUsb::evento);
        QDBusConnection::sessionBus().connect(QStringLiteral("org.freedesktop.Notifications"), QStringLiteral("/org/freedesktop/Notifications"),
                                              QStringLiteral("org.freedesktop.Notifications"), QStringLiteral("ActionInvoked"), this, SLOT(acao(uint, QString)));
    }
    ~GuardaUsb() override
    {
        if (m_mon) udev_monitor_unref(m_mon);
        if (m_udev) udev_unref(m_udev);
    }

private Q_SLOTS:
    void acao(uint id, const QString &qual)
    {
        if (!m_avisos.contains(id)) return;
        const QString porta = m_avisos.take(id);
        if (qual != QLatin1String("liberar")) return;
        QDBusMessage m = QDBusMessage::createMethodCall(QStringLiteral("org.athena.Seguranca"), QStringLiteral("/org/athena/Seguranca"),
                                                        QStringLiteral("org.athena.Seguranca1"), QStringLiteral("Ajustar"));
        m << QStringLiteral("usbLiberarPorta") << porta;
        m.setInteractiveAuthorizationAllowed(true);
        QDBusConnection::systemBus().call(m, QDBus::NoBlock, 180000);
    }

private:
    void evento()
    {
        udev_device *d = udev_monitor_receive_device(m_mon);
        if (!d) return;
        const QByteArray acao = udev_device_get_action(d) ? udev_device_get_action(d) : "";
        const QString caminho = QString::fromLocal8Bit(udev_device_get_syspath(d));
        udev_device_unref(d);
        if (acao != "add" && acao != "change") return;
        // o USBGuard decide logo depois de o aparelho aparecer: olha um instante depois
        QTimer::singleShot(700, this, [this, caminho] { conferir(caminho); });
    }
    static QString ler(const QString &arq)
    {
        QFile f(arq);
        return f.open(QIODevice::ReadOnly) ? QString::fromUtf8(f.readAll()).trimmed() : QString();
    }
    void conferir(const QString &caminho)
    {
        if (ler(caminho + QStringLiteral("/authorized")) != QLatin1String("0")) return;
        const QString porta = caminho.section(QLatin1Char('/'), -1);
        for (const QString &p : std::as_const(m_avisos)) if (p == porta) return;
        QString nome = (ler(caminho + QStringLiteral("/manufacturer")) + QLatin1Char(' ') + ler(caminho + QStringLiteral("/product"))).simplified();
        if (nome.isEmpty()) nome = QStringLiteral("Aparelho USB");
        QDBusMessage m = QDBusMessage::createMethodCall(QStringLiteral("org.freedesktop.Notifications"), QStringLiteral("/org/freedesktop/Notifications"),
                                                        QStringLiteral("org.freedesktop.Notifications"), QStringLiteral("Notify"));
        m << QStringLiteral("Pendrives e aparelhos USB") << uint(0) << QStringLiteral("drive-removable-media")
          << QStringLiteral("Liberar %1?").arg(nome)
          << QStringLiteral("Este aparelho é novo neste computador e está bloqueado até você deixar.")
          << QStringList{QStringLiteral("liberar"), QStringLiteral("Liberar"), QStringLiteral("bloquear"), QStringLiteral("Manter bloqueado")}
          << QVariantMap{{QStringLiteral("urgency"), QVariant::fromValue(uchar(2))}, {QStringLiteral("x-kde-appname"), QStringLiteral("athena-seguranca")}}
          << int(0);
        const QDBusMessage r = QDBusConnection::sessionBus().call(m, QDBus::Block, 3000);
        if (r.type() == QDBusMessage::ReplyMessage && !r.arguments().isEmpty()) m_avisos.insert(r.arguments().first().toUInt(), porta);
    }

    udev *m_udev = nullptr;
    udev_monitor *m_mon = nullptr;
    QHash<uint, QString> m_avisos;   // aviso -> porta USB ("1-2")
};
