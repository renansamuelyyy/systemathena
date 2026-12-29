import QtQuick

// Item da lateral do desenho: 32 px, cantos 8, símbolo azul de 17 px (ou a capa do álbum) e o nome
Rectangle {
    id: it
    property string nome
    property string simbolo: ""
    property string capa: ""
    property string numero: ""
    property bool atual: false
    property bool acao: false                 // "Novo álbum": azul
    property bool recebe: false               // aceita fotos arrastadas
    signal clicado()
    signal menu()
    signal recebeu()
    activeFocusOnTab: true
    Accessible.role: Accessible.Button; Accessible.name: nome
    Keys.onReturnPressed: clicado()
    Keys.onSpacePressed: clicado()
    Rectangle { visible: it.activeFocus; z: 5; anchors { fill: parent; margins: -1 } radius: 9; color: "transparent"; border { width: 2; color: Tema.destaque } }
    width: parent ? parent.width - 20 : 0
    x: 10
    height: 32; radius: 8
    color: solta.containsDrag ? Qt.rgba(Tema.destaque.r, Tema.destaque.g, Tema.destaque.b, .22) : atual ? Tema.selecao : ma.containsMouse ? Tema.passar : "transparent"
    border { width: solta.containsDrag ? 2 : 0; color: Tema.destaque }

    Simbolo { visible: it.simbolo !== ""; x: 10; anchors.verticalCenter: parent.verticalCenter; nome: it.simbolo; tamanho: 17; cor: Tema.escuro ? "#6EA0FF" : Tema.destaque }
    Item {
        visible: it.simbolo === ""
        x: 7; anchors.verticalCenter: parent.verticalCenter
        width: 22; height: 22
        Rectangle { anchors.fill: parent; radius: 5; color: Tema.seg; visible: !it.capa }
        Simbolo { anchors.centerIn: parent; visible: !it.capa; nome: "biblioteca"; tamanho: 14; cor: Tema.tx3 }
        FotoRedonda { anchors.fill: parent; visible: !!it.capa; endereco: it.capa; raio: 5; fundo: it.atual ? (Tema.escuro ? "#3C3E48" : "#E8E8EA") : Tema.lateral }
    }
    Text {
        anchors { left: parent.left; leftMargin: 37; right: num.left; rightMargin: 6; verticalCenter: parent.verticalCenter }
        text: it.nome; elide: Text.ElideRight
        font { family: Tema.fonte; pixelSize: 13; weight: it.atual ? 600 : it.acao ? 500 : 400 }
        color: it.acao ? (Tema.escuro ? "#7DAAFF" : Qt.darker(Tema.destaque, 1.15)) : Tema.tx
    }
    Texto { id: num; anchors { right: parent.right; rightMargin: 10; verticalCenter: parent.verticalCenter } text: it.numero; tamanho: 12; cor: Tema.tx2 }
    MouseArea {
        id: ma
        anchors.fill: parent; hoverEnabled: true
        acceptedButtons: Qt.LeftButton | Qt.RightButton
        onClicked: (e) => e.button === Qt.RightButton ? it.menu() : it.clicado()
    }
    DropArea { id: solta; anchors.fill: parent; enabled: it.recebe; onDropped: (d) => { d.accept(Qt.CopyAction); it.recebeu() } }
}
