import QtQuick

// A onda da gravação: barras de 0 a 1, centralizadas; a parte já tocada em vermelho
Item {
    id: o
    property var picos: []
    property real progresso: 0           // 0..1
    property color corTocada: "#FF3B30"
    property color corResto: Tema.escuro ? Qt.rgba(1, 1, 1, .22) : Qt.rgba(28/255, 31/255, 38/255, .22)
    property int barras: 150
    readonly property real passo: width / barras
    Repeater {
        model: o.picos.length
        delegate: Rectangle {
            required property int index
            readonly property real v: o.picos[index] || 0
            x: index * o.width / o.picos.length + (o.width / o.picos.length - width) / 2
            width: Math.max(1.5, o.width / o.picos.length * .6)
            height: Math.max(4, v * o.height)
            y: (o.height - height) / 2
            radius: width / 2
            color: (index + .5) / o.picos.length <= o.progresso ? o.corTocada : o.corResto
        }
    }
}
