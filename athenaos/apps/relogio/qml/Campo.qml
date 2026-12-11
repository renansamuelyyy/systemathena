import QtQuick

// Campo de texto do desenho (30 px, cantos 8, fundo cinza claro)
Rectangle {
    id: c
    property alias texto: entrada.text
    property string dica: ""
    height: 30
    radius: 8
    color: Tema.seg
    TextInput {
        id: entrada
        anchors { left: parent.left; right: parent.right; leftMargin: 10; rightMargin: 10; verticalCenter: parent.verticalCenter }
        font { family: Tema.fonte; pixelSize: 13 }
        color: Tema.tx
        selectionColor: Tema.destaque
        selectedTextColor: "#fff"
        clip: true
        Text { anchors.fill: parent; text: c.dica; font: entrada.font; color: Tema.tx3; visible: !entrada.text }
    }
}
