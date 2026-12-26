import QtQuick

// Cartão de escolha com um desenho em cima e o nome embaixo (botão direito do touchpad, daltonismo)
Rectangle {
    id: o
    property string nome
    property bool escolhida: false
    property int folga: 16
    property int espaco: 11
    default property alias desenho: alto.data
    signal clicado()
    height: alto.height + 2 * folga + espaco + 16
    radius: 12
    color: escolhida ? Qt.rgba(Tema.destaque.r, Tema.destaque.g, Tema.destaque.b, Tema.escuro ? .2 : .09) : Tema.escuro ? Qt.rgba(1, 1, 1, ma.containsMouse ? .09 : .05) : Qt.rgba(0, 0, 0, ma.containsMouse ? .055 : .035)
    border { width: escolhida || activeFocus ? 2 : 0; color: Tema.destaque }
    activeFocusOnTab: true
    Accessible.role: Accessible.RadioButton; Accessible.name: nome; Accessible.checked: escolhida
    Keys.onSpacePressed: clicado()
    Keys.onReturnPressed: clicado()
    Item { id: alto; anchors.horizontalCenter: parent.horizontalCenter; y: o.folga; width: childrenRect.width; height: childrenRect.height }
    Text { anchors { horizontalCenter: parent.horizontalCenter; bottom: parent.bottom; bottomMargin: o.folga - 2 } text: o.nome; font { family: Tema.fonte; pixelSize: 13; weight: o.escolhida ? 600 : 500 } color: Tema.tx }
    MouseArea { id: ma; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: o.clicado() }
}
