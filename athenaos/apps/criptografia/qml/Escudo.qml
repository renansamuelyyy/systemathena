import QtQuick

// Escudo do cofre forte (quadrado roxo com o escudo branco e o "check" recortado na cor do fundo)
Rectangle {
    id: e
    property int lado: 96
    property color cor: "#5E5CE6"
    width: lado; height: lado
    radius: Math.round(lado * .27)
    color: cor
    Simbolo { anchors.centerIn: parent; nome: "escudo"; tamanho: Math.round(e.lado * .58); cor: "#FFFFFF" }
    Simbolo { anchors.centerIn: parent; anchors.verticalCenterOffset: -Math.round(e.lado * .02); nome: "check"; tamanho: Math.round(e.lado * .3); cor: e.cor }
}
