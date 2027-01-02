import QtQuick

// barra de rolagem fina (6 px), aparece só enquanto rola ou com o mouse por perto; dá para arrastar
Rectangle {
    id: b
    property Flickable alvo
    parent: alvo
    z: 20
    x: alvo.width - width - 3
    width: arrastando || perto.containsMouse ? 8 : 6
    radius: width / 2
    readonly property real util: alvo.height - 6
    readonly property bool arrastando: perto.pressed
    visible: alvo.contentHeight > alvo.height + 1
    height: Math.max(30, alvo.visibleArea.heightRatio * util)
    y: 3 + Math.max(0, Math.min(util - height, alvo.visibleArea.yPosition * util))
    color: Tema.tx3
    opacity: alvo.moving || arrastando || perto.containsMouse ? .8 : 0
    Behavior on opacity { NumberAnimation { duration: 300 } }
    Behavior on width { NumberAnimation { duration: 120 } }

    MouseArea {
        id: perto
        parent: b.alvo
        z: 19
        x: b.alvo.width - 14; width: 14; height: b.alvo.height
        hoverEnabled: true
        visible: b.visible && !Uso.dedo        // (o dedo rola pela página; a barrinha só mostra onde está)
        acceptedButtons: Qt.LeftButton
        preventStealing: true
        onPressed: (m) => {
            // clique fora do polegar pula para lá
            const frac = Math.max(0, Math.min(1, (m.y - b.height / 2) / (b.util - b.height)))
            b.alvo.contentY = frac * (b.alvo.contentHeight + b.alvo.topMargin + b.alvo.bottomMargin - b.alvo.height) - b.alvo.topMargin
        }
        onPositionChanged: (m) => {
            if (!pressed) return
            const frac = Math.max(0, Math.min(1, (m.y - b.height / 2) / (b.util - b.height)))
            b.alvo.contentY = frac * (b.alvo.contentHeight + b.alvo.topMargin + b.alvo.bottomMargin - b.alvo.height) - b.alvo.topMargin
        }
    }
}
