import QtQuick

// Onde a página está: barrinha fina à direita, que dá para puxar
Rectangle {
    id: b
    property Flickable alvo
    property int topo: 4
    property int fundo: 4
    readonly property real util: alvo.height - topo - fundo
    parent: alvo; z: 50
    visible: alvo.contentHeight > alvo.height + 4
    anchors { right: parent.right; rightMargin: 4 } width: 5; radius: 2.5; color: Tema.escuro ? Qt.rgba(1, 1, 1, .24) : Qt.rgba(0, 0, 0, .2)
    height: Math.max(30, alvo.height / alvo.contentHeight * util); y: topo + (alvo.contentY - alvo.originY) / Math.max(1, alvo.contentHeight - alvo.height) * (util - height)
    opacity: alvo.moving || m.pressed || m.containsMouse ? 1 : .55
    Behavior on opacity { NumberAnimation { duration: 200 } }
    MouseArea { id: m; enabled: !Uso.dedo; anchors { fill: parent; leftMargin: -6; rightMargin: -4 } hoverEnabled: true; preventStealing: true; property real y0; onPressed: (e) => { y0 = e.y } onPositionChanged: (e) => { if (pressed) b.alvo.contentY = b.alvo.originY + Math.max(0, Math.min(b.alvo.contentHeight - b.alvo.height, b.alvo.contentY - b.alvo.originY + (e.y - y0) * (b.alvo.contentHeight - b.alvo.height) / Math.max(1, b.util - b.height))) } }
}
