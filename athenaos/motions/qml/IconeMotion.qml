import QtQuick
import QtQuick.Window
import org.kde.kirigami as Kirigami
import "quadros.js" as Q

// Motion de um ícone da Athena: os quadros do motion aprovado (flipbook, 192 por segundo), já no tamanho
// exato da doca (62 px com o zoom da doca, ou 124 px em tela com escala; há também 54 e 108). Nada é calculado por quadro: a placa de vídeo só mostra
// o pedaço certo de uma folha de quadros. A folha é lida só quando o motion toca e sai da memória no fim.
// O motion nunca pula: cada quadro desenhado avança no máximo 34 ms do motion. Se o sistema para um instante
// (um app pesado abrindo), o motion para junto e continua do mesmo ponto, sem salto.
// Em repouso este item não desenha nada: o ícone parado é o do tema, que fica por baixo.
Item {
    id: raiz
    required property string icone          // "arquivos", "musica", ...
    property bool animacoes: true
    property bool teste: false               // ferramenta de quadros: mostra o quadro de "pos", sem tocar
    property real pos: 0                     // quadro mostrado (0 .. n)
    property int travadas: 0                 // quadros em que o sistema demorou mais de 34 ms (só para medir)
    readonly property var dados: Q.info[icone] || null
    readonly property real fator: Kirigami.Units.longDuration / 200      // segue a velocidade das animações do sistema
    // a folha no tamanho certo (ou a menor maior que ele): 54, 62, 108 ou 124 px
    readonly property int tam: { const p = Math.round(width * Screen.devicePixelRatio); return p <= 54 ? 54 : p <= 62 ? 62 : p <= 108 ? 108 : 124 }
    readonly property bool tocando: passo.running
    // Calendário: as páginas chegam em branco e os dias de verdade (de quem usa o motion: a doca) são escritos por cima
    readonly property bool comData: !!dados && dados.data === true
    property string fonteData: "image://athena-data/"
    readonly property bool carregada: folha.status === Image.Ready && (!comData || (mascara.status === Image.Ready && hoje.status === Image.Ready && ontem.status === Image.Ready))
    property bool _ativo: false
    property bool _primeiro: false           // o 1º quadro mostra o quadro 0 (o tempo até ele não conta)

    signal terminou()

    function tocar() {
        if (_ativo) return
        if (!animacoes || fator <= 0 || !dados) { terminou(); return }
        _ativo = true                         // pede a folha; o motion começa quando ela estiver pronta
        if (carregada) _comecar()
    }
    function _comecar() {
        pos = 0; travadas = 0; _primeiro = true
        passo.start()
    }

    Image {
        id: folha
        visible: false
        source: (raiz._ativo || raiz.teste) && raiz.dados ? Qt.resolvedUrl("quadros/" + raiz.icone + "-" + raiz.tam + ".png") : ""
        asynchronous: true
        cache: false
        smooth: true
        onStatusChanged: {
            if (raiz.carregada && raiz._ativo && !passo.running) raiz._comecar()
            else if (status === Image.Error && raiz._ativo) { console.warn("athena-motion:", raiz.icone, "sem quadros"); raiz._ativo = false; raiz.terminou() }
        }
    }

    onCarregadaChanged: if (carregada && _ativo && !passo.running) _comecar()
    readonly property bool _pedeData: comData && (_ativo || teste)
    Image { id: mascara; visible: false; asynchronous: true; cache: false; smooth: true
        source: raiz._pedeData ? Qt.resolvedUrl("quadros/" + raiz.icone + "-mascara-" + raiz.tam + ".png") : "" }
    Image { id: hoje; visible: false; cache: false; smooth: true; sourceSize: Qt.size(raiz.tam * 2, raiz.tam * 2); source: raiz._pedeData ? raiz.fonteData + "hoje" : "" }
    Image { id: ontem; visible: false; cache: false; smooth: true; sourceSize: Qt.size(raiz.tam * 2, raiz.tam * 2); source: raiz._pedeData ? raiz.fonteData + "ontem" : "" }

    ShaderEffect {
        id: efeito
        anchors.fill: parent
        visible: raiz.carregada && (raiz._ativo || raiz.teste)
        readonly property variant folha: folha
        readonly property variant mascara: mascara
        readonly property variant hoje: hoje
        readonly property variant ontem: ontem
        readonly property real corpo: 824 / 1024          // o ícone dentro do quadrado (molde.py): o texto vai no mesmo lugar
        property real pos: raiz.pos
        readonly property real n: raiz.dados ? raiz.dados.n : 1
        readonly property real cols: raiz.dados ? raiz.dados["c" + raiz.tam] : 1
        readonly property real passoX: folha.sourceSize.width > 0 ? (raiz.tam + Q.vao) / folha.sourceSize.width : 0
        readonly property real passoY: folha.sourceSize.height > 0 ? (raiz.tam + Q.vao) / folha.sourceSize.height : 0
        readonly property real ladoX: folha.sourceSize.width > 0 ? raiz.tam / folha.sourceSize.width : 0
        readonly property real ladoY: folha.sourceSize.height > 0 ? raiz.tam / folha.sourceSize.height : 0
        // entra e sai em 90 ms sobre o ícone parado (o desenho do motion aprovado é quase igual ao nosso ícone)
        readonly property real rampa: raiz.teste ? 0 : 0.09 * (raiz.dados ? raiz.dados.fps : 192)
        fragmentShader: Qt.resolvedUrl(raiz.comData ? "shaders/calendario.frag.qsb" : "shaders/quadro.frag.qsb")
    }

    // um passo por quadro desenhado: tempo real, mas nunca mais que 34 ms de motion por quadro (2 quadros a 60 Hz)
    FrameAnimation {
        id: passo
        onTriggered: {
            const dt = raiz._primeiro ? 0 : Math.min(frameTime, 0.034)
            if (!raiz._primeiro && frameTime > 0.034) raiz.travadas++
            raiz._primeiro = false
            raiz.pos += dt * raiz.dados.fps / raiz.fator
            if (raiz.pos >= raiz.dados.n) {
                raiz.pos = raiz.dados.n
                stop()
                raiz._ativo = false; raiz.terminou()   // a folha sai da memória (source vazio, sem cache)
            }
        }
    }
}
