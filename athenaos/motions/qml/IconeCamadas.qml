import QtQuick

// Ícone montado em camadas (mesma pilha do desenho), desenhado ao vivo pela placa de vídeo.
// pasta: onde estão as peças (pilha.json + PNGs). params: posição de cada peça agora (vem do motion).
Item {
    id: raiz
    property url pasta
    property var spec: null
    property var params: ({})
    readonly property real k: width / 1024
    readonly property bool pronto: _final !== null
    property var _final: null

    function _p(nome, repouso) { return Object.assign({}, repouso || {}, raiz.params[nome] || {}) }

    onSpecChanged: Qt.callLater(montar)
    onWidthChanged: if (spec) Qt.callLater(montar)

    function limpar() {
        for (let i = raiz.children.length - 1; i >= 0; --i) raiz.children[i].destroy()
        _final = null
    }

    function montar() {
        limpar()
        if (!spec || width <= 0) return
        let estagio = estagioComp.createObject(raiz)
        const mascaras = {}
        // máscaras dos vidros usadas como recorte por peças anteriores a eles
        for (const c of spec.camadas) {
            if (c.recorte && !mascaras[c.recorte]) {
                const v = spec.camadas.find(x => x.nome === c.recorte)
                const it = estagioComp.createObject(raiz)
                pecaComp.createObject(it, { source: raiz.pasta + "/" + v.mascara, k: Qt.binding(() => raiz.k), p: Qt.binding(() => raiz._p(v.nome, v.repouso)) })
                mascaras[c.recorte] = fonteComp.createObject(raiz, { sourceItem: it })
            }
        }
        for (const c of spec.camadas) {
            if (c.tipo === "folha") {
                // página virando: tudo o que já foi desenhado vai por baixo, a folha por cima com a dobra
                const nome = c.nome
                const abaixo = fonteComp.createObject(raiz, { sourceItem: estagio })
                const pag = imgComp.createObject(raiz, { source: raiz.pasta + "/" + c.img })
                const novo = estagioComp.createObject(raiz)
                const P = () => raiz._p(nome, c.repouso)
                folhaComp.createObject(novo, { abaixo: abaixo, pagina: pag,
                    op: Qt.binding(() => P().op || 0), ang: Qt.binding(() => P().ang || 45), d0: Qt.binding(() => P().d0 !== undefined ? P().d0 : 2000),
                    raio: Qt.binding(() => P().R || 60), bw: Qt.binding(() => P().bw !== undefined ? P().bw : .8),
                    sv: Qt.binding(() => P().sv !== undefined ? P().sv : .3), so: Qt.binding(() => P().so !== undefined ? P().so : .3) })
                estagio = novo
            } else if (c.tipo === "solido" && c.giro) {
                // peça que gira com borrão de movimento (o giro e o borrão são feitos no shader)
                const nome = c.nome
                const img = imgComp.createObject(raiz, { source: raiz.pasta + "/" + c.img })
                const o = c.giro
                giroComp.createObject(estagio, { source: img, centro: Qt.point(o[0] / 1024, o[1] / 1024),
                                                 rot: Qt.binding(() => raiz._p(nome).rot || 0), gb: Qt.binding(() => raiz._p(nome).gb || 0) })
            } else if (c.tipo === "solido" && c.forma) {
                // luz parada, forma se mexendo: imagem fixa recortada pela forma em movimento
                const nome = c.nome
                const img = imgComp.createObject(raiz, { source: raiz.pasta + "/" + c.img })
                const it = estagioComp.createObject(raiz)
                pecaComp.createObject(it, { source: raiz.pasta + "/" + c.forma, k: Qt.binding(() => raiz.k), p: Qt.binding(() => raiz._p(nome, c.repouso)) })
                const fm = fonteComp.createObject(raiz, { sourceItem: it })
                recorteComp.createObject(estagio, { source: img, mascara: fm })
            } else if (c.tipo === "solido" && c.recorte) {
                const nome = c.nome
                const it = estagioComp.createObject(raiz)
                pecaComp.createObject(it, { source: raiz.pasta + "/" + c.img, k: Qt.binding(() => raiz.k), p: Qt.binding(() => raiz._p(nome, c.repouso)),
                                            degrade: c.degrade || null })
                const f = fonteComp.createObject(raiz, { sourceItem: it })
                recorteComp.createObject(estagio, { source: f, mascara: mascaras[c.recorte] })
            } else if (c.tipo === "fundo" || c.tipo === "solido") {
                pecaComp.createObject(estagio, { source: raiz.pasta + "/" + c.img, k: Qt.binding(() => raiz.k),
                                                  p: Qt.binding(() => raiz._p(c.nome || c.tipo, c.repouso)), degrade: c.degrade || null,
                                                  revelar: !!c.revelar })
            } else if (c.tipo === "vidro") {
                const nome = c.nome
                const abaixo = fonteComp.createObject(raiz, { sourceItem: estagio })
                const sig = c.refr * raiz.width * Screen.devicePixelRatio / 1024
                const h = desfoqueComp.createObject(raiz, { source: abaixo, passo: Qt.point(1 / (raiz.width * Screen.devicePixelRatio), 0), sigma: sig })
                const fh = fonteComp.createObject(raiz, { sourceItem: h })
                const v = desfoqueComp.createObject(raiz, { source: fh, passo: Qt.point(0, 1 / (raiz.width * Screen.devicePixelRatio)), sigma: sig })
                const fv = fonteComp.createObject(raiz, { sourceItem: v })
                const mItem = estagioComp.createObject(raiz)
                pecaComp.createObject(mItem, { source: raiz.pasta + "/" + c.mascara, k: Qt.binding(() => raiz.k), p: Qt.binding(() => raiz._p(nome, c.repouso)) })
                const fm = mascaras[nome] || fonteComp.createObject(raiz, { sourceItem: mItem })
                if (mascaras[nome]) mItem.destroy()
                const sItem = estagioComp.createObject(raiz)
                pecaComp.createObject(sItem, { source: raiz.pasta + "/" + c.sombra, k: Qt.binding(() => raiz.k), p: Qt.binding(() => raiz._p(nome, c.repouso)) })
                const fs = fonteComp.createObject(raiz, { sourceItem: sItem })
                const novo = estagioComp.createObject(raiz)
                const t = Qt.color(c.tom)
                vidroComp.createObject(novo, { abaixo: abaixo, desfocado: fv, mascara: fm, sombra: fs, tom: Qt.vector4d(t.r, t.g, t.b, 1),
                                               corpo: c.corpo, clarear: c.clarear, satur: c.satur })
                pecaComp.createObject(novo, { source: raiz.pasta + "/" + c.brilho, k: Qt.binding(() => raiz.k), p: Qt.binding(() => raiz._p(nome, c.repouso)) })
                estagio = novo
            }
        }
        const fc = fonteComp.createObject(raiz, { sourceItem: estagio })
        _final = finalComp.createObject(raiz, { cena: fc, viva: spec.viva || 1.08,
                                                recorte: imgComp.createObject(raiz, { source: raiz.pasta + "/recorte.png" }),
                                                acabamento: imgComp.createObject(raiz, { source: raiz.pasta + "/acabamento.png" }) })
    }

    component Estagio: Item { width: raiz.width; height: raiz.height }
    Component { id: estagioComp; Estagio {} }
    Component { id: pecaComp; Peca {} }
    Component {
        id: fonteComp
        ShaderEffectSource {
            width: raiz.width; height: raiz.height
            hideSource: true; live: true; smooth: true
            textureSize: Qt.size(raiz.width * Screen.devicePixelRatio, raiz.height * Screen.devicePixelRatio)
            wrapMode: ShaderEffectSource.ClampToEdge
            visible: false
        }
    }
    Component {
        id: imgComp
        Image {
            width: raiz.width; height: raiz.height; visible: false; smooth: true
            sourceSize: Qt.size(raiz.width * Screen.devicePixelRatio, raiz.height * Screen.devicePixelRatio)
        }
    }
    Component {
        id: desfoqueComp
        ShaderEffect {
            property var source
            property point passo
            property real sigma
            width: raiz.width; height: raiz.height
            fragmentShader: Qt.resolvedUrl("shaders/desfoque.frag.qsb")
        }
    }
    Component {
        id: vidroComp
        ShaderEffect {
            property var abaixo
            property var desfocado
            property var mascara
            property var sombra
            property vector4d tom
            property real corpo
            property real clarear
            property real satur
            width: raiz.width; height: raiz.height
            fragmentShader: Qt.resolvedUrl("shaders/vidro.frag.qsb")
        }
    }
    Component {
        id: folhaComp
        ShaderEffect {
            property var abaixo
            property var pagina
            property real op; property real ang; property real d0; property real raio
            property real bw; property real sv; property real so
            property real k: 1
            width: raiz.width; height: raiz.height
            fragmentShader: Qt.resolvedUrl("shaders/folha.frag.qsb")
        }
    }
    Component {
        id: giroComp
        ShaderEffect {
            property var source
            property real rot
            property real gb
            property point centro
            width: raiz.width; height: raiz.height
            fragmentShader: Qt.resolvedUrl("shaders/giro.frag.qsb")
        }
    }
    Component {
        id: recorteComp
        ShaderEffect {
            property var source
            property var mascara
            width: raiz.width; height: raiz.height
            fragmentShader: Qt.resolvedUrl("shaders/recortar.frag.qsb")
        }
    }
    Component {
        id: finalComp
        ShaderEffect {
            property var cena
            property var recorte
            property var acabamento
            property real viva
            width: raiz.width; height: raiz.height
            fragmentShader: Qt.resolvedUrl("shaders/final.frag.qsb")
        }
    }
}
