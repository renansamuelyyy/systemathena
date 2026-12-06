import QtQuick
import QtQuick.Effects
import org.kde.kirigami as Kirigami

// Motion da pasta da área de trabalho ao abrir (duplo clique): a aba da frente abre e volta, o papel sobe e
// desce — o mesmo movimento do motion aprovado (aba 92 ms + 147 ms; papel espera 28 ms, sobe 92 ms, desce 105 ms;
// InOutSine), com o desenho da nossa pasta. A frente é o próprio ícone da pasta recortado (assim cada pasta
// mantém o seu símbolo); a parte de trás, o papel e a sombra vêm de athena-pasta/ (mesmo enquadramento do ícone).
// Fora do motion não desenha nada: o ícone normal fica no lugar.
Item {
    id: raiz
    property Item icone                       // o Kirigami.Icon da pasta
    readonly property bool tocando: aba.running || folha.running
    property real abertura: 0
    property real subida: 0
    readonly property real fator: Kirigami.Units.longDuration / 200      // velocidade das animações do sistema

    function tocar() {
        if (tocando || fator <= 0 || !icone) return
        aba.start(); folha.start()
    }

    visible: tocando

    Item {
        id: quadro
        // o ícone desenha um quadrado centrado no espaço dele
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
                sourceItem: raiz.icone
                hideSource: raiz.tocando
                readonly property real lado: raiz.icone ? Math.min(raiz.icone.width, raiz.icone.height) : 0
                sourceRect: raiz.icone ? Qt.rect((raiz.icone.width - lado) / 2, (raiz.icone.height - lado) / 2, lado, lado) : Qt.rect(0, 0, 0, 0)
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
                origin.y: frente.height * 212 / 256          // pé da frente
                yScale: 1 - 0.18 * raiz.abertura
                xScale: 1 + 0.045 * raiz.abertura
            }
        }
    }

    SequentialAnimation {
        id: aba
        NumberAnimation { target: raiz; property: "abertura"; from: 0; to: 1; duration: 92 * raiz.fator; easing.type: Easing.InOutSine }
        NumberAnimation { target: raiz; property: "abertura"; to: 0; duration: 147 * raiz.fator; easing.type: Easing.InOutSine }
    }
    SequentialAnimation {
        id: folha
        PauseAnimation { duration: 28 * raiz.fator }
        NumberAnimation { target: raiz; property: "subida"; from: 0; to: 1; duration: 92 * raiz.fator; easing.type: Easing.InOutSine }
        NumberAnimation { target: raiz; property: "subida"; to: 0; duration: 105 * raiz.fator; easing.type: Easing.InOutSine }
    }
}
