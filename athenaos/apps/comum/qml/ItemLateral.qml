import QtQuick

// Item da lateral do desenho: 26 px, cantos 7, padding 0 8, quadradinho de 20 + 9 px + nome 13 px + número à direita.
// "sub" (opcional) faz o item alto das listas (Gravador): 30 px de ícone, nome 500, linha de baixo 11,5 px.
Rectangle {
    id: it
    property string nome
    property string sub: ""
    property string direita: ""
    property string selo: ""            // etiqueta à direita (ex.: FORTE no cofre forte)
    property bool selecionado: false
    default property alias icone: caixa.data      // o quadradinho ou a imagem do app
    property int ladoIcone: sub ? 30 : 20
    signal clicado()
    signal clicadoDireito(real x, real y)
    activeFocusOnTab: true
    Accessible.name: nome
    Accessible.role: Accessible.Button
    Keys.onReturnPressed: clicado()
    Keys.onSpacePressed: clicado()
    Rectangle { visible: it.activeFocus; z: 5; anchors { fill: parent; margins: -1 } radius: it.radius + 1; color: "transparent"; border { width: 2; color: Tema.destaque } }

    width: parent ? parent.width : 0
    height: sub ? 44 : 26
    radius: sub ? 8 : 7
    color: selecionado ? Tema.selecao : (ma.containsMouse ? Tema.passar : "transparent")

    Item {
        id: caixa
        x: 8
        width: it.ladoIcone; height: it.ladoIcone
        anchors.verticalCenter: parent.verticalCenter
    }
    Column {
        anchors { left: caixa.right; leftMargin: it.sub ? 10 : 9; right: selo.visible ? selo.left : dir.left; rightMargin: 8; verticalCenter: parent.verticalCenter }
        spacing: 1
        Text {
            width: parent.width
            elide: Text.ElideRight
            text: it.nome
            font { family: Tema.fonte; pixelSize: 13; weight: it.selecionado ? 600 : (it.sub ? 500 : 400) }
            color: Tema.tx
        }
        Texto { visible: it.sub !== ""; width: parent.width; text: it.sub; tamanho: 11.5; cor: Tema.tx3; elide: Text.ElideRight }
    }
    Rectangle {
        id: selo
        visible: it.selo !== ""
        anchors { right: parent.right; rightMargin: 8; verticalCenter: parent.verticalCenter }
        width: seloTexto.implicitWidth + 12; height: 18; radius: 5
        color: Qt.rgba(94 / 255, 92 / 255, 230 / 255, .14)
        Texto { id: seloTexto; anchors.centerIn: parent; text: it.selo; tamanho: 10.5; peso: 600; cor: Tema.escuro ? "#A9A8FF" : "#5E5CE6" }
    }
    Texto {
        id: dir
        anchors { right: parent.right; rightMargin: 8; verticalCenter: parent.verticalCenter }
        text: it.direita
        tamanho: it.sub ? 11.5 : 12
        peso: it.sub ? 400 : 500
        cor: Tema.tx3
    }
    MouseArea {
        id: ma
        anchors.fill: parent
        hoverEnabled: true
        acceptedButtons: Qt.LeftButton | Qt.RightButton
        onClicked: (m) => m.button === Qt.RightButton ? it.clicadoDireito(m.x, m.y) : it.clicado()
    }
}
