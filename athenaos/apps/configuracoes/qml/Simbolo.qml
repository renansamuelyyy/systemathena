import QtQuick
import QtQuick.Effects

// Ícone do desenho (SVG branco) pintado na cor pedida.
Item {
    id: s
    property string nome
    property int tamanho: 16
    property color cor: Tema.tx
    width: tamanho; height: tamanho

    Image {
        id: img
        anchors.fill: parent
        source: s.nome ? Qt.resolvedUrl("../icones/" + s.nome + ".svg") : ""
        sourceSize: Qt.size(s.tamanho * 2, s.tamanho * 2)
        smooth: true
        visible: false
    }
    MultiEffect {
        anchors.fill: parent
        source: img
        colorization: 1
        colorizationColor: s.cor
        brightness: 0
    }
}
