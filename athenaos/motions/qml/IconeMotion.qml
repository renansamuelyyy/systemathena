import QtQuick
import QtQuick.Window
import org.kde.kirigami as Kirigami
import "quadros.js" as Q

// Motion de um ícone da Athena: os quadros do motion aprovado (flipbook, 192 por segundo), já no tamanho
// exato da doca (54 px, ou 108 px em tela com escala). Nada é calculado por quadro: a placa de vídeo só mostra
// o pedaço certo de uma folha de quadros. A folha é lida só quando o motion toca e sai da memória no fim.
// Em repouso este item não desenha nada: o ícone parado é o do tema, que fica por baixo.
Item {
    id: raiz
    required property string icone          // "arquivos", "musica", ...
    property bool animacoes: true
    property bool teste: false               // ferramenta de quadros: mostra o quadro de "pos", sem tocar
    readonly property var dados: Q.info[icone] || null
    readonly property real fator: Kirigami.Units.longDuration / 200      // segue a velocidade das animações do sistema
    readonly property int tam: width * Screen.devicePixelRatio > 56 ? 108 : 54
    readonly property bool tocando: anim.running
    readonly property bool carregada: folha.status === Image.Ready
    property real pos: 0                     // quadro atual (0 .. n), em quadros de 1/192 s
    property bool _ativo: false

    signal terminou()

    // entra e sai em 90 ms sobre o ícone parado: o desenho do motion aprovado é quase igual ao nosso ícone,
    // e a troca fica sem salto
    readonly property real _rampa: 0.09 * (dados ? dados.fps : 192)
    readonly property real cobertura: teste ? 1 : !dados ? 0 : Math.max(0, Math.min(1, pos / _rampa, (dados.n - pos) / _rampa))

    function tocar() {
        if (_ativo) return
        if (!animacoes || fator <= 0 || !dados) { terminou(); return }
        pos = 0
        _ativo = true                         // pede a folha; o motion começa quando ela estiver pronta
        if (carregada) _comecar()
    }
    function _comecar() {
        anim.duration = dados.n * 1000 / dados.fps * fator
        anim.restart()
    }

    Item {
        anchors.fill: parent
        clip: true
        visible: raiz.carregada && (raiz.tocando || raiz.teste)
        opacity: raiz.cobertura
        Image {
            id: folha
            readonly property int i: raiz.dados ? Math.min(raiz.dados.n - 1, Math.floor(raiz.pos)) : 0
            readonly property int c: raiz.dados ? raiz.dados["c" + raiz.tam] : 1
            readonly property real k: raiz.width / raiz.tam
            readonly property real passo: (raiz.tam + Q.vao) * k
            source: (raiz._ativo || raiz.teste) && raiz.dados ? Qt.resolvedUrl("quadros/" + raiz.icone + "-" + raiz.tam + ".png") : ""
            asynchronous: true
            cache: false
            smooth: true
            width: sourceSize.width * k
            height: sourceSize.height * k
            x: -(i % c) * passo
            y: -Math.floor(i / c) * passo
            onStatusChanged: {
                if (status === Image.Ready && raiz._ativo && !anim.running) raiz._comecar()
                else if (status === Image.Error && raiz._ativo) { console.warn("athena-motion:", raiz.icone, "sem quadros"); raiz._ativo = false; raiz.terminou() }
            }
        }
    }

    NumberAnimation {
        id: anim
        target: raiz
        property: "pos"
        from: 0
        to: raiz.dados ? raiz.dados.n : 1
        easing.type: Easing.Linear
        onFinished: { raiz._ativo = false; raiz.terminou() }   // a folha sai da memória (source vazio, sem cache)
    }
}
