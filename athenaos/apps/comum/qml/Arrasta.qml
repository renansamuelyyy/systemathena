import QtQuick

// Área que move a janela (o alto dos apps sem barra de título); dois cliques ampliam
MouseArea {
    id: ar
    property var janela
    property real px: 0
    property real py: 0
    property bool indo: false
    onPressed: (e) => { px = e.x; py = e.y; indo = false }
    onPositionChanged: (e) => { if (pressed && !indo && Math.abs(e.x - px) + Math.abs(e.y - py) > 5) { indo = true; Janela.mover(janela) } }
    onDoubleClicked: janela.maximizada ? janela.showNormal() : janela.showMaximized()
}
