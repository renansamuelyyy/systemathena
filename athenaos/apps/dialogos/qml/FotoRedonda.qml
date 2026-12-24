import QtQuick

// Foto já cortada, com os cantos redondos recortados por quem lê a foto (sem efeito nem camada na placa de vídeo)
Image {
    property string caminho
    property int raio: 10
    sourceSize: Qt.size(width * 2, height * 2)
    source: caminho ? "image://miniatura/" + raio * 2 + "/" + encodeURIComponent(caminho) : ""
    asynchronous: true
    fillMode: Image.PreserveAspectCrop
    smooth: true
}
