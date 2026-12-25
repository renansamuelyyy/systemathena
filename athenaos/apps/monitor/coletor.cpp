#include "coletor.h"
#include <QDBusConnectionInterface>
#include <QDBusMessage>
#include <QDBusReply>
#include <QDBusVariant>
#include <QDateTime>
#include <QDir>
#include <QFile>
#include <QFileInfo>
#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>
#include <QRegularExpression>
#include <dirent.h>
#include <fcntl.h>
#include <sys/stat.h>
#include <unistd.h>

static QByteArray ler(const char *c, qsizetype max = 8192) { const int f = ::open(c, O_RDONLY | O_CLOEXEC); if (f < 0) return {}; QByteArray b(max, Qt::Uninitialized); qsizetype n = 0; for (ssize_t k; n < max && (k = ::read(f, b.data() + n, size_t(max - n))) > 0;) n += k; ::close(f); b.resize(n); return b; }
// "app-firefox\x2desr-1234.scope", "app-flatpak-com.discordapp.Discord-9.scope", "app-org.kde.konsole@a1b2.service" → o nome do .desktop
static QString doGrupo(const QByteArray &cg)
{
    const qsizetype i = cg.lastIndexOf("/app-"); if (i < 0) return {}; QString u = QString::fromUtf8(cg.mid(i + 1)).section(QLatin1Char('/'), 0, 0).trimmed(); static const QRegularExpression esc(QStringLiteral("\\\\x([0-9a-f]{2})"));
    if (u.endsWith(QLatin1String(".scope"))) { u.chop(6); u.remove(QRegularExpression(QStringLiteral("-[0-9a-f]+$"))); } else if (u.endsWith(QLatin1String(".service"))) { u.chop(8); u = u.section(QLatin1Char('@'), 0, 0); } else return {};
    u.remove(0, 4); for (const char *p : {"flatpak-", "gnome-", "KDE-", "dde-"}) if (u.startsWith(QLatin1String(p))) u.remove(0, qstrlen(p));
    for (auto m = esc.match(u); m.hasMatch(); m = esc.match(u)) u.replace(m.capturedStart(), 4, QChar(m.captured(1).toInt(nullptr, 16))); return u;
}
void Coletor::medir()
{
    Retrato r; const qint64 pg = ::sysconf(_SC_PAGESIZE); const uid_t eu = ::getuid(); r.nucleos = int(qMax(1L, ::sysconf(_SC_NPROCESSORS_ONLN))); ++m_vez;
    { const auto c = ler("/proc/stat", 512).split('\n').value(0).simplified().split(' '); quint64 t = 0; for (int i = 1; i < c.size() && i <= 8; ++i) t += c[i].toULongLong(); const quint64 o = c.value(4).toULongLong() + c.value(5).toULongLong(); if (m_total && t > m_total) r.cpu = qBound(0., 100. * (1. - double(o - m_ocioso) / double(t - m_total)), 100.); const quint64 dt = m_total ? t - m_total : 0; m_total = t; m_ocioso = o;
      QHash<QByteArray, qint64> m; for (const QByteArray &l : ler("/proc/meminfo").split('\n')) { const qsizetype k = l.indexOf(':'); if (k > 0) m[l.left(k)] = l.mid(k + 1).simplified().split(' ').value(0).toLongLong() * 1024; } r.total = m["MemTotal"]; r.usada = r.total - m["MemAvailable"]; r.trocaTotal = m["SwapTotal"]; r.troca = r.trocaTotal - m["SwapFree"];
      QHash<int, Antes> novo; int lidos = 0; const bool primeira = m_antes.isEmpty(); DIR *d = ::opendir("/proc"); if (!d) return;
      for (dirent *e; (e = ::readdir(d));) {
          const int pid = atoi(e->d_name); if (pid <= 0) continue; char c[64]; snprintf(c, sizeof c, "/proc/%d/stat", pid); const QByteArray s = ler(c, 1024); const qsizetype f = s.lastIndexOf(')'), a = s.indexOf('('); if (f < 0) continue; const auto k = s.mid(f + 2).split(' ');
          Proc p; p.pid = pid; p.pai = k.value(1).toInt(); if (pid == 2 || p.pai == 2) continue; p.nome = QString::fromUtf8(s.mid(a + 1, f - a - 1)); p.tempo = k.value(11).toULongLong() + k.value(12).toULongLong(); p.inicio = k.value(19).toULongLong();
          snprintf(c, sizeof c, "/proc/%d", pid); struct stat st; if (::stat(c, &st) != 0) continue; p.dono = st.st_uid; snprintf(c, sizeof c, "/proc/%d/statm", pid); const auto sm = ler(c, 256).split(' '); const qint64 rss = sm.value(1).toLongLong() * pg, dividida = sm.value(2).toLongLong() * pg; if (!rss) continue;
          Antes n = m_antes.value(pid); if (n.inicio != p.inicio) n = {}; if (n.inicio && dt) p.cpu = qMin(100., 100. * double(p.tempo - n.tempo) / double(dt));
          if (p.dono == eu && (n.pss < 0 || qAbs(rss - n.rss) > qMax<qint64>(n.rss / 25, 1 << 20) || n.idade > 10) && (primeira || n.pss < 0 || lidos < 24)) { snprintf(c, sizeof c, "/proc/%d/smaps_rollup", pid); const QByteArray b = ler(c, 4096); const qsizetype i = b.indexOf("\nPss:"); if (i >= 0) { n.pss = b.mid(i + 5, 40).simplified().split(' ').value(0).toLongLong() * 1024; ++lidos; n.idade = 0; n.rss = rss; } }
          p.mem = n.pss >= 0 ? n.pss : qMax<qint64>(0, rss - dividida) + dividida / 8; if (n.pss < 0) n.rss = rss; ++n.idade; n.tempo = p.tempo; n.inicio = p.inicio; novo[pid] = n;
          snprintf(c, sizeof c, "/proc/%d/cgroup", pid); const QByteArray cg = ler(c, 1024); p.unidade = doGrupo(cg.mid(cg.indexOf("0::")).split('\n').value(0));
          snprintf(c, sizeof c, "/proc/%d/cmdline", pid); QByteArray cl = ler(c, 1024); p.comando = QString::fromUtf8(cl.replace('\0', ' ')).trimmed(); r.procs << p;
      }
      ::closedir(d); m_antes = novo; }
    quemToca(r); abasDoFirefox(r); Q_EMIT pronto(r);
}

// quem está tocando agora (MPRIS): processo → título
void Coletor::quemToca(Retrato &r)
{
    auto b = QDBusConnection::sessionBus(); const auto i = b.interface(); if (!i) return; const auto chama = [&](const QString &s, const QString &c, const QString &in, const QString &me, const QVariantList &a) { auto m = QDBusMessage::createMethodCall(s, c, in, me); m.setArguments(a); m.setAutoStartService(false); return b.call(m, QDBus::Block, 250); };
    const auto l = chama(QStringLiteral("org.freedesktop.DBus"), QStringLiteral("/"), QStringLiteral("org.freedesktop.DBus"), QStringLiteral("ListNames"), {});
    for (const QString &n : l.arguments().value(0).toStringList()) {
        if (!n.startsWith(QLatin1String("org.mpris.MediaPlayer2.")) || n.endsWith(QLatin1String("plasma-browser-integration"))) continue;
        const auto e = chama(n, QStringLiteral("/org/mpris/MediaPlayer2"), QStringLiteral("org.freedesktop.DBus.Properties"), QStringLiteral("Get"), {QStringLiteral("org.mpris.MediaPlayer2.Player"), QStringLiteral("PlaybackStatus")}); if (e.arguments().value(0).value<QDBusVariant>().variant().toString() != QLatin1String("Playing")) continue;
        const auto p = chama(QStringLiteral("org.freedesktop.DBus"), QStringLiteral("/"), QStringLiteral("org.freedesktop.DBus"), QStringLiteral("GetConnectionUnixProcessID"), {n}); if (const int pid = p.arguments().value(0).toInt()) r.tocando[pid] = n;
    }
}

// o Firefox grava as abas abertas a cada 15 segundos (recovery.jsonlz4): dá para contar sem entrar nele
static QByteArray abrirLz4(const QByteArray &e)
{
    if (!e.startsWith("mozLz40")) return {}; const auto *p = reinterpret_cast<const uchar *>(e.constData()) + 12, *fim = reinterpret_cast<const uchar *>(e.constData()) + e.size(); const auto *t = reinterpret_cast<const uchar *>(e.constData()) + 8; const quint32 n = t[0] | t[1] << 8 | t[2] << 16 | quint32(t[3]) << 24; if (n > 64u << 20) return {}; QByteArray s; s.reserve(n);
    const auto mais = [&](int v) { if (v == 15) for (uchar b = 255; b == 255 && p < fim;) { b = *p++; v += b; } return v; };
    while (p < fim) { const uchar k = *p++; const int lit = mais(k >> 4); if (p + lit > fim) return {}; s.append(reinterpret_cast<const char *>(p), lit); p += lit; if (p + 2 > fim) break; const int volta = p[0] | p[1] << 8; p += 2; const int c = mais(k & 15) + 4; if (!volta || volta > s.size() || s.size() + c > qsizetype(n)) return {}; for (int i = 0; i < c; ++i) s.append(s.at(s.size() - volta)); }
    return s;
}
void Coletor::abasDoFirefox(Retrato &r)
{
    bool ha = false; for (const Proc &p : std::as_const(r.procs)) if (p.nome.startsWith(QLatin1String("firefox"))) { ha = true; break; } if (!ha) { m_abas = -1; m_quando = 0; return; }
    QString melhor; qint64 q = 0; for (const QString &b : {QDir::homePath() + QStringLiteral("/.mozilla/firefox"), QDir::homePath() + QStringLiteral("/.var/app/org.mozilla.firefox/.mozilla/firefox")}) for (const QFileInfo &i : QDir(b).entryInfoList(QDir::Dirs | QDir::NoDotAndDotDot)) { const QFileInfo f(i.filePath() + QStringLiteral("/sessionstore-backups/recovery.jsonlz4")); if (f.exists() && f.lastModified().toMSecsSinceEpoch() > q) { q = f.lastModified().toMSecsSinceEpoch(); melhor = f.filePath(); } }
    if (q && q != m_quando) { m_quando = q; m_abas = -1; QFile f(melhor); if (f.size() < 6 << 20 && f.open(QIODevice::ReadOnly)) { const auto o = QJsonDocument::fromJson(abrirLz4(f.readAll())).object(); if (!o.isEmpty()) { int n = 0; for (const auto &w : o[QStringLiteral("windows")].toArray()) n += int(w.toObject()[QStringLiteral("tabs")].toArray().size()); m_abas = n; } } }
    r.abas = m_abas;
}
