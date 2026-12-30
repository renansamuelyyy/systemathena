#pragma once
// O pendrive ao vivo, sem o espaço que guarda: tudo o que a pessoa fez some ao desligar. Aqui se conta o que ela perderia (a tela de
// desligar avisa) e quais pastas têm algo dela (o Arquivos copia). Conta só o que apareceu depois que a sessão começou.
#include <QDateTime>
#include <QDir>
#include <QDirIterator>
#include <QElapsedTimer>
#include <QFile>
#include <QFileInfo>
#include <QRegularExpression>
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
// pastas: o que está direto na pasta pessoal e tem algo novo; dosApps: as pastas dos apps (Notas, Calendário, Cofres…) com algo da pessoa
struct Conta {
    int arquivos = 0; qint64 bytes = 0; int apps = 0; QStringList pastas; int notas = 0, compromissos = 0; QStringList lembretes, dosApps;
    bool vazia() const { return !arquivos && !notas && !compromissos && lembretes.isEmpty() && dosApps.isEmpty(); }
    // "3 arquivos (83 KB), 1 nota e 2 compromissos"
    QString frase(bool comApps, const QString &tamanho) const
    {
        QStringList p; const auto n = [&p](qsizetype q, const char *um, const char *varios) { if (q > 0) p << (q == 1 ? QStringLiteral("1 ") + QString::fromUtf8(um) : QString::number(q) + QLatin1Char(' ') + QString::fromUtf8(varios)); };
        n(arquivos, "arquivo", "arquivos"); if (arquivos) p.last() += QStringLiteral(" (%1)").arg(tamanho);
        n(notas, "nota", "notas"); n(compromissos, "compromisso", "compromissos"); n(lembretes.size(), "lembrete", "lembretes"); if (comApps) n(apps, "app", "apps");
        if (p.isEmpty() && !dosApps.isEmpty()) p << QStringLiteral("o que você fez nos apps");
        const QString u = p.isEmpty() ? QString() : p.takeLast(); return p.isEmpty() ? u : p.join(QStringLiteral(", ")) + QStringLiteral(" e ") + u;
    }
};
inline QString casaDosApps() { return QStandardPaths::writableLocation(QStandardPaths::GenericDataLocation) + QStringLiteral("/athena"); }
// os lembretes moram na configuração da área de trabalho
inline QStringList lembretes()
{
    QFile f(QStandardPaths::writableLocation(QStandardPaths::GenericConfigLocation) + QStringLiteral("/plasma-org.kde.plasma.desktop-appletsrc")); QStringList r; if (!f.open(QIODevice::ReadOnly)) return r;
    for (const QByteArray &l : f.readAll().split('\n')) if (l.startsWith("itens=")) { QString s; const QString t = QString::fromUtf8(l.mid(6)); for (qsizetype i = 0; i < t.size(); ++i) { if (t[i] == QLatin1Char('\\') && i + 1 < t.size()) s += t[++i]; else if (t[i] == QLatin1Char(',')) { if (!s.trimmed().isEmpty()) r << s.trimmed(); s.clear(); } else s += t[i]; } if (!s.trimmed().isEmpty()) r << s.trimmed(); }
    return r;
}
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
    // Notas, Calendário, Cofres, álbuns do Fotos, listas do Música… (só o que a pessoa fez: os avisos e as buscas não contam)
    for (const char *n : {"notas", "calendario", "cofres", "fotos", "musica", "editor", "leitor", "copiados"}) {
        const QString p = casaDosApps() + QLatin1Char('/') + QLatin1String(n); bool tem = false; QDirIterator d(p, QDir::Files | QDir::Hidden | QDir::NoSymLinks, QDirIterator::Subdirectories);
        while (d.hasNext() && t.elapsed() < 8000) {
            d.next(); const QString a = d.filePath(); if (!nova(a, desde) || d.fileInfo().size() == 0) continue;
            if (!qstrcmp(n, "notas")) { if (a.endsWith(QLatin1String(".md"))) ++c.notas; tem = true; }
            else if (!qstrcmp(n, "calendario")) { if (!a.endsWith(QLatin1String(".ics"))) continue; QFile f(a); if (f.open(QIODevice::ReadOnly)) if (const auto q = f.readAll().count("BEGIN:VEVENT"); q > 0) { c.compromissos += int(q); tem = true; } }
            else if (!qstrcmp(n, "cofres")) tem = true;
            else if (!qstrcmp(n, "fotos")) tem = tem || a.endsWith(QLatin1String("dados.json")) || a.contains(QLatin1String("/originais/"));
            else if (!qstrcmp(n, "musica")) tem = tem || a.contains(QLatin1String("/listas/"));
            else if (!qstrcmp(n, "editor")) tem = tem || a.contains(QLatin1String("/rascunhos/"));
            else if (!qstrcmp(n, "leitor")) tem = tem || a.endsWith(QLatin1String("assinaturas.json"));
            else tem = true;
        }
        if (tem) c.dosApps << p;
    }
    c.lembretes = lembretes();
    for (const QString &p : {QStringLiteral("/var/lib/flatpak/app"), QDir::homePath() + QStringLiteral("/.local/share/flatpak/app")}) for (const QFileInfo &f : QDir(p).entryInfoList(QDir::Dirs | QDir::NoDotAndDotDot)) if (nova(f.absoluteFilePath(), desde)) ++c.apps;
    for (const QString &p : {QStringLiteral("/usr/share/applications"), QDir::homePath() + QStringLiteral("/.local/share/applications")}) for (const QFileInfo &f : QDir(p).entryInfoList({QStringLiteral("*.desktop")}, QDir::Files | QDir::NoSymLinks)) {
        if (!nova(f.absoluteFilePath(), desde)) continue; QFile a(f.absoluteFilePath()); if (!a.open(QIODevice::ReadOnly)) continue; const QByteArray t = a.readAll(); if (t.contains("\nType=Application") && !t.contains("\nNoDisplay=true")) ++c.apps;
    }
    return c;
}
// põe o que é dos apps na pasta de destino com nome de gente: Notas, Calendário, Cofres, Lembretes.txt e, no fim, Dados dos apps.
// Os nomes viram o que qualquer pendrive aceita. Devolve quantos arquivos não foram.
inline int copiarDosApps(const Conta &c, const QString &para)
{
    int falhou = 0; static const QRegularExpression ruim(QStringLiteral("[\\\\:*?\"<>|\\x00-\\x1f]"));
    for (const QString &p : c.dosApps) {
        const QString n = p.section(QLatin1Char('/'), -1); const QString raiz = para + (n == QLatin1String("notas") ? QStringLiteral("/Notas") : n == QLatin1String("calendario") ? QStringLiteral("/Calendário") : n == QLatin1String("cofres") ? QStringLiteral("/Cofres") : QStringLiteral("/Dados dos apps/") + n);
        if (n == QLatin1String("notas")) QDir().mkpath(raiz + QStringLiteral("/.anexos"));      // é por ela que o "Trazer notas…" reconhece as notas da Athena
        QDirIterator d(p, QDir::Files | QDir::Hidden | QDir::NoSymLinks, QDirIterator::Subdirectories);
        while (d.hasNext()) { d.next(); QString rel = QDir(p).relativeFilePath(d.filePath()); rel.replace(ruim, QStringLiteral("-")); const QString a = raiz + QLatin1Char('/') + rel; if (QFile::exists(a)) continue; if (!QDir().mkpath(QFileInfo(a).path()) || !QFile::copy(d.filePath(), a)) { ++falhou; continue; }
            if (QFile f(a); f.open(QIODevice::Append)) f.setFileTime(d.fileInfo().lastModified(), QFileDevice::FileModificationTime); }        // (a nota de semana passada continua sendo da semana passada)
    }
    if (!c.lembretes.isEmpty()) { QFile f(para + QStringLiteral("/Lembretes.txt")); if (!f.open(QIODevice::WriteOnly) || f.write((c.lembretes.join(QStringLiteral("\r\n")) + QStringLiteral("\r\n")).toUtf8()) <= 0) ++falhou; }
    return falhou;
}
}
