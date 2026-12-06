import QtQuick

// Título de seção: 13 px, peso 650, margem 22 em cima, 8 embaixo, 2 à esquerda
Text {
    property int acima: 22
    property int abaixo: 8
    width: parent ? parent.width : 0
    topPadding: acima
    bottomPadding: abaixo
    leftPadding: 2
    font { family: Tema.fonte; pixelSize: 13; weight: 650 }
    color: Tema.tx
}
