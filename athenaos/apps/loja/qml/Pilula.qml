import QtQuick

// Botão de texto redondo, de 30 px
Rectangle {
    id: b
    property string texto
    property bool forte: false
    property bool azul: false
    property bool perigo: false
    property bool ativo: true
    signal clicado()
    width: t.implicitWidth + 32; height: 30; radius: 15
    color: perigo ? "#D92D20" : forte ? Tema.destaque : azul ? Qt.rgba(Tema.destaque.r, Tema.destaque.g, Tema.destaque.b, Tema.escuro ? .24 : .13) : Tema.seg
    opacity: !ativo ? .45 : ma.pressed ? .75 : ma.containsMouse ? .88 : 1
    activeFocusOnTab: ativo
    Accessible.role: Accessible.Button; Accessible.name: texto
    Keys.onReturnPressed: if (ativo) clicado()
    Keys.onSpacePressed: if (ativo) clicado()
    Rectangle { visible: b.activeFocus; anchors { fill: parent; margins: -3 } radius: 18; color: "transparent"; border { width: 2; color: Tema.destaque } }
    Texto { id: t; anchors.centerIn: parent; text: b.texto; tamanho: 13; peso: 600; cor: b.forte || b.perigo ? "#FFFFFF" : b.azul ? (Tema.escuro ? "#8FB6FF" : "#1F5FD6") : Tema.tx }
    MouseArea { id: ma; anchors.fill: parent; hoverEnabled: true; enabled: b.ativo; cursorShape: Qt.PointingHandCursor; onClicked: b.clicado() }
}
