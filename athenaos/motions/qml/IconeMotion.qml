import QtQuick
import QtQuick.Window
import org.kde.kirigami as Kirigami
import "quadros.js" as Q

// Motion de um ícone da Athena: os quadros do motion aprovado (flipbook, 192 por segundo), já no tamanho
// exato da doca (54 px, ou 108 px em tela com escala). Nada é calculado por quadro: a placa de vídeo só mostra
// o pedaço certo de uma folha de quadros. A folha é lida só quando o motion toca e sai da memória no fim.
// O avanço dos quadros roda na linha de desenho (UniformAnimator), não na linha principal do Plasma: abrir o
// app (janela nova, ícone da doca refeito) não trava nem faz o motion pular.
// Em repouso este item não desenha nada: o ícone parado é o do tema, que fica por baixo.
Item {
    id: raiz
    required property string icone          // "arquivos", "musica", ...
    property bool animacoes: true
    property bool teste: false               // ferramenta de quadros: mostra o quadro de "pos", sem tocar
    property real pos: 0                     // (teste) quadro mostrado
    readonly property var dados: Q.info[icone] || null
    readonly property real fator: Kirigami.Units.longDuration / 200      // segue a velocidade das animações do sistema
    readonly property int tam: width * Screen.devicePixelRatio > 56 ? 108 : 54
    readonly property bool tocando: anim.running
    readonly property bool carregada: folha.status === Image.Ready
    property bool _ativo: false

    signal terminou()

    function tocar() {
        if (_ativo) return
        if (!animacoes || fator <= 0 || !dados) { terminou(); return }
        _ativo = true                         // pede a folha; o motion começa quando ela estiver pronta
        if (carregada) _comecar()
    }
    function _comecar() {
        efeito.pos = 0
        anim.duration = dados.n * 1000 / dados.fps * fator
        anim.restart()
    }

    Image {
        id: folha
        visible: false
        source: (raiz._ativo || raiz.teste) && raiz.dados ? Qt.resolvedUrl("quadros/" + raiz.icone + "-" + raiz.tam + ".png") : ""
        asynchronous: true
        cache: false
        smooth: true
        onStatusChanged: {
            if (status === Image.Ready && raiz._ativo && !anim.running) raiz._comecar()
            else if (status === Image.Error && raiz._ativo) { console.warn("athena-motion:", raiz.icone, "sem quadros"); raiz._ativo = false; raiz.terminou() }
        }
    }

    ShaderEffect {
        id: efeito
        anchors.fill: parent
        visible: raiz.carregada && (raiz._ativo || raiz.teste)
        readonly property variant folha: folha
        property real pos: raiz.teste ? raiz.pos : 0
        readonly property real n: raiz.dados ? raiz.dados.n : 1
        readonly property real cols: raiz.dados ? raiz.dados["c" + raiz.tam] : 1
        readonly property real passoX: folha.sourceSize.width > 0 ? (raiz.tam + Q.vao) / folha.sourceSize.width : 0
        readonly property real passoY: folha.sourceSize.height > 0 ? (raiz.tam + Q.vao) / folha.sourceSize.height : 0
        readonly property real ladoX: folha.sourceSize.width > 0 ? raiz.tam / folha.sourceSize.width : 0
        readonly property real ladoY: folha.sourceSize.height > 0 ? raiz.tam / folha.sourceSize.height : 0
        // entra e sai em 90 ms sobre o ícone parado (o desenho do motion aprovado é quase igual ao nosso ícone)
        readonly property real rampa: raiz.teste ? 0 : 0.09 * (raiz.dados ? raiz.dados.fps : 192)
        fragmentShader: Qt.resolvedUrl("shaders/quadro.frag.qsb")
    }

    UniformAnimator {
        id: anim
        target: efeito
        uniform: "pos"
        from: 0
        to: raiz.dados ? raiz.dados.n : 1
        easing.type: Easing.Linear
        onFinished: { raiz._ativo = false; raiz.terminou() }   // a folha sai da memória (source vazio, sem cache)
    }
}
