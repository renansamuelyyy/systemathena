import QtQuick

// Linha da lateral (desenho): 32 px, cantos 8, traço de 17 px na cor de destaque, 13,5 px
Rectangle {
    id: l
    property string nome
    property string traco
    property bool at: false
    signal clicado()
    x: 10; width: 180; height: visible ? 32 : 0; radius: 8
    color: at ? Tema.selecao : ma.containsMouse ? Tema.passar : "transparent"
    Traco { x: 10; anchors.verticalCenter: parent.verticalCenter; nome: l.traco; tamanho: 17; cor: Tema.destaque }
    Texto { anchors { left: parent.left; leftMargin: 37; right: parent.right; rightMargin: 8; verticalCenter: parent.verticalCenter } text: l.nome; elide: Text.ElideRight; tamanho: 13.5; peso: l.at ? 600 : 400 }
    MouseArea { id: ma; anchors.fill: parent; hoverEnabled: true; onClicked: l.clicado() }
    Accessible.role: Accessible.Button; Accessible.name: nome
}
