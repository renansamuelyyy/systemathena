import QtQuick

// Campo com rótulo em cima (12/500) e caixa de 34 px; senha tem o olho para mostrar
Column {
    id: c
    property string rotulo
    property alias texto: entrada.text
    property bool segredo: false
    property bool mostrar: false
    property string dica: ""
    readonly property alias foco: entrada.activeFocus
    signal confirmado()
    function focar() { entrada.forceActiveFocus() }
    width: parent ? parent.width : 0
    spacing: 6
    Text { text: c.rotulo; font { family: Tema.fonte; pixelSize: 12; weight: 500 } color: Tema.tx2 }
    Rectangle {
        width: parent.width; height: 34; radius: 8
        color: Tema.seg
        border { width: entrada.activeFocus ? 1 : 0; color: Tema.destaque }
        Rectangle { visible: entrada.activeFocus; anchors.fill: parent; anchors.margins: -3; radius: 11; color: "transparent"
                    border { width: 3; color: Qt.rgba(Tema.destaque.r, Tema.destaque.g, Tema.destaque.b, .3) } }
        TextInput { activeFocusOnTab: true
            id: entrada
            anchors { left: parent.left; leftMargin: 10; right: caps.visible ? caps.left : olho.visible ? olho.left : parent.right; rightMargin: 10; verticalCenter: parent.verticalCenter }
            font { family: Tema.fonte; pixelSize: 13; weight: 500; letterSpacing: c.segredo && !c.mostrar ? 2 : 0.3 }
            color: Tema.tx
            echoMode: c.segredo && !c.mostrar ? TextInput.Password : TextInput.Normal
            passwordCharacter: "•"
            selectionColor: Tema.destaque; selectedTextColor: "#fff"
            clip: true
            onAccepted: c.confirmado()
            Text { anchors.fill: parent; verticalAlignment: Text.AlignVCenter; text: c.dica; font { family: Tema.fonte; pixelSize: 13 } color: Tema.tx3; visible: !entrada.text }
        }
        AvisoCaps { id: caps; campo: entrada; anchors { right: olho.left; rightMargin: 10; verticalCenter: parent.verticalCenter } }
        Simbolo {
            id: olho
            visible: c.segredo
            anchors { right: parent.right; rightMargin: 10; verticalCenter: parent.verticalCenter }
            nome: c.mostrar ? "inst-olho-fechado" : "inst-olho"; tamanho: 16; cor: Tema.tx3
            Toque { anchors.fill: parent; anchors.margins: -6; activeFocusOnTab: false; cursorShape: Qt.PointingHandCursor; onClicked: c.mostrar = !c.mostrar }
        }
    }
}
