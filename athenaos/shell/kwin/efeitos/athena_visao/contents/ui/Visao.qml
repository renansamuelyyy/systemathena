import QtQuick
import QtQuick.Effects
import org.kde.kwin as KWin

// Uma tela da visão geral. Medidas do desenho (1440 × 900) na proporção da altura da tela.
FocusScope {
    id: v
    required property var efeito
    required property var tela
    readonly property real p: efeito.progresso
    readonly property real k: Math.max(.72, Math.min(1.5, height / 900))
    readonly property var area: KWin.Workspace.currentDesktop
    readonly property color azul: "#3478F6"
    focus: true

    // ─── fundo: o papel de parede desfocado e escurecido
    KWin.DesktopBackground { id: papel; anchors.fill: parent; outputName: v.tela.name; desktop: v.area; activity: KWin.Workspace.currentActivity }
    MultiEffect { anchors.fill: papel; source: papel; blurEnabled: true; blur: 1; blurMax: 64; saturation: .15; autoPaddingEnabled: false; opacity: v.p; visible: v.p > 0; scale: 1 + .06 * v.p }
    Rectangle { anchors.fill: parent; color: Qt.rgba(14 / 255, 14 / 255, 26 / 255, .38 * v.p) }
    TapHandler { gesturePolicy: TapHandler.ReleaseWithinBounds; onTapped: v.efeito.fechar() }

    // barra e doca: somem enquanto a visão abre e voltam quando ela fecha
    KWin.WindowModel { id: tudo }
    Repeater {
        model: KWin.WindowFilterModel { windowModel: tudo; screenName: v.tela.name; windowType: KWin.WindowFilterModel.Dock }
        delegate: KWin.WindowThumbnail {
            required property var window
            readonly property bool emCima: window.y - v.tela.geometry.y + window.height / 2 < v.height / 2
            wId: window.internalId; visible: !window.hidden && v.p < 1
            x: window.x - v.tela.geometry.x; y: window.y - v.tela.geometry.y + (emCima ? -1 : 1) * 40 * v.p
            width: window.width; height: window.height; opacity: Math.max(0, 1 - 1.6 * v.p); z: 5
        }
    }

    // ─── janelas da área atual
    KWin.WindowFilterModel {
        id: modelo
        windowModel: tudo; screenName: v.tela.name; desktop: v.area; activity: KWin.Workspace.currentActivity
        windowType: ~KWin.WindowFilterModel.Dock & ~KWin.WindowFilterModel.Desktop & ~KWin.WindowFilterModel.Notification & ~KWin.WindowFilterModel.CriticalNotification & ~KWin.WindowFilterModel.OnScreenDisplay
    }
    Repeater {
        id: janelas
        model: modelo
        onItemAdded: jaja.restart()
        onItemRemoved: { v.escolhida = null; jaja.restart() }
        delegate: Miniatura { visao: v; onMudou: jaja.restart() }
    }
    property var escolhida: null
    Timer { id: jaja; interval: 0; onTriggered: v.arrumar() }
    onWidthChanged: jaja.restart()
    onHeightChanged: jaja.restart()
    Component.onCompleted: { arrumar(); forceActiveFocus() }

    // lugares: em fileiras, todas na mesma proporção do tamanho de verdade, cada uma perto de onde estava
    function lista() { const l = []; for (let i = 0; i < janelas.count; ++i) { const j = janelas.itemAt(i); if (j && j.vale) l.push(j) } return l }
    function arrumar() {
        const l = lista(); if (!l.length) return
        const esq = 64 * k, W = width - 2 * esq, topo = 206 * k, H = height - topo - 44 * k, vao = 56 * k, nome = 40 * k
        const y = l.slice().sort((a, b) => (a.ny + a.nh / 2) - (b.ny + b.nh / 2) || (a.nx + a.nw / 2) - (b.nx + b.nw / 2))
        let melhor = null
        for (let n = 1; n <= Math.min(l.length, 6); ++n) {
            const total = y.reduce((s, j) => s + j.nw, 0), fil = []; let at = [], soma = 0
            for (const j of y) { if (at.length && fil.length < n - 1 && soma + j.nw / 2 > total / n) { fil.push(at); at = []; soma = 0 } at.push(j); soma += j.nw }
            fil.push(at)
            let e = .86, alto = 0
            for (const f of fil) { e = Math.min(e, (W - vao * (f.length - 1)) / f.reduce((s, j) => s + j.nw, 0)); alto += Math.max(...f.map((j) => j.nh)) }
            e = Math.min(e, (H - fil.length * nome - (fil.length - 1) * 14 * k) / alto)
            if (e > 0 && (!melhor || e > melhor.e * 1.02)) melhor = { e: e, fil: fil, alto: alto }
        }
        if (!melhor) return
        const e = melhor.e, sobra = H - melhor.alto * e - melhor.fil.length * nome, entre = Math.min(40 * k, sobra / melhor.fil.length)
        let cy = topo + (sobra - entre * (melhor.fil.length - 1)) / 2
        melhor.fil.forEach((f, fi) => {
            f.sort((a, b) => (a.nx + a.nw / 2) - (b.nx + b.nw / 2))
            const alto = Math.max(...f.map((j) => j.nh)) * e, larg = f.reduce((s, j) => s + j.nw * e, 0)
            const g = Math.min(vao * 1.6, (W - larg) / Math.max(1, f.length - 1))
            let cx = esq + (W - larg - g * (f.length - 1)) / 2
            for (const j of f) { j.colocar(Math.round(cx), Math.round(cy + (alto - j.nh * e) / 2), Math.round(j.nw * e), Math.round(j.nh * e), fi); cx += j.nw * e + g }
            cy += alto + nome + entre
        })
    }
    Column {   // área vazia
        anchors.centerIn: parent; anchors.verticalCenterOffset: 60 * v.k
        opacity: v.p; visible: v.vazia; spacing: 6 * v.k
        Text { anchors.horizontalCenter: parent.horizontalCenter; text: "Nenhuma janela aberta aqui"; font { family: "Inter"; pixelSize: 19 * v.k; weight: 600 } color: "#FFFFFF" }
        Text { anchors.horizontalCenter: parent.horizontalCenter; text: "Comece a digitar para buscar um app"; font { family: "Inter"; pixelSize: 14 * v.k } color: Qt.rgba(1, 1, 1, .8) }
    }
    readonly property bool vazia: { janelas.count; for (let i = 0; i < janelas.count; ++i) { const j = janelas.itemAt(i); if (j && j.vale) return false } return true }

    // ─── áreas de trabalho (clicar no vão entre elas não fecha nada)
    Item { x: areas.x - 20; width: areas.width + 40; height: areas.y + areas.height + 10; z: 19; TapHandler { gesturePolicy: TapHandler.ReleaseWithinBounds } }
    Row {
        id: areas
        readonly property int n: KWin.Workspace.desktops.length
        readonly property real larg: Math.min(176 * v.k, (v.width - 60 * v.k) / (n + 1) - 22 * v.k)
        anchors.horizontalCenter: parent.horizontalCenter
        y: 26 * v.k - 60 * v.k * (1 - v.p); opacity: v.p; z: 20
        spacing: 22 * v.k
        Repeater { id: rAreas; model: KWin.Workspace.desktops; delegate: Area { required property var modelData; required property int index; desktop: modelData; visao: v; larg: areas.larg; todas: tudo; numero: index } }
        Item {
            id: nova
            // já está numa área nova e vazia: não há o que criar
            readonly property bool serve: !(v.dinamicas && v.vazia && KWin.Workspace.desktops.indexOf(v.area) === KWin.Workspace.desktops.length - 1)
            opacity: serve ? 1 : .45
            width: areas.larg; height: areas.larg * 110 / 176 + 30 * v.k
            Rectangle {
                width: parent.width; height: areas.larg * 110 / 176; radius: 14 * v.k
                color: Qt.rgba(1, 1, 1, v.alvo === nova ? .3 : mn.hovered ? .22 : .14); border { width: 1; color: Qt.rgba(1, 1, 1, .25) }
                Rectangle { anchors.centerIn: parent; width: 24 * v.k; height: 2.2 * v.k; radius: height; color: "#FFFFFF" }
                Rectangle { anchors.centerIn: parent; width: 2.2 * v.k; height: 24 * v.k; radius: width; color: "#FFFFFF" }
                HoverHandler { id: mn; enabled: nova.serve; cursorShape: Qt.PointingHandCursor }
                TapHandler { gesturePolicy: TapHandler.ReleaseWithinBounds; enabled: nova.serve; onTapped: KWin.Workspace.currentDesktop = v.novaArea() }
            }
            Text { anchors.horizontalCenter: parent.horizontalCenter; y: parent.height - 21 * v.k; height: 21 * v.k; verticalAlignment: Text.AlignVCenter; text: "Nova área"; font { family: "Inter"; pixelSize: Math.round(13 * v.k); weight: 500 } color: "#FFFFFF" }
        }
    }
    // com as áreas dinâmicas a última está sempre vazia: a "nova" é ela (criar outra deixaria duas vazias)
    readonly property bool dinamicas: efeito.configuration ? efeito.configuration.Dinamicas !== false : false
    function ocupada(d) { for (const w of KWin.Workspace.stackingOrder) if (w.normalWindow && !w.skipTaskbar && !w.onAllDesktops && w.desktops.indexOf(d) >= 0) return true; return false }
    function ultima() { return KWin.Workspace.desktops[KWin.Workspace.desktops.length - 1] }
    function novaArea() { if (!dinamicas || ocupada(ultima())) KWin.Workspace.createDesktop(KWin.Workspace.desktops.length, ""); return ultima() }

    // ─── arrastar uma janela até uma área
    property var alvo: null
    function sobre(pt) {
        const f = areas.spacing / 2         // o vão entre duas áreas vale para a mais perto
        const em = (a) => { const q = a.mapFromItem(v, pt.x, pt.y); return q.x >= -f && q.y >= -areas.y && q.x < a.width + f && q.y < a.height + f }
        for (let i = 0; i < rAreas.count; ++i) if (em(rAreas.itemAt(i))) return rAreas.itemAt(i)
        return em(nova) ? nova : null
    }
    function soltar(janela, pt) {
        const a = sobre(pt); alvo = null;
        if (a === nova) { janela.desktops = [novaArea()]; return true }
        if (a) { if (janela.desktops.indexOf(a.desktop) >= 0 && janela.desktops.length === 1) return false; janela.desktops = [a.desktop]; return true }
        const g = v.tela.geometry, onde = Qt.point(g.x + pt.x, g.y + pt.y)
        if (pt.x < 0 || pt.y < 0 || pt.x > v.width || pt.y > v.height) { const o = KWin.Workspace.screenAt(onde); if (o && o !== v.tela) { KWin.Workspace.sendClientToScreen(janela, o); return true } }
        return false
    }

    // ─── teclado: setas, Enter, Esc, 1 a 9 trocam de área, Delete fecha a janela, letras vão para a Busca
    function ativar(j) { if (j) KWin.Workspace.activeWindow = j.window; v.efeito.fechar() }
    function andar(dx, dy) {
        const l = lista(); if (!l.length) return
        if (!escolhida) { escolhida = l.find((j) => j.window === KWin.Workspace.activeWindow) || l[0]; return }
        const c = (j) => [j.ax + j.aw / 2, j.ay + j.ah / 2], [ox, oy] = c(escolhida)
        let m = null, md = 1e9
        for (const j of l) { if (j === escolhida) continue; const [x, y] = c(j), ax = (x - ox) * dx + (y - oy) * dy; if (ax <= 4) continue; const d = ax + 2.4 * Math.abs((x - ox) * dy + (y - oy) * dx); if (d < md) { md = d; m = j } }
        if (m) escolhida = m
    }
    Keys.onPressed: (e) => {
        e.accepted = true
        if (efeito.digitado !== "" && e.text.length === 1 && e.text >= " ") { efeito.buscar(e.text); return }
        if (e.key === Qt.Key_Escape) efeito.fechar()
        else if (e.key === Qt.Key_Right || e.key === Qt.Key_Tab && !(e.modifiers & Qt.ShiftModifier)) andar(1, 0)
        else if (e.key === Qt.Key_Left || e.key === Qt.Key_Backtab) andar(-1, 0)
        else if (e.key === Qt.Key_Down) andar(0, 1)
        else if (e.key === Qt.Key_Up) andar(0, -1)
        else if (e.key === Qt.Key_Return || e.key === Qt.Key_Enter) { const l = lista(); ativar(escolhida || (l.length === 1 ? l[0] : null)) }
        else if (e.key === Qt.Key_Delete) { if (escolhida && !e.isAutoRepeat) escolhida.window.closeWindow() }
        else if (e.key >= Qt.Key_1 && e.key <= Qt.Key_9 && !(e.modifiers & Qt.MetaModifier)) { const d = KWin.Workspace.desktops[e.key - Qt.Key_1]; if (d) KWin.Workspace.currentDesktop = d }
        else if (e.text.length === 1 && e.text > " " && !(e.modifiers & (Qt.ControlModifier | Qt.AltModifier | Qt.MetaModifier))) efeito.buscar(e.text)
        else e.accepted = false
    }
}
