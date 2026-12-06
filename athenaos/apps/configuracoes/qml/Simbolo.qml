import QtQuick

// Ícone do desenho (SVG) já pintado na cor pedida
Image {
    id: s
    property string nome
    property int tamanho: 16
    property color cor: Tema.tx
    width: tamanho; height: tamanho
    sourceSize: Qt.size(tamanho * 2, tamanho * 2)
    source: nome ? "image://simbolo/" + nome + "/" + String(cor).slice(1) : ""
    smooth: true
    cache: true
}
