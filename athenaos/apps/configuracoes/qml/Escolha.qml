import QtQuick

// Valor atual + setinha; abre a lista de opções por cima (menu flutuante da janela)
Item {
    id: e
    property var opcoes: []
    property int atual: -1
    property string texto: atual >= 0 && atual < opcoes.length ? opcoes[atual] : ""
    signal escolhido(int indice)
    implicitWidth: r.implicitWidth
    implicitHeight: 26
    Row {
        id: r
        anchors.verticalCenter: parent.verticalCenter
        spacing: 6
        Text { text: e.texto; font { family: Tema.fonte; pixelSize: 13 } color: Tema.tx2; anchors.verticalCenter: parent.verticalCenter }
        Simbolo { nome: "seletor"; tamanho: 13; cor: Tema.tx3; anchors.verticalCenter: parent.verticalCenter }
    }
    MouseArea {
        anchors.fill: parent; anchors.margins: -6
        enabled: e.opcoes.length > 0
        onClicked: Tema.pedirMenu(e, e.opcoes, e.atual, (i) => e.escolhido(i))
    }
}
