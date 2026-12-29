#pragma once
// O pendrive ao vivo, sem o espaço que guarda: tudo o que a pessoa fez some ao desligar. Aqui se conta o que ela perderia (a tela de
// desligar avisa) e quais pastas têm algo dela (o Arquivos copia). Conta só o que apareceu depois que a sessão começou.
#include <QDateTime>
#include <QDir>
#include <QDirIterator>
#include <QElapsedTimer>
#include <QFile>
#include <QFileInfo>
#include <QStandardPaths>
#include <QStringList>
#include <sys/stat.h>

namespace SoAqui
{
// SOMENTE TESTE: ATHENA_TESTE_VIVO=1 finge o pendrive sem guardar
inline bool vivoSemGuardar()
{
    if (qEnvironmentVariableIsSet("ATHENA_TESTE_VIVO")) return true;
    if (!QFile::exists(QStringLiteral("/etc/athena/ao-vivo"))) return false;
    QFile m(QStringLiteral("/proc/mounts")); return !(m.open(QIODevice::ReadOnly) && m.readAll().contains(" /run/live/persistence"));
}
// quando a sessão começou: a hora em que nasceu a tomada do D-Bus dela
inline qint64 comeco()
{
    const QByteArray r = qgetenv("XDG_RUNTIME_DIR"); struct stat s;
    for (const char *f : {"/bus", "/systemd/private", ""}) if (!r.isEmpty() && ::stat(QByteArray(r + f).constData(), &s) == 0) return qint64(s.st_ctim.tv_sec);
    return 0;
}
inline bool nova(const QString &arq, qint64 desde) { struct stat s; return ::lstat(QFile::encodeName(arq).constData(), &s) == 0 && !S_ISLNK(s.st_mode) && qint64(s.st_ctim.tv_sec) > desde; }
struct Conta { int arquivos = 0; qint64 bytes = 0; int apps = 0; QStringList pastas; };      // pastas: o que está direto na pasta pessoal e tem algo novo
inline Conta contar()
{
    Conta c; const qint64 desde = comeco(); QElapsedTimer t; t.start();
    const auto conta = [&c, desde](const QString &a, qint64 tam) { if (a.endsWith(QLatin1String(".desktop")) || !nova(a, desde)) return false; ++c.arquivos; c.bytes += tam; return true; };
    for (const QFileInfo &f : QDir::home().entryInfoList(QDir::Files | QDir::Dirs | QDir::NoDotAndDotDot | QDir::NoSymLinks)) {       // (os que começam com ponto ficam de fora)
        if (f.isFile()) { if (conta(f.absoluteFilePath(), f.size())) c.pastas << f.absoluteFilePath(); continue; }
        bool tem = false; QDirIterator d(f.absoluteFilePath(), QDir::Files | QDir::NoSymLinks, QDirIterator::Subdirectories);
        while (d.hasNext() && t.elapsed() < 6000) { d.next(); if (conta(d.filePath(), d.fileInfo().size())) tem = true; }
        if (tem) c.pastas << f.absoluteFilePath();
    }
    for (const QString &p : {QStringLiteral("/var/lib/flatpak/app"), QDir::homePath() + QStringLiteral("/.local/share/flatpak/app")}) for (const QFileInfo &f : QDir(p).entryInfoList(QDir::Dirs | QDir::NoDotAndDotDot)) if (nova(f.absoluteFilePath(), desde)) ++c.apps;
    for (const QString &p : {QStringLiteral("/usr/share/applications"), QDir::homePath() + QStringLiteral("/.local/share/applications")}) for (const QFileInfo &f : QDir(p).entryInfoList({QStringLiteral("*.desktop")}, QDir::Files | QDir::NoSymLinks)) {
        if (!nova(f.absoluteFilePath(), desde)) continue; QFile a(f.absoluteFilePath()); if (!a.open(QIODevice::ReadOnly)) continue; const QByteArray t = a.readAll(); if (t.contains("\nType=Application") && !t.contains("\nNoDisplay=true")) ++c.apps;
    }
    return c;
}
}
