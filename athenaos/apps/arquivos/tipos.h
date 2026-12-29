#pragma once
// O tipo de um arquivo dito de um jeito só, na lista e nas Informações: "Foto JPEG", "Vídeo MP4", "Música MP3", "Documento PDF"
#include <QString>

namespace Tipos
{
inline QString nome(const QString &mime, const QString &comentario, const QString &sufixo)
{
    QString f = sufixo.toUpper(); if (f == QLatin1String("JPG")) f = QStringLiteral("JPEG"); if (f == QLatin1String("TIF")) f = QStringLiteral("TIFF"); if (f == QLatin1String("HEIF")) f = QStringLiteral("HEIC"); if (f == QLatin1String("SVGZ")) f = QStringLiteral("SVG");
    const auto com = [&](const char *t) { return (QString::fromUtf8(t) + QLatin1Char(' ') + (f.size() <= 5 ? f : QString())).trimmed(); };
    if (mime.startsWith(QLatin1String("image/svg"))) return com("Desenho");
    if (mime.startsWith(QLatin1String("image/"))) return com("Foto");
    if (mime.startsWith(QLatin1String("video/"))) return com("Vídeo");
    if (mime.startsWith(QLatin1String("audio/"))) return com("Música");
    if (mime == QLatin1String("text/plain")) return QStringLiteral("Texto");
    if (mime == QLatin1String("application/pdf")) return QStringLiteral("Documento PDF");
    QString c = comentario; if (!c.isEmpty()) c[0] = c[0].toUpper(); return c;
}
}
