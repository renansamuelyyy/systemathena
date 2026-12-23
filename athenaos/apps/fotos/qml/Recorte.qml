import QtQuick
import QtQuick.Effects

// Conteúdo que vai até a borda da janela, cortado nos cantos arredondados dela
Item {
    id: r
    property real raio: 0
    layer.enabled: raio > 0
    layer.effect: MultiEffect { maskEnabled: true; maskSource: molde; maskThresholdMin: .5; maskSpreadAtMin: 1 }
    Rectangle { id: molde; anchors.fill: parent; radius: r.raio; visible: false; layer.enabled: r.raio > 0; layer.smooth: true }
}
