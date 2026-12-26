import QtQuick
import QtQuick.Effects

// uma imagem de cantos redondos (a origem fica escondida, com layer ligada)
Item {
    id: r
    property Item origem
    property real raio: 10
    Item { id: molde; anchors.fill: parent; visible: false; layer.enabled: true; layer.smooth: true; Rectangle { anchors.fill: parent; radius: r.raio } }
    MultiEffect { anchors.fill: parent; source: r.origem; maskEnabled: true; maskSource: molde; maskThresholdMin: .5; maskSpreadAtMin: 1; autoPaddingEnabled: false }
}
