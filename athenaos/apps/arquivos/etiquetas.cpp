#include "etiquetas.h"

#include <QDir>
#include <QDirIterator>
#include <QFile>
#include <cerrno>
#include <sys/xattr.h>

namespace
{
const char *ATRIBUTO = "user.xdg.tags";
}

namespace Etiquetas
{
QStringList nomes() { return {QStringLiteral("Importante"), QStringLiteral("Trabalho"), QStringLiteral("Pessoal")}; }

QString cor(const QString &e)
{
    if (e == QLatin1String("Importante")) return QStringLiteral("#FF3B30");
    if (e == QLatin1String("Trabalho")) return QStringLiteral("#007AFF");
    if (e == QLatin1String("Pessoal")) return QStringLiteral("#34C759");
    if (e == QLatin1String("Laranja")) return QStringLiteral("#FF9500");
    if (e == QLatin1String("Amarela")) return QStringLiteral("#FFCC00");
    if (e == QLatin1String("Roxa")) return QStringLiteral("#AF52DE");
    return QStringLiteral("#8E8E93");
}
// na ordem do desenho: vermelha, laranja, amarela, verde, azul, roxa e cinza
QStringList todas()
{
    return {QStringLiteral("Importante"), QStringLiteral("Laranja"), QStringLiteral("Amarela"), QStringLiteral("Pessoal"), QStringLiteral("Trabalho"), QStringLiteral("Roxa"), QStringLiteral("Cinza")};
}
QStringList coresTodas()
{
    QStringList r;
    for (const QString &e : todas()) r << cor(e);
    return r;
}

QStringList doArquivo(const QString &caminho)
{
    if (caminho.isEmpty()) return {};
    const QByteArray c = QFile::encodeName(caminho);
    char buf[1024];
    const ssize_t n = getxattr(c.constData(), ATRIBUTO, buf, sizeof buf);
    if (n <= 0) return {};
    return QString::fromUtf8(buf, int(n)).split(QLatin1Char(','), Qt::SkipEmptyParts);
}

QStringList coresDe(const QString &caminho)
{
    QStringList r;
    for (const QString &e : doArquivo(caminho)) r.append(cor(e.trimmed()));
    return r;
}

bool definir(const QString &caminho, const QStringList &etiquetas)
{
    const QByteArray c = QFile::encodeName(caminho);
    if (etiquetas.isEmpty()) return removexattr(c.constData(), ATRIBUTO) == 0 || errno == ENODATA;
    const QByteArray v = etiquetas.join(QLatin1Char(',')).toUtf8();
    return setxattr(c.constData(), ATRIBUTO, v.constData(), size_t(v.size()), 0) == 0;
}

QList<QUrl> procurar(const QString &etiqueta)
{
    QList<QUrl> r;
    QDirIterator it(QDir::homePath(), QDir::AllEntries | QDir::NoDotAndDotDot, QDirIterator::Subdirectories);
    int vistos = 0;
    while (it.hasNext() && vistos < 200000) {
        const QString p = it.next();
        ++vistos;
        if (it.fileName().startsWith(QLatin1Char('.'))) continue;
        if (p.contains(QLatin1String("/."))) continue;          // nada dentro de pastas ocultas
        if (doArquivo(p).contains(etiqueta)) r.append(QUrl::fromLocalFile(p));
    }
    return r;
}
}
