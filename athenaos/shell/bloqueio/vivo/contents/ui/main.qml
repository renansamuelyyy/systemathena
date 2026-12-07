import QtQuick
import QtMultimedia
import org.kde.plasma.plasmoid
import org.athena.bloqueio

// Papel de parede animado da Athena (baseado na ideia do GPT, refeito):
// • na área de trabalho o vídeo fica PARADO num quadro (não gasta nada: nem o vídeo fica carregado, só a imagem);
// • na tela de bloqueio ele começa a andar devagar a partir desse mesmo quadro (acelera suave, sem tranco);
// • ao desbloquear, a área de trabalho já está no mesmo ponto do vídeo e ele vai freando até parar — sem pulo;
// • com a tela apagada ele não decodifica nada.
// A tela de bloqueio e a área de trabalho são programas diferentes; os dois seguem o MESMO trajeto (uma conta
// a partir do relógio), que a tela de bloqueio publica em athena-bloqueiorc.
WallpaperItem {
    id: raiz

    readonly property bool naTelaDeBloqueio: Qt.application.name.indexOf("kscreenlocker") >= 0
    readonly property string pacote: {
        const p = configuration && configuration.Pacote ? String(configuration.Pacote) : ""
        return (p || "/usr/share/wallpapers/AthenaSeda").replace(/^file:\/\//, "").replace(/\/+$/, "")
    }
    readonly property string arquivoVideo: Sessao.primeiroArquivo(pacote + "/contents/videos", ["*.mp4", "*.webm", "*.mkv"])
    readonly property string arquivoPoster: Sessao.primeiroArquivo(pacote + "/contents/images", ["*.png", "*.jpg"])
    readonly property string quadroParado: Sessao.pastaCache + "/vivo-parado.png"

    // aceleração ao começar (ms) e frenagem ao desbloquear (ms)
    readonly property int partida: 1800
    readonly property int frenagem: 2600

    // ── onde o vídeo está parado (posição em ms) e a imagem desse quadro
    property real posicaoParada: 0
    property url imagemParada: ""
    function lerParada() {
        const valido = Sessao.ler("Parado", "Video", "") === arquivoVideo && Sessao.existe(quadroParado)
        posicaoParada = valido ? Number(Sessao.ler("Parado", "Posicao", 0)) : 0
        imagemParada = valido ? "file://" + quadroParado + "?" + Sessao.ler("Parado", "Quando", 0) : (arquivoPoster ? "file://" + arquivoPoster : "")
    }

    // ── trajeto: começa em "de" no instante "inicio", acelera de 0 a 1× em "partida" ms e segue a 1×
    property real inicio: 0
    property real de: 0
    property bool temTrajeto: false
    function lerTrajeto() {
        if (Sessao.ler("Movimento", "Video", "") !== arquivoVideo) { temTrajeto = false; return }
        inicio = Number(Sessao.ler("Movimento", "Inicio", 0))
        de = Number(Sessao.ler("Movimento", "De", 0))
        temTrajeto = inicio > 0
    }
    // âncora: a tela de bloqueio, ao sair, diz exatamente onde o vídeo dela estava (vale mais que a conta)
    property bool usarAncora: false
    property real ancora: 0
    property real ancoraT: 0
    function publicarSaida() {
        if (estado !== "andando") return
        Sessao.gravar("Saida", { "Video": arquivoVideo, "Posicao": player.position, "Quando": Sessao.agora() })
    }
    function lerSaida() {
        if (Sessao.ler("Saida", "Video", "") !== arquivoVideo) return
        const q = Number(Sessao.ler("Saida", "Quando", 0))
        if (Sessao.agora() - q > 3000) return
        ancora = Number(Sessao.ler("Saida", "Posicao", 0)); ancoraT = q; usarAncora = true
        if (estado === "andando") seguir(false, 60)
    }
    function alvo(t) {               // posição (ms) no instante t
        if (usarAncora) return ancora + (t - ancoraT)
        const s = (t - inicio) / partida
        const andado = s <= 0 ? 0 : (s < 1 ? partida * (s * s * s - s * s * s * s / 2) : partida / 2 + (t - inicio - partida))
        return de + andado
    }
    function ritmo(t) {              // velocidade (1 = normal) no instante t
        if (usarAncora) return 1
        const s = Math.min(1, Math.max(0, (t - inicio) / partida))
        return s * s * (3 - 2 * s)
    }

    // ── estado: "parado" (só a imagem) · "preparando" · "andando" · "freando" · "dormindo" (tela apagada)
    property string estado: "parado"
    onEstadoChanged: console.info("athena-vivo:", naTelaDeBloqueio ? "bloqueio" : "area", "estado", estado, "pos", player.position,
                                  "bloqueada", Sessao.bloqueada, "tela", Sessao.telaLigada, "trajeto", temTrajeto, de, inicio)
    property bool mostrandoVideo: false
    property real ritmoNaFreada: 1
    property real comecoDaFreada: 0
    readonly property bool precisaDoVideo: estado !== "parado" && arquivoVideo !== ""

    function andar() {
        if (!arquivoVideo) return
        if (estado === "parado") { estado = "preparando"; return }    // o vídeo carrega; "carregou" continua daqui
        if (estado === "dormindo" || estado === "freando") estado = "preparando"
        if (player.mediaStatus === MediaPlayer.LoadedMedia || player.mediaStatus === MediaPlayer.BufferedMedia
                || player.mediaStatus === MediaPlayer.EndOfMedia)
            carregou()
    }
    function carregou() {
        if (estado !== "preparando") return
        if (naTelaDeBloqueio) {
            // parte do quadro em que a área de trabalho parou: primeiro posiciona, e só anda quando o quadro chegou
            esperandoQuadro = true
            player.setPosition(posicaoParada)
            player.pause()
        } else {
            // atrás da tela de bloqueio: já vai para o ponto do trajeto e anda junto (ninguém vê esta parte)
            esperandoQuadro = true
            lerTrajeto()
            seguir(true)
            player.play()
            estado = "andando"
        }
    }
    property bool esperandoQuadro: false
    Timer { id: desistir; interval: 1500; property bool disparou: false; onTriggered: { disparou = true; raiz.quadroChegou() } }
    function quadroChegou() {
        if (!esperandoQuadro) return
        // o primeiro quadro pode ainda ser o do começo do arquivo: espera o do ponto pedido (ou desiste em 1,5 s)
        if (naTelaDeBloqueio && Math.abs(player.position - posicaoParada) > 150 && !desistir.disparou) {
            if (!desistir.running) desistir.start()
            return
        }
        desistir.stop()
        esperandoQuadro = false
        mostrandoVideo = true
        if (!naTelaDeBloqueio) return
        // publica o trajeto: daqui em diante os dois programas seguem a mesma conta
        inicio = Sessao.agora() + 40
        de = player.position
        temTrajeto = true
        Sessao.gravar("Movimento", { "Video": arquivoVideo, "Inicio": inicio, "De": de })
        player.playbackRate = 0.02
        player.play()
        estado = "andando"
    }
    function dormir() {
        if (estado === "parado") return
        player.pause()
        estado = "dormindo"
    }
    function acordar() {
        if (estado !== "dormindo") return
        if (naTelaDeBloqueio) {
            // tela acendeu de novo: o vídeo volta a andar dali mesmo, acelerando suave (novo trajeto)
            estado = "andando"
            inicio = Sessao.agora() + 40
            de = player.position
            temTrajeto = true
            Sessao.gravar("Movimento", { "Video": arquivoVideo, "Inicio": inicio, "De": de })
            player.playbackRate = 0.02
            player.play()
        } else {
            estado = "andando"
            seguir(true)
            player.play()
        }
    }
    function frear() {
        console.info("athena-vivo: freando de", player.position, "alvo", Math.round(alvo(Sessao.agora())), "ritmo", player.playbackRate, "estado", estado, "vídeo", mostrandoVideo)
        if (estado === "andando" && mostrandoVideo) {
            usarAncora = false
            ritmoNaFreada = Math.max(0.05, player.playbackRate)
            comecoDaFreada = Sessao.agora()
            estado = "freando"
        } else {
            parar()
        }
    }
    function parar() {
        player.pause()
        estado = "parado"
        if (!mostrandoVideo) return
        // guarda o quadro exato em que parou: ele vira a imagem da área de trabalho e o ponto de partida da
        // próxima tela de bloqueio. A troca vídeo → imagem só acontece depois que a imagem está pronta (iguais).
        const quando = Math.round(Sessao.agora())
        Sessao.guardarQuadro(saida, quadroParado, "Parado", { "Video": arquivoVideo, "Posicao": player.position, "Quando": quando })
    }

    // corrige a velocidade para seguir o trajeto (diferenças pequenas viram ±10% de velocidade, imperceptível)
    function seguir(pularSePreciso, limite) {
        if ((!temTrajeto && !usarAncora) || player.duration <= 0) return
        const d = player.duration
        const agora = Sessao.agora()
        let erro = ((alvo(agora) - player.position) % d + d) % d
        if (erro > d / 2) erro -= d
        // atrás da tela de bloqueio pode pular à vontade (ninguém vê); na frente, só corrige a velocidade
        const pulo = limite !== undefined ? limite : (naTelaDeBloqueio ? 900 : 250)
        if (Math.abs(erro) > pulo || pularSePreciso) {
            if (Math.abs(erro) > 40) player.setPosition(((alvo(agora + 80) % d) + d) % d)
            player.playbackRate = Math.max(0.02, ritmo(agora))
            return
        }
        player.playbackRate = Math.max(0.02, ritmo(agora) + Math.max(-0.15, Math.min(0.15, erro / 700)))
    }
    Timer {
        interval: 66
        repeat: true
        running: raiz.estado === "andando" || raiz.estado === "freando"
        onTriggered: {
            if (raiz.estado === "andando") {
                raiz.seguir(false)
            } else {
                // freada: velocidade cai como (1 − s)², do jeito que estava até parar
                const s = (Sessao.agora() - raiz.comecoDaFreada) / raiz.frenagem
                if (s >= 1) { raiz.parar(); return }
                player.playbackRate = Math.max(0.02, raiz.ritmoNaFreada * (1 - s) * (1 - s))
            }
        }
    }

    // ── o que dispara cada coisa
    Connections {
        target: Sessao
        function onBloqueadaMudou() {
            console.info("athena-vivo:", raiz.naTelaDeBloqueio ? "bloqueio" : "area", "sessão bloqueada", Sessao.bloqueada)
            if (raiz.naTelaDeBloqueio) return
            if (Sessao.bloqueada) { raiz.lerParada(); raiz.andar() } else raiz.frear()
        }
        function onTelaLigadaMudou() {
            console.info("athena-vivo:", raiz.naTelaDeBloqueio ? "bloqueio" : "area", "tela ligada", Sessao.telaLigada)
            if (Sessao.telaLigada) raiz.acordar(); else raiz.dormir()
        }
        function onMudou(grupo) {
            console.info("athena-vivo:", raiz.naTelaDeBloqueio ? "bloqueio" : "area", "mudou", grupo)
            if (grupo === "Saida" && !raiz.naTelaDeBloqueio) raiz.lerSaida()
            if (grupo === "Movimento" && !raiz.naTelaDeBloqueio) {
                raiz.usarAncora = false
                raiz.lerTrajeto()
                if (raiz.estado === "andando") raiz.seguir(true)
                else if (raiz.estado === "dormindo" && Sessao.telaLigada) raiz.acordar()
            }
        }
        function onQuadroGuardado(caminho) {
            raiz.imagemParada = "file://" + caminho + "?" + Math.round(Sessao.agora())
        }
    }
    Component.onCompleted: {
        lerParada()
        if (!imagemParada) loading = false
        if (naTelaDeBloqueio) andar()
        else if (Sessao.bloqueada) andar()
    }

    // ── imagem parada (sempre por baixo) e o vídeo por cima quando está andando
    Image {
        id: imagem
        anchors.fill: parent
        source: raiz.imagemParada
        fillMode: Image.PreserveAspectCrop
        cache: false
        smooth: true
        onStatusChanged: {
            if (status !== Image.Ready) return
            raiz.loading = false
            // a imagem do quadro onde parou ficou pronta: o vídeo pode sair (e liberar a memória)
            if (raiz.estado === "parado") raiz.mostrandoVideo = false
        }
    }
    VideoOutput {
        id: saida
        anchors.fill: parent
        fillMode: VideoOutput.PreserveAspectCrop
        visible: raiz.mostrandoVideo
    }
    Connections {
        target: saida.videoSink
        function onVideoFrameChanged() { raiz.quadroChegou() }
    }
    MediaPlayer {
        id: player
        source: raiz.precisaDoVideo || raiz.mostrandoVideo ? "file://" + raiz.arquivoVideo : ""
        videoOutput: saida
        loops: MediaPlayer.Infinite
        onMediaStatusChanged: {
            if (mediaStatus === MediaPlayer.LoadedMedia) raiz.carregou()
            if (mediaStatus === MediaPlayer.InvalidMedia) { console.warn("athena-vivo: vídeo inválido", raiz.arquivoVideo); raiz.estado = "parado" }
        }
        onErrorOccurred: (erro, texto) => console.warn("athena-vivo:", texto)
    }
}
