#pragma once
// Uma foto (ou vídeo) da biblioteca e as contas de data e de tipo de arquivo.
#include <QDateTime>
#include <QFileInfo>
#include <QRegularExpression>
#include <QSet>
#include <QString>

struct Foto {
    enum Marca : quint8 { DaCamera = 1, Print = 2, Apagada = 4, Avulsa = 8 };
    QString caminho;
    qint64 tamanho = 0;
    qint64 mtime = 0;        // ms
    qint64 data = 0;         // ms: quando foi tirada (EXIF, nome do arquivo ou data do arquivo)
    int w = 0, h = 0;        // já na posição certa (com a rotação do EXIF)
    qint32 duracao = 0;      // ms (vídeo)
    quint64 dhash = 0;       // "impressão" da imagem, para achar repetidas
    quint32 tom = 0;         // cor média e o quanto é colorida (uma cópia em preto e branco não é repetida)
    bool temHash = false;
    bool video = false;
    bool viva = true;        // continua na biblioteca
    quint8 marcas = 0;
    qreal proporcao() const { return w > 0 && h > 0 ? qreal(w) / h : 1.5; }
};

inline const QSet<QString> &extensoesFoto()
{
    static const QSet<QString> s{QStringLiteral("jpg"), QStringLiteral("jpeg"), QStringLiteral("jpe"), QStringLiteral("jfif"), QStringLiteral("png"),
        QStringLiteral("webp"), QStringLiteral("gif"), QStringLiteral("bmp"), QStringLiteral("tif"), QStringLiteral("tiff"), QStringLiteral("heic"),
        QStringLiteral("heif"), QStringLiteral("avif"), QStringLiteral("jxl"), QStringLiteral("svg"), QStringLiteral("svgz"), QStringLiteral("ico"), QStringLiteral("jp2"),
        QStringLiteral("qoi"), QStringLiteral("tga"), QStringLiteral("ppm"), QStringLiteral("pgm"), QStringLiteral("pbm"), QStringLiteral("xpm"), QStringLiteral("xbm"),
        QStringLiteral("exr"), QStringLiteral("psd"), QStringLiteral("xcf"), QStringLiteral("dds"), QStringLiteral("pcx"),
        QStringLiteral("cr2"), QStringLiteral("cr3"), QStringLiteral("nef"), QStringLiteral("arw"), QStringLiteral("dng"), QStringLiteral("rw2"), QStringLiteral("orf"), QStringLiteral("raf")};
    return s;
}
inline const QSet<QString> &extensoesVideo()
{
    static const QSet<QString> s{QStringLiteral("mp4"), QStringLiteral("m4v"), QStringLiteral("mov"), QStringLiteral("mkv"), QStringLiteral("webm"), QStringLiteral("avi"),
        QStringLiteral("3gp"), QStringLiteral("mpg"), QStringLiteral("mpeg"), QStringLiteral("wmv"), QStringLiteral("flv"), QStringLiteral("ogv"), QStringLiteral("mts"), QStringLiteral("m2ts")};
    return s;
}
inline bool ehVideo(const QString &c) { return extensoesVideo().contains(QFileInfo(c).suffix().toLower()); }
inline bool ehFoto(const QString &c) { return extensoesFoto().contains(QFileInfo(c).suffix().toLower()); }

// data no nome do arquivo: IMG_20261223_164200, IMG-20261223-WA0001, 2026-12-23 16.42.00, Foto 2026-12-23…
inline qint64 dataDoNome(const QString &nome)
{
    static const QRegularExpression re(QStringLiteral("(?<!\\d)((?:19|20)\\d{2})[-_.]?(0[1-9]|1[0-2])[-_.]?(0[1-9]|[12]\\d|3[01])(?:[ _T-]+(?:às |at )?([01]\\d|2[0-3])[-_.:h]?([0-5]\\d)(?:[-_.:m]?([0-5]\\d))?)?(?!\\d{5})"));
    const auto m = re.match(nome);
    if (!m.hasMatch()) return 0;
    const QDate d(m.captured(1).toInt(), m.captured(2).toInt(), m.captured(3).toInt());
    if (!d.isValid() || d > QDate::currentDate().addDays(1)) return 0;
    const QTime t = m.captured(4).isEmpty() ? QTime(12, 0) : QTime(m.captured(4).toInt(), m.captured(5).toInt(), m.captured(6).toInt());
    return QDateTime(d, t).toMSecsSinceEpoch();
}
