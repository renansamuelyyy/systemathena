#pragma once
// Bloquear, suspender, reiniciar, desligar e sair, de onde quer que se peça: a marca da Athena, a Central, a busca e o menu de apps.
// Desligar, reiniciar e sair abrem a tela que confirma; bloquear e suspender são na hora.
#include <QDBusConnection>
#include <QDBusMessage>
#include <QString>

namespace Sair
{
inline void fazer(const QString &o)
{
    const auto s = [](const char *srv, const char *obj, const char *iface, const char *m) { return QDBusMessage::createMethodCall(QLatin1String(srv), QLatin1String(obj), QLatin1String(iface), QLatin1String(m)); };
    if (o == QLatin1String("bloquear")) QDBusConnection::sessionBus().send(s("org.freedesktop.ScreenSaver", "/ScreenSaver", "org.freedesktop.ScreenSaver", "Lock"));
    else if (o == QLatin1String("suspender")) QDBusConnection::systemBus().send(s("org.freedesktop.login1", "/org/freedesktop/login1", "org.freedesktop.login1.Manager", "Suspend") << true);
    else QDBusConnection::sessionBus().send(s("org.kde.LogoutPrompt", "/LogoutPrompt", "org.kde.LogoutPrompt", o == QLatin1String("reiniciar") ? "promptReboot" : o == QLatin1String("sair") ? "promptLogout" : o == QLatin1String("desligar") ? "promptShutDown" : "promptAll"));
}
}
