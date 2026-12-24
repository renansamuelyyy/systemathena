import QtQuick

// Caixinha de marcar (19 px, cantos 6) com o texto do lado
Item {
    id: m
    property string texto
    property bool marcada: false
    signal clicado()
    implicitWidth: 29 + rot.implicitWidth; implicitHeight: 20
    width: implicitWidth; height: 20
    activeFocusOnTab: true
    Rectangle {
        width: 19; height: 19; radius: 6
        color: m.marcada ? "#2A6AE8" : "transparent"
        border { width: m.marcada && !m.activeFocus ? 0 : m.activeFocus ? 2 : 1.5; color: m.activeFocus ? Tema.destaque : Tema.escuro ? Qt.rgba(1, 1, 1, .35) : Qt.rgba(28 / 255, 31 / 255, 38 / 255, .35) }
        Traco { visible: m.marcada; anchors.centerIn: parent; nome: "ok"; tamanho: 12; grossura: 3; cor: "#FFFFFF" }
    }
    Texto { id: rot; x: 29; anchors.verticalCenter: parent.verticalCenter; width: Math.min(implicitWidth, m.width - 29); elide: Text.ElideRight; text: m.texto; tamanho: 13.5 }
    MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: m.clicado() }
    Keys.onSpacePressed: m.clicado()
    Accessible.role: Accessible.CheckBox; Accessible.name: texto; Accessible.checked: marcada
}
