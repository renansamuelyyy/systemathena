#pragma once
// Entrar numa rede Wi-Fi nova com a senha digitada. O NetworkManager completa o resto pela antena (WPA2, WPA3, WEP) e guarda
// a senha no arquivo dele, que só o administrador lê. Pelo jeito do KDE a senha ficava com o "agente" da sessão, e uma
// senha errada demorava minutos para ser avisada.
#include <QDBusArgument>
#include <QDBusConnection>
#include <QDBusMessage>
#include <QDBusMetaType>
#include <QDBusObjectPath>
#include <QDBusPendingCallWatcher>
#include <QObject>
#include <QVariantMap>
#include <functional>

namespace EntrarWifi {
using Partes = QMap<QString, QVariantMap>;
// placa e antena: os caminhos do NetworkManager. falhou recebe o motivo (vazio: começou a conectar)
inline void entrar(QObject *dono, const QString &placa, const QString &antena, const QString &nome, const QString &senha, bool wep, std::function<void(const QString &)> fim = {}, bool escondida = false)
{
    qDBusRegisterMetaType<Partes>();
    Partes c{{QStringLiteral("connection"), {{QStringLiteral("id"), nome}, {QStringLiteral("type"), QStringLiteral("802-11-wireless")}}}};
    if (escondida) c.insert(QStringLiteral("802-11-wireless"), {{QStringLiteral("ssid"), nome.toUtf8()}, {QStringLiteral("hidden"), true}});       // para achar de novo quando voltar
    if (!senha.isEmpty()) c.insert(QStringLiteral("802-11-wireless-security"), wep ? QVariantMap{{QStringLiteral("key-mgmt"), QStringLiteral("none")}, {QStringLiteral("wep-key0"), senha}, {QStringLiteral("wep-key-type"), 1u}} : QVariantMap{{QStringLiteral("psk"), senha}});
    auto m = QDBusMessage::createMethodCall(QStringLiteral("org.freedesktop.NetworkManager"), QStringLiteral("/org/freedesktop/NetworkManager"), QStringLiteral("org.freedesktop.NetworkManager"), QStringLiteral("AddAndActivateConnection"));
    m << QVariant::fromValue(c) << QVariant::fromValue(QDBusObjectPath(placa)) << QVariant::fromValue(QDBusObjectPath(antena.isEmpty() ? QStringLiteral("/") : antena));
    auto *w = new QDBusPendingCallWatcher(QDBusConnection::systemBus().asyncCall(m, 30000), dono);
    QObject::connect(w, &QDBusPendingCallWatcher::finished, dono, [w, fim] { w->deleteLater(); const QDBusMessage r = w->reply(); if (r.type() == QDBusMessage::ErrorMessage) qWarning("wifi: %s", qPrintable(r.errorMessage())); if (fim) fim(r.type() == QDBusMessage::ErrorMessage ? r.errorMessage() : QString()); });
}
}
