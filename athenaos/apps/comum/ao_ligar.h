#pragma once
// Apps que abrem quando a Athena liga (Configurações e Monitor mostram a mesma lista): /etc/xdg/autostart e ~/.config/autostart; a cópia da pessoa manda
#include <KConfigGroup>
#include <KDesktopFile>
#include <KService>
#include <QDir>
#include <QDirIterator>
#include <QFile>
#include <QFileInfo>
#include <QStandardPaths>
#include <QVariantMap>

namespace AoLigar {
inline QString minha() { return QStandardPaths::writableLocation(QStandardPaths::GenericConfigLocation) + QStringLiteral("/autostart/"); }
inline QVariantList lista()
{
    QMap<QString, QString> arquivos;
    for (const QString &base : QStandardPaths::locateAll(QStandardPaths::GenericConfigLocation, QStringLiteral("autostart"), QStandardPaths::LocateDirectory)) {
        QDirIterator it(base, {QStringLiteral("*.desktop")}, QDir::Files);
        while (it.hasNext()) { const QString p = it.next(), id = QFileInfo(p).fileName(); if (!arquivos.contains(id) || p.startsWith(minha())) arquivos.insert(id, p); }
    }
    QVariantList r;
    for (auto it = arquivos.cbegin(); it != arquivos.cend(); ++it) {
        KDesktopFile d(it.value()); const KConfigGroup g = d.desktopGroup();
        // só os apps que a pessoa reconhece (os serviços internos ficam de fora)
        if (g.readEntry("NoDisplay", false) && !it.value().startsWith(minha())) continue;
        if (g.hasKey("OnlyShowIn") && !g.readXdgListEntry("OnlyShowIn").contains(QStringLiteral("KDE"))) continue;
        if (g.readEntry("X-KDE-autostart-phase", QString()) == QLatin1String("0")) continue;
        const QString exec = g.readEntry("Exec", QString());
        if (exec.contains(QLatin1String("plasma")) || exec.contains(QLatin1String("kded")) || exec.contains(QLatin1String("polkit")) || exec.contains(QLatin1String("xdg-user-dirs"))
            || (exec.contains(QLatin1String("athena")) && g.readEntry("X-Athena-Adicionado", QString()).isEmpty())) continue;
        const bool ligado = !g.readEntry("Hidden", false) && g.readEntry("X-KDE-Autostart-enabled", true) && g.readEntry("X-GNOME-Autostart-enabled", true);
        r.append(QVariantMap{{QStringLiteral("id"), it.key()}, {QStringLiteral("nome"), d.readName()}, {QStringLiteral("icone"), d.readIcon()}, {QStringLiteral("ligado"), ligado}, {QStringLiteral("meu"), !QFile::exists(QStringLiteral("/etc/xdg/autostart/") + it.key())}});
    }
    std::sort(r.begin(), r.end(), [](const QVariant &a, const QVariant &b) { return QString::localeAwareCompare(a.toMap()[QStringLiteral("nome")].toString(), b.toMap()[QStringLiteral("nome")].toString()) < 0; });
    return r;
}
inline void definir(const QString &id, bool ligado)
{
    const QString local = minha() + id;
    if (!QFile::exists(local)) { const QString s = QStandardPaths::locate(QStandardPaths::GenericConfigLocation, QStringLiteral("autostart/") + id); QDir().mkpath(minha()); if (!s.isEmpty()) QFile::copy(s, local); }
    KDesktopFile d(local); KConfigGroup g = d.desktopGroup(); g.writeEntry("Hidden", !ligado);
    if (ligado) { if (g.hasKey("X-KDE-Autostart-enabled")) g.writeEntry("X-KDE-Autostart-enabled", true); if (g.hasKey("X-GNOME-Autostart-enabled")) g.writeEntry("X-GNOME-Autostart-enabled", true); }
    g.sync();
}
inline void adicionar(const QString &app)
{
    const KService::Ptr s = KService::serviceByDesktopName(app); if (!s) return; const QString onde = QStandardPaths::locate(QStandardPaths::ApplicationsLocation, s->entryPath().section(QLatin1Char('/'), -1)), id = app + QStringLiteral(".desktop"), local = minha() + id;
    QDir().mkpath(minha()); if (!QFile::exists(local)) { QFile::copy(onde.isEmpty() ? s->entryPath() : onde, local); QFile::setPermissions(local, QFile::ReadOwner | QFile::WriteOwner | QFile::ReadGroup | QFile::ReadOther); }
    KDesktopFile d(local); KConfigGroup g = d.desktopGroup(); g.writeEntry("Hidden", false); g.writeEntry("X-Athena-Adicionado", "sim"); g.deleteEntry("X-KDE-autostart-phase"); g.deleteEntry("DBusActivatable"); g.sync();
}
inline void tirar(const QString &id) { if (!QFile::exists(QStringLiteral("/etc/xdg/autostart/") + id)) QFile::remove(minha() + id); else definir(id, false); }
}
