import QtQuick

// Item da lateral: padding 0 8, quadradinho de 22 (cantos 6, contorno de meio pixel claro), 10 px, nome 13 px
Rectangle {
    id: it
    property string nome
    property string icone
    property color cor
    property bool selecionado: false
    signal clicado()

    activeFocusOnTab: true
    Accessible.role: Accessible.Button; Accessible.name: nome
    Keys.onReturnPressed: clicado()
    Keys.onSpacePressed: clicado()
    Rectangle { visible: it.activeFocus; anchors { fill: parent; margins: 0 } radius: 8; color: "transparent"; border { width: 2; color: Tema.destaque } }

    radius: 8
    color: selecionado ? Tema.selecao : (ma.containsMouse ? Tema.passar : "transparent")

    Rectangle {
        id: quadrado
        visible: it.icone !== ""
        x: 8; y: Math.round((it.height - 22) / 2)
        width: 22; height: 22; radius: 6
        color: it.cor
        border { width: 1; color: Qt.rgba(1, 1, 1, .09) }
        Simbolo { anchors.centerIn: parent; nome: it.icone; tamanho: 14; cor: "#fff" }
    }
    Text {
        x: 40; width: parent.width - 48; y: Math.round((it.height - implicitHeight) / 2)
        text: it.nome
        elide: Text.ElideRight
        font { family: Tema.fonte; pixelSize: it.icone ? 13 : 12; weight: it.selecionado ? 600 : 400 }
        color: it.icone ? Tema.tx : Tema.tx2
    }
    MouseArea { id: ma; anchors.fill: parent; hoverEnabled: true; onClicked: it.clicado() }
}
