import QtQuick

// Chave liga/desliga (40 × 22)
Rectangle {
    id: ch
    property bool ligada: false
    signal alternada(bool ligada)
    width: 40; height: 22; radius: 11
    color: ligada ? Tema.destaque : Tema.chaveOff
    Behavior on color { ColorAnimation { duration: Tema.duracao } }
    Rectangle {
        y: 2
        x: ch.ligada ? 20 : 2
        width: 18; height: 18; radius: 9
        color: "#fff"
        border { width: 1; color: Qt.rgba(0, 0, 0, .06) }
        Behavior on x { NumberAnimation { duration: Tema.duracao; easing.type: Easing.OutCubic } }
    }
    MouseArea { anchors.fill: parent; anchors.margins: -6; onClicked: ch.alternada(!ch.ligada) }
}
