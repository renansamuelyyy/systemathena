import QtQuick

// Chave liga/desliga do desenho dos apps (38 × 22, bolinha de 18 com sombra 0 1px 2px)
Rectangle {
    id: ch
    property bool ligada: false
    signal alternada(bool ligada)
    width: 38; height: 22; radius: 11
    color: ligada ? Tema.destaque : Tema.chaveOff
    Behavior on color { ColorAnimation { duration: Tema.duracao } }
    Rectangle { x: bola.x; y: bola.y + 1; width: 18; height: 18; radius: 9; color: Qt.rgba(0, 0, 0, .12) }
    Rectangle {
        id: bola
        y: 2
        x: ch.ligada ? 18 : 2
        width: 18; height: 18; radius: 9
        color: "#fff"
        Behavior on x { NumberAnimation { duration: Tema.duracao; easing.type: Easing.OutCubic } }
    }
    MouseArea { anchors.fill: parent; anchors.margins: -6; cursorShape: Qt.PointingHandCursor; onClicked: ch.alternada(!ch.ligada) }
}
