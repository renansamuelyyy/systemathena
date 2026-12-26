import QtQuick

// Barra de rolagem fina: aparece ao rolar ou passar por cima
Item {
    id: b
    property Flickable alvo
    anchors { right: alvo ? alvo.right : undefined; top: alvo ? alvo.top : undefined; bottom: alvo ? alvo.bottom : undefined; margins: 3 }
    width: 8
    visible: alvo && alvo.visibleArea.heightRatio < .999
    Rectangle {
        x: 1; width: 6; radius: 3
        height: b.alvo ? Math.max(34, b.height * b.alvo.visibleArea.heightRatio) : 0
        y: !b.alvo ? 0 : Math.max(0, Math.min(b.height - height, b.alvo.visibleArea.yPosition / Math.max(.0001, 1 - b.alvo.visibleArea.heightRatio) * (b.height - height)))
        color: Tema.escuro ? Qt.rgba(1, 1, 1, .35) : Qt.rgba(0, 0, 0, .28)
        opacity: ma.pressed || ma.containsMouse || (b.alvo && b.alvo.moving) || demora.running ? 1 : 0
        Behavior on opacity { NumberAnimation { duration: 180 } }
    }
    Timer { id: demora; interval: 900 }
    Connections { target: b.alvo; function onContentYChanged() { demora.restart() } }
    MouseArea {
        id: ma
        anchors { fill: parent; margins: -2 }
        hoverEnabled: true
        function ir(y) { const f = b.alvo; const r = f.visibleArea.heightRatio; f.contentY = f.originY - f.topMargin + Math.max(0, Math.min(1, (y - b.height * r / 2) / (b.height * (1 - r)))) * (f.contentHeight + f.topMargin + f.bottomMargin - f.height) }
        onPressed: (m) => ir(m.y)
        onPositionChanged: (m) => { if (pressed) ir(m.y) }
    }
}
