import QtQuick

// Grade do desenho: 22 px em cima, 24 dos lados; colunas iguais (6 na largura do desenho; a conta é
// "quantas cabem com pelo menos 126 px"), linhas de 132 px com 10 px entre elas.
// Clique escolhe; Ctrl soma; Shift faz faixa; arrastar no vazio faz o laço; arrastar um item leva os escolhidos.
GridView {
    id: g
    property var pasta
    property int editando: -1
    property var novos: ({})
    signal abrirItem(int i)
    signal menuItem(int i, real x, real y)
    signal menuVazio(real x, real y)
    signal renomear(int i, string novo)
    function guardarNome() { editor.confirmar() }      // vai sair da pasta com um nome sendo escrito
    signal soltarEm(var urls, url destino, bool copiar)

    // zoom: o lado da caixa do ícone. 78 é o tamanho do desenho (seis colunas na janela de abertura)
    property int tam: 78
    signal zoom(int passo)              // Ctrl + rodinha ou dois dedos: +1 maior, -1 menor
    readonly property int minimo: tam <= 78 ? Math.round(96 + (tam - 48)) : tam + 48
    readonly property int nomeMax: Math.max(96, Math.min(larguraCelula - 6, Math.max(128, tam + 30)))
    readonly property int colunas: Math.max(1, Math.floor((width - 48) / minimo))
    readonly property real larguraCelula: (width - 48) / colunas

    leftMargin: 24; rightMargin: 24; topMargin: 22; bottomMargin: 22
    cellWidth: larguraCelula
    cellHeight: tam + 64
    boundsBehavior: Flickable.StopAtBounds
    flickDeceleration: 4000
    maximumFlickVelocity: 4500
    clip: true
    reuseItems: true
    cacheBuffer: 600
    highlightFollowsCurrentItem: false
    keyNavigationEnabled: false

    function posicao(i) {   // canto da célula i (no conteúdo)
        return Qt.point((i % colunas) * larguraCelula, Math.floor(i / colunas) * cellHeight)
    }
    function mostrar(i) { if (i >= 0) positionViewAtIndex(i, GridView.Contain) }

    delegate: Item {
        id: d
        required property int index
        required property var model
        // a célula começa num pixel inteiro (o GridView usa a largura fracionada da coluna)
        width: g.larguraCelula
        height: g.cellHeight

        Celula {
            id: cel
            x: Math.round(d.x) - d.x
            width: Math.round(d.x + g.larguraCelula) - Math.round(d.x)
            height: g.tam + 54
            tam: g.tam
            index: d.index
            nome: d.model.nome
            url: d.model.url
            icone: d.model.icone
            ehPasta: d.model.ehPasta
            ehImagem: d.model.ehImagem
            ehVideo: d.model.ehVideo
            caminho: d.model.caminho
            selecionado: d.model.selecionado
            oculto: d.model.oculto
            etiquetas: d.model.etiquetas || []
            editando: g.editando === d.index
            alvoDeSoltura: alvo.containsDrag
            novo: !!g.novos[String(d.model.url)]

            // o arrasto leva o desenho do ícone
            Item { id: fantasma; width: 1; height: 1 }
            Drag.active: area.drag.active
            Drag.dragType: Drag.Automatic
            Drag.supportedActions: Qt.MoveAction | Qt.CopyAction | Qt.LinkAction
            Drag.proposedAction: Qt.MoveAction
            Drag.hotSpot: Qt.point(g.tam / 2, g.tam / 2)

            MouseArea {
                id: area
                // só o ícone e o nome respondem (como no desenho: o resto da célula é vazio)
                x: Math.min(cel.areaDoIcone.x, cel.areaDoNome.x) - 4
                y: 2
                width: Math.max(cel.areaDoIcone.width, cel.areaDoNome.width) + 8
                height: cel.areaDoNome.y + cel.areaDoNome.height + 4
                acceptedButtons: Qt.LeftButton | Qt.RightButton
                preventStealing: !Uso.dedo
                drag.target: Uso.dedo ? null : fantasma
                drag.threshold: 6
                property bool soltarSelecao: false
                onPressed: (m) => {
                    g.forceActiveFocus()
                    if (g.editando >= 0 && g.editando !== d.index) g.editando = -1
                    const ctrl = m.modifiers & Qt.ControlModifier, shift = m.modifiers & Qt.ShiftModifier
                    soltarSelecao = false
                    if (Uso.dedo && m.button === Qt.LeftButton) return          // pode ser para rolar: escolhe ao soltar
                    if (m.button === Qt.RightButton) {
                        if (!d.model.selecionado) g.pasta.selecionar(d.index, 0)
                        return
                    }
                    if (shift) g.pasta.selecionar(d.index, 2)
                    else if (ctrl) g.pasta.selecionar(d.index, 1)
                    else if (!d.model.selecionado) g.pasta.selecionar(d.index, 0)
                    else soltarSelecao = true          // já escolhido: pode ser o começo de um arrasto de vários
                    // o que vai no arrasto é lido aqui, já com a escolha certa (lido na criação da célula, ia vazio)
                    cel.Drag.mimeData = { "text/uri-list": g.pasta.textoSelecionadas().join("\r\n") + "\r\n" }
                    if (cel.Drag.active === false) cel.grabToImage((r) => { cel.Drag.imageSource = r.url }, Qt.size(cel.width, cel.height))
                }
                onReleased: (m) => {
                    if (soltarSelecao && !drag.active) g.pasta.selecionar(d.index, 0)
                    fantasma.x = 0; fantasma.y = 0
                }
                onCanceled: { soltarSelecao = false; fantasma.x = 0; fantasma.y = 0 }   // o arrasto terminou em outro lugar
                onClicked: (m) => {
                    if (m.button === Qt.RightButton) {
                        const p = mapToItem(g, m.x, m.y)
                        g.menuItem(d.index, p.x, p.y)
                    } else if (Uso.dedo) g.pasta.selecionar(d.index, 0)
                }
                onDoubleClicked: (m) => {
                    if (m.button !== Qt.LeftButton) return
                    if (d.model.ehPasta) cel.tocarMotion()
                    g.abrirItem(d.index)
                }
            }
            DropArea {
                id: alvo
                anchors.fill: area
                enabled: d.model.ehPasta && !d.model.selecionado
                keys: ["text/uri-list"]
                onDropped: (ev) => {
                    g.soltarEm(ev.urls, d.model.url, ev.proposedAction === Qt.CopyAction)
                    ev.acceptProposedAction()
                }
            }
        }
    }

    // ─── vazio: clique limpa a escolha, botão direito abre o menu da pasta, arrastar faz o laço
    MouseArea {
        id: fundo
        parent: g.contentItem; x: g.contentX; y: g.contentY; width: g.width; height: g.height        // (dentro do que rola: fora dele, a lista pegava o clique antes)
        z: -1
        acceptedButtons: Qt.LeftButton | Qt.RightButton
        preventStealing: !Uso.dedo
        property point inicio
        property bool laco: false
        property var antes: []
        onPressed: (m) => {
            g.forceActiveFocus()
            g.editando = -1
            if (m.button === Qt.RightButton) { g.pasta.limparSelecao(); return }
            if (Uso.dedo) return
            inicio = Qt.point(m.x + g.contentX, m.y + g.contentY)
            laco = false
            antes = (m.modifiers & (Qt.ControlModifier | Qt.ShiftModifier)) ? g.pasta.urlsSelecionadas() : []
            if (!antes.length) g.pasta.limparSelecao()
        }
        onPositionChanged: (m) => {
            if (!(m.buttons & Qt.LeftButton) || Uso.dedo) return
            const fim = Qt.point(m.x + g.contentX, m.y + g.contentY)
            if (!laco && Math.abs(fim.x - inicio.x) + Math.abs(fim.y - inicio.y) < 4) return
            laco = true
            const x0 = Math.min(inicio.x, fim.x), x1 = Math.max(inicio.x, fim.x)
            const y0 = Math.min(inicio.y, fim.y), y1 = Math.max(inicio.y, fim.y)
            caixaLaco.x = x0 - g.contentX; caixaLaco.y = y0 - g.contentY
            caixaLaco.width = x1 - x0; caixaLaco.height = y1 - y0
            // escolhe as células cujo ícone ou nome tocam o laço (a grade é regular: conta direto)
            const ids = []
            const n = g.count
            const c0 = Math.max(0, Math.floor((x0 - g.leftMargin) / g.larguraCelula)), c1 = Math.min(g.colunas - 1, Math.floor((x1 - g.leftMargin) / g.larguraCelula))
            const l0 = Math.max(0, Math.floor((y0 - g.topMargin) / g.cellHeight)), l1 = Math.floor((y1 - g.topMargin) / g.cellHeight)
            for (let l = l0; l <= l1; ++l) for (let c = c0; c <= c1; ++c) {
                const i = l * g.colunas + c
                if (i < 0 || i >= n) continue
                // área útil da célula: 78 px do ícone no meio + nome (até 128 px)
                const cx = g.leftMargin + c * g.larguraCelula + g.larguraCelula / 2, cy = g.topMargin + l * g.cellHeight
                const mx = Math.max(g.nomeMax, g.tam) / 2
                if (x1 < cx - mx || x0 > cx + mx || y1 < cy + 4 || y0 > cy + g.tam + 46) continue
                ids.push(i)
            }
            if (antes.length) { g.pasta.selecionarUrls(antes); g.pasta.selecionarIndices(ids, true) }
            else g.pasta.selecionarIndices(ids, false)
            // rola sozinho perto das bordas
            if (m.y < 20) g.contentY = Math.max(-g.topMargin, g.contentY - 12)
            else if (m.y > g.height - 20) g.contentY = Math.min(g.contentHeight - g.height + g.bottomMargin, g.contentY + 12)
        }
        onReleased: { laco = false; caixaLaco.width = 0 }
        onClicked: (m) => { if (m.button === Qt.RightButton) g.menuVazio(m.x, m.y); else if (Uso.dedo) g.pasta.limparSelecao() }
        onDoubleClicked: {}
    }
    Rectangle {
        id: caixaLaco
        parent: g
        z: 10
        visible: fundo.laco
        color: Qt.rgba(Tema.destaque.r, Tema.destaque.g, Tema.destaque.b, .12)
        border { width: 1; color: Qt.rgba(Tema.destaque.r, Tema.destaque.g, Tema.destaque.b, .6) }
        radius: 3
    }

    // soltar no vazio: para dentro da pasta aberta
    DropArea {
        parent: g
        anchors.fill: parent
        z: -2
        keys: ["text/uri-list"]
        onDropped: (ev) => {
            g.soltarEm(ev.urls, g.pasta.url, ev.proposedAction === Qt.CopyAction)
            ev.acceptProposedAction()
        }
    }

    Barra { alvo: g }

    // ao mudar o tamanho, o que estava no meio da tela continua no meio
    property int doMeio: -1
    function antesDoZoom() { doMeio = pasta.atual >= 0 && pasta.selecionados === 1 && itemAtIndex(pasta.atual) ? pasta.atual : Math.min(count - 1, Math.max(0, Math.floor((contentY + height / 2) / cellHeight)) * colunas) }
    onTamChanged: if (doMeio >= 0) Qt.callLater(() => { positionViewAtIndex(doMeio, GridView.Center); doMeio = -1 })
    WheelHandler {
        acceptedModifiers: Qt.ControlModifier; acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
        property real soma: 0
        onWheel: (e) => { soma += e.angleDelta.y; while (Math.abs(soma) >= 120) { g.zoom(soma > 0 ? 1 : -1); soma -= soma > 0 ? 120 : -120 } }
    }
    PinchHandler { target: null; property real ultima: 1; onActiveChanged: ultima = 1; onActiveScaleChanged: { if (activeScale / ultima > 1.22) { g.zoom(1); ultima = activeScale } else if (activeScale / ultima < .82) { g.zoom(-1); ultima = activeScale } } }

    // renomear no lugar: um campo por cima do nome (fica fora da grade para a grade não tirar o foco dele)
    Rectangle {
        id: editor
        parent: g.parent
        z: 30
        visible: g.editando >= 0
        readonly property Item celula: g.editando >= 0 ? g.itemAtIndex(g.editando) : null
        readonly property point p: celula && g.contentY > -1e9 && g.width > 0 ? celula.mapToItem(g.parent, Math.round((g.larguraCelula - (g.nomeMax - 4)) / 2), 6 + g.tam + 5) : Qt.point(-1000, -1000)
        x: p.x; y: p.y
        width: g.nomeMax - 4
        height: Math.max(20, Math.round(entrada.contentHeight / 2) + 6)
        radius: 5
        color: Tema.conteudo
        border { width: 1.5; color: Tema.destaque }
        property string original
        function comecar() {
            const it = g.pasta.item(g.editando)
            original = it.nome || ""
            entrada.text = original
            entrada.forceActiveFocus()
            const p = it.ehPasta ? -1 : original.lastIndexOf(".")
            entrada.select(0, p > 0 ? p : original.length)
        }
        function confirmar() { if (g.editando < 0) return; const i = g.editando; g.renomear(i, entrada.text) }
        Connections { target: g; function onEditandoChanged() { if (g.editando >= 0) Qt.callLater(editor.comecar) } }
        Item {
            anchors.fill: parent; anchors.margins: 4
            clip: true
            TextEdit {
                id: entrada
                width: parent.width * 2
                scale: .5
                transformOrigin: Item.TopLeft
                font { family: Tema.fonte; pixelSize: 25 }
                color: Tema.tx
                selectionColor: Tema.destaque
                selectedTextColor: "#FFFFFF"
                horizontalAlignment: TextEdit.AlignHCenter
                wrapMode: TextEdit.WrapAtWordBoundaryOrAnywhere
                Keys.onReturnPressed: (e) => { e.accepted = true; editor.confirmar() }
                Keys.onEnterPressed: (e) => { e.accepted = true; editor.confirmar() }
                Keys.onEscapePressed: (e) => { e.accepted = true; g.editando = -1; g.forceActiveFocus() }
                onActiveFocusChanged: if (!activeFocus && g.editando >= 0 && editor.visible) editor.confirmar()
            }
        }
    }
}
