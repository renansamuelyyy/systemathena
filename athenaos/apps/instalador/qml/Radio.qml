import QtQuick

// Bolinha de escolha do desenho: ligada = 18 px azul com miolo branco; desligada = anel de 16 px
Item {
    id: r
    property bool ligado: false
    property color cor: Tema.destaque
    width: 18; height: 18
    Rectangle { visible: r.ligado; anchors.fill: parent; radius: 9; color: r.cor
        Rectangle { anchors.centerIn: parent; width: 7; height: 7; radius: 3.5; color: "#fff" } }
    Rectangle { visible: !r.ligado; anchors.centerIn: parent; width: 16; height: 16; radius: 8; color: "transparent"; border { width: 1.5; color: Tema.tx3 } }
}
