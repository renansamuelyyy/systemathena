import QtQuick

// Título de seção do desenho: 600 13px, margem 18 em cima, 8 embaixo, 2 à esquerda
Text {
    property int acima: 18
    property int abaixo: 8
    width: parent ? parent.width : 0
    topPadding: acima
    bottomPadding: abaixo
    leftPadding: 2
    font { family: Tema.fonte; pixelSize: 13; weight: 600 }
    color: Tema.tx
}
