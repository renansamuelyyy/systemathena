import QtQuick
import org.kde.kirigami as Kirigami

// Motion de um ícone da Athena: as peças do ícone se mexem como no motion aprovado (mesma duração e
// mesmo caminho, quadro a quadro). Em repouso mostra o ícone normal do tema; o motion só existe enquanto toca.
Item {
    id: raiz
    required property string icone          // "arquivos", "musica", ...
    property url base: Qt.resolvedUrl("pecas/" + icone)
    property bool animacoes: true
    property string imagemRepouso: ""        // ícone do tema (quando vazio, usa as próprias camadas em repouso)
    readonly property bool tocando: anim.running
    readonly property bool pronto: tocando && camadas.pronto     // tocando e já desenhado
    property real t: 0                       // ms desde o início

    signal terminou()

    property var mov: null
    // os dados (peças e movimento) ficam num Dados.qml gerado na instalação, ao lado das peças
    function carregar() {
        if (mov) return true
        const c = Qt.createComponent(base + "/Dados.qml", Component.PreferSynchronous)
        if (c.status !== Component.Ready) { console.log("athena-motion:", icone, c.errorString()); return false }
        const d = c.createObject(raiz)
        if (!d) return false
        camadas.spec = d.pilha
        mov = d.movimento
        d.destroy()
        return true
    }

    // segue a "velocidade das animações" do sistema (0 = sem animações; 2 = duas vezes mais lento...)
    readonly property real fator: Kirigami.Units.longDuration / 200

    function tocar() { tocarDesde(0) }

    // continua um motion que já começou há "decorrido" ms (de relógio): quando o ícone da doca é refeito no meio
    // do motion (o lançador vira a janela aberta), o ícone novo segue do ponto em que o antigo estava
    function tocarDesde(decorrido) {
        if (tocando) return
        if (!animacoes || fator <= 0 || !carregar()) { console.warn("athena-motion:", icone, "não tocou; fator", fator); terminou(); return }
        const total = mov.duracao_ms * fator
        if (decorrido >= total) { terminou(); return }
        anim.from = decorrido / fator
        anim.duration = total - decorrido
        console.warn("athena-motion:", icone, "tocando", Math.round(anim.duration), "ms a partir de", Math.round(anim.from))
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

    NumberAnimation { id: anim; target: raiz; property: "t"; to: mov ? mov.duracao_ms : 0; easing.type: Easing.Linear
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
