import QtQuick

// Régua da barra (5 px, bolinha de 14): andamento e volume
Item {
    id: r
    property real valor: 0            // 0 a 1
    property bool ativo: true
    readonly property bool puxando: ma.pressed
    readonly property real mostra: puxando ? novo : Math.max(0, Math.min(1, valor))
    property real novo: 0
    signal movido(real v)             // enquanto puxa
    signal solto(real v)
    implicitHeight: 20
    activeFocusOnTab: true
    Accessible.role: Accessible.Slider
    Keys.onLeftPressed: solto(Math.max(0, valor - .03))
    Keys.onRightPressed: solto(Math.min(1, valor + .03))
    Rectangle { id: t; anchors.verticalCenter: parent.verticalCenter; width: parent.width; height: 5; radius: 2.5; color: Tema.escuro ? Qt.rgba(1, 1, 1, .16) : Qt.rgba(0, 0, 0, .12); Rectangle { width: Math.max(5, r.mostra * parent.width); height: 5; radius: 2.5; color: Tema.destaque; visible: r.mostra > 0 } }
    Rectangle { x: r.mostra * (r.width - 14); anchors.verticalCenter: parent.verticalCenter; width: 14; height: 14; radius: 7; color: "#FFFFFF"; visible: r.ativo; border { width: r.activeFocus ? 2 : 0; color: Tema.destaque } Sombra { raio: 7; desce: 1; borrao: 4; forca: .35 } }
    MouseArea { id: ma; anchors { fill: parent; leftMargin: -4; rightMargin: -4 } enabled: r.ativo; preventStealing: true; cursorShape: Qt.PointingHandCursor
        function q(m) { return Math.max(0, Math.min(1, (m.x - 4 - 7) / (r.width - 14))) }
        onPressed: (m) => { r.novo = q(m); r.movido(r.novo) } onPositionChanged: (m) => { if (pressed) { r.novo = q(m); r.movido(r.novo) } } onReleased: r.solto(r.novo) }
}
