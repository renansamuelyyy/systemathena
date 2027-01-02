import QtQuick

// Botão dos desenhos: 34 px (ou 40 nos avisos), cantos 10, 600 13 px. tipo: claro | azul | vermelho | branco
Rectangle {
    id: b
    property string texto
    property string tipo: "claro"
    property bool ligado: true
    signal clicado()
    readonly property color base: tipo === "azul" ? (Tema.destaque.toString() === "#3478f6" ? "#2A6AE8" : Qt.darker(Tema.destaque, 1.06)) : tipo === "vermelho" ? "#D92D20" : tipo === "branco" ? "#FFFFFF" : (Tema.escuro ? Qt.rgba(1, 1, 1, .1) : Qt.rgba(0, 0, 0, .06))
    implicitWidth: Math.ceil(t.implicitWidth) + 32
    implicitHeight: 34
    radius: 10
    opacity: ligado ? 1 : .45
    color: ma.pressed ? Qt.darker(base, 1.12) : ma.containsMouse && ligado ? (tipo === "claro" ? (Tema.escuro ? Qt.rgba(1, 1, 1, .15) : Qt.rgba(0, 0, 0, .09)) : tipo === "branco" ? "#EDEFF3" : Qt.lighter(base, 1.08)) : base
    activeFocusOnTab: true
    Rectangle { anchors { fill: parent; margins: -3 } radius: 13; visible: b.activeFocus && Dialogo.teclado; color: "transparent"; border { width: 2; color: Tema.destaque } }
    Text { id: t; anchors.centerIn: parent; text: b.texto; font { family: Tema.fonte; pixelSize: 13; weight: 600 } color: b.tipo === "azul" || b.tipo === "vermelho" ? "#FFFFFF" : b.tipo === "branco" ? "#1C1F26" : Tema.tx }
    MouseArea { id: ma; anchors.fill: parent; hoverEnabled: true; enabled: b.ligado; cursorShape: Qt.PointingHandCursor; onClicked: b.clicado(); onDoubleClicked: {} }        // (um clique duplo vale um)
    // com o foco num botão, as setas passam para o vizinho
    Keys.onLeftPressed: nextItemInFocusChain(false).forceActiveFocus()
    Keys.onRightPressed: nextItemInFocusChain(true).forceActiveFocus()
    Keys.onPressed: (e) => { if ((e.key === Qt.Key_Space || e.key === Qt.Key_Return || e.key === Qt.Key_Enter) && b.ligado) { e.accepted = true; b.clicado() } }
    Accessible.role: Accessible.Button
    Accessible.name: texto
}
