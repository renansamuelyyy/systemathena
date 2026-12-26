import QtQuick
import QtQuick.Effects
import org.kde.kirigami as Kirigami
import org.kde.plasma.plasmoid
import org.kde.plasma.plasma5support as P5Support

// Menu do botão direito da área de trabalho, como no desenho: caixa de 268 px, cantos 14, 6 px por dentro,
// itens de 30 px (ícone 15, 10 px, texto 13), divisórias de meio pixel; submenu "Organizar por" de 210 px,
// 4 px à direita. Vidro: o papel de parede desfocado (30 px) e mais saturado (1,9×) por trás.
Item {
    id: m
    anchors.fill: parent
    z: 100000
    property bool visivel: false

    property var modelo: null       // FolderModel da área de trabalho
    property var posicionador: null // Positioner (organizar e selecionar tudo)
    property Item papel: null       // papel de parede (para o vidro)
    property int contagem: 0
    property Item vista: null       // FolderView (para saber se o clique foi num ícone)
    property Item aplicativos: null // AppletsLayout (para saber se o clique foi num widget)
    property Item camadaPastas: null

    readonly property bool esc: Kirigami.ColorUtils.brightnessForColor(Kirigami.Theme.backgroundColor) === Kirigami.ColorUtils.Dark
    readonly property color tx: esc ? "#F2F4F8" : "#1C1F26"
    readonly property color fundo: esc ? Qt.rgba(34 / 255, 36 / 255, 46 / 255, .72) : Qt.rgba(250 / 255, 250 / 255, 252 / 255, .78)
    readonly property color linha: esc ? Qt.rgba(1, 1, 1, .04) : Qt.rgba(28 / 255, 31 / 255, 38 / 255, .04)
    // cor de destaque escolhida nas Configurações (athenarc); a paleta da área de trabalho vem atenuada (janela inativa)
    property color acento: "#3478F6"
    readonly property string lerDestaque: "kreadconfig6 --file athenarc --group Aparencia --key Destaque --default '#3478f6'"
    readonly property int doca: 100  // a doca fica por cima da área de trabalho: o menu não vai para trás dela
    property string qualSub: ""      // submenu aberto: "novo" | "ordem" | (nos ícones) "apps" | "etiquetas" | "enviar"
    property bool noItem: false       // o menu é de um ícone (ou de vários), não do fundo
    property var alvo: ({ urls: [], nome: "", pasta: false, atalho: false })
    property var sobre: ({ imagem: false, apps: [], etiquetas: [] })      // o que o Arquivos conta dos arquivos escolhidos

    // 0 = sem ordem; KDirModel: 0 nome, 1 tamanho, 2 data, 6 tipo
    readonly property int ordem: Plasmoid.configuration.sortMode

    P5Support.DataSource {
        id: rodar
        engine: "executable"
        onNewData: (fonte, dados) => {
            if (fonte === m.lerDestaque) {
                var c = String(dados["stdout"] || "").trim()
                if (/^#[0-9a-fA-F]{6}$/.test(c)) m.acento = c
            } else if (fonte.indexOf("athena-arquivos --fazer 'menu'") === 0) {
                try { m.sobre = JSON.parse(String(dados["stdout"] || "{}")) } catch (e) { console.warn("athena-area: menu", e) }
            } else {
                var r = /^PRONTO (.+)$/m.exec(String(dados["stdout"] || ""))
                if (r) { chegando.nome = r[1].split("/").pop(); chegando.vezes = 0; chegando.start() }
            }
            disconnectSource(fonte)
        }
    }
    Component.onCompleted: executar(lerDestaque)
    function executar(cmd) { rodar.connectSource(cmd) }

    // menu de um ícone: os mesmos itens do Arquivos, com o que está selecionado
    function abrirItem(x, y) {
        const l = [], n = []; let pasta = false, atalho = false
        for (let i = 0; m.modelo && i < m.modelo.rowCount(); ++i) if (m.modelo.isSelected(i)) { const k = m.modelo.index(i, 0), r = (q) => m.modelo.data(k, Qt.UserRole + q); l.push(String(r(6))); n.push(String(r(10) || "")); pasta = pasta || !!r(3); atalho = atalho || /\.desktop$/.test(String(r(6))) }
        if (!l.length) return
        alvo = { urls: l, nome: n[0], pasta: pasta, atalho: atalho }; sobre = { imagem: false, apps: [], etiquetas: [] }
        abrir(x, y, true); rodar.connectSource(pedido("menu"))
        Qt.callLater(() => m.forceActiveFocus())        // (o clique no ícone devolve o teclado para a grade logo depois)
    }
    function pedido(o) { return "athena-arquivos --fazer '" + String(o).replace(/'/g, "'\\''") + "' -- " + alvo.urls.map((u) => "'" + u.replace(/'/g, "%27") + "'").join(" ") }
    function pedir(o) { const c = pedido(o); fechar(); executar(c) }
    function abrir(x, y, item) {
        noItem = item === true
        executar(lerDestaque)
        if (modelo) modelo.updateActions()
        qualSub = ""
        caixa.x = Math.max(8, Math.min(x + 8, width - caixa.width - 8))
        caixa.y = Math.max(8, Math.min(y + 5, height - caixa.height - m.doca))
        caixa.pedidoX = x; caixa.pedidoY = y
        visivel = true
        forceActiveFocus()
    }
    function fechar() { visivel = false; qualSub = ""; focado = null }

    // Shift+Delete: a pergunta e o apagar de vez são os do Arquivos (vale o "apagar de verdade" das Configurações)
    function apagar() {
        var l = []
        for (var i = 0; m.modelo && i < m.modelo.rowCount(); ++i) if (m.modelo.isSelected(i)) l.push("'" + String(m.modelo.data(m.modelo.index(i, 0), Qt.UserRole + 6)).replace(/'/g, "%27") + "'")
        if (l.length) executar("athena-arquivos --apagar -- " + l.join(" "))
    }

    // pasta ou documento novo: assim que o ícone aparece, vai para onde a pessoa clicou e o nome fica pronto para escrever
    property real criadoX: 0
    property real criadoY: 0
    function criar(tipo) { criadoX = caixa.pedidoX; criadoY = caixa.pedidoY; executar("athena-novo " + tipo + " \"$(xdg-user-dir DESKTOP)\"") }
    Timer {
        id: chegando
        property string nome: ""
        property int vezes: 0
        interval: 80; repeat: true
        function onde() {
            var g = m.vista ? m.vista.view : null
            for (var i = 0; g && i < g.count; ++i) { var it = g.itemAtIndex(i); if (it && !it.blank && it.name === nome) return i }
            return -1
        }
        onTriggered: {
            if (++vezes > 60) { stop(); return }
            var i = onde(), g = m.vista ? m.vista.view : null
            if (i < 0) return
            // o ícone fica onde a pessoa clicou, como ao soltar um arquivo: a ordem automática sai (vale na próxima volta)
            if (Plasmoid.configuration.sortMode !== -1) { Plasmoid.configuration.sortMode = -1; return }
            stop()
            if (g.flow === GridView.FlowTopToBottom && g.effectiveLayoutDirection === Qt.RightToLeft) {
                var p = m.mapToItem(g, m.criadoX, m.criadoY), porColuna = Math.floor(g.height / g.cellHeight)
                var para = Math.floor((g.width - p.x) / g.cellWidth) * porColuna + Math.min(porColuna - 1, Math.floor(p.y / g.cellHeight))
                var la = para >= 0 ? g.itemAtIndex(para) : null
                if (para >= 0 && para !== i && (!la || la.blank)) m.posicionador.move([i, para])
            }
            nomear.start()
        }
    }
    Timer {
        id: nomear
        interval: 60
        onTriggered: {
            var i = chegando.onde()
            if (i < 0) return
            m.vista.view.currentIndex = i
            m.modelo.clearSelection(); m.modelo.setSelected(m.posicionador.map(i)); m.modelo.updateActions()
            m.vista.rename()
        }
    }

    // soltar arquivos na área de trabalho (ou numa pasta dela): faz direto, sem perguntar "mover, copiar ou vincular?".
    // Do mesmo disco, move; de outro disco, copia; app do menu de apps vira um atalho. Com Ctrl ou Shift vale a tecla.
    QtObject {
        id: recebido
        property var mimeData: null
        property int x: 0
        property int y: 0
        property int proposedAction: 0
        property int possibleActions: 0
        property int buttons: 0
        property int modifiers: 0
    }
    function direto(ev, emCima) {   // emCima: ícone debaixo do mouse (-1 = fundo)
        var urls = ev.mimeData && ev.mimeData.urls ? ev.mimeData.urls : []
        if (!urls.length || ev.modifiers & (Qt.ControlModifier | Qt.ShiftModifier | Qt.AltModifier) || (modelo && modelo.dragging && !(emCima >= 0))) return ev
        var app = true, fora = false
        for (var i = 0; i < urls.length; ++i) {
            var u = String(urls[i])
            if (!/^file:\/\//.test(u)) return ev
            if (!/\/share\/applications\/.*\.desktop$/.test(u)) app = false
            if (!/^file:\/\/\/home\//.test(u)) fora = true
        }
        recebido.mimeData = ev.mimeData; recebido.x = ev.x; recebido.y = ev.y; recebido.buttons = ev.buttons
        recebido.proposedAction = app ? Qt.LinkAction : fora ? Qt.CopyAction : Qt.MoveAction
        recebido.possibleActions = Qt.MoveAction | Qt.CopyAction | Qt.LinkAction
        recebido.modifiers = app ? Qt.ControlModifier | Qt.ShiftModifier : fora ? Qt.ControlModifier : Qt.ShiftModifier
        return recebido
    }

    // o clique direito no fundo vazio é nosso; em cima de um ícone ou de um widget, segue para o menu dele
    function fundoVazio(x, y) {
        if (aplicativos && aplicativos.editMode) return false
        if (aplicativos) {
            var p = captador.mapToItem(aplicativos, x, y)
            var c = aplicativos.childAt(p.x, p.y)
            if (c && c !== camadaPastas && c.applet !== undefined && c.applet !== null) return false
        }
        if (vista && vista.view) {
            var g = vista.view
            var q = captador.mapToItem(g.contentItem, x, y)
            var it = g.itemAt(q.x, q.y)
            if (it && !it.blank) return false
            if (vista.hoveredItem && !vista.hoveredItem.blank) return false
        }
        return true
    }
    MouseArea {
        id: captador
        anchors.fill: parent
        acceptedButtons: Qt.RightButton
        enabled: !m.visivel
        onPressed: (mouse) => {
            // Shift ou Ctrl + botão direito: o menu completo do Plasma (modo de edição, adicionar widgets…)
            if ((mouse.modifiers & (Qt.ShiftModifier | Qt.ControlModifier)) || !m.fundoVazio(mouse.x, mouse.y)) { mouse.accepted = false; return }
            if (m.modelo) m.modelo.clearSelection()
            m.abrir(mouse.x, mouse.y)
        }
    }
    function donoDoSub() { return { novo: itemNovo, ordem: itemOrdem, apps: itemApps, etiquetas: itemEtiquetas, enviar: itemEnviar }[qualSub] || itemNovo }
    // teclado: setas andam, → entra no submenu, ← volta, Enter escolhe, Esc fecha
    property Item focado: null
    function itensDe(c) { var l = []; for (var i = 0; i < c.children.length; ++i) { var k = c.children[i]; if (k.texto !== undefined && k.visible && !k.apagado) l.push(k) } return l }
    Keys.onPressed: (e) => {
        if (!visivel) return
        e.accepted = true
        var noSub = qualSub !== "" && focado && focado.parent === subCol
        if (e.key === Qt.Key_Escape) fechar()
        else if (e.key === Qt.Key_Down || e.key === Qt.Key_Up) {
            var l = itensDe(noSub ? subCol : noItem ? colItem : col), i = l.indexOf(focado), p = e.key === Qt.Key_Down ? 1 : -1
            focado = l[i < 0 ? (p > 0 ? 0 : l.length - 1) : (i + p + l.length) % l.length]
            if (!noSub) qualSub = ""
        } else if (e.key === Qt.Key_Left && noSub) { var volta = donoDoSub(); qualSub = ""; focado = volta }
        else if (focado && (e.key === Qt.Key_Right && focado.seta || e.key === Qt.Key_Return || e.key === Qt.Key_Enter || e.key === Qt.Key_Space)) {
            var abre = focado.seta; focado.acionado()
            if (abre) Qt.callLater(() => { focado = itensDe(subCol)[0] || null })
        }
    }

    // clique fora fecha
    MouseArea { anchors.fill: parent; visible: m.visivel; acceptedButtons: Qt.AllButtons; onPressed: m.fechar() }

    component Vidro: Item {
        id: v
        property real raio: 14
        // sombra 0 18px 50px + contorno de meio pixel
        Rectangle {
            id: baseSombra
            anchors.fill: parent; radius: v.raio; color: "black"; visible: false; layer.enabled: true
        }
        MultiEffect {
            anchors.fill: parent; source: baseSombra
            shadowEnabled: true; shadowVerticalOffset: 18; shadowBlur: 1; blurMax: 50
            shadowColor: m.esc ? Qt.rgba(0, 0, 0, .45) : Qt.rgba(20 / 255, 25 / 255, 50 / 255, .25)
            maskEnabled: true; maskSource: baseSombra; maskInverted: true
            autoPaddingEnabled: true
        }
        ShaderEffectSource {
            id: fatia
            visible: false
            sourceItem: m.papel
            sourceRect: m.papel ? Qt.rect(v.mapToItem(m.papel, 0, 0).x, v.mapToItem(m.papel, 0, 0).y, v.width, v.height) : Qt.rect(0, 0, 0, 0)
            width: v.width; height: v.height
            live: true
        }
        Rectangle { id: forma; anchors.fill: parent; radius: v.raio; visible: false; layer.enabled: true }
        MultiEffect {
            anchors.fill: parent
            visible: m.papel !== null
            source: fatia
            blurEnabled: true; blur: 1; blurMax: 64; saturation: .9
            maskEnabled: true; maskSource: forma; maskThresholdMin: .5; maskSpreadAtMin: 1
        }
        Rectangle { anchors.fill: parent; radius: v.raio; color: m.fundo }
        Rectangle {
            anchors.fill: parent; anchors.margins: -1; radius: v.raio + 1; color: "transparent"
            border { width: 1; color: m.esc ? Qt.rgba(1, 1, 1, .07) : Qt.rgba(0, 0, 0, .05) }
        }
    }

    // Itens e divisórias como no desenho: a divisória tem 10,5 px (meio pixel de linha + 5 px de cada lado), então os
    // itens caem em meio pixel; como o navegador, cada item é encaixado no pixel inteiro mais próximo (texto nítido).
    component Item30: Item {
        id: it
        property string texto
        property string icone
        property bool apagado: false
        property bool seta: false
        property bool negrito: false
        property bool aceso: false
        signal acionado()
        signal passou()
        width: parent ? parent.width : 0
        height: 30
        readonly property bool realce: aceso || m.focado === it || (ma.containsMouse && !apagado)
        readonly property color cor: realce ? "#FFFFFF" : m.tx
        Rectangle {
            id: corpo
            y: Math.round(it.y) - it.y
            width: parent.width; height: 30
            radius: 7
            color: it.realce ? m.acento : "transparent"
            opacity: it.apagado ? .4 : 1
            Item {
                id: ic
                x: 10; y: 8   // 7,5 no desenho; o navegador encaixa a imagem no pixel de baixo
                width: 15; height: 15
                opacity: .85
                Image { id: img; anchors.fill: parent; source: it.icone ? Qt.resolvedUrl("menu-icones/" + it.icone + ".svg") : ""; sourceSize: Qt.size(30, 30); visible: false }
                MultiEffect { anchors.fill: parent; source: img; visible: it.icone !== ""; colorization: 1; colorizationColor: it.cor }
            }
            Text {
                x: 35
                width: parent.width - 35 - (it.seta ? 32 : 10)
                height: 30
                verticalAlignment: Text.AlignVCenter
                text: it.texto
                elide: Text.ElideRight
                font { family: "Inter"; pixelSize: 13; weight: it.negrito ? 600 : 400 }
                color: it.cor
            }
            Item {
                x: parent.width - 22; y: 9
                width: 12; height: 12
                visible: it.seta
                Image { id: cimg; anchors.fill: parent; source: Qt.resolvedUrl("menu-icones/chevron.svg"); sourceSize: Qt.size(24, 24); visible: false }
                MultiEffect { anchors.fill: parent; source: cimg; colorization: 1; colorizationColor: it.cor }
            }
        }
        MouseArea {
            id: ma
            anchors.fill: corpo
            hoverEnabled: true
            onContainsMouseChanged: if (containsMouse) { m.focado = null; it.passou() }
            onClicked: if (!it.apagado) it.acionado()
        }
    }
    component Divisoria: Item {
        id: dv
        width: parent ? parent.width : 0; height: 10.5
        Rectangle { x: 10; y: Math.round(dv.y + 5) - dv.y; width: parent.width - 20; height: 1; color: m.linha }
    }

    // ── menu principal
    Item {
        id: caixa
        property real pedidoX: 0
        property real pedidoY: 0
        visible: m.visivel
        width: 268
        height: Math.round((m.noItem ? colItem : col).implicitHeight + 12)
        Vidro { anchors.fill: parent }
        MouseArea { anchors.fill: parent }     // não deixa o clique passar para o fundo
        Column {
            id: colItem
            visible: m.noItem
            x: 6; y: 6
            width: parent.width - 12
            readonly property bool varios: m.alvo.urls.length > 1
            Item30 { texto: "Abrir"; icone: "abrir"; onPassou: m.qualSub = ""; onAcionado: { m.fechar(); m.modelo.runSelected() } }
            Item30 { id: itemApps; visible: !m.alvo.pasta && !m.alvo.atalho; height: visible ? 30 : 0; texto: "Abrir com"; icone: "abrir"; seta: true; aceso: m.qualSub === "apps"; onPassou: m.qualSub = "apps"; onAcionado: m.qualSub = "apps" }
            Divisoria {}
            Item30 { texto: "Mostrar informações"; icone: "info"; onPassou: m.qualSub = ""; onAcionado: m.pedir("informacoes") }
            Item30 { texto: "Renomear"; icone: "renomear"; apagado: colItem.varios; onPassou: m.qualSub = ""; onAcionado: { m.fechar(); m.vista.rename() } }
            Item30 { texto: "Duplicar"; icone: "duplicar"; onPassou: m.qualSub = ""; onAcionado: m.pedir("duplicar") }
            Item30 { texto: colItem.varios ? "Compactar " + m.alvo.urls.length + " itens…" : "Compactar…"; icone: "compactar"; onPassou: m.qualSub = ""; onAcionado: m.pedir("compactar") }
            Divisoria {}
            Item30 { texto: "Copiar"; icone: "copiar"; onPassou: m.qualSub = ""; onAcionado: { m.fechar(); m.modelo.copy() } }
            Item30 { texto: "Recortar"; icone: "recortar"; onPassou: m.qualSub = ""; onAcionado: { m.fechar(); m.modelo.cut() } }
            Item30 { readonly property var a: m.noItem && m.alvo.pasta && !colItem.varios && m.modelo ? m.modelo.action("pasteto") : null; visible: !!a; height: visible ? 30 : 0; apagado: !a || !a.enabled; texto: "Colar dentro"; icone: "colar"; onPassou: m.qualSub = ""; onAcionado: { const q = a; m.fechar(); q.trigger() } }
            Divisoria {}
            Item30 { id: itemEtiquetas; texto: "Etiquetas"; icone: "etiqueta"; seta: true; aceso: m.qualSub === "etiquetas"; onPassou: m.qualSub = "etiquetas"; onAcionado: m.qualSub = "etiquetas" }
            Item30 { id: itemEnviar; texto: "Compartilhar"; icone: "compartilhar"; seta: true; aceso: m.qualSub === "enviar"; onPassou: m.qualSub = "enviar"; onAcionado: m.qualSub = "enviar" }
            Item30 { visible: !!m.sobre.imagem && !colItem.varios; height: visible ? 30 : 0; texto: "Usar como papel de parede"; icone: "imagem"; onPassou: m.qualSub = ""
                     onAcionado: m.pedir("papel") }
            Divisoria {}
            Item30 { texto: "Mover para a Lixeira"; icone: "lixeira"; onPassou: m.qualSub = ""; onAcionado: { m.fechar(); const a = m.modelo.action("trash"); if (a) a.trigger() } }
        }
        Column {
            id: col
            visible: !m.noItem
            x: 6; y: 6
            width: parent.width - 12
            Item30 { texto: "Nova pasta"; icone: "pasta"; onPassou: m.qualSub = ""
                     onAcionado: { m.fechar(); m.criar("pasta") } }
            Item30 { id: itemNovo; texto: "Novo documento"; icone: "documento"; seta: true; aceso: m.qualSub === "novo"
                     onPassou: m.qualSub = "novo"; onAcionado: m.qualSub = "novo" }
            Divisoria {}
            Item30 { texto: "Colar"; icone: "colar"; onPassou: m.qualSub = ""
                     apagado: !(m.modelo && m.modelo.action("paste") && m.modelo.action("paste").enabled)
                     onAcionado: { m.fechar(); m.modelo.paste() } }
            Divisoria {}
            Item30 { texto: "Selecionar tudo"; icone: "todos"; onPassou: m.qualSub = ""
                     onAcionado: { m.fechar(); if (m.posicionador && m.contagem > 0) m.posicionador.setRangeSelected(0, m.contagem - 1) } }
            Divisoria {}
            Item30 { texto: "Organizar ícones"; icone: "organizar"; onPassou: m.qualSub = ""
                     onAcionado: { m.fechar(); if (m.posicionador) m.posicionador.reset() } }
            Item30 { id: itemOrdem; texto: "Organizar por"; icone: "ordenar"; seta: true; aceso: m.qualSub === "ordem"
                     onPassou: m.qualSub = "ordem"; onAcionado: m.qualSub = "ordem" }
            Divisoria {}
            Item30 { texto: "Mostrar no Arquivos"; icone: "abrir"; onPassou: m.qualSub = ""
                     onAcionado: { m.fechar(); Qt.openUrlExternally("desktop:/") } }
            Item30 { texto: "Abrir no Terminal"; icone: "terminal"; onPassou: m.qualSub = ""
                     onAcionado: { m.fechar(); m.executar("athena-terminal --workdir \"$(xdg-user-dir DESKTOP)\"") } }
            Divisoria {}
            Item30 { texto: "Mudar papel de parede…"; icone: "imagem"; onPassou: m.qualSub = ""
                     onAcionado: { m.fechar(); m.executar("athena-configuracoes --pagina papel") } }
            Divisoria {}
            Item30 { texto: "Ícones da área de trabalho…"; icone: "doca"; onPassou: m.qualSub = ""
                     onAcionado: { m.fechar(); m.executar("athena-configuracoes --pagina doca") } }
            Item30 { texto: "Configurações de tela…"; icone: "mesa"; onPassou: m.qualSub = ""
                     onAcionado: { m.fechar(); m.executar("athena-configuracoes --pagina telas") } }
        }
    }

    // ── submenus (272 px à direita, na altura do item que abre)
    Item {
        id: sub
        visible: m.visivel && m.qualSub !== "" && sub.lista.length > 0
        width: m.qualSub === "novo" || m.qualSub === "apps" ? 236 : 210
        readonly property var lista: m.qualSub === "novo" ? [{ t: "Texto", c: "texto" }, { t: "Documento (Word)", c: "documento" }, { t: "Planilha (Excel)", c: "planilha" }, { t: "Apresentação (PowerPoint)", c: "apresentacao" }]
            : m.qualSub === "ordem" ? [{ t: "Nome", v: 0 }, { t: "Data de modificação", v: 2 }, { t: "Tamanho", v: 1 }, { t: "Tipo", v: 6 }]
            : m.qualSub === "apps" ? (m.sobre.apps || []).map((a) => ({ t: a.nome, p: "abrircom:" + a.id })).concat([{ t: "Outro app…", p: "abrircom:" }])
            : m.qualSub === "etiquetas" ? (m.sobre.etiquetas || []).map((e) => ({ t: e.nome, p: "etiqueta:" + e.nome, cor: e.cor, tem: e.tem === 2 }))
            : m.qualSub === "enviar" ? [{ t: "Enviar por e-mail", p: "email", no: m.alvo.pasta }, { t: "Copiar caminho", p: "caminho" }] : []
        height: subCol.implicitHeight + 12
        x: caixa.x + 272 + width > m.width - 8 ? caixa.x - width - 4 : caixa.x + 272
        y: Math.min(caixa.y + m.donoDoSub().y, m.height - height - m.doca)
        Vidro { anchors.fill: parent }
        MouseArea { anchors.fill: parent; hoverEnabled: true }
        Column {
            id: subCol
            x: 6; y: 6
            width: parent.width - 12
            Repeater {
                model: sub.lista
                delegate: Item30 {
                    required property var modelData
                    texto: modelData.t
                    icone: modelData.v !== undefined && m.ordem === modelData.v || modelData.tem ? "check" : ""
                    negrito: modelData.v !== undefined && m.ordem === modelData.v
                    apagado: !!modelData.no
                    Rectangle { visible: !!modelData.cor; anchors { right: parent.right; rightMargin: 12; verticalCenter: parent.verticalCenter } width: 10; height: 10; radius: 5; color: modelData.cor || "transparent" }
                    onAcionado: {
                        // fechar troca a lista e desfaz este item: guarda antes o que vai usar
                        var menu = m, tipo = modelData.c || "", ordem = modelData.v, pede = modelData.p
                        if (pede) { menu.pedir(pede); return }
                        if (tipo) Qt.callLater(menu.criar, tipo)
                        else Plasmoid.configuration.sortMode = ordem
                        menu.fechar()
                    }
                }
            }
        }
    }
}
