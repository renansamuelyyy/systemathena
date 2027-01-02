import QtQuick

// Uma página: a imagem dela, o que foi achado, o que está escolhido e os campos do formulário
Item {
    id: p
    property var v                      // Vista
    property var doc
    property int n: 0
    property int versao: 0
    readonly property alias imagem: img
    readonly property real pr: Screen.devicePixelRatio
    readonly property int quer: Math.max(1, Math.min(2400, Math.round(width * pr)))
    property int pedida: 0
    function base() { return "image://pdf/" + doc.id + "/" + n + "/" + versao + "/" + doc.giro + "/" }
    function pedir(limpa) { if (!visible || !doc) return; if (limpa) { img.source = ""; pedaco.source = "" } pedida = quer; img.source = base() + quer; perto.restart() }
    onNChanged: { versao = doc.rev(n); riscos = doc.riscos(n); achados = doc.achadosEm(n); lerCampos(true); pedir(true) }
    onVisibleChanged: if (visible) { versao = doc.rev(n); riscos = doc.riscos(n); achados = doc.achadosEm(n); lerCampos(true); pedir(true) } else { img.source = ""; pedaco.source = "" }
    onQuerChanged: if (visible) espera.restart()
    Component.onCompleted: if (visible) { versao = doc.rev(n); lerCampos(true); pedir(true) }
    Timer { id: espera; interval: img.source == "" ? 0 : 90; onTriggered: p.pedir(false) }
    property var riscos: []
    property var achados: []
    property var campos: []
    property var valores: ({})          // separado dos campos: preencher um não recria os outros (o clique no próximo se perdia)
    function lerCampos(todos) { if (!doc.temFormulario) { if (campos.length) campos = []; return } const l = doc.campos(n), m = {}; for (const c of l) m[c.id] = c.valor; valores = m; if (todos || l.length !== campos.length) campos = l }
    Connections {
        target: p.doc
        function onPaginaMudou(k) { if (k !== p.n || !p.visible) return; p.versao = p.doc.rev(p.n); p.lerCampos(false); p.pedir(false) }
        function onGirou() { if (p.visible) { p.pedir(true); p.riscos = p.doc.riscos(p.n); p.achados = p.doc.achadosEm(p.n); p.lerCampos(true) } }
        function onSelecaoMudou() { if (p.visible) p.riscos = p.doc.riscos(p.n) }
        function onAchadosMudaram() { if (p.visible) p.achados = p.doc.achadosEm(p.n) }
    }
    Sombra { de: folha; raio: 1; desce: 2; borrao: 14; forca: .16 }
    Rectangle { id: folha; anchors.fill: parent; color: "#FFFFFF" }
    Image { id: img; anchors.fill: parent; asynchronous: true; cache: false; retainWhileLoading: true; fillMode: Image.Stretch; smooth: true; onStatusChanged: if (status === Image.Ready) p.v.chegou(p.n) }
    // muito ampliada: só o pedaço que está na tela, no tamanho certo
    Image { id: pedaco; property rect r; x: r.x; y: r.y; width: r.width; height: r.height; visible: status === Image.Ready && p.width * p.pr > 2400; asynchronous: true; cache: false; retainWhileLoading: true }
    Timer { id: perto; interval: 140; onTriggered: p.detalhar() }
    function detalhar() {
        if (!visible || width * pr <= 2400) { pedaco.source = ""; return }
        const a = v.areaVisivel(p), x = Math.max(0, a.x - 60), y = Math.max(0, a.y - 60), w = Math.min(width, a.x + a.width + 60) - x, h = Math.min(height, a.y + a.height + 60) - y; if (w < 1 || h < 1) return
        pedaco.r = Qt.rect(x, y, w, h); pedaco.source = base() + Math.round(width * pr) + "/" + Math.round(x * pr) + "/" + Math.round(y * pr) + "/" + Math.round(w * pr) + "/" + Math.round(h * pr)
    }
    Connections { target: p.v; function onAndou() { if (p.visible && p.width * p.pr > 2400) perto.restart() } }

    Repeater { model: p.achados; delegate: Rectangle { required property var modelData; x: modelData.x * p.width - 1.5; y: modelData.y * p.height - 1; width: modelData.w * p.width + 3; height: modelData.h * p.height + 2; radius: 3; color: modelData.este ? Qt.rgba(1, .6, 0, .5) : Qt.rgba(1, .85, .2, .42) } }
    Repeater { model: p.riscos; delegate: Rectangle { required property var modelData; x: modelData.x * p.width; y: modelData.y * p.height; width: modelData.w * p.width; height: modelData.h * p.height; color: Qt.rgba(52 / 255, 120 / 255, 246 / 255, .28) } }

    MouseArea {
        id: ma
        anchors.fill: parent; hoverEnabled: true; acceptedButtons: Qt.LeftButton | Qt.RightButton; preventStealing: !rolando
        readonly property bool rolando: Uso.dedo && !comSolto && p.v.ferramenta !== "marcar"          // com o dedo, deslizar rola a página
        property string tipo; property real x0; property real y0; property bool andou: false; property bool comSolto: false; property real antes: 0; property int vezes: 0
        cursorShape: p.v.ferramenta === "escrever" ? Qt.IBeamCursor : tipo === "texto" || p.v.ferramenta === "marcar" ? Qt.IBeamCursor : tipo === "link" || tipo === "marca" ? Qt.PointingHandCursor : tipo === "objeto" ? Qt.SizeAllCursor : Qt.ArrowCursor
        Timer { id: olha; interval: 45; onTriggered: ma.tipo = p.doc.oQue(p.n, ma.mouseX / p.width, ma.mouseY / p.height) }
        onPressed: (e) => {
            p.v.forceActiveFocus(); p.v.fecharPop(); x0 = e.x; y0 = e.y; andou = false; comSolto = false
            const x = e.x / p.width, y = e.y / p.height; tipo = p.doc.oQue(p.n, x, y)
            if (p.v.temSolto) { p.v.largarSolto(); if (tipo !== "objeto") { tipo = ""; return } tipo = p.doc.oQue(p.n, x, y) }
            if (e.button === Qt.RightButton) { p.v.menu(p, e.x, e.y, p.n, x, y); return }
            if (p.v.ferramenta === "escrever") { p.v.novoTexto(p.n, x, y); return }
            if (tipo === "objeto" && p.doc.podeMarcar) { comSolto = p.v.pegar(p.n, x, y); return }
            const agora = Date.now(); vezes = agora - antes < 420 ? vezes + 1 : 1; antes = agora
            if (vezes === 2) p.doc.palavra(p.n, x, y); else if (vezes >= 3) p.doc.linha(p.n, x, y); else { p.doc.largar(); p.doc.comecar(p.n, x, y) }
        }
        onPositionChanged: (e) => {
            if (!pressed) { if (!olha.running) olha.start(); return }
            if (Math.abs(e.x - x0) + Math.abs(e.y - y0) > 3) andou = true
            if (comSolto) { p.v.moverSolto((e.x - x0) / p.width, (e.y - y0) / p.height); x0 = e.x; y0 = e.y; return }
            if (andou && !rolando && (pressedButtons & Qt.LeftButton) && p.v.ferramenta !== "escrever" && !p.v.temSolto) p.v.levar(p.mapToItem(p.v, e.x, e.y))
        }
        onReleased: (e) => {
            p.v.pararDeAndar(); if (comSolto || e.button === Qt.RightButton || p.v.ferramenta === "escrever" || p.v.temSolto) return
            if (andou || vezes > 1) { if (p.v.ferramenta === "marcar" && p.doc.temSelecao) p.doc.marcar(p.v.cor); return }
            p.doc.largar(); if (tipo === "link") p.v.seguir(p.doc.link(p.n, e.x / p.width, e.y / p.height)); else if (tipo === "marca") p.v.abrirPop(p, p.n, e.x / p.width, e.y / p.height)
        }
    }
    Repeater { model: p.campos; delegate: CampoPdf { required property var modelData; d: modelData; valor: p.valores[modelData.id]; doc: p.doc; pagina: p.n; esc: p.v.esc; x: modelData.x * p.width; y: modelData.y * p.height; width: modelData.w * p.width; height: modelData.h * p.height } }
}
