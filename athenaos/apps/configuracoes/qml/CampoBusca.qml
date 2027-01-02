import QtQuick

// Busca no alto de uma página (36 px, com a lupa)
Rectangle {
    readonly property bool semPerda: true       // (o que se busca não é trabalho da pessoa: a folha fecha no primeiro clique fora)
    id: c
    property alias text: e.text
    property alias entrada: e
    property string dica
    signal desceu()
    height: 36; radius: 10
    color: Tema.card
    border { width: e.activeFocus ? 2 : 1; color: e.activeFocus ? Tema.destaque : Tema.escuro ? Qt.rgba(1, 1, 1, .1) : Qt.rgba(0, 0, 0, .08) }
    Simbolo { x: 12; anchors.verticalCenter: parent.verticalCenter; nome: "lat-busca"; tamanho: 16; cor: Tema.tx2 }
    TextInput {
        id: e
        anchors { left: parent.left; leftMargin: 37; right: x.visible ? x.left : parent.right; rightMargin: 12; top: parent.top; bottom: parent.bottom }
        verticalAlignment: TextInput.AlignVCenter; clip: true; selectByMouse: true; activeFocusOnTab: true
        font { family: Tema.fonte; pixelSize: 13 } color: Tema.tx; selectionColor: Tema.destaque; selectedTextColor: "#FFFFFF"
        Accessible.name: c.dica
        Keys.onEscapePressed: (ev) => { if (text) text = ""; else ev.accepted = false }
        Keys.onDownPressed: c.desceu()
        Text { anchors.fill: parent; verticalAlignment: Text.AlignVCenter; visible: !e.text; text: c.dica; font: e.font; color: Tema.tx3; elide: Text.ElideRight }
    }
    Item {
        id: x
        visible: e.text !== ""
        anchors { right: parent.right; rightMargin: 8; verticalCenter: parent.verticalCenter }
        width: 24; height: 24
        Accessible.role: Accessible.Button; Accessible.name: "Limpar"
        Simbolo { anchors.centerIn: parent; nome: "xis"; tamanho: 13; cor: Tema.tx2 }
        MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: { e.text = ""; e.forceActiveFocus() } }
    }
}
