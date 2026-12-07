import QtQuick

// Valor atual (cinza) + setinha para baixo de 13 px, 6 px entre eles; abre a lista de opções por cima
Item {
    id: e
    property var opcoes: []
    property int atual: -1
    property string texto: atual >= 0 && atual < opcoes.length ? opcoes[atual] : ""
    property string seta: "baixo"
    signal escolhido(int indice)
    implicitWidth: r.implicitWidth
    implicitHeight: 20
    Row {
        id: r
        anchors.verticalCenter: parent.verticalCenter
        spacing: 6
        Text { text: e.texto; font { family: Tema.fonte; pixelSize: 13 } color: Tema.tx2; anchors.verticalCenter: parent.verticalCenter; anchors.verticalCenterOffset: -1 }
        Simbolo { nome: e.seta; tamanho: 13; cor: Tema.tx2; anchors.verticalCenter: parent.verticalCenter }
    }
    MouseArea {
        anchors.fill: parent; anchors.margins: -8
        enabled: e.opcoes.length > 0
        cursorShape: Qt.PointingHandCursor
        onClicked: Tema.pedirMenu(e, e.opcoes, e.atual, (i) => e.escolhido(i))
    }
}
