import QtQuick

// Botões em segmentos (escolha única): 30 px, cantos 9, pílula branca que desliza até o escolhido
Rectangle {
    id: sg
    property var opcoes: []
    property int atual: 0
    property int folga: 14          // padding dos lados de cada botão
    property int minimo: 0          // largura mínima de cada botão
    property real tamanho: 12.5
    signal escolhido(int indice)
    height: 30
    width: linha.implicitWidth + 6
    radius: 9
    color: Tema.seg

    // pelo teclado: Tab chega, as setas escolhem
    activeFocusOnTab: visible && enabled
    Accessible.role: Accessible.PageTabList; Accessible.name: atual >= 0 && atual < opcoes.length ? String(opcoes[atual]) : ""
    Keys.onLeftPressed: if (atual > 0) escolhido(atual - 1)
    Keys.onRightPressed: if (atual < opcoes.length - 1) escolhido(atual + 1)
    Rectangle { visible: sg.activeFocus; anchors { fill: parent; margins: -2 } radius: sg.radius + 2; color: "transparent"; border { width: 2; color: Tema.destaque } }

    Rectangle {
        id: pilula
        y: 3; height: 24; radius: 7
        color: Tema.segAtivo
        border { width: 1; color: Tema.contorno }
        visible: sg.atual >= 0 && sg.atual < rep.count
        x: rep.count && rep.itemAt(Math.max(0, sg.atual)) ? rep.itemAt(Math.max(0, sg.atual)).x + 3 : 3
        width: rep.count && rep.itemAt(Math.max(0, sg.atual)) ? rep.itemAt(Math.max(0, sg.atual)).width : 0
        Behavior on x { NumberAnimation { duration: Tema.duracao; easing.type: Easing.OutCubic } }
        Behavior on width { NumberAnimation { duration: Tema.duracao; easing.type: Easing.OutCubic } }
    }
    Row {
        id: linha
        x: 3
        anchors.verticalCenter: parent.verticalCenter
        Repeater {
            id: rep
            model: sg.opcoes
            delegate: Item {
                required property var modelData
                required property int index
                width: Math.max(sg.minimo, Math.ceil(t.implicitWidth) + 2 * sg.folga)
                height: 24
                Texto {
                    id: t
                    anchors.centerIn: parent
                    text: modelData
                    tamanho: sg.tamanho
                    peso: index === sg.atual ? 600 : 400
                }
                MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: sg.escolhido(index) }
            }
        }
    }
}
