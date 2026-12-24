import QtQuick

// Uma tecla da calculadora: 62 px, cantos 19. "c" cinza-claro, "o" laranja, "f" função, "n" número
Rectangle {
    id: k
    property string t
    property string rotulo: t
    property string tipo: "n"
    property string traco: ""
    property string diz: rotulo
    property bool acesa: false            // apertada pelo teclado
    signal apertou()
    signal segurou()
    readonly property bool embaixo: ma.pressed || acesa
    height: 62; radius: 19
    color: {
        if (tipo === "o") return embaixo ? "#FFB84D" : ma.containsMouse ? "#FFA01F" : "#FF9500"
        const a = tipo === "c" ? .2 : tipo === "f" ? .055 : .1
        return Qt.rgba(1, 1, 1, a + (embaixo ? .16 : ma.containsMouse ? .04 : 0))
    }
    Behavior on color { ColorAnimation { duration: k.embaixo ? 0 : 140 } }
    Accessible.role: Accessible.Button
    Accessible.name: diz
    Accessible.onPressAction: apertou()
    Text {
        visible: k.traco === ""
        anchors.centerIn: parent
        text: k.rotulo
        font { family: Tema.fonte; pixelSize: k.tipo === "f" ? 16 : 24; weight: 500 }
        color: k.tipo === "o" ? "#1C1206" : k.tipo === "f" ? Qt.rgba(1, 1, 1, .92) : "#FFFFFF"
    }
    Traco { visible: k.traco !== ""; anchors.centerIn: parent; nome: k.traco; tamanho: 26; cor: "#FFFFFF" }
    MouseArea { id: ma; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: k.apertou(); onPressAndHold: k.segurou() }
}
