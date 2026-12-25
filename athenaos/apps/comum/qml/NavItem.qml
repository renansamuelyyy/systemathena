import QtQuick

// Item da lateral dos apps novos: 32 px, cantos 8, símbolo de traço de 17 px (ou uma imagem) e o nome 13,5 px
Rectangle {
    id: it
    property string nome
    property string traco: ""
    property string numero: ""
    property color cor: Tema.escuro ? "#6EA0FF" : Tema.destaque
    property bool atual: false
    property bool tem2: false                  // aceita clique com o botão direito
    default property alias figura: fig.data
    signal clicado()
    signal menu()
    property string aceita: ""                 // o que pode ser solto aqui (a chave de quem arrasta)
    signal soltaram(var origem)
    x: 10; width: parent ? parent.width - 20 : 0
    height: 32; radius: 8
    color: solta.containsDrag ? Qt.rgba(cor.r, cor.g, cor.b, .28) : atual ? Tema.selecao : ma.containsMouse ? Tema.passar : "transparent"
    activeFocusOnTab: true
    Accessible.role: Accessible.Button; Accessible.name: nome
    Keys.onReturnPressed: clicado()
    Keys.onSpacePressed: clicado()
    Rectangle { visible: it.activeFocus; anchors { fill: parent; margins: -2 } radius: 10; color: "transparent"; border { width: 2; color: Tema.destaque } }
    Traco { visible: it.traco !== ""; x: 10; anchors.verticalCenter: parent.verticalCenter; nome: it.traco; tamanho: 17; cor: it.cor }
    Item { id: fig; x: 10; width: 17; height: 17; anchors.verticalCenter: parent.verticalCenter }
    Texto {
        anchors { left: parent.left; leftMargin: 37; right: num.left; rightMargin: 6; verticalCenter: parent.verticalCenter }
        text: it.nome; elide: Text.ElideRight; tamanho: 13.5; peso: it.atual ? 600 : 400
    }
    Texto { id: num; anchors { right: parent.right; rightMargin: 10; verticalCenter: parent.verticalCenter } text: it.numero; tamanho: 12; peso: 500; cor: Tema.tx62 }
    DropArea { id: solta; anchors.fill: parent; enabled: it.aceita !== ""; keys: [it.aceita]; onDropped: (d) => it.soltaram(d.source) }
    MouseArea {
        id: ma
        anchors.fill: parent; hoverEnabled: true
        acceptedButtons: it.tem2 ? Qt.LeftButton | Qt.RightButton : Qt.LeftButton
        onClicked: (e) => e.button === Qt.RightButton ? it.menu() : it.clicado()
    }
}
