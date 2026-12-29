import QtQuick

// Uma linha: ícone, nome e situação, processador e a barra de memória
Rectangle {
    id: l
    property var d: ({})
    property bool atual: false
    property bool baixa: false          // lista de tudo: linha mais baixa
    signal clicado()
    signal duplo()
    signal menu()
    readonly property alias lugar: onde           // onde a pessoa clicou: o menu abre ali
    Item { id: onde; width: 1; height: 1 }
    height: baixa ? 46 : 54; radius: 14
    color: atual ? Qt.rgba(52 / 255, 120 / 255, 246 / 255, Tema.escuro ? .2 : .1) : m.containsMouse ? Tema.passar : "transparent"
    IconeApp { id: ic; x: 16; anchors.verticalCenter: parent.verticalCenter; icone: l.d.icone || ""; lado: l.baixa ? 26 : 32 }
    Texto { id: n; x: 62; y: l.baixa ? 5 : 9; width: l.width - 62 - 390; elide: Text.ElideRight; text: l.d.nome || ""; tamanho: l.baixa ? 13.5 : 14; peso: l.baixa ? 500 : 600 }
    Texto { x: 62; y: l.baixa ? 24 : 29; width: n.width; elide: Text.ElideRight; text: l.d.sub || ""; tamanho: l.baixa ? 12 : 12.5; cor: Tema.tx62 }
    Texto { anchors { right: parent.right; rightMargin: 16 + 290; verticalCenter: parent.verticalCenter } text: Math.round(l.d.cpu || 0) + "%"; tamanho: 14; peso: 500; recursos: ({ "tnum": 1 }) }
    Rectangle { x: l.width - 16 - 244; width: 170; height: 8; radius: 4; anchors.verticalCenter: parent.verticalCenter; color: Tema.escuro ? Qt.rgba(1, 1, 1, .1) : Qt.rgba(28 / 255, 31 / 255, 38 / 255, .08)
        Rectangle { width: Math.max(8, parent.width * Math.min(1, l.d.parte || 0)); height: 8; radius: 4; color: l.d.cor || Tema.destaque; Behavior on width { NumberAnimation { duration: 300; easing.type: Easing.OutCubic } } } }
    Texto { anchors { right: parent.right; rightMargin: 16; verticalCenter: parent.verticalCenter } text: Formato.memoria(l.d.mem || 0); tamanho: 14; peso: 500; recursos: ({ "tnum": 1 }) }
    MouseArea { id: m; anchors.fill: parent; hoverEnabled: true; acceptedButtons: Qt.LeftButton | Qt.RightButton; onClicked: (e) => { l.clicado(); if (e.button === Qt.RightButton) { onde.x = e.x; onde.y = e.y; l.menu() } } onDoubleClicked: l.duplo() }
}
