import QtQuick

// Campo de texto das folhas: 34 px, cantos 9, contorno azul de 2 px quando escolhido
Rectangle {
    id: c
    property alias text: entrada.text
    property alias segredo: c.ehSegredo
    property bool ehSegredo: false
    property string dica: ""
    property bool ruim: false
    signal confirmar()
    signal editado()
    function focar() { entrada.forceActiveFocus(); entrada.selectAll() }
    implicitHeight: 34
    radius: 9
    color: Tema.seg
    border { width: entrada.activeFocus || ruim ? 2 : 0; color: ruim ? "#E5372B" : Tema.destaque }
    TextInput { activeFocusOnTab: true
        id: entrada
        anchors { left: parent.left; leftMargin: 12; right: olho.visible ? olho.left : parent.right; rightMargin: olho.visible ? 4 : 12; verticalCenter: parent.verticalCenter; verticalCenterOffset: 1 }
        font { family: Tema.fonte; pixelSize: 14 }
        color: Tema.tx
        selectionColor: Tema.destaque
        selectedTextColor: "#FFFFFF"
        echoMode: c.ehSegredo && !olho.vendo ? TextInput.Password : TextInput.Normal
        passwordCharacter: "•"
        clip: true
        onTextEdited: c.editado()
        Keys.onReturnPressed: c.confirmar()
        Keys.onEnterPressed: c.confirmar()
        Text { anchors.fill: parent; verticalAlignment: Text.AlignVCenter; visible: !entrada.text; text: c.dica; font: entrada.font; color: Tema.tx3 }
    }
    AvisoCaps { campo: entrada; anchors { right: parent.right; rightMargin: olho.visible ? 36 : 8; verticalCenter: parent.verticalCenter } }
    Item {
        id: olho
        property bool vendo: false
        visible: c.ehSegredo && entrada.text !== ""
        anchors { right: parent.right; rightMargin: 4; verticalCenter: parent.verticalCenter }
        width: 28; height: 28
        Simbolo { anchors.centerIn: parent; nome: olho.vendo ? "olho-fechado" : "olho"; tamanho: 16; cor: Tema.tx2 }
        Accessible.role: Accessible.Button; Accessible.name: vendo ? "Esconder a senha" : "Mostrar a senha"
        Toque { anchors.fill: parent; activeFocusOnTab: false; cursorShape: Qt.PointingHandCursor; onClicked: { olho.vendo = !olho.vendo; entrada.forceActiveFocus() } }
    }
}
