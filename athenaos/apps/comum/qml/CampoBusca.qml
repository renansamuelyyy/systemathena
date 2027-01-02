import QtQuick

// Campo de busca dos apps novos: 30 px, cantos 9, lupa de traço
Rectangle {
    readonly property bool semPerda: true       // (o que se busca não é trabalho da pessoa: a folha fecha no primeiro clique fora)
    id: b
    property alias texto: campo.text
    property string dica: "Buscar"
    readonly property alias digitando: campo.activeFocus
    signal confirmado()
    signal desceu()
    function focar() { campo.forceActiveFocus(); campo.selectAll() }
    height: 30; radius: 9
    color: Tema.escuro ? Qt.rgba(1, 1, 1, .08) : Qt.rgba(0, 0, 0, .055)
    border { width: campo.activeFocus ? 2 : 0; color: Tema.destaque }
    Traco { id: lupa; x: 10; anchors.verticalCenter: parent.verticalCenter; nome: "busca"; tamanho: 14; grossura: 1.8; cor: Tema.tx62 }
    TextInput {
        id: campo
        activeFocusOnTab: true
        anchors { left: lupa.right; leftMargin: 7; right: x1.left; rightMargin: 4; verticalCenter: parent.verticalCenter }
        font { family: Tema.fonte; pixelSize: 13 } color: Tema.tx; selectionColor: Tema.destaque; selectedTextColor: "#FFFFFF"; clip: true
        Accessible.name: b.dica
        Keys.onReturnPressed: b.confirmado()
        Keys.onDownPressed: b.desceu()
        Keys.onEscapePressed: (e) => { if (text) text = ""; else { focus = false; e.accepted = false } }
        Text { anchors.fill: parent; text: b.dica; font: campo.font; color: Tema.tx62; visible: !campo.text && !campo.preeditText }
    }
    Traco { id: x1; visible: campo.text !== ""; width: visible ? 14 : 0; anchors { right: parent.right; rightMargin: 9; verticalCenter: parent.verticalCenter } nome: "x"; tamanho: 13; cor: Tema.tx62; MouseArea { anchors { fill: parent; margins: -5 } onClicked: { campo.text = ""; campo.forceActiveFocus() } } }
}
