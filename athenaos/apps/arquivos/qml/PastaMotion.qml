import QtQuick
import QtQuick.Effects

// Motion da pasta ao abrir (o mesmo da área de trabalho): a aba da frente abre e volta, o papel sobe e desce
// (aba 92 ms + 147 ms; papel espera 28 ms, sobe 92 ms, desce 105 ms; InOutSine). A frente é o próprio ícone
// recortado (cada pasta mantém o seu símbolo); trás, papel e sombra vêm de athena-pasta/.
Item {
    id: raiz
    property Item alvo
    readonly property bool tocando: aba.running || folha.running
    property real abertura: 0
    property real subida: 0

    function tocar() {
        if (tocando || !alvo) return
        aba.start(); folha.start()
    }

    visible: tocando

    Item {
        id: quadro
        width: Math.min(raiz.width, raiz.height); height: width
        anchors.centerIn: parent

        Image { anchors.fill: parent; source: "athena-pasta/sombra.png"; smooth: true; mipmap: true }
        Image { anchors.fill: parent; source: "athena-pasta/tras.png"; smooth: true; mipmap: true }
        Image {
            width: parent.width; height: parent.height
            y: -height * 0.0633 * raiz.subida
            source: "athena-pasta/papel.png"; smooth: true; mipmap: true
        }
        Item {
            id: frente
            anchors.fill: parent
            ShaderEffectSource {
                id: fonte
                visible: false
                sourceItem: raiz.alvo
                hideSource: raiz.tocando
            }
            Image { id: mascara; anchors.fill: parent; source: "athena-pasta/frente-mascara.png"; visible: false; layer.enabled: true; smooth: true }
            MultiEffect {
                anchors.fill: parent
                source: fonte
                maskEnabled: true
                maskSource: mascara
                maskThresholdMin: 0.5
                maskSpreadAtMin: 0.5
            }
            transform: Scale {
                origin.x: frente.width / 2
                origin.y: frente.height * 212 / 256
                yScale: 1 - 0.18 * raiz.abertura
                xScale: 1 + 0.045 * raiz.abertura
            }
        }
    }

    SequentialAnimation {
        id: aba
        NumberAnimation { target: raiz; property: "abertura"; from: 0; to: 1; duration: 92; easing.type: Easing.InOutSine }
        NumberAnimation { target: raiz; property: "abertura"; to: 0; duration: 147; easing.type: Easing.InOutSine }
    }
    SequentialAnimation {
        id: folha
        PauseAnimation { duration: 28 }
        NumberAnimation { target: raiz; property: "subida"; from: 0; to: 1; duration: 92; easing.type: Easing.InOutSine }
        NumberAnimation { target: raiz; property: "subida"; to: 0; duration: 105; easing.type: Easing.InOutSine }
    }
}
