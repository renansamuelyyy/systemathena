import QtQuick

// Botões em segmentos (escolha única), como no desenho
Rectangle {
    id: sg
    property var opcoes: []
    property int atual: 0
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

    Rectangle {   // a pílula do escolhido desliza
        id: pilula
        y: 3; height: parent.height - 6; radius: 7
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
                width: Math.max(64, t.implicitWidth + 28)
                height: 24
                Text {
                    id: t
                    anchors.centerIn: parent
                    text: modelData
                    font { family: Tema.fonte; pointSize: 9.375; weight: index === sg.atual ? Font.DemiBold : Font.Normal }
                    color: Tema.tx
                }
                MouseArea { anchors.fill: parent; onClicked: sg.escolhido(index) }
            }
        }
    }
}
