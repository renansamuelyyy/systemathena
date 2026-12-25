import QtQuick

// Tocar e Misturar (42 px, redondos)
Rectangle {
    id: b
    property string texto
    property string traco
    property bool forte: true
    signal clicado()
    readonly property color letra: forte ? (Tema.escuro ? "#1C1F26" : "#FFFFFF") : Tema.tx
    width: lin.width + (forte ? 40 : 36); height: 42; radius: 21
    color: forte ? (Tema.escuro ? "#F2F4F8" : "#1C1F26") : Tema.escuro ? Qt.rgba(1, 1, 1, .1) : Qt.rgba(0, 0, 0, .06)
    opacity: ma.pressed ? .8 : ma.containsMouse ? .9 : 1
    activeFocusOnTab: true
    Accessible.role: Accessible.Button; Accessible.name: texto
    Keys.onReturnPressed: clicado()
    Rectangle { visible: b.activeFocus; anchors { fill: parent; margins: -3 } radius: 24; color: "transparent"; border { width: 2; color: Tema.destaque } }
    Row { id: lin; x: b.forte ? 18 : 16; anchors.verticalCenter: parent.verticalCenter; spacing: 9; Traco { anchors.verticalCenter: parent.verticalCenter; nome: b.traco; tamanho: 17; cor: b.letra } Texto { anchors.verticalCenter: parent.verticalCenter; text: b.texto; tamanho: 14; peso: 600; cor: b.letra } }
    MouseArea { id: ma; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: b.clicado() }
}
