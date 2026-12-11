import QtQuick

// Barrinhas de uso de cada núcleo (26 × 56, cantos 6), com o número embaixo
Row {
    id: n
    property var usos: []
    property real larguraMax: 300
    readonly property int lado: Math.max(6, Math.min(26, Math.floor((larguraMax - 10 * Math.max(0, usos.length - 1)) / Math.max(1, usos.length))))
    spacing: usos.length > 12 ? 4 : 10
    Repeater {
        model: n.usos.length          // pelo número de núcleos: as barras ficam e só a altura muda
        delegate: Column {
            required property int index
            readonly property real modelData: n.usos[index] || 0
            spacing: 5
            Rectangle {
                width: n.lado; height: 56; radius: Math.min(6, n.lado / 2)
                color: Qt.rgba(10/255, 132/255, 255/255, Tema.escuro ? .2 : .12)
                clip: true
                Rectangle {
                    anchors { left: parent.left; right: parent.right; bottom: parent.bottom }
                    height: Math.max(0, Math.min(1, modelData / 100)) * parent.height
                    radius: 0
                    color: "#0A84FF"
                    Behavior on height { NumberAnimation { duration: 400; easing.type: Easing.OutCubic } }
                }
            }
            Text {
                anchors.horizontalCenter: parent.horizontalCenter
                visible: n.usos.length <= 16
                text: index + 1
                font { family: Tema.fonte; pixelSize: 11 }
                color: Tema.tx3
            }
        }
    }
}
