import QtQuick

// Botão que abre uma lista: 30 px, cantos 8, com a setinha
Rectangle {
    id: d
    property string texto
    property color bola: "transparent"
    signal clicado()
    height: 30; radius: 8; width: 200
    color: ma.containsMouse ? Tema.selecao : Tema.seg
    activeFocusOnTab: true
    Keys.onSpacePressed: clicado()
    Keys.onReturnPressed: clicado()
    Accessible.role: Accessible.ButtonMenu; Accessible.name: texto
    border { width: activeFocus ? 2 : 0; color: Qt.rgba(Tema.destaque.r, Tema.destaque.g, Tema.destaque.b, .6) }
    Rectangle { visible: d.bola.a > 0; x: 10; anchors.verticalCenter: parent.verticalCenter; width: 10; height: 10; radius: 5; color: d.bola }
    Texto { anchors { left: parent.left; leftMargin: d.bola.a > 0 ? 28 : 10; right: st.left; rightMargin: 6; verticalCenter: parent.verticalCenter } elide: Text.ElideRight; text: d.texto; tamanho: 13 }
    Traco { id: st; anchors { right: parent.right; rightMargin: 9; verticalCenter: parent.verticalCenter } nome: "baixo"; tamanho: 13; grossura: 1.8; cor: Tema.tx62 }
    MouseArea { id: ma; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: d.clicado() }
}
