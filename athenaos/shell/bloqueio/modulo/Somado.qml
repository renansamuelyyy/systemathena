import QtQuick

// Texto que SOMA luz ao fundo (como mix-blend-mode: plus-lighter do desenho). Os filhos são a forma (em branco).
Item {
    id: somado
    default property alias conteudo: forma.data
    property color cor: "white"
    property real intensidade: .6
    Item { id: forma; anchors.fill: parent; visible: false; layer.enabled: true }
    ShaderEffect {
        anchors.fill: parent
        property var fonte: forma
        property vector4d cor: Qt.vector4d(somado.cor.r, somado.cor.g, somado.cor.b, somado.intensidade)
        fragmentShader: "qrc:/org/athena/bloqueio/somar.frag.qsb"
    }
}
