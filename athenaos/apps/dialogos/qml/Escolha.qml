import QtQuick

// Campo que abre um menu (Onde, Formato): cantos 10, setinha à direita
Rectangle {
    id: e
    property string texto
    property string icone: ""
    signal clicado()
    height: 34; radius: 10
    color: ma.containsMouse ? (Tema.escuro ? Qt.rgba(1, 1, 1, .13) : Qt.rgba(0, 0, 0, .08)) : (Tema.escuro ? Qt.rgba(1, 1, 1, .08) : Qt.rgba(0, 0, 0, .055))
    activeFocusOnTab: true
    border { width: activeFocus ? 2 : 0; color: Tema.destaque }
    Image { visible: e.icone !== ""; x: 12; width: 22; height: 22; anchors.verticalCenter: parent.verticalCenter; sourceSize: Qt.size(44, 44); source: e.icone ? "image://icone/" + e.icone : "" }
    Text { anchors { left: parent.left; leftMargin: e.icone ? 43 : 12; right: parent.right; rightMargin: 32; verticalCenter: parent.verticalCenter } text: e.texto; elide: Text.ElideRight; font { family: Tema.fonte; pixelSize: e.height > 34 ? 14 : 13; weight: 500 } color: Tema.tx }
    Traco { anchors { right: parent.right; rightMargin: 12; verticalCenter: parent.verticalCenter } nome: "baixo"; tamanho: 14; grossura: 2; cor: Tema.tx62 }
    MouseArea { id: ma; anchors.fill: parent; hoverEnabled: true; onClicked: e.clicado() }
    Keys.onPressed: (k) => { if (k.key === Qt.Key_Space || k.key === Qt.Key_Down) { k.accepted = true; e.clicado() } }
    Accessible.role: Accessible.ComboBox; Accessible.name: texto
}
