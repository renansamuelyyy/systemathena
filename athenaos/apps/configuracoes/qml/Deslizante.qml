import QtQuick

// Controle deslizante (0…1). "movendo" vai mudando enquanto arrasta; "solto" quando larga.
Item {
    id: d
    property real valor: 0
    signal movendo(real valor)
    signal solto(real valor)
    width: 220; height: 22
    readonly property real _v: ma.pressed ? ma.v : valor
    activeFocusOnTab: true
    Accessible.role: Accessible.Slider
    function andar(n) { const x = Math.max(0, Math.min(1, valor + n)); movendo(x); solto(x) }
    Keys.onLeftPressed: andar(-.05)
    Keys.onRightPressed: andar(.05)
    Rectangle { visible: d.activeFocus; anchors { fill: parent; margins: -3 } radius: 14; color: "transparent"; border { width: 2; color: Tema.destaque } }

    Rectangle {
        id: trilho
        anchors.verticalCenter: parent.verticalCenter
        x: 10; width: parent.width - 20; height: 4; radius: 2
        color: Tema.chaveOff
        Rectangle { width: parent.width * d._v; height: parent.height; radius: 2; color: Tema.destaque }
    }
    Rectangle {
        x: trilho.x + trilho.width * d._v - 10
        anchors.verticalCenter: parent.verticalCenter
        width: 20; height: 20; radius: 10
        color: "#fff"
        border { width: 1; color: Qt.rgba(0, 0, 0, .12) }
    }
    MouseArea {
        id: ma
        anchors.fill: parent
        property real v: 0
        function calc(x) { return Math.max(0, Math.min(1, (x - trilho.x) / trilho.width)) }
        onPressed: (m) => { v = calc(m.x); d.movendo(v) }
        onPositionChanged: (m) => { if (pressed) { v = calc(m.x); d.movendo(v) } }
        onReleased: d.solto(v)
    }
}
