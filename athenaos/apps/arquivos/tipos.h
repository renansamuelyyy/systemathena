#pragma once
// O tipo de um arquivo dito de um jeito só, na lista e nas Informações: "Foto JPEG", "Vídeo MP4", "Música MP3", "Documento PDF"
#include <QHash>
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
    static const QHash<QString, QString> meus{{QStringLiteral("message/rfc822"), QStringLiteral("E-mail")}, {QStringLiteral("text/x-log"), QStringLiteral("Registro de um programa")}, {QStringLiteral("application/x-subrip"), QStringLiteral("Legenda")}, {QStringLiteral("text/vtt"), QStringLiteral("Legenda")}, {QStringLiteral("text/csv"), QStringLiteral("Tabela CSV")},
        {QStringLiteral("text/markdown"), QStringLiteral("Texto Markdown")}, {QStringLiteral("text/html"), QStringLiteral("Página da internet")}, {QStringLiteral("application/json"), QStringLiteral("Dados JSON")}, {QStringLiteral("application/xml"), QStringLiteral("Dados XML")}, {QStringLiteral("text/calendar"), QStringLiteral("Agenda")}, {QStringLiteral("text/vcard"), QStringLiteral("Contato")},
        {QStringLiteral("application/vnd.oasis.opendocument.text"), QStringLiteral("Documento ODT")}, {QStringLiteral("application/vnd.oasis.opendocument.spreadsheet"), QStringLiteral("Planilha ODS")}, {QStringLiteral("application/vnd.oasis.opendocument.presentation"), QStringLiteral("Apresentação ODP")},
        {QStringLiteral("application/vnd.openxmlformats-officedocument.wordprocessingml.document"), QStringLiteral("Documento Word")}, {QStringLiteral("application/msword"), QStringLiteral("Documento Word")}, {QStringLiteral("application/vnd.openxmlformats-officedocument.spreadsheetml.sheet"), QStringLiteral("Planilha Excel")}, {QStringLiteral("application/vnd.ms-excel"), QStringLiteral("Planilha Excel")},
        {QStringLiteral("application/vnd.openxmlformats-officedocument.presentationml.presentation"), QStringLiteral("Apresentação PowerPoint")}, {QStringLiteral("application/vnd.ms-powerpoint"), QStringLiteral("Apresentação PowerPoint")}, {QStringLiteral("application/epub+zip"), QStringLiteral("Livro EPUB")}, {QStringLiteral("application/x-bittorrent"), QStringLiteral("Torrent")},
        {QStringLiteral("application/zip"), QStringLiteral("Arquivo ZIP")}, {QStringLiteral("application/x-7z-compressed"), QStringLiteral("Arquivo 7Z")}, {QStringLiteral("application/vnd.rar"), QStringLiteral("Arquivo RAR")}, {QStringLiteral("application/x-compressed-tar"), QStringLiteral("Arquivo TAR.GZ")}, {QStringLiteral("application/x-tar"), QStringLiteral("Arquivo TAR")},
        {QStringLiteral("application/x-cd-image"), QStringLiteral("Imagem de disco ISO")}, {QStringLiteral("application/vnd.efi.iso"), QStringLiteral("Imagem de disco ISO")}, {QStringLiteral("application/vnd.appimage"), QStringLiteral("Programa AppImage")}, {QStringLiteral("application/vnd.debian.binary-package"), QStringLiteral("Programa DEB")}, {QStringLiteral("application/x-shellscript"), QStringLiteral("Script")}, {QStringLiteral("application/octet-stream"), QStringLiteral("Arquivo")},
        {QStringLiteral("application/x-desktop"), QStringLiteral("Atalho")}, {QStringLiteral("font/ttf"), QStringLiteral("Fonte")}, {QStringLiteral("font/otf"), QStringLiteral("Fonte")}, {QStringLiteral("application/x-ms-dos-executable"), QStringLiteral("Programa do Windows")}, {QStringLiteral("application/vnd.microsoft.portable-executable"), QStringLiteral("Programa do Windows")}, {QStringLiteral("application/x-msi"), QStringLiteral("Instalador do Windows")}};
    if (const auto m = meus.constFind(mime); m != meus.cend()) return *m;
    if (mime == QLatin1String("application/pdf")) return QStringLiteral("Documento PDF");
    QString c = comentario; if (!c.isEmpty()) c[0] = c[0].toUpper(); return c;
}
}
