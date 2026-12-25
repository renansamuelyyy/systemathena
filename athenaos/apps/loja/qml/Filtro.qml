import QtQuick

// Filtro redondo de uma página (Todos, Ação, Corrida…)
Rectangle {
    id: f
    property string texto
    property bool ligado: false
    signal clicado()
    width: t.implicitWidth + 26; height: 32; radius: 16
    color: ligado ? (Tema.escuro ? "#F2F4F8" : "#1C1F26") : ma.containsMouse ? Tema.selecao : Tema.seg
    activeFocusOnTab: true
    Accessible.role: Accessible.RadioButton; Accessible.name: texto; Accessible.checked: ligado
    Keys.onReturnPressed: clicado()
    Keys.onSpacePressed: clicado()
    Rectangle { visible: f.activeFocus; anchors { fill: parent; margins: -3 } radius: 19; color: "transparent"; border { width: 2; color: Tema.destaque } }
    Texto { id: t; anchors.centerIn: parent; text: f.texto; tamanho: 13; peso: 500; cor: f.ligado ? (Tema.escuro ? "#1C1F26" : "#FFFFFF") : Tema.tx }
    MouseArea { id: ma; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: f.clicado() }
}
