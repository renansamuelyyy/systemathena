#include "rastros.h"
#include <QDBusMessage>
#include <QDBusConnection>
#include <QDir>
#include <QDirIterator>
#include <QFile>
#include <QProcess>
#include <QRegularExpression>
#include <QSaveFile>
#include <QStandardPaths>
#include <QThreadPool>
#include <QUrl>
#include <QtEndian>

namespace
{
// a miniatura guarda de que arquivo ela é (padrão freedesktop: texto "Thumb::URI" dentro do PNG)
QString origemDaMiniatura(const QString &png)
{
    QFile f(png);
    if (!f.open(QIODevice::ReadOnly)) return {};
    const QByteArray d = f.read(64 * 1024);
    if (!d.startsWith("\x89PNG\r\n\x1a\n")) return {};
    int p = 8;
    while (p + 12 <= d.size()) {
        const quint32 n = qFromBigEndian<quint32>(d.constData() + p);
        const QByteArray tipo = d.mid(p + 4, 4);
        if (p + 12 + qint64(n) > d.size()) break;
        if (tipo == "tEXt") {
            const QByteArray c = d.mid(p + 8, int(n));
            const int z = c.indexOf('\0');
            if (z > 0 && c.left(z) == "Thumb::URI") return QUrl::fromEncoded(c.mid(z + 1)).toLocalFile();
        }
        if (tipo == "IDAT" || tipo == "IEND") break;
        p += 12 + int(n);
    }
    return {};
}

bool dentro(const QString &caminho, const QString &pasta) { return caminho == pasta || caminho.startsWith(pasta + QLatin1Char('/')); }

void limpar(const QString &pasta)
{
    QStringList apagar;
    // 1. miniaturas
    const QString cache = QStandardPaths::writableLocation(QStandardPaths::GenericCacheLocation) + QStringLiteral("/thumbnails");
    QDirIterator it(cache, {QStringLiteral("*.png")}, QDir::Files, QDirIterator::Subdirectories);
    while (it.hasNext()) {
        const QString png = it.next();
        if (dentro(origemDaMiniatura(png), pasta)) apagar << png;
    }
    // 2. arquivos recentes (lista do freedesktop e a do KDE)
    const QString dados = QStandardPaths::writableLocation(QStandardPaths::GenericDataLocation);
    QFile xbel(dados + QStringLiteral("/recently-used.xbel"));
    if (xbel.open(QIODevice::ReadOnly)) {
        const QString antes = QString::fromUtf8(xbel.readAll());
        xbel.close();
        const QString href = QString::fromUtf8(QUrl::fromLocalFile(pasta).toEncoded());
        QString depois = antes;
        depois.remove(QRegularExpression(QStringLiteral("[ \\t]*<bookmark href=\"") + QRegularExpression::escape(href)
                                             + QStringLiteral("(/[^\"]*)?\".*?</bookmark>[ \\t]*\\n?"),
                                         QRegularExpression::DotMatchesEverythingOption));
        if (depois != antes) {
            QSaveFile s(xbel.fileName());
            if (s.open(QIODevice::WriteOnly)) { s.write(depois.toUtf8()); s.commit(); }
        }
    }
    QDirIterator rd(dados + QStringLiteral("/RecentDocuments"), {QStringLiteral("*.desktop")}, QDir::Files);
    while (rd.hasNext()) {
        const QString d = rd.next();
        QFile f(d);
        if (!f.open(QIODevice::ReadOnly)) continue;
        const QString t = QString::fromUtf8(f.readAll());
        const QRegularExpressionMatch m = QRegularExpression(QStringLiteral("^URL(\\[\\$e\\])?=(.*)$"), QRegularExpression::MultilineOption).match(t);
        if (!m.hasMatch()) continue;
        QString u = m.captured(2).trimmed();
        const QString local = u.startsWith(QLatin1String("file:")) ? QUrl(u).toLocalFile() : u;
        if (dentro(local, pasta)) apagar << d;
    }
    // 3. histórico de uso do KDE (o que foi aberto e quando)
    QDBusMessage m = QDBusMessage::createMethodCall(QStringLiteral("org.kde.ActivityManager"), QStringLiteral("/ActivityManager/Resources/Scoring"),
                                                    QStringLiteral("org.kde.ActivityManager.ResourcesScoring"), QStringLiteral("DeleteStatsForResource"));
    for (const QString &padrao : {pasta, pasta + QStringLiteral("/*"), QString::fromUtf8(QUrl::fromLocalFile(pasta).toEncoded()) + QStringLiteral("/*")}) {
        m.setArguments({QStringLiteral(":any"), QStringLiteral(":any"), padrao});
        QDBusConnection::sessionBus().call(m, QDBus::Block, 3000);
    }
    if (apagar.isEmpty()) return;
    const QString prog = QStandardPaths::findExecutable(QStringLiteral("athena-apagar"));
    if (!prog.isEmpty()) QProcess::execute(prog, QStringList{QStringLiteral("--")} + apagar);
    else for (const QString &a : std::as_const(apagar)) QFile::remove(a);
}
}

void limparRastros(const QString &pastaDoCofre)
{
    const QString pasta = QDir::cleanPath(pastaDoCofre);
    if (pasta.isEmpty() || pasta == QDir::homePath()) return;
    QThreadPool::globalInstance()->start([pasta] { limpar(pasta); });
}

void limparRastrosAgora(const QString &pastaDoCofre)
{
    const QString pasta = QDir::cleanPath(pastaDoCofre);
    if (pasta.isEmpty() || pasta == QDir::homePath()) return;
    limpar(pasta);
}
