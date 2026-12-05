import QtQuick

// Motion de um ícone da Athena: as peças do ícone se mexem como no motion aprovado (mesma duração e
// mesmo caminho, quadro a quadro). Em repouso mostra o ícone normal do tema; o motion só existe enquanto toca.
Item {
    id: raiz
    required property string icone          // "arquivos", "musica", ...
    property url base: Qt.resolvedUrl("pecas/" + icone)
    property bool animacoes: true
    property string imagemRepouso: ""        // ícone do tema (quando vazio, usa as próprias camadas em repouso)
    readonly property bool tocando: anim.running
    property real t: 0                       // ms desde o início

    signal terminou()

    property var mov: null
    function carregar() {
        if (mov) return true
        const x = new XMLHttpRequest()
        x.open("GET", base + "/movimento.json", false)
        x.send()
        if (x.status !== 200 && x.status !== 0) return false
        try { mov = JSON.parse(x.responseText) } catch (e) { return false }
        const y = new XMLHttpRequest()
        y.open("GET", base + "/pilha.json", false)
        y.send()
        try { camadas.spec = JSON.parse(y.responseText) } catch (e) { return false }
        return true
    }

    function tocar() {
        if (tocando) return
        if (!animacoes || !carregar()) { terminou(); return }
        anim.duration = mov.duracao_ms
        anim.restart()
    }

    // valor de cada peça no instante t (amostras a cada passo_ms, interpoladas)
    readonly property var params: {
        if (!mov) return ({})
        const f = Math.max(0, raiz.t / mov.passo_ms)
        const out = {}
        for (const nome in mov.pecas) {
            const peca = mov.pecas[nome], o = Object.assign({}, mov.origens[nome] || {})
            for (const campo in peca) {
                const a = peca[campo], n = a.length
                const i = Math.min(n - 1, Math.floor(f)), j = Math.min(n - 1, i + 1), u = Math.min(1, f - i)
                o[campo] = a[i] + (a[j] - a[i]) * u
            }
            out[nome] = o
        }
        return out
    }

    NumberAnimation { id: anim; target: raiz; property: "t"; from: 0; to: mov ? mov.duracao_ms : 0; easing.type: Easing.Linear
                      onFinished: { raiz.t = 0; raiz.terminou() } }

    Image {
        anchors.fill: parent
        visible: !raiz.tocando && raiz.imagemRepouso !== ""
        source: raiz.imagemRepouso
        sourceSize: Qt.size(width * Screen.devicePixelRatio, height * Screen.devicePixelRatio)
        smooth: true
    }
    IconeCamadas {
        id: camadas
        anchors.fill: parent
        visible: raiz.tocando || raiz.imagemRepouso === ""
        pasta: raiz.base
        params: raiz.params
    }
}
