import QtQuick

// As páginas, uma embaixo da outra. Só existem na memória as que estão perto da tela.
Item {
    id: v
    property var doc
    property var jan
    property string ferramenta: ""      // "", marcar, escrever
    property color cor: "#FFE27A"
    property string modo: "largura"     // largura (até 100%), inteira, livre
    property real zoom: 1
    readonly property real esc: zoom * 96 / 72
    property var larg: []
    property var alt: []
    property var somas: [0]
    property real maiorL: 1
    readonly property int nPag: larg.length
    readonly property int alto: 26
    readonly property int entre: 20
    readonly property int pe: 96
    readonly property alias rolo: rolo
    property int atual: 0
    signal andou()

    function medir() {
        const m = doc.medidas(), s = [0]; let g = 1; for (let i = 0; i < m.a.length; ++i) { s.push(s[i] + m.a[i]); g = Math.max(g, m.l[i]) }
        larg = m.l; alt = m.a; somas = s; maiorL = g; caber()
    }
    function topo(i) { return alto + somas[i] * esc + i * entre }
    function xPag(i) { return Math.round((rolo.contentWidth - larg[i] * esc) / 2) }
    function pagEm(y) { let a = 0, b = nPag - 1; while (a < b) { const m = (a + b + 1) >> 1; if (topo(m) - entre / 2 <= y) a = m; else b = m - 1 } return a }
    function caber() {
        if (!nPag || width < 50) return; const p = pagEm(rolo.contentY + 1), f = nPag ? (rolo.contentY - topo(p)) / (alt[p] * esc) : 0
        if (modo === "largura") zoom = Math.max(.1, Math.min(1, (width - 48) / (maiorL * 96 / 72))); else if (modo === "inteira") zoom = Math.max(.1, Math.min((width - 48) / (larg[atual] * 96 / 72), (height - 44) / (alt[atual] * 96 / 72)))
        rolo.contentY = Math.max(0, Math.min(Math.max(0, rolo.contentHeight - rolo.height), topo(p) + f * alt[p] * esc))
    }
    onWidthChanged: caber()
    onHeightChanged: if (modo === "inteira") caber()
    function porZoom(z, cx, cy) {
        if (cx === undefined) { cx = width / 2; cy = height / 2 }
        z = Math.max(.1, Math.min(6, z)); const y = rolo.contentY + cy, p = pagEm(y), fy = (y - topo(p)) / (alt[p] * esc), fx = (rolo.contentX + cx - xPag(p)) / (larg[p] * esc)
        modo = "livre"; zoom = z; rolo.contentX = Math.max(0, Math.min(rolo.contentWidth - rolo.width, xPag(p) + fx * larg[p] * esc - cx)); rolo.contentY = Math.max(0, Math.min(Math.max(0, rolo.contentHeight - rolo.height), topo(p) + fy * alt[p] * esc - cy))
    }
    readonly property var degraus: [.1, .25, .33, .5, .67, .75, .9, 1, 1.1, 1.25, 1.5, 1.75, 2, 2.5, 3, 4, 5, 6]
    function passo(n, cx, cy) { let z = zoom; for (let k = 0; k < Math.abs(n); ++k) { if (n > 0) z = degraus.find((d) => d > z + .005) || 6; else { let r = .1; for (const d of degraus) if (d < z - .005) r = d; z = r } } porZoom(z, cx, cy) }
    function usarModo(m) { modo = m; caber(); if (m === "inteira") irPara(atual, 0) }
    function irPara(p, y) { if (p < 0 || p >= nPag) return; roda.anda.stop(); rolo.contentY = Math.max(0, Math.min(Math.max(0, rolo.contentHeight - rolo.height), topo(p) + (y || 0) * alt[p] * esc - (y ? 30 : 12))); atual = p }
    function mostrar(m) {               // {pagina, x, y, w, h}: traz para a tela
        const y = topo(m.pagina) + m.y * alt[m.pagina] * esc, x = xPag(m.pagina) + m.x * larg[m.pagina] * esc, w = m.w * larg[m.pagina] * esc
        if (y < rolo.contentY + 30 || y > rolo.contentY + rolo.height - 140) rolo.contentY = Math.max(0, Math.min(Math.max(0, rolo.contentHeight - rolo.height), y - rolo.height * .35)); if (x < rolo.contentX || x + w > rolo.contentX + rolo.width) rolo.contentX = Math.max(0, Math.min(rolo.contentWidth - rolo.width, x - 60))
    }
    function seguir(l) { if (l.url) Qt.openUrlExternally(l.url); else if (l.pagina !== undefined) irPara(l.pagina, l.y) }
    function areaVisivel(it) { const a = it.mapFromItem(v, 0, 0); return Qt.rect(a.x, a.y, width, height) }

    // escolher texto arrastando, também para fora da tela
    property point rato
    function levar(pt) { rato = pt; anda.running = pt.y < 24 || pt.y > height - 24; aplicar() }
    function aplicar() { const y = rolo.contentY + Math.max(0, Math.min(height, rato.y)), p = pagEm(y); doc.levar(p, (rolo.contentX + rato.x - xPag(p)) / (larg[p] * esc), (y - topo(p)) / (alt[p] * esc)) }
    function pararDeAndar() { anda.stop() }
    Timer { id: anda; interval: 25; repeat: true; onTriggered: { const d = v.rato.y < 24 ? v.rato.y - 24 : v.rato.y - (v.height - 24); rolo.contentY = Math.max(0, Math.min(Math.max(0, rolo.contentHeight - rolo.height), rolo.contentY + d * .5)); v.aplicar() } }

    // texto ou assinatura que está solto na página, para mover, mudar e apagar
    readonly property bool temSolto: solto.ativo
    function largarSolto() { solto.largar() }
    function moverSolto(dx, dy) { solto.mover(dx, dy) }
    function pegar(p, x, y) { const m = doc.pegar(p, x, y); if (!m.nome) return false; solto.receber(m, false); return true }
    function novoTexto(p, x, y) { if (doc.giro) { jan.avisar("Para escrever, gire a página de volta"); return } if (!doc.podeMarcar) { jan.avisar("Este PDF não deixa fazer marcas nele"); return } solto.receber({ pagina: p, nome: "", tipo: "texto", texto: "", tam: solto.ultimoTam, cor: solto.ultimaCor, x: x, y: Math.max(0, y - solto.ultimoTam * .6 / alt[p]), w: .02, h: .02, grossura: 1.6 }, true) }
    function porAssinatura(a) {
        const p = atual, w = Math.min(.6, 170 / larg[p]), h = w * larg[p] / a.prop / alt[p], t = a.tracos.map((s) => { const r = []; for (let i = 0; i + 1 < s.length; i += 2) r.push(Qt.point(s[i], s[i + 1])); return r })
        const cy = (rolo.contentY + height * .45 - topo(p)) / (alt[p] * esc), cx = (rolo.contentX + width / 2 - xPag(p)) / (larg[p] * esc)
        solto.receber({ pagina: p, nome: "", tipo: "tinta", texto: "", tam: 13, cor: "#1F3C88", tracos: t, grossura: 1.7, x: Math.max(0, Math.min(1 - w, cx - w / 2)), y: Math.max(0, Math.min(1 - h, cy - h / 2)), w: w, h: h }, true)
    }
    function chegou(p) { solto.chegou(p) }
    signal menu(Item de, real px, real py, int p, real x, real y)
    signal abrirPop(Item de, int p, real x, real y)
    signal fecharPop()

    Connections { target: v.doc; function onAbriu() { v.medir() } function onGirou() { const p = v.atual; v.medir(); v.irPara(p, 0) } }
    Component.onCompleted: medir()

    Flickable {
        id: rolo
        anchors.fill: parent; clip: true; interactive: Uso.dedo; boundsBehavior: Flickable.StopAtBounds
        contentWidth: Math.max(width, v.maiorL * v.esc + 48); contentHeight: v.nPag ? v.topo(v.nPag) - v.entre + v.pe : height
        onContentYChanged: { v.ver(); v.andou() }
        onContentXChanged: v.andou()
        onContentHeightChanged: v.ver()
        onHeightChanged: v.ver()
        MouseArea { width: rolo.contentWidth; height: rolo.contentHeight; onPressed: { v.forceActiveFocus(); v.fecharPop(); solto.largar(); v.doc.largar() } }
        Repeater {
            id: poco
            // poucas folhas que se revezam: a página n usa sempre a folha n mod quantas
            model: v.nPag ? Math.min(v.nPag, v.quantas) : 0
            delegate: PaginaPdf {
                required property int index
                v: v2.eu; doc: v.doc
                readonly property int pg: v.primeira + (((index - v.primeira) % poco.count) + poco.count) % poco.count
                n: Math.min(pg, v.nPag - 1); visible: pg < v.nPag
                x: v.xPag(n); y: v.topo(n); width: v.larg[n] * v.esc; height: v.alt[n] * v.esc
            }
        }
        Solto { id: solto; v: v2.eu }
    }
    QtObject { id: v2; readonly property var eu: v }
    property int primeira: 0
    readonly property int quantas: Math.max(4, Math.min(14, Math.ceil(rolo.height / Math.max(60, menorA * esc + entre)) + 3))
    readonly property real menorA: { let m = 1e9; for (const a of alt) m = Math.min(m, a); return m }
    function ver() { if (!nPag) return; primeira = Math.max(0, pagEm(rolo.contentY) - 1); atual = pagEm(rolo.contentY + rolo.height * .4) }
    Rodinha { id: roda; alvo: rolo; passo: 1; onComCtrl: (n, p) => v.passo(n, p.x, p.y) }
    PinchHandler { target: null; property real z0; onActiveChanged: if (active) z0 = v.zoom; onActiveScaleChanged: if (active) v.porZoom(z0 * activeScale, centroid.position.x, centroid.position.y) }
    Rolagem { alvo: rolo; topo: 6; fundo: 6 }

    focus: true
    Keys.onPressed: (e) => {
        const h = rolo.height, y = rolo.contentY, vai = (k) => { roda.anda.stop(); roda.anda.from = y; roda.anda.to = Math.max(0, Math.min(Math.max(0, rolo.contentHeight - h), k)); roda.anda.start(); e.accepted = true }
        if (e.key === Qt.Key_Down) vai(y + 80); else if (e.key === Qt.Key_Up) vai(y - 80); else if (e.key === Qt.Key_PageDown || (e.key === Qt.Key_Space && !(e.modifiers & Qt.ShiftModifier))) vai(y + h * .9); else if (e.key === Qt.Key_PageUp || e.key === Qt.Key_Space) vai(y - h * .9)
        else if (e.key === Qt.Key_Home) vai(0); else if (e.key === Qt.Key_End) vai(rolo.contentHeight); else if (e.key === Qt.Key_Right) { irPara(Math.min(nPag - 1, atual + 1), 0); e.accepted = true } else if (e.key === Qt.Key_Left) { irPara(Math.max(0, atual - 1), 0); e.accepted = true }
        else if (e.key === Qt.Key_Escape) { fecharPop(); if (temSolto) solto.largar(); else if (doc.temSelecao) doc.largar(); else ferramenta = ""; e.accepted = true }
        else if (e.key === Qt.Key_Delete && temSolto) { solto.apagar(); e.accepted = true }
    }
}
