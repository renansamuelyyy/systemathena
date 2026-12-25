#pragma once
// Placas de vídeo do computador, com o modelo inteiro (a base pci.ids traduz os números do aparelho)
#include <QDir>
#include <QFile>
#include <QRegularExpression>
#include <QStringList>

inline QStringList placasDeVideo(const QString &drm = QStringLiteral("/sys/class/drm"), const QString &base = QStringLiteral("/usr/share/misc/pci.ids"))
{
    const auto ler = [](const QString &c) { QFile f(c); return f.open(QIODevice::ReadOnly) ? QString::fromUtf8(f.readAll()).trimmed() : QString(); };
    QStringList r, vistos;
    for (const QString &n : QDir(drm).entryList({QStringLiteral("card?"), QStringLiteral("card??")}, QDir::Dirs | QDir::System, QDir::Name)) {
        const QString d = drm + QLatin1Char('/') + n + QStringLiteral("/device/"), onde = QFileInfo(d).canonicalFilePath(); if (vistos.contains(onde)) continue; vistos << onde;
        const QString v = ler(d + QStringLiteral("vendor")).mid(2).toLower(), a = ler(d + QStringLiteral("device")).mid(2).toLower(); const auto m = QRegularExpression(QStringLiteral("^DRIVER=(.+)$"), QRegularExpression::MultilineOption).match(ler(d + QStringLiteral("uevent"))); const QString drv = m.captured(1);
        if (drv.contains(QLatin1String("virtio")) || drv.contains(QLatin1String("bochs")) || drv.contains(QLatin1String("qxl")) || drv.contains(QLatin1String("vmwgfx")) || drv.contains(QLatin1String("vbox")) || drv.contains(QLatin1String("cirrus"))) { r << QStringLiteral("Placa virtual"); continue; }
        const QString marca = v == QLatin1String("8086") ? QStringLiteral("Intel") : v == QLatin1String("1002") || v == QLatin1String("1022") ? QStringLiteral("AMD") : v == QLatin1String("10de") ? QStringLiteral("NVIDIA") : QString(); QString modelo;
        if (QFile f(base); !v.isEmpty() && f.open(QIODevice::ReadOnly)) {
            bool dentro = false; const QByteArray iv = v.toLatin1() + "  ", ia = "\t" + a.toLatin1() + "  ";
            while (!f.atEnd()) { const QByteArray l = f.readLine(); if (l.startsWith('#') || l.trimmed().isEmpty()) continue; if (l[0] != '\t') { if (dentro) break; dentro = l.startsWith(iv); } else if (dentro && l.startsWith(ia)) { modelo = QString::fromUtf8(l.mid(ia.size())).trimmed(); break; } }
        }
        // "GP107M [GeForce GTX 1050 Mobile]" → o nome que a pessoa conhece é o dos colchetes
        if (const auto c = QRegularExpression(QStringLiteral("\\[([^\\]]+)\\]")).match(modelo); c.hasMatch()) modelo = c.captured(1);
        if (modelo.startsWith(marca + QLatin1Char(' '))) modelo.remove(0, marca.size() + 1);
        if (modelo.isEmpty()) modelo = marca.isEmpty() ? (drv.isEmpty() ? QString() : drv) : QStringLiteral("(modelo %1)").arg(a); const QString t = (marca + QLatin1Char(' ') + modelo).trimmed(); if (!t.isEmpty()) r << t;
    }
    return r;
}
