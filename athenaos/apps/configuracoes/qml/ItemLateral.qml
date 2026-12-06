import QtQuick

// Item da lateral: padding 0 8, quadradinho de 22 (cantos 6, contorno de meio pixel claro), 10 px, nome 13 px
Rectangle {
    id: it
    property string nome
    property string icone
    property color cor
    property bool selecionado: false
    signal clicado()

    radius: 8
    color: selecionado ? Tema.selecao : (ma.containsMouse ? Tema.passar : "transparent")

    Rectangle {
        id: quadrado
        anchors { left: parent.left; leftMargin: 8; verticalCenter: parent.verticalCenter }
        width: 22; height: 22; radius: 6
        color: it.cor
        border { width: 1; color: Qt.rgba(1, 1, 1, .09) }
        Simbolo { anchors.centerIn: parent; nome: it.icone; tamanho: 14; cor: "#fff" }
    }
    Text {
        anchors { left: quadrado.right; leftMargin: 10; right: parent.right; rightMargin: 8; verticalCenter: parent.verticalCenter }
        text: it.nome
        elide: Text.ElideRight
        font { family: Tema.fonte; pixelSize: 13; weight: it.selecionado ? 600 : 400 }
        color: Tema.tx
    }
    MouseArea { id: ma; anchors.fill: parent; hoverEnabled: true; onClicked: it.clicado() }
}
