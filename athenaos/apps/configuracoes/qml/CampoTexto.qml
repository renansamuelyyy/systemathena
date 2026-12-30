import QtQuick

// Campo de texto (30 px): contorno fino, azul quando escolhido, vermelho quando algo está errado
Rectangle {
    id: c
    property alias text: e.text
    property alias entrada: e
    property string dica: ""
    property bool segredo: false
    property bool errado: false
    property alias somenteLer: e.readOnly
    property string nome: ""
    property alias validador: e.validator
    signal editado()
    signal pronto()        // Enter ou saiu do campo
    function focar() { e.forceActiveFocus(); e.selectAll() }
    width: 230; height: 30; radius: 8
    color: Tema.escuro ? Qt.rgba(1, 1, 1, .06) : "#FFFFFF"
    border { width: e.activeFocus || errado ? 2 : 1; color: errado ? "#E5372B" : e.activeFocus ? Tema.destaque : (Tema.escuro ? Qt.rgba(1, 1, 1, .16) : Qt.rgba(0, 0, 0, .14)) }
    TextInput {
        id: e
        anchors { left: parent.left; leftMargin: 10; right: olho.visible ? olho.left : parent.right; rightMargin: 10; top: parent.top; bottom: parent.bottom }
        verticalAlignment: TextInput.AlignVCenter
        clip: true; selectByMouse: true; activeFocusOnTab: true
        echoMode: c.segredo && !olho.vendo ? TextInput.Password : TextInput.Normal
        passwordCharacter: "•"
        font { family: Tema.fonte; pixelSize: 13 }
        color: Tema.tx; selectionColor: Tema.destaque; selectedTextColor: "#FFFFFF"
        Accessible.name: c.nome || c.dica
        inputMethodHints: c.segredo ? Qt.ImhSensitiveData | Qt.ImhNoPredictiveText : Qt.ImhNone
        onTextEdited: c.editado()
        onEditingFinished: c.pronto()
        Text { anchors.fill: parent; verticalAlignment: Text.AlignVCenter; visible: !e.text; text: c.dica; elide: Text.ElideRight; font: e.font; color: Tema.tx3 }
    }
    AvisoCaps { campo: e; anchors { right: parent.right; rightMargin: olho.visible ? 32 : 6; verticalCenter: parent.verticalCenter } }
    Item {
        id: olho
        property bool vendo: false
        visible: c.segredo && e.text !== ""
        anchors { right: parent.right; rightMargin: 4; verticalCenter: parent.verticalCenter }
        width: 26; height: 26
        Simbolo { anchors.centerIn: parent; nome: olho.vendo ? "olho-fechado" : "olho"; tamanho: 15; cor: Tema.tx2 }
        Accessible.role: Accessible.Button; Accessible.name: vendo ? "Esconder a senha" : "Mostrar a senha"
        Toque { anchors.fill: parent; activeFocusOnTab: false; cursorShape: Qt.PointingHandCursor; onClicked: olho.vendo = !olho.vendo }        // (Tab vai direto para o próximo campo)
    }
}
