import QtQuick

// Campo de busca do desenho: 25 px, cantos 8, lupa de 12 px, texto 13 px
Rectangle {
    readonly property bool semPerda: true       // (o que se busca não é trabalho da pessoa: a folha fecha no primeiro clique fora)
    id: b
    property alias texto: campo.text
    property string dica: "Buscar"
    property int altura: 25
    function focar() { campo.forceActiveFocus(); campo.selectAll() }
    signal confirmado()
    height: altura
    radius: 8
    color: Tema.seg
    Simbolo { id: lupa; anchors { left: parent.left; leftMargin: 9; verticalCenter: parent.verticalCenter } nome: "busca"; tamanho: 12; cor: Tema.tx3 }
    TextInput {
        id: campo
        activeFocusOnTab: true
        anchors { left: lupa.right; leftMargin: 6; right: limpar.left; rightMargin: 4; verticalCenter: parent.verticalCenter }
        font { family: Tema.fonte; pixelSize: 13 }
        color: Tema.tx
        selectionColor: Tema.destaque
        selectedTextColor: "#fff"
        clip: true
        Keys.onReturnPressed: b.confirmado()
        Keys.onEscapePressed: { text = ""; focus = false }
        Text { anchors.fill: parent; text: b.dica; font: campo.font; color: Tema.tx3; visible: !campo.text }
    }
    Rectangle {
        id: limpar
        visible: campo.text !== ""
        width: visible ? 14 : 0; height: 14; radius: 7
        anchors { right: parent.right; rightMargin: 7; verticalCenter: parent.verticalCenter }
        color: Tema.tx3
        Text { anchors.centerIn: parent; text: "×"; color: Tema.conteudo; font { pixelSize: 12; weight: 700 } }
        MouseArea { anchors.fill: parent; onClicked: campo.text = "" }
    }
}
