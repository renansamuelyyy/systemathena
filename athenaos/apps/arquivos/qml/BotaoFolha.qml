import QtQuick

// Botão das folhas (desenho "Uso de verdade"): 28 px, cantos 7, texto 13 peso 500; azul (principal) ou cinza
Rectangle {
    id: b
    property string texto
    property bool principal: false
    property bool ativo: true
    property real larguraMinima: 0
    signal clicado()
    implicitWidth: Math.max(larguraMinima, t.implicitWidth + 28)
    implicitHeight: 28
    radius: 7
    color: principal ? (ativo ? Tema.destaque : Qt.rgba(Tema.destaque.r, Tema.destaque.g, Tema.destaque.b, .45)) : Tema.seg
    Rectangle { anchors.fill: parent; radius: parent.radius; color: "#000"; opacity: m.pressed ? .12 : (m.containsMouse && b.ativo ? .05 : 0) }
    Text {
        id: t
        anchors.centerIn: parent
        anchors.verticalCenterOffset: 1
        text: b.texto
        font { family: Tema.fonte; pixelSize: 13; weight: 500 }
        color: b.principal ? "#FFFFFF" : Tema.tx
        opacity: b.ativo ? 1 : .6
    }
    Toque { id: m; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: if (b.ativo) b.clicado(); onDoubleClicked: {} }
}
