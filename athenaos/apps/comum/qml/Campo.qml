import QtQuick

// Campo de texto do desenho (30 px, cantos 8, fundo cinza claro). "segredo": senha (pontinhos)
Rectangle {
    id: c
    property alias texto: entrada.text
    property string dica: ""
    property bool segredo: false
    signal confirmado()
    signal editado()
    function focar() { entrada.forceActiveFocus(); entrada.selectAll() }
    height: 30
    radius: 8
    color: Tema.seg
    border { width: entrada.activeFocus ? 2 : 0; color: Qt.rgba(Tema.destaque.r, Tema.destaque.g, Tema.destaque.b, .6) }
    TextInput {
        id: entrada
        activeFocusOnTab: true
        anchors { left: parent.left; right: parent.right; leftMargin: 10; rightMargin: 10; verticalCenter: parent.verticalCenter }
        font { family: Tema.fonte; pixelSize: 13 }
        color: Tema.tx
        echoMode: c.segredo ? TextInput.Password : TextInput.Normal
        passwordCharacter: "•"
        selectionColor: Tema.destaque
        selectedTextColor: "#fff"
        clip: true
        onAccepted: c.confirmado()
        onTextEdited: c.editado()
        Text { anchors.fill: parent; text: c.dica; font: entrada.font; color: Tema.tx3; visible: !entrada.text }
    }
    AvisoCaps { campo: entrada; anchors { right: parent.right; rightMargin: 6; verticalCenter: parent.verticalCenter } }
}
