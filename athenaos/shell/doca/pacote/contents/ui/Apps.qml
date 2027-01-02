import QtQuick
import QtQuick.Effects
import QtQuick.Shapes
import org.kde.plasma.plasmoid
import org.kde.plasma.private.kicker as Kicker
import org.kde.kirigami as Kirigami

// Menu de apps em tela cheia (desenho "Menu de apps"): fundo = papel de parede com blur(46px) saturate(1.5)
// e véu; busca no topo; grade de 7 colunas × 150 px, ícones 96 px, linhas a cada 162 px; pontos das páginas.
Window {
    id: menuApps
    visible: false
    transientParent: null
    color: "transparent"
    flags: Qt.FramelessWindowHint

    required property var doca          // janela da doca (fica por cima enquanto o menu está aberto)
    required property bool esc
    property bool aberto: false
    property int pagina: 0
    property int selecionado: -1        // navegação pelo teclado

    // ── apps instalados (os mesmos do menu do KDE), na ordem da Athena e depois em ordem alfabética ──
    Kicker.AppsModel {
        id: todos
        flat: true
        sorted: true
        showSeparators: false
        showTopLevelItems: true
        appletInterface: Plasmoid
        onCountChanged: menuApps.recarregar()
        Component.onCompleted: menuApps.recarregar()
    }
    readonly property var ordemAthena: ["athena-arquivos", "org.kde.falkon", "firefox-esr", "firefox", "athena-musica", "athena-fotos",
        "org.kde.haruna", "athena-calendario", "athena-notas", "athena-calculadora", "athena-terminal", "athena-loja",
        "athena-monitor", "athena-editor", "athena-leitor", "athena-configuracoes", "discord", "torbrowser"]
    property var lista: []
    function semAcento(t) { return (t || "").normalize("NFD").replace(/[̀-ͯ]/g, "").toLowerCase() }
    // a raiz do menu do KDE vem em categorias (Sistema, Utilitários...): junta os apps de todas, sem repetir
    function recarregar() {
        let l = [], vistos = {}
        function coletar(modelo, profundidade) {
            if (!modelo || profundidade > 4) return
            for (let i = 0; i < modelo.count; i++) {
                const ix = modelo.index(i, 0)
                if (modelo.data(ix, Qt.UserRole + 6)) {                       // IsParentRole: é uma categoria
                    coletar(modelo.modelForRow(i), profundidade + 1)
                    continue
                }
                let id = String(modelo.data(ix, Qt.UserRole + 3) || "")       // FavoriteIdRole: "org.kde.dolphin.desktop"
                id = id.replace(/^applications:/, "").replace(/\.desktop$/, "")
                if (!id || vistos[id] || Plasmoid.repetido(id) || id === "athena-downloads" || id === "athena-lixeira") continue
                // programas do Windows: o desinstalador que o instalador cria não vira um app no menu
                const nomeApp = String(modelo.data(ix, Qt.DisplayRole) || "")
                if (id.indexOf("wine") >= 0 && /uninstal|desinstal|remover /i.test(nomeApp)) continue
                vistos[id] = true
                l.push({ modelo: modelo, linha: i, id: id, nome: String(modelo.data(ix, Qt.DisplayRole) || ""), desc: String(modelo.data(ix, Qt.UserRole + 1) || "") })
            }
        }
        coletar(todos, 0)
        l.sort((a, b) => {
            const pa = ordemAthena.indexOf(a.id), pb = ordemAthena.indexOf(b.id)
            if (pa >= 0 || pb >= 0) return (pa < 0 ? 999 : pa) - (pb < 0 ? 999 : pb)
            return a.nome.localeCompare(b.nome, "pt-BR")
        })
        lista = l
    }
    readonly property var filtrados: {
        const q = semAcento(busca.text.trim())
        if (!q) return lista
        // primeiro o nome que começa com o que foi escrito, depois a palavra do nome, o meio do nome e, por último, a descrição (só no começo de uma palavra).
        // O código do app não conta. Dentro de cada grupo fica a ordem da grade: o primeiro é o que o Enter abre
        const g = [[], [], [], []], palavra = (t) => t.startsWith(q) || t.split(/[\s\-_.,;:()\/]+/).some(p => p.startsWith(q)) || (q.includes(" ") && t.includes(" " + q))
        for (const a of lista) { const n = semAcento(a.nome); if (n.startsWith(q)) g[0].push(a); else if (palavra(n)) g[1].push(a); else if (q.length > 1 && n.includes(q)) g[2].push(a); else if (q.length > 1 && palavra(semAcento(a.desc))) g[3].push(a) }
        return g[0].concat(g[1], g[2], g[3])
    }

    // ── medidas (desenho a 1920 × 1080; outras telas mantêm as proporções) ──
    readonly property int colunas: Math.max(3, Math.min(7, Math.floor((width - 200) / 150)))
    readonly property int topoGrade: Math.round(height * 300 / 1080)
    readonly property int yPontos: height - 145
    readonly property int linhas: Math.max(1, Math.floor((yPontos - 20 - topoGrade + 40) / 162))
    readonly property int porPagina: colunas * linhas
    // páginas: normalmente a lista em sequência. No modo Clássico (sem busca), primeiro os apps com ícone clássico e,
    // arrastando para o lado, numa parte separada, os que ainda não têm (com o ícone normal deles)
    property int versaoClassico: 0
    property string dia: ""             // muda à meia-noite: o ícone do Calendário mostra o dia
    Connections { target: Plasmoid; function onClassicoMudou() { menuApps.versaoClassico++ } function onPedidoRecarregar() { menuApps.versaoClassico++ } function onDiaMudou() { menuApps.dia = Qt.formatDate(new Date(), "-ddMM") } }
    readonly property bool separar: Plasmoid.classico && !busca.text.trim()
    readonly property var ordenados: {
        if (!separar || versaoClassico < 0) return filtrados
        const c = [], o = []
        for (const a of filtrados) (Plasmoid.temClassico(a.id) ? c : o).push(a)
        return c.concat(o)
    }
    readonly property int qtdClassicos: {
        if (!separar || versaoClassico < 0) return ordenados.length
        let n = 0
        for (const a of filtrados) if (Plasmoid.temClassico(a.id)) n++
        return n
    }
    // início (na lista "ordenados") de cada página
    readonly property var inicios: {
        const r = []
        const partes = separar && qtdClassicos < ordenados.length ? [[0, qtdClassicos], [qtdClassicos, ordenados.length]] : [[0, ordenados.length]]
        for (const [de, ate] of partes) {
            if (de === ate && (r.length || partes.length > 1)) continue
            for (let i = de; i < Math.max(ate, de + 1); i += porPagina) r.push([i, Math.min(ate, i + porPagina)])
        }
        return r
    }
    readonly property int paginas: Math.max(1, inicios.length)
    function paginaDe(i) {
        for (let p = 0; p < inicios.length; p++) if (i >= inicios[p][0] && i < inicios[p][1]) return p
        return 0
    }

    property double abriuEm: 0         // dois cliques na esfera não abrem e fecham
    function abrir() {
        abriuEm = Date.now()
        recarregar()
        busca.text = ""
        pagina = 0
        selecionado = -1
        Plasmoid.prepararApps(menuApps)
        Plasmoid.doca_porCima(doca, true)
        fundo.source = "image://athena-fundo/" + Screen.width + "x" + Screen.height + Plasmoid.papelDeParede(esc)
        visible = true
        aberto = true
        busca.forceActiveFocus()
    }
    function fechar() {
        if (!aberto) return
        aberto = false
        saida.start()
    }
    // "desligar", "reiniciar", "sair"… também se acham aqui: os cinco jeitos de encerrar, com o pedido na frente
    readonly property var sessoes: [{ id: "desligar", nome: "Desligar", frases: "desligar|encerrar|power off", traco: "M12 3.5v8M7.2 6.6a7.5 7.5 0 1 0 9.6 0" }, { id: "reiniciar", nome: "Reiniciar", frases: "reiniciar|ligar de novo|reboot", traco: "M19 12a7 7 0 1 1-2.2-5.1M19 4v4.5h-4.5" },
        { id: "suspender", nome: "Suspender", frases: "suspender|dormir|hibernar", traco: "M19.5 14.6A8 8 0 0 1 9.4 4.5a8 8 0 1 0 10.1 10.1z" }, { id: "bloquear", nome: "Bloquear", frases: "bloquear|trancar a tela|travar a tela", traco: "M7 10.5h10a2 2 0 0 1 2 2v6a2 2 0 0 1-2 2H7a2 2 0 0 1-2-2v-6a2 2 0 0 1 2-2zM8 10.5V8a4 4 0 0 1 8 0v2.5" },
        { id: "sair", nome: "Sair da conta", frases: "sair|sair da conta|trocar de usuario|logout", traco: "M10 4.5H6.5A1.5 1.5 0 0 0 5 6v12a1.5 1.5 0 0 0 1.5 1.5H10M10 12h10M16.5 8.5L20 12l-3.5 3.5" }]
    readonly property var encerrar: {
        const q = semAcento(busca.text.trim()); if (q.length < 3 || ordenados.length) return []
        const i = sessoes.findIndex((s) => s.frases.split("|").some((f) => f.startsWith(q))); return i < 0 ? [] : [sessoes[i]].concat(sessoes.filter((s, k) => k !== i))
    }
    property int naSessao: 0
    onEncerrarChanged: naSessao = 0
    function encerrarCom(s) { fechar(); Plasmoid.sessao(s.id) }
    function entrar() { const t = busca.text.trim(); if (encerrar.length) encerrarCom(encerrar[naSessao]); else if (ordenados.length === 0 && t) tudo(); else iniciar(ordenados[Math.max(0, selecionado)]) }
    function tudo() { const t = busca.text.trim(); fechar(); Plasmoid.buscarTudo(t) }
    // Esc fecha de qualquer lugar da janela (não só com o foco na busca)
    Shortcut {
        sequences: ["Escape"]
        context: Qt.WindowShortcut
        enabled: menuApps.aberto
        onActivated: busca.text ? busca.text = "" : menuApps.fechar()
    }
    function alternar() { aberto ? Date.now() - abriuEm > 300 && fechar() : abrir() }
    signal abriu(string id)
    signal fixar(string id, bool sim)
    property var fixados: []
    function naDoca(id) { return fixados.indexOf("applications:" + id + ".desktop") >= 0 }
    // levando um app para fora: o menu some e embaixo ficam a doca e a área de trabalho para receber
    property bool levando: false
    property int versaoNovos: 0
    function iniciar(a) {
        if (!a || !aberto) return           // (o segundo clique cai no menu que já está fechando: abria o app duas vezes)
        if (Plasmoid.programaNovo(a.id)) { Plasmoid.marcarAberto(a.id); versaoNovos++ }
        const ok = a.modelo.trigger(a.linha, "", null)
        console.log("athena-apps: abrir", a.id, ok ? "ok" : "falhou")
        if (ok) abriu(a.id)
        fechar()
    }

    Timer { id: fimDaCarga; interval: 260; onTriggered: { Plasmoid.deixarPassar(menuApps, false); menuApps.levando = false } }

    // abrir: aparece em 200 ms (opacidade) e a grade assenta de 1,06× para 1× — tudo pela placa de vídeo
    Item {
        id: conteudo
        anchors.fill: parent
        opacity: menuApps.aberto && !menuApps.levando ? 1 : 0
        Behavior on opacity { NumberAnimation { duration: 200; easing.type: Easing.OutCubic } }
        SequentialAnimation {
            id: saida
            PauseAnimation { duration: 200 }
            ScriptAction { script: { menuApps.visible = false; Plasmoid.doca_porCima(menuApps.doca, false); Plasmoid.aliviar() } }
        }

        Image {
            id: fundo
            anchors.fill: parent
            fillMode: Image.Stretch
            cache: true
            asynchronous: false
        }
        Rectangle {
            anchors.fill: parent
            color: menuApps.esc ? Qt.rgba(6 / 255, 8 / 255, 14 / 255, 0.4) : Qt.rgba(20 / 255, 24 / 255, 44 / 255, 0.34)
        }
        // clicar fora dos ícones fecha
        MouseArea {
            id: fundoArea
            anchors.fill: parent
            // arrastar para o lado troca de página (a grade acompanha o dedo/mouse e assenta na página)
            // (com o dedo, deslizar por cima de um ícone também troca; e um deslize nunca vale como clique: não fecha nem abre nada)
            property real x0: 0
            property real y0: 0
            property bool mexeu: false
            property bool arrastando: false
            function comeca(x, y) { x0 = x; y0 = y; arrastando = false; mexeu = false }
            function anda(x, y) {
                if (Math.abs(x - x0) + Math.abs(y - y0) > 14) mexeu = true
                if (!arrastando && Math.abs(x - x0) > 12 && menuApps.paginas > 1) arrastando = true
                if (arrastando) trilho.arrasto = x - x0
            }
            onPressed: (m) => comeca(m.x, m.y)
            onPositionChanged: (m) => anda(m.x, m.y)
            onReleased: (m) => larga(m.x)
            onCanceled: larga(x0)
            function larga(x) {
                if (!arrastando) return
                arrastando = false
                const dx = x - x0
                if (dx < -paginasArea.width * 0.12) menuApps.pagina = Math.min(menuApps.paginas - 1, menuApps.pagina + 1)
                else if (dx > paginasArea.width * 0.12) menuApps.pagina = Math.max(0, menuApps.pagina - 1)
                trilho.arrasto = 0
            }
            onClicked: if (!mexeu && Date.now() - menuApps.abriuEm > 450) menuApps.fechar()
            onWheel: (w) => {
                if (Math.abs(w.angleDelta.y) + Math.abs(w.angleDelta.x) < 60) return
                const d = (w.angleDelta.y || -w.angleDelta.x) < 0 ? 1 : -1
                menuApps.pagina = Math.max(0, Math.min(menuApps.paginas - 1, menuApps.pagina + d))
            }
        }

        // busca: 280 × 32, raio 16, fundo branco .16, contorno .5 px branco .35, texto 13 px
        Rectangle {
            id: caixaBusca
            x: Math.round((parent.width - width) / 2)
            y: 38
            width: 280; height: 32; radius: 16
            color: Qt.rgba(1, 1, 1, 0.16)
            border.width: 1; border.color: Qt.rgba(1, 1, 1, 0.175)
            Item {
                x: 12; width: 14; height: 14
                anchors.verticalCenter: parent.verticalCenter
                Canvas {
                    anchors.fill: parent
                    onPaint: {
                        const c = getContext("2d"); const k = 14 / 24
                        c.reset(); c.scale(k, k); c.strokeStyle = "rgba(255,255,255,0.75)"; c.lineCap = "round"
                        c.lineWidth = 2; c.beginPath(); c.arc(10.5, 10.5, 6.5, 0, 2 * Math.PI); c.stroke()
                        c.lineWidth = 2.2; c.beginPath(); c.moveTo(15.5, 15.5); c.lineTo(20.5, 20.5); c.stroke()
                    }
                }
            }
            TextInput { activeFocusOnTab: true
                id: busca
                x: 34; width: parent.width - 46
                anchors.verticalCenter: parent.verticalCenter
                color: "white"
                selectionColor: Qt.rgba(1, 1, 1, 0.3)
                font.family: "Inter"; font.pixelSize: 13
                clip: true
                onTextChanged: { menuApps.pagina = 0; menuApps.selecionado = text ? 0 : -1 }
                Text {
                    visible: !busca.text
                    text: "Buscar apps"
                    color: Qt.rgba(1, 1, 1, 0.75)
                    font: busca.font
                }
                Keys.onEscapePressed: busca.text ? busca.text = "" : menuApps.fechar()
                Keys.onReturnPressed: menuApps.entrar()
                Keys.onEnterPressed: menuApps.entrar()
                Keys.onPressed: (e) => {
                    e.accepted = false
                    const n = menuApps.ordenados.length
                    let s = menuApps.selecionado
                    if (menuApps.encerrar.length) {
                        if (e.key === Qt.Key_Down || e.key === Qt.Key_Tab) menuApps.naSessao = (menuApps.naSessao + 1) % 5
                        else if (e.key === Qt.Key_Up || e.key === Qt.Key_Backtab) menuApps.naSessao = (menuApps.naSessao + 4) % 5
                        else return
                        e.accepted = true; return
                    }
                    if (e.key === Qt.Key_Right && (!busca.text || busca.cursorPosition === busca.text.length)) s = Math.min(n - 1, s + 1)
                    else if (e.key === Qt.Key_Left && (!busca.text || busca.cursorPosition === 0)) s = Math.max(0, s - 1)
                    else if (e.key === Qt.Key_Down) s = Math.min(n - 1, s < 0 ? 0 : s + menuApps.colunas)
                    else if (e.key === Qt.Key_Up) s = Math.max(0, s - menuApps.colunas)
                    else if (e.key === Qt.Key_PageDown) { menuApps.pagina = Math.min(menuApps.paginas - 1, menuApps.pagina + 1); e.accepted = true; return }
                    else if (e.key === Qt.Key_PageUp) { menuApps.pagina = Math.max(0, menuApps.pagina - 1); e.accepted = true; return }
                    else return
                    e.accepted = true
                    menuApps.selecionado = s
                    menuApps.pagina = menuApps.paginaDe(Math.max(0, s))
                }
            }
        }

        // ── páginas ──
        Item {
            id: paginasArea
            x: 0; y: menuApps.topoGrade
            width: parent.width; height: menuApps.linhas * 162
            scale: menuApps.aberto ? 1 : 1.06
            Behavior on scale { NumberAnimation { duration: 200; easing.type: Easing.OutCubic } }

            Row {
                id: trilho
                property real arrasto: 0
                x: -menuApps.pagina * paginasArea.width + arrasto
                Behavior on x { enabled: !fundoArea.arrastando; NumberAnimation { duration: 250; easing.type: Easing.OutCubic } }
                Repeater {
                    model: menuApps.paginas
                    delegate: Item {
                        id: pag
                        required property int index
                        width: paginasArea.width; height: paginasArea.height
                        readonly property var faixa: menuApps.inicios[index] || [0, 0]
                        readonly property var itens: menuApps.ordenados.slice(faixa[0], faixa[1])
                        readonly property int x0: Math.round((width - menuApps.colunas * 150) / 2)

                        // ícones (sombra do desenho: drop-shadow 0 8px 14px rgba(0,0,0,.28)), numa camada só
                        Item {
                            anchors.fill: parent
                            layer.enabled: menuApps.visible
                            layer.effect: MultiEffect { shadowEnabled: true; shadowColor: Qt.rgba(0, 0, 0, 0.28); shadowVerticalOffset: 8; blurMax: 28; shadowBlur: 1.0 }
                            Repeater {
                                model: pag.itens
                                delegate: Image {
                                    required property var modelData
                                    required property int index
                                    x: pag.x0 + (index % menuApps.colunas) * 150 + 27
                                    y: Math.floor(index / menuApps.colunas) * 162
                                    width: 96; height: 96
                                    source: "image://athena-app/" + modelData.id + "#" + menuApps.versaoClassico + menuApps.dia
                                    sourceSize: Qt.size(96 * Screen.devicePixelRatio, 96 * Screen.devicePixelRatio)
                                    smooth: true
                                }
                            }
                        }
                        // nomes (13 px, peso 500, branco; sombra 0 1px 3px rgba(0,0,0,.45))
                        Item {
                            anchors.fill: parent
                            layer.enabled: menuApps.visible
                            layer.effect: MultiEffect { shadowEnabled: true; shadowColor: Qt.rgba(0, 0, 0, 0.45); shadowVerticalOffset: 1; blurMax: 6; shadowBlur: 1.0 }
                            Repeater {
                                model: pag.itens
                                delegate: Text {
                                    required property var modelData
                                    required property int index
                                    x: pag.x0 + (index % menuApps.colunas) * 150
                                    y: Math.floor(index / menuApps.colunas) * 162 + 96 + 10
                                    width: 150
                                    horizontalAlignment: Text.AlignHCenter
                                    elide: Text.ElideRight
                                    text: modelData.nome
                                    color: "white"
                                    font.family: "Inter"; font.pixelSize: 13; font.weight: 500
                                    // ponto azul: programa baixado recém-instalado, ainda não aberto (desenho "Uso de verdade", prancha 7)
                                    Rectangle {
                                        visible: menuApps.versaoNovos >= 0 && Plasmoid.programaNovo(modelData.id)
                                        width: 7; height: 7; radius: 4; color: "#0A84FF"
                                        x: (parent.width - parent.contentWidth) / 2 - 12
                                        anchors.verticalCenter: parent.verticalCenter
                                    }
                                }
                            }
                        }
                        // clique, mouse por cima e seleção do teclado
                        Repeater {
                            model: pag.itens
                            delegate: MouseArea {
                                id: celula
                                required property var modelData
                                required property int index
                                readonly property int global: pag.faixa[0] + index
                                x: pag.x0 + (index % menuApps.colunas) * 150 + 15
                                y: Math.floor(index / menuApps.colunas) * 162 - 8
                                width: 120; height: 140
                                hoverEnabled: true
                                acceptedButtons: Qt.LeftButton | Qt.RightButton
                                // arrastar o app: para a doca (fica fixado) ou para a área de trabalho (atalho)
                                property bool dedo: false
                                function la(m) { return mapToItem(fundoArea, m.x, m.y) }
                                drag.target: dedo ? null : carga
                                drag.threshold: 10
                                onPositionChanged: (m) => { if (pressed && dedo) { const p = la(m); fundoArea.anda(p.x, p.y) } }
                                onPressed: (m) => { dedo = m.source !== Qt.MouseEventNotSynthesized; const p = la(m); fundoArea.comeca(p.x, p.y); if (m.button === Qt.LeftButton) carga.Drag.mimeData = { "text/uri-list": Plasmoid.enderecoDoApp(modelData.id) + "\r\n" } }
                                onReleased: (m) => { carga.x = 0; carga.y = 0; if (dedo) fundoArea.larga(la(m).x) }
                                onCanceled: { carga.x = 0; carga.y = 0; if (dedo) fundoArea.larga(fundoArea.x0) }
                                Item {
                                    id: carga
                                    width: 1; height: 1
                                    Drag.active: celula.drag.active
                                    Drag.dragType: Drag.Automatic
                                    Drag.supportedActions: Qt.CopyAction | Qt.LinkAction
                                    Drag.proposedAction: Qt.CopyAction
                                    Drag.imageSource: "image://athena-app/" + celula.modelData.id
                                    Drag.imageSourceSize: Qt.size(64, 64)
                                    Drag.hotSpot: Qt.point(32, 32)
                                    Drag.onDragStarted: { menuApps.levando = true; Plasmoid.deixarPassar(menuApps, true) }
                                    Drag.onDragFinished: { menuApps.fechar(); fimDaCarga.restart() }
                                }
                                onClicked: (m) => {
                                    if (m.button === Qt.RightButton) { const p = mapToItem(menuApp.parent, m.x, m.y); menuApp.abrirEm(modelData, p.x, p.y) }
                                    else if (!fundoArea.mexeu) menuApps.iniciar(modelData)
                                }
                                Rectangle {
                                    anchors.fill: parent
                                    radius: 22
                                    color: Qt.rgba(1, 1, 1, celula.pressed ? 0.22 : 0.14)
                                    visible: celula.pressed || menuApps.selecionado === celula.global
                                    z: -1
                                }
                            }
                        }
                    }
                }
            }
        }

        // pontos das páginas: 7 px, 9 px entre eles
        Row {
            x: Math.round((parent.width - width) / 2)
            y: menuApps.yPontos
            spacing: 9
            visible: menuApps.paginas > 1
            Repeater {
                model: menuApps.paginas
                delegate: Rectangle {
                    required property int index
                    width: 7; height: 7; radius: 3.5
                    color: index === menuApps.pagina ? "white" : Qt.rgba(1, 1, 1, 0.4)
                    MouseArea { anchors.fill: parent; anchors.margins: -6; onClicked: menuApps.pagina = parent.index }
                }
            }
        }

        Text {
            visible: busca.text && menuApps.ordenados.length === 0 && !menuApps.encerrar.length
            anchors.centerIn: parent
            text: "Nenhum app com esse nome"
            color: "white"
            font.family: "Inter"; font.pixelSize: 15; font.weight: 500
        }
        // desligar e companhia
        Rectangle {
            visible: menuApps.encerrar.length > 0
            anchors.horizontalCenter: parent.horizontalCenter; y: 96
            width: 300; height: 5 * 48 + 12; radius: 18
            color: Qt.rgba(1, 1, 1, .14); border { width: 1; color: Qt.rgba(1, 1, 1, .16) }
            Repeater {
                model: menuApps.encerrar
                delegate: Rectangle {
                    id: ss
                    required property var modelData
                    required property int index
                    readonly property bool sim: index === menuApps.naSessao
                    x: 6; y: 6 + index * 48; width: 288; height: 48; radius: 12
                    color: sim ? Qt.rgba(1, 1, 1, .26) : "transparent"
                    Rectangle {
                        x: 10; anchors.verticalCenter: parent.verticalCenter; width: 32; height: 32; radius: 16
                        color: ss.sim && ss.modelData.id === "desligar" ? "#D92D20" : Qt.rgba(1, 1, 1, .24)
                        Shape { anchors.centerIn: parent; width: 24; height: 24; scale: .72; preferredRendererType: Shape.CurveRenderer
                            ShapePath { fillColor: "transparent"; strokeColor: "white"; strokeWidth: 2.2; capStyle: ShapePath.RoundCap; joinStyle: ShapePath.RoundJoin; PathSvg { path: ss.modelData.traco } } }
                    }
                    Text { x: 54; anchors.verticalCenter: parent.verticalCenter; text: ss.modelData.nome; color: "white"; font { family: "Inter"; pixelSize: 15; weight: 600 } }
                    MouseArea { anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onEntered: menuApps.naSessao = ss.index; onClicked: menuApps.encerrarCom(ss.modelData) }
                    Accessible.role: Accessible.Button; Accessible.name: modelData.nome
                }
            }
        }
        // o menu só conhece apps: daqui a busca segue para arquivos, ajustes, contas e ações
        Rectangle {
            id: tudoMais
            visible: busca.text.trim() !== ""
            readonly property bool nada: menuApps.ordenados.length === 0
            anchors.horizontalCenter: parent.horizontalCenter
            y: nada && !menuApps.encerrar.length ? parent.height / 2 + 26 : menuApps.yPontos - 14
            width: Math.min(parent.width - 80, tMais.implicitWidth + 64); height: 36; radius: 18
            color: Qt.rgba(1, 1, 1, mMais.containsMouse ? .3 : nada ? .24 : .16); border { width: 1; color: Qt.rgba(1, 1, 1, .3) }
            Canvas {
                x: 16; anchors.verticalCenter: parent.verticalCenter; width: 14; height: 14
                onPaint: { const c = getContext("2d"), k = 14 / 24; c.reset(); c.scale(k, k); c.strokeStyle = "white"; c.lineCap = "round"; c.lineWidth = 2; c.beginPath(); c.arc(10.5, 10.5, 6.5, 0, 2 * Math.PI); c.stroke(); c.beginPath(); c.moveTo(15.5, 15.5); c.lineTo(20.5, 20.5); c.stroke() }
            }
            Text { id: tMais; x: 40; width: parent.width - 56; anchors.verticalCenter: parent.verticalCenter; elide: Text.ElideRight; text: "Buscar “" + busca.text.trim() + "” no computador inteiro"; color: "white"; font.family: "Inter"; font.pixelSize: 13; font.weight: 500 }
            MouseArea { id: mMais; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; Accessible.role: Accessible.Button; Accessible.name: tMais.text; onClicked: menuApps.tudo() }
        }
    }

    // botão direito num app (desenho "Uso de verdade", prancha 7): abrir, manter na doca e, para programas baixados,
    // mostrar no Arquivos e desinstalar. Mesmo vidro escuro do menu, cantos 12, itens de 30 px.
    Item {
        id: menuApp
        anchors.fill: parent
        visible: false
        z: 50
        property var app: null
        property string pasta: ""
        property bool confirmar: false
        function abrirEm(a, x, y) {
            confirmar = false; app = a; pasta = Plasmoid.pastaDoPrograma(a.id)
            caixaApp.x = Math.min(x, width - caixaApp.width - 12); caixaApp.y = Math.min(y, height - caixaApp.height - 12)
            visible = true
        }
        readonly property var itens: !app ? [] : confirmar ? [{ t: "Desinstalar o " + app.nome + "?", titulo: true },
                                                  { t: "Desinstalar", perigo: true, f: () => { Plasmoid.desinstalarApp(app.id) } }, { t: "Cancelar", f: () => {} }]
                                                  : [{ t: "Abrir", f: () => menuApps.iniciar(app) },
                                                  menuApps.naDoca(app.id) ? { t: "Remover da doca", f: () => menuApps.fixar(app.id, false) }
                                                                          : { t: "Manter na doca", f: () => menuApps.fixar(app.id, true) },
                                                  { t: "Pôr na área de trabalho", f: () => { Plasmoid.naAreaDeTrabalho(app.id); menuApps.fechar() } }]
            .concat(Plasmoid.registrado(app.id) ? [{ t: "Tirar dos apps", perigo: true, f: () => Plasmoid.tirarDosApps(app.id) }] : [])
            .concat(pasta ? [{ t: "Mostrar na pasta", f: () => { Plasmoid.mostrarNoArquivos(pasta); menuApps.fechar() } }] : [])
            .concat(Plasmoid.podeDesinstalar(app.id) ? [{ t: "Desinstalar…", perigo: true, fica: true, f: () => { menuApp.confirmar = true } }] : [])
        MouseArea { anchors.fill: parent; acceptedButtons: Qt.AllButtons; onClicked: menuApp.visible = false }
        Rectangle {
            id: caixaApp
            width: 220; height: colApp.height + 12; radius: 12
            color: Qt.rgba(40 / 255, 42 / 255, 50 / 255, 0.92)
            border { width: 1; color: Qt.rgba(1, 1, 1, 0.08) }
            Column {
                id: colApp
                x: 6; y: 6; width: parent.width - 12
                Repeater {
                    model: menuApp.itens
                    delegate: Rectangle {
                        required property var modelData
                        width: colApp.width; height: 30; radius: 7
                        color: mi.containsMouse && !modelData.titulo ? (modelData.perigo ? "#FF3B30" : "#3478F6") : "transparent"
                        Text { x: 10; anchors.verticalCenter: parent.verticalCenter; text: modelData.t; width: parent.width - 20; elide: Text.ElideRight; color: "white"; font.family: "Inter"; font.pixelSize: 14; font.weight: modelData.titulo ? 600 : 400 }
                        MouseArea { id: mi; anchors.fill: parent; hoverEnabled: true; enabled: !modelData.titulo; onClicked: { if (!modelData.fica) menuApp.visible = false; modelData.f() } }
                    }
                }
            }
        }
    }

}
