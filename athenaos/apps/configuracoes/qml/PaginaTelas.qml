import QtQuick
import QtQuick.Effects

Column {
    id: pag
    width: parent ? parent.width : 0
    Component.onCompleted: Ajustes.lerTelas()

    readonly property url fundoAtual: {
        for (const p of Ajustes.papeis) if (p.caminho === Ajustes.papel) return p.miniatura
        return Ajustes.papeis.length ? Ajustes.papeis[0].miniatura : ""
    }
    readonly property var escalas: [1, 1.25, 1.5, 1.75, 2]
    readonly property var rotacoes: ["none", "left", "inverted", "right"]

    // mudança de tela com volta automática: se a imagem sumir, em 15 s tudo volta como estava
    property var desfazer: null        // { tela, tipo, valor }
    property int restante: 0
    Timer {
        id: relogio
        interval: 1000; repeat: true
        onTriggered: { pag.restante--; if (pag.restante <= 0) pag.voltar() }
    }
    function mudar(tela, tipo, novo, antigo) {
        desfazer = { tela: tela, tipo: tipo, valor: antigo }
        restante = 15
        relogio.restart()
        aplicar(tela, tipo, novo)
    }
    function aplicar(tela, tipo, v) {
        if (tipo === "modo") Ajustes.definirResolucao(tela, v)
        else if (tipo === "escala") Ajustes.definirEscala(tela, v)
        else Ajustes.definirRotacao(tela, v)
    }
    function voltar() { relogio.stop(); if (desfazer) aplicar(desfazer.tela, desfazer.tipo, desfazer.valor); desfazer = null }
    function manter() { relogio.stop(); desfazer = null }

    function mdc(a, b) { return b ? mdc(b, a % b) : a }
    function proporcao(w, h) {
        const g = mdc(w, h); let a = w / g, b = h / g
        if (a === 8 && b === 5) return "16:10"
        if (a > 40) return ""
        return a + ":" + b
    }

    Text {
        visible: Ajustes.telas.length === 0
        width: parent.width; topPadding: 30
        horizontalAlignment: Text.AlignHCenter
        text: "Procurando as telas…"
        font { family: Tema.fonte; pixelSize: 13 }
        color: Tema.tx2
    }

    // aviso de manter / voltar
    Rectangle {
        visible: pag.desfazer !== null
        width: parent.width; height: 54; radius: 14
        color: Qt.rgba(Tema.destaque.r, Tema.destaque.g, Tema.destaque.b, Tema.escuro ? .22 : .12)
        border { width: 1; color: Qt.rgba(Tema.destaque.r, Tema.destaque.g, Tema.destaque.b, .35) }
        Text {
            anchors { left: parent.left; leftMargin: 16; verticalCenter: parent.verticalCenter }
            text: "Manter a nova configuração? Volta sozinha em " + pag.restante + " s."
            font { family: Tema.fonte; pixelSize: 13; weight: Font.Medium }
            color: Tema.tx
        }
        Row {
            anchors { right: parent.right; rightMargin: 16; verticalCenter: parent.verticalCenter }
            spacing: 18
            Botao { texto: "Voltar"; onClicado: pag.voltar() }
            Botao { texto: "Manter"; onClicado: pag.manter() }
        }
    }

    // brilho de cada tela que deixa mudar (a do notebook, e os monitores que obedecem pelo cabo)
    property var brilhos: []
    property int movendo: 0
    function lerBrilho() {
        const S = "org.kde.ScreenBrightness", O = "/org/kde/ScreenBrightness", l = []
        for (const n of (Geral.lerDbus(false, S, O, S, "DisplaysDBusNames") || [])) { const de = (p) => Geral.lerDbus(false, S, O + "/" + n, S + ".Display", p), max = Number(de("MaxBrightness")); if (max > 0) l.push({ id: n, nome: String(de("Label") || ""), interna: de("IsInternal") === true, max: max, valor: Number(de("Brightness")) / max }) }
        if (movendo === 0) brilhos = l
    }
    Timer { interval: 2500; repeat: true; triggeredOnStart: true; running: true; onTriggered: pag.lerBrilho() }     // as teclas do teclado também mudam
    Titulo { text: "Brilho" }
    Cartao {
        Repeater {
            model: pag.brilhos.length
            delegate: Linha {
                id: lb
                required property int index
                readonly property var d: pag.brilhos[index] || ({})
                titulo: d.interna ? "Tela do notebook" : d.nome || "Monitor"; sub: Math.round((d.valor || 0) * 100) + "%"; ultima: index === pag.brilhos.length - 1
                Deslizante {
                    width: 220; valor: lb.d.valor || 0
                    function por(v) { Geral.rodar("brilho", "busctl", ["--user", "call", "org.kde.ScreenBrightness", "/org/kde/ScreenBrightness/" + lb.d.id, "org.kde.ScreenBrightness.Display", "SetBrightness", "iu", String(Math.max(1, Math.round(v * lb.d.max))), "1"]) }
                    onMovendo: (v) => { pag.movendo = 1; por(v) }
                    onSolto: (v) => { por(v); pag.movendo = 0 }
                }
            }
        }
        Linha { visible: pag.brilhos.length === 0; titulo: "Brilho"; sub: "Este monitor não deixa mudar o brilho pelo computador. Use os botões dele"; ultima: true }
    }

    Repeater {
        model: Ajustes.telas
        delegate: Column {
            id: tela
            required property var modelData
            required property int index
            width: pag.width

            readonly property var tamanhos: {
                const vistos = {}, r = []
                for (const m of modelData.modos) {
                    const k = m.larg + "x" + m.alt
                    if (!vistos[k]) { vistos[k] = true; r.push({ larg: m.larg, alt: m.alt }) }
                }
                r.sort((a, b) => b.larg * b.alt - a.larg * a.alt)
                return r
            }
            readonly property var taxas: modelData.modos.filter(m => m.larg === modelData.larg && m.alt === modelData.alt)
                                                       .map(m => m.hz).filter((v, i, a) => a.indexOf(v) === i).sort((a, b) => b - a)
            function modoPara(larg, alt, hz) {
                const c = modelData.modos.filter(m => m.larg === larg && m.alt === alt)
                const igual = c.find(m => m.hz === hz)
                return (igual || c.sort((a, b) => b.hz - a.hz)[0]).id
            }
            function modoAtualId() { return modoPara(modelData.larg, modelData.alt, modelData.hz) }

            Item { width: 1; height: tela.index === 0 ? 8 : 22 }
            Cartao {
                preenchimento: 22
                Column {
                    anchors.horizontalCenter: parent.horizontalCenter
                    spacing: 8
                    Item {
                        id: monitor
                        anchors.horizontalCenter: parent.horizontalCenter
                        readonly property bool retrato: tela.modelData.rotacao === "left" || tela.modelData.rotacao === "right"
                        width: retrato ? 140 : 230; height: retrato ? 230 : 140
                        Behavior on width { NumberAnimation { duration: 220; easing.type: Easing.OutCubic } }
                        Behavior on height { NumberAnimation { duration: 220; easing.type: Easing.OutCubic } }
                        // anel de 3 px + sombra 0 8px 20px rgba(0,0,0,.2)
                        Rectangle {
                            anchors.fill: parent; anchors.margins: -3; radius: 13
                            color: Tema.destaque
                            layer.enabled: true
                            layer.effect: MultiEffect { shadowEnabled: true; shadowColor: Qt.rgba(0, 0, 0, .2); shadowVerticalOffset: 8; shadowBlur: 1; blurMax: 20; autoPaddingEnabled: true }
                        }
                        Miniatura { anchors.fill: parent; raio: 10; fonte: pag.fundoAtual; escolhida: false }
                    }
                    Texto {
                        anchors.horizontalCenter: parent.horizontalCenter
                        text: tela.modelData.rotulo + " · " + (tela.modelData.polegadas || (tela.modelData.larg + " × " + tela.modelData.alt))
                        tamanho: 12.5; peso: 600
                        cor: Tema.tx
                    }
                }
            }

            Titulo { text: tela.modelData.rotulo }
            Cartao {
                Linha {
                    titulo: "Orientação"
                    Escolha {
                        opcoes: ["Paisagem", "Retrato", "Paisagem invertida", "Retrato invertido"]
                        atual: pag.rotacoes.indexOf(tela.modelData.rotacao)
                        onEscolhido: (i) => pag.mudar(tela.modelData.nome, "rotacao", pag.rotacoes[i], tela.modelData.rotacao)
                    }
                }
                Linha {
                    titulo: "Resolução"
                    Escolha {
                        opcoes: tela.tamanhos.map(t => t.larg + " × " + t.alt + (pag.proporcao(t.larg, t.alt) ? " (" + pag.proporcao(t.larg, t.alt) + ")" : ""))
                        atual: tela.tamanhos.findIndex(t => t.larg === tela.modelData.larg && t.alt === tela.modelData.alt)
                        onEscolhido: (i) => pag.mudar(tela.modelData.nome, "modo", tela.modoPara(tela.tamanhos[i].larg, tela.tamanhos[i].alt, tela.modelData.hz), tela.modoAtualId())
                    }
                }
                Linha {
                    titulo: "Taxa de atualização"
                    Escolha {
                        opcoes: tela.taxas.map(h => h + " Hz")
                        atual: tela.taxas.indexOf(tela.modelData.hz)
                        onEscolhido: (i) => pag.mudar(tela.modelData.nome, "modo", tela.modoPara(tela.modelData.larg, tela.modelData.alt, tela.taxas[i]), tela.modoAtualId())
                    }
                }
                Linha {
                    titulo: "Escala"
                    ultima: true
                    Escolha {
                        opcoes: pag.escalas.map(e => Math.round(e * 100) + "%")
                        atual: {
                            let m = 0
                            for (let i = 0; i < pag.escalas.length; ++i)
                                if (Math.abs(pag.escalas[i] - tela.modelData.escala) < Math.abs(pag.escalas[m] - tela.modelData.escala)) m = i
                            return m
                        }
                        onEscolhido: (i) => pag.mudar(tela.modelData.nome, "escala", pag.escalas[i], tela.modelData.escala)
                    }
                }
            }
        }
    }

    Item { width: 1; height: 22; visible: Ajustes.telas.length > 0 }
    Cartao {
        visible: Ajustes.telas.length > 0
        Linha {
            altura: 52
            titulo: "Luz noturna"
            icone: "noturna"; corIcone: "#FF9500"
            ultima: true
            Escolha {
                seta: "chevron"
                opcoes: ["Desligada", "Sempre ligada", "Das 19h às 7h"]
                atual: ["desligada", "sempre", "noite"].indexOf(Ajustes.luz)
                onEscolhido: (i) => Ajustes.definirLuz(["desligada", "sempre", "noite"][i])
            }
        }
    }
}
