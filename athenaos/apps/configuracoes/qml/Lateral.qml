import QtQuick

// Lateral: busca + páginas em grupos (quadradinho colorido + nome).
// Medidas do desenho: itens de 30 px, separador de grupo de 8 px, 1 px entre tudo, 14 px em cima e embaixo.
// Quando não cabe tudo (janela de 700 px), o desenho encolhe itens, busca e separadores na mesma proporção
// (é o que a coluna flexível do desenho faz) — aqui a conta é a mesma, para ficar idêntico.
Rectangle {
    id: lat
    property int raio: 22
    property var grupos: []
    property string atual: ""
    signal escolhido(string id)
    function focarBusca() { busca.forceActiveFocus(); busca.selectAll() }

    color: Tema.lateral
    topLeftRadius: raio
    bottomLeftRadius: raio

    // "wifi" acha Wi-Fi e "resolucao" acha Resolução: sem acento, sem hífen, sem maiúscula
    function simples(t) { return String(t).normalize("NFD").replace(/[\u0300-\u036f]/g, "").toLowerCase().replace(/-/g, "").replace(/\s+/g, " ").trim() }
    readonly property string filtro: simples(busca.text)
    readonly property var indice: Geral.indice().map((a) => ({ pagina: a.pagina, nome: a.nome, alvo: simples(a.nome + " " + a.palavras) }))
    function casa(alvo) { return filtro.split(" ").every(t => alvo.startsWith(t) || alvo.indexOf(" " + t) >= 0 || (t.length > 3 && alvo.indexOf(t) >= 0)) }
    // os ajustes de uma página (e das de dentro dela) que batem com o que foi digitado
    readonly property var deDentro: ({ idioma: "sistema", widgets: "doca", atalhos: "teclado", permissoes: "privacidade" })
    function ajustesDe(p) { return filtro ? indice.filter((a) => (deDentro[a.pagina] || a.pagina) === p.id && a.nome !== p.nome && casa(a.alvo)).slice(0, 4) : [] }
    function bate(p) { return !filtro || casa(simples(p.nome + " " + (p.chaves || ""))) || indice.some((a) => (deDentro[a.pagina] || a.pagina) === p.id && casa(a.alvo)) }
    // o Enter: a página com esse nome, senão o ajuste com esse nome, senão o primeiro da lista
    function primeiro() {
        const ps = grupos.reduce((x, g) => x.concat(g), []).filter(bate); if (!ps.length || !filtro) return ""
        const p = ps.find((x) => casa(simples(x.nome))); if (p) return p.id
        const a = indice.find((x) => casa(simples(x.nome))); if (a) return a.pagina + "#" + a.nome
        const d = ajustesDe(ps[0]); return d.length ? d[0].pagina + "#" + d[0].nome : ps[0].id
    }
    // quantos itens e separadores aparecem (com a busca, os grupos vazios somem)
    readonly property var visiveis: grupos.map(g => g.filter(p => bate(p)).length)
    readonly property int nItens: visiveis.reduce((a, b) => a + b, 0)
    readonly property int nAjustes: grupos.reduce((n, g) => n + g.reduce((m, p) => m + (bate(p) ? ajustesDe(p).length : 0), 0), 0)
    readonly property int nSeparadores: Math.max(0, visiveis.filter(n => n > 0).length - 1)
    readonly property real k: {
        const filhos = 1 + nItens + nSeparadores
        const fixo = 14 + Math.max(0, filhos - 1)            // margens da busca (2 + 12) e 1 px entre filhos
        const base = 30 + 30 * nItens + 8 * nSeparadores + 26 * nAjustes
        return Math.min(1, (height - 28 - fixo) / base)
    }

    // linha à direita (meio pixel no desenho)
    Rectangle { anchors { right: parent.right; top: parent.top; bottom: parent.bottom } width: 1; color: Tema.linha }

    // arrastar pelo alto da lateral também move a janela (não há barra de título)
    MouseArea {
        anchors { left: parent.left; right: parent.right; top: parent.top }
        height: 14
        onPressed: (e) => { px = e.x; py = e.y; indo = false }
        onPositionChanged: (e) => { if (!indo && Math.abs(e.x - px) + Math.abs(e.y - py) > 5) { indo = true; Janela.mover(Window.window) } }
        property real px: 0; property real py: 0; property bool indo: false
    }

    Column {
        x: 10; y: 14
        width: parent.width - 20
        spacing: 1

        // busca (2 px de margem dos lados e em cima, 12 embaixo)
        Item {
            width: parent.width
            height: 2 + Math.round(30 * lat.k) + 12
            Rectangle {
                x: 2; y: 2
                width: parent.width - 4
                height: Math.round(30 * lat.k)
                radius: 8
                color: Tema.seg
                Simbolo { id: lupa; anchors { left: parent.left; leftMargin: 9; verticalCenter: parent.verticalCenter } nome: "busca"; tamanho: 13; cor: Tema.tx3 }
                TextInput {
                    id: busca
                    activeFocusOnTab: true
                    anchors { left: lupa.right; leftMargin: 7; right: parent.right; rightMargin: 9; verticalCenter: parent.verticalCenter }
                    font { family: Tema.fonte; pixelSize: 13 }
                    color: Tema.tx
                    selectionColor: Tema.destaque
                    selectedTextColor: "#fff"
                    clip: true
                    Text {
                        anchors.fill: parent
                        text: "Buscar"
                        font: busca.font
                        color: Tema.tx3
                        visible: !busca.text && !busca.activeFocus
                    }
                    Keys.onReturnPressed: {
                        const a = lat.primeiro(); if (a) lat.escolhido(a)
                    }
                    Keys.onEscapePressed: text = ""
                }
            }
        }

        Text {
            visible: lat.nItens === 0
            width: parent.width
            topPadding: 10
            horizontalAlignment: Text.AlignHCenter
            text: "Nada encontrado"
            font { family: Tema.fonte; pixelSize: 13 }
            color: Tema.tx3
        }
    }

        // itens e separadores em posições exatas: a conta é fracionada, mas cada caixa começa e termina num pixel
    // inteiro (como o navegador faz ao desenhar o desenho), para as bordas ficarem nítidas
    Item {
        id: lista
        x: 10
        width: lat.width - 20
        readonly property var linhas: {
            const r = []
            let y = 14 + 2 + 30 * lat.k + 12 + 1, primeiro = true   // depois da busca (posição na lateral)
            for (let g = 0; g < lat.grupos.length; ++g) {
                if (lat.visiveis[g] === 0) continue
                if (!primeiro) y += 8 * lat.k + 1
                primeiro = false
                for (const p of lat.grupos[g]) {
                    if (!lat.bate(p)) continue
                    r.push({ p: p, y0: Math.round(y), y1: Math.round(y + 30 * lat.k) })
                    y += 30 * lat.k + 1
                    for (const a of lat.ajustesDe(p)) { r.push({ a: a, y0: Math.round(y), y1: Math.round(y + 25 * lat.k) }); y += 26 * lat.k }
                }
            }
            return r
        }
        height: lat.height
        Repeater {
            model: lista.linhas
            delegate: ItemLateral {
                required property var modelData
                readonly property var p: modelData.p
                width: lista.width
                y: modelData.y0
                height: modelData.y1 - modelData.y0
                nome: p ? p.nome : modelData.a.nome
                icone: p ? p.icone : ""
                cor: p ? p.cor : "transparent"
                selecionado: !!p && lat.atual === p.id
                onClicado: lat.escolhido(p ? p.id : modelData.a.pagina + "#" + modelData.a.nome)
            }
        }
    }
}
