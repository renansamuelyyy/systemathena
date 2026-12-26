#include "midia.h"
#include <QCryptographicHash>
#include <QDateTime>
#include <QDir>
#include <QFileInfo>
#include <QLibrary>
#include <QMutex>
#include <QSaveFile>
#include <QStandardPaths>
#include <sys/stat.h>

// vídeo e música: tamanho e duração, pela mesma biblioteca do Fotos (só entra na memória se precisar)
static QLibrary &biblioteca()
{
    static QLibrary l(qEnvironmentVariable("ATHENA_FOTOS_VIDEO", QStringLiteral(ATHENA_LIB "/libathena-fotos-video.so")));
    static QMutex m; QMutexLocker t(&m);
    if (!l.isLoaded()) l.load();
    return l;
}
InfoVideo Midia::info(const QString &c)
{
    InfoVideo r;
    if (auto f = reinterpret_cast<FnInfoVideo>(biblioteca().resolve("athena_video_info"))) f(c, &r);
    return r;
}

QImage Midia::quadro(const QString &video, int lado)
{
    const QFileInfo fi(video);
    static const QString pasta = [] { const QString p = QStandardPaths::writableLocation(QStandardPaths::GenericCacheLocation) + QStringLiteral("/athena/miniaturas"); QDir().mkpath(p); return p; }();
    const int guardado = lado <= 320 ? 320 : 640;
    const QByteArray chave = QCryptographicHash::hash((fi.absoluteFilePath() + QLatin1Char('|') + QString::number(fi.lastModified().toMSecsSinceEpoch()) + QLatin1Char('|') + QString::number(fi.size())).toUtf8(), QCryptographicHash::Md5).toHex();
    const QString arq = pasta + QLatin1Char('/') + QString::fromLatin1(chave) + (guardado == 320 ? QStringLiteral("-p.jpg") : QStringLiteral("-g.jpg"));
    // só guarda o que está no mesmo disco da pasta pessoal: vídeo de um cofre ou de um pendrive não deixa cópia aqui
    struct stat a, b; const bool guarda = stat(QFile::encodeName(video).constData(), &a) == 0 && stat(QFile::encodeName(pasta).constData(), &b) == 0 && a.st_dev == b.st_dev;
    QImage i; if (guarda) i.load(arq);
    if (!i.isNull() || (guarda && QFile::exists(arq + QStringLiteral(".nao")))) return i;
    if (auto f = reinterpret_cast<FnQuadroVideo>(biblioteca().resolve("athena_video_quadro"))) f(video, guardado, &i);
    if (!guarda) return i;
    if (!i.isNull()) { QSaveFile s(arq); if (s.open(QIODevice::WriteOnly) && i.convertToFormat(QImage::Format_RGB32).save(&s, "JPG", 84)) s.commit(); }
    else { QFile n(arq + QStringLiteral(".nao")); (void)n.open(QIODevice::WriteOnly); }       // vídeo que não abre: não tenta de novo a cada visita
    return i;
}
