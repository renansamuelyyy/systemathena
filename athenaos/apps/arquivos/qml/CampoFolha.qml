import QtQuick

// Campo de texto das folhas: 34 px, cantos 9, contorno azul de 2 px quando escolhido
Rectangle {
    id: c
    property alias text: entrada.text
    property alias segredo: c.ehSegredo
    property bool ehSegredo: false
    property string dica: ""
    signal confirmar()
    function focar() { entrada.forceActiveFocus(); entrada.selectAll() }
    implicitHeight: 34
    radius: 9
    color: Tema.seg
    border { width: entrada.activeFocus ? 2 : 0; color: Tema.destaque }
    TextInput { activeFocusOnTab: true
        id: entrada
        anchors { left: parent.left; leftMargin: 12; right: parent.right; rightMargin: 12; verticalCenter: parent.verticalCenter; verticalCenterOffset: 1 }
        font { family: Tema.fonte; pixelSize: 14 }
        color: Tema.tx
        selectionColor: Tema.destaque
        selectedTextColor: "#FFFFFF"
        echoMode: c.ehSegredo ? TextInput.Password : TextInput.Normal
        passwordCharacter: "•"
        clip: true
        Keys.onReturnPressed: c.confirmar()
        Keys.onEnterPressed: c.confirmar()
        Text { anchors.fill: parent; verticalAlignment: Text.AlignVCenter; visible: !entrada.text; text: c.dica; font: entrada.font; color: Tema.tx3 }
    }
}
