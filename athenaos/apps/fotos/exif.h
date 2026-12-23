#pragma once
// EXIF lido direto do arquivo (só o começo dele), sem carregar biblioteca nenhuma: data, câmera e local da foto.
#include <QByteArray>
#include <QString>

struct Exif {
    qint64 data = 0;          // ms, hora local
    QString camera;
    double abertura = 0, exposicao = 0, foco = 0;
    int iso = 0;
    bool local = false;
    double lat = 0, lon = 0;
};
Exif lerExif(const QString &caminho);
// põe em "destino" (JPEG recém-gravado) o EXIF do JPEG "origem", já com a rotação zerada
bool copiarExif(const QString &origem, const QString &destino);
