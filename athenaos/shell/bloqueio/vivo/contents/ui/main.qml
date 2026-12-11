import QtQuick
import QtMultimedia
import org.kde.plasma.plasmoid
import org.athena.bloqueio
import "perfis.js" as Perfis

// Papel de parede animado da Athena (refeito do zero).
//
// Como no macOS, mas melhor:
//  • na área de trabalho fica PARADO num quadro (só a imagem: o vídeo nem fica carregado);
//  • ao bloquear, a tela de bloqueio parte desse mesmo quadro e acelera suave até a velocidade normal (60 fps);
//  • ao desbloquear, a área de trabalho já está no mesmo quadro e faz a saída escolhida (suave, impulso ou misto)
//    até parar — o quadro onde parou vira a imagem da área de trabalho e o ponto de partida da próxima vez;
//  • ao entrar na sessão (ligar o PC / login) ele também anda e para do mesmo jeito;
//  • com a tela apagada não decodifica nada; "Reduzir movimento" deixa tudo parado;
//  • opcional: animar também na área de trabalho (desligado por padrão).
// A tela de bloqueio (kscreenlocker_greet) e a área de trabalho (plasmashell) são programas diferentes: os dois seguem o
// MESMO trajeto, uma conta a partir do relógio, combinada pelo arquivo athena-bloqueiorc.
WallpaperItem {
    id: raiz

    readonly property bool naTelaDeBloqueio: Qt.application.name.indexOf("kscreenlocker") >= 0
    readonly property string onde: naTelaDeBloqueio ? "bloqueio" : "area"
    readonly property string pacote: {
        const p = configuration && configuration.Pacote ? String(configuration.Pacote) : ""
        return (p || "/usr/share/wallpapers/AthenaHorizonte").replace(/^file:\/\//, "").replace(/\/+$/, "")
    }
    readonly property string arquivoVideo: Sessao.primeiroArquivo(pacote + "/contents/videos", ["*.mp4", "*.webm", "*.mkv", "*.mov"])
    readonly property string arquivoPoster: Sessao.primeiroArquivo(pacote + "/contents/images", ["*.png", "*.jpg", "*.jpeg"])
    readonly property string quadroParado: Sessao.pastaCache + "/vivo-parado.png"

    // ── ajustes (Configurações › Papel de parede), em athena-bloqueiorc [Vivo]
    property string saida: "impulso"
    property bool naArea: false
    property bool reduzir: false
    function lerAjustes() {
        saida = String(Sessao.ler("Vivo", "Saida", "impulso"))
        naArea = String(Sessao.ler("Vivo", "NaArea", "false")) === "true"
        reduzir = String(Sessao.ler("Vivo", "ReduzirMovimento", "false")) === "true"
    }

    function log() {
        const partes = ["athena-vivo:", onde]
        for (let i = 0; i < arguments.length; ++i) partes.push(arguments[i])
        console.info(partes.join(" "))
    }

    // ── onde o vídeo está parado (posição em ms) e a imagem desse quadro
    property real posicaoParada: 0
    property url imagemParada: ""
    function lerParada() {
        const valido = Sessao.ler("Parado", "Video", "") === arquivoVideo && Sessao.existe(quadroParado)
        posicaoParada = valido ? Number(Sessao.ler("Parado", "Posicao", 0)) : 0
        imagemParada = valido ? "file://" + quadroParado + "?" + Sessao.ler("Parado", "Quando", 0)
                              : (arquivoPoster ? "file://" + arquivoPoster : "")
    }

    // ── trajeto: "entrada" (acelera e segue a 1×), "saida:<curva>" (até parar) ou "continuo" (1×)
    property string tipo: ""
    property real base: 0
    property real t0: 0
    function alvo(t) {
        const d = t - t0
        if (tipo === "entrada") return base + Perfis.andadoEntrada(d)
        if (tipo.indexOf("saida:") === 0) return base + Perfis.andado(tipo.slice(6), d)
        return base + Math.max(0, d)
    }
    function taxa(t) {
        const d = t - t0
        if (tipo === "entrada") return Perfis.taxaEntrada(d)
        if (tipo.indexOf("saida:") === 0) return Perfis.taxa(tipo.slice(6), d)
        return d < 0 ? 0 : 1
    }
    function terminou(t) { return tipo.indexOf("saida:") === 0 && t - t0 >= Perfis.duracao(tipo.slice(6)) }
    function comecar(novoTipo, de, quando) {
        tipo = novoTipo; base = de; t0 = quando
        log("trajeto", tipo, "de", Math.round(de), "em", Math.round(quando - Sessao.agora()), "ms")
    }

    // ── estado: "parado" (só a imagem) · "preparando" (vídeo carregando) · "andando" · "dormindo" (tela apagada)
    property string estado: "parado"
    onEstadoChanged: log("estado", estado, "pos", Math.round(player.position), "tipo", tipo, "bloqueada", Sessao.bloqueada)
    property bool mostrandoVideo: false
    property string depoisDeCarregar: ""      // o que fazer quando o primeiro quadro chegar
    property bool esperandoQuadro: false
    property real pedido: 0                   // posição pedida antes de mostrar o vídeo

    // carrega o vídeo no quadro "de" (escondido atrás da imagem) e, quando o quadro chega, faz "acao"
    function preparar(de, acao) {
        if (!arquivoVideo) return
        depoisDeCarregar = acao
        pedido = de
        if (estado === "parado" || estado === "dormindo") estado = "preparando"
        if (player.mediaStatus === MediaPlayer.LoadedMedia || player.mediaStatus === MediaPlayer.BufferedMedia
                || player.mediaStatus === MediaPlayer.EndOfMedia)
            carregou()
    }
    function carregou() {
        if (estado !== "preparando") return
        esperandoQuadro = true
        desistir.disparou = false
        player.setPosition(pedido)
        player.pause()
        player.playbackRate = 1
    }
    Timer { id: desistir; interval: 1500; property bool disparou: false; onTriggered: { disparou = true; raiz.quadroChegou() } }
    function quadroChegou() {
        medidor.quadro()
        if (!esperandoQuadro) return
        // o primeiro quadro pode ainda ser o do começo do arquivo: espera o do ponto pedido (ou desiste em 1,5 s)
        if (Math.abs(player.position - pedido) > 120 && !desistir.disparou) {
            if (!desistir.running) desistir.start()
            return
        }
        desistir.stop()
        esperandoQuadro = false
        mostrandoVideo = true
        const acao = depoisDeCarregar
        depoisDeCarregar = ""
        if (acao === "entrada") {
            // tela de bloqueio: parte do quadro parado e acelera; publica o trajeto para a área de trabalho seguir
            comecar("entrada", player.position, Sessao.agora() + 34)
            Sessao.gravar("Movimento", { "Video": arquivoVideo, "Inicio": t0, "De": base })
        } else if (acao === "seguir") {
            // área de trabalho escondida atrás da tela de bloqueio: segue o trajeto dela (pode pular, ninguém vê)
            lerMovimento()
        } else if (acao.indexOf("saida:") === 0) {
            comecar(acao, player.position, Sessao.agora() + 34)
        } else if (acao === "continuo") {
            comecar("entrada", player.position, Sessao.agora() + 34)
        }
        andarAgora()
    }
    function andarAgora() {
        estado = "andando"
        player.playbackRate = Math.max(0.02, taxa(Sessao.agora()))
        player.play()
        corrigir(true)
    }
    function dormir() {
        if (estado === "parado") return
        player.pause()
        estado = "dormindo"
    }
    function acordar() {
        if (estado !== "dormindo") return
        if (naTelaDeBloqueio) {
            // a tela acendeu: volta a andar dali mesmo, acelerando suave (novo trajeto, publicado)
            comecar("entrada", player.position, Sessao.agora() + 34)
            Sessao.gravar("Movimento", { "Video": arquivoVideo, "Inicio": t0, "De": base })
        }
        andarAgora()
    }
    function parar() {
        player.pause()
        estado = "parado"
        tipo = ""
        if (!mostrandoVideo) return
        // guarda o quadro exato em que parou: vira a imagem da área de trabalho e o ponto de partida da próxima tela
        // de bloqueio. A troca vídeo → imagem só acontece quando a imagem está pronta (são iguais: ninguém vê).
        Sessao.guardarQuadro(saidaVideo, quadroParado, "Parado",
                             { "Video": arquivoVideo, "Posicao": player.position, "Quando": Math.round(Sessao.agora()) })
    }

    // a tela de bloqueio, ao sair, diz exatamente onde o vídeo dela estava e quando (vale mais que a conta)
    function publicarSaida() {
        if (!naTelaDeBloqueio || estado !== "andando") return
        Sessao.gravar("Saida", { "Video": arquivoVideo, "Posicao": player.position, "Quando": Sessao.agora() })
    }
    function lerMovimento() {
        if (Sessao.ler("Movimento", "Video", "") !== arquivoVideo) return
        comecar("entrada", Number(Sessao.ler("Movimento", "De", 0)), Number(Sessao.ler("Movimento", "Inicio", 0)))
    }

    // ── desbloqueou / entrou na sessão: a saída escolhida, a partir do quadro certo
    function sair() {
        if (reduzir || !arquivoVideo) { if (estado !== "parado") parar(); return }
        // "Também animar na área de trabalho": não para, segue em velocidade normal
        const nome = naArea ? "continuo" : "saida:" + saida
        let de = player.position, quando = Sessao.agora()
        if (Sessao.ler("Saida", "Video", "") === arquivoVideo) {
            const q = Number(Sessao.ler("Saida", "Quando", 0))
            if (quando - q < 3000) { de = Number(Sessao.ler("Saida", "Posicao", 0)); quando = q }
        }
        if (estado === "andando" && mostrandoVideo) {
            comecar(nome, de, quando)
            corrigir(false, 60)
        } else {
            // o vídeo ainda não estava pronto aqui: parte do quadro parado
            preparar(posicaoParada, nome)
        }
    }

    // ── corrige a velocidade para seguir o trajeto (diferenças pequenas viram até ±12% de velocidade: imperceptível)
    function corrigir(pularSePreciso, limite) {
        if (!tipo || player.duration <= 0) return
        const d = player.duration
        const agora = Sessao.agora()
        if (terminou(agora)) {
            parar(); return
        }
        let erro = ((alvo(agora) - player.position) % d + d) % d
        if (erro > d / 2) erro -= d
        // escondido pode pular à vontade; na frente das pessoas, só ajusta a velocidade
        const escondido = !naTelaDeBloqueio && Sessao.bloqueada
        const pulo = limite !== undefined ? limite : (escondido ? 250 : 900)
        const t = taxa(agora)
        if (Math.abs(erro) > pulo || (pularSePreciso && escondido)) {
            if (Math.abs(erro) > 40) player.setPosition(((alvo(agora + 80) % d) + d) % d)
            player.playbackRate = Math.max(0.02, t)
            return
        }
        player.playbackRate = Math.max(0.02, t + Math.max(-0.12, Math.min(0.12, erro / 600)) * Math.max(0.25, Math.min(1, t)))
    }
    Timer {
        interval: 33
        repeat: true
        running: raiz.estado === "andando"
        onTriggered: raiz.corrigir(false)
    }

    // ── medida de quadros por segundo (o que aparece de verdade na tela), para o teste no PC real
    QtObject {
        id: medidor
        property int quadros: 0
        property real desde: 0
        property real pior: 999
        property real somaFps: 0
        property int janelas: 0
        function quadro() {
            if (raiz.estado !== "andando" || Math.abs(player.playbackRate - 1) > 0.15) { desde = 0; return }
            const agora = Sessao.agora()
            if (!desde) { desde = agora; quadros = 0; return }
            quadros++
            if (agora - desde >= 1000) {
                const fps = quadros * 1000 / (agora - desde)
                pior = Math.min(pior, fps); somaFps += fps; janelas++
                Sessao.gravar("Medida", { "Onde": raiz.onde, "Fps": Math.round(fps * 10) / 10,
                                          "Media": Math.round(somaFps / janelas * 10) / 10, "Pior": Math.round(pior * 10) / 10,
                                          "Janelas": janelas, "Quando": Math.round(agora) })
                raiz.log("fps", fps.toFixed(1), "média", (somaFps / janelas).toFixed(1), "pior", pior.toFixed(1))
                desde = agora; quadros = 0
            }
        }
    }

    // ── o que dispara cada coisa
    Connections {
        target: Sessao
        function onBloqueadaMudou() {
            raiz.log("sessão bloqueada", Sessao.bloqueada)
            if (raiz.naTelaDeBloqueio) return
            if (Sessao.bloqueada) {
                if (raiz.reduzir) return
                raiz.lerParada()
                if (raiz.estado === "andando" && raiz.mostrandoVideo) raiz.lerMovimento()
                else raiz.preparar(raiz.posicaoParada, "seguir")
            } else {
                raiz.sair()
            }
        }
        function onTelaLigadaMudou() {
            raiz.log("tela ligada", Sessao.telaLigada)
            if (Sessao.telaLigada) raiz.acordar(); else raiz.dormir()
        }
        function onMudou(grupo) {
            if (grupo === "Vivo") {
                raiz.lerAjustes()
                if (raiz.naTelaDeBloqueio || Sessao.bloqueada) return
                if (raiz.reduzir && raiz.estado !== "parado") raiz.parar()
                else if (raiz.naArea && raiz.estado === "parado" && !raiz.reduzir) raiz.preparar(raiz.posicaoParada, "continuo")
                else if (!raiz.naArea && (raiz.tipo === "entrada" || raiz.tipo === "continuo")) raiz.comecar("saida:" + raiz.saida, raiz.player.position, Sessao.agora())
            }
            if (grupo === "Movimento" && !raiz.naTelaDeBloqueio && Sessao.bloqueada) {
                raiz.lerMovimento()
                if (raiz.estado === "andando") raiz.corrigir(true)
                else if (raiz.estado === "dormindo" && Sessao.telaLigada) raiz.acordar()
            }
            if (grupo === "Saida" && !raiz.naTelaDeBloqueio && !Sessao.bloqueada && raiz.tipo.indexOf("saida:") === 0) {
                // a âncora da tela de bloqueio chegou depois do aviso de desbloqueio: refaz a saída a partir dela
                raiz.sair()
            }
        }
        function onQuadroGuardado(caminho) {
            raiz.imagemParada = "file://" + caminho + "?" + Math.round(Sessao.agora())
        }
    }
    readonly property alias player: player
    Component.onCompleted: {
        lerAjustes()
        lerParada()
        if (!imagemParada) loading = false
        if (reduzir || !arquivoVideo) return
        if (naTelaDeBloqueio) preparar(posicaoParada, "entrada")
        else if (Sessao.consultarBloqueio()) preparar(posicaoParada, "seguir")
        else if (naArea) preparar(posicaoParada, "continuo")
        else preparar(posicaoParada, "saida:login-" + saida)      // entrou na sessão: anda um pouco e para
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
        id: saidaVideo
        anchors.fill: parent
        fillMode: VideoOutput.PreserveAspectCrop
        visible: raiz.mostrandoVideo
    }
    Connections {
        target: saidaVideo.videoSink
        function onVideoFrameChanged() { raiz.quadroChegou() }
    }
    MediaPlayer {
        id: player
        source: raiz.estado !== "parado" || raiz.mostrandoVideo ? "file://" + raiz.arquivoVideo : ""
        videoOutput: saidaVideo
        loops: MediaPlayer.Infinite
        onMediaStatusChanged: {
            if (mediaStatus === MediaPlayer.LoadedMedia) raiz.carregou()
            if (mediaStatus === MediaPlayer.InvalidMedia) { console.warn("athena-vivo: vídeo inválido", raiz.arquivoVideo); raiz.estado = "parado" }
        }
        onErrorOccurred: (erro, texto) => console.warn("athena-vivo:", texto)
    }
}
