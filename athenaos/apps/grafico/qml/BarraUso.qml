import QtQuick

// Barra de uso (disco): fundo cinza claro, partes coloridas da esquerda para a direita
Rectangle {
    id: b
    property var partes: []      // [{fracao, cor}]
    height: 10
    radius: height / 2
    color: Tema.escuro ? Qt.rgba(1, 1, 1, .08) : Qt.rgba(0, 0, 0, .06)
    clip: true
    layer.enabled: true
    Row {
        Repeater {
            model: b.partes
            delegate: Rectangle {
                required property var modelData
                width: Math.max(0, Math.min(1, modelData.fracao)) * b.width
                height: b.height
                color: modelData.cor
            }
        }
    }
}
