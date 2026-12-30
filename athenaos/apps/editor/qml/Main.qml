import QtQuick
import QtQuick.Window
import Qt.labs.platform as Plataforma

// 11. Editor de texto (desenho): sem lateral; as abas no alto, o texto no meio e as contas embaixo.
Moldura {
    id: jan
    readonly property var t: Editor.pagina
    readonly property var pg: paginas.count > Editor.atual ? paginas.itemAt(Editor.atual) : null
    readonly property int linhaAtual: { void (pg ? pg.edicao.length : 0); return pg && t ? t.linhaDe(pg.edicao.cursorPosition) : 1 }
    // "●" no título: a tela de desligar sabe que há o que guardar
    title: { const s = Editor.semGuardar, n = t ? t.nome : ""; return s.length ? "● " + (t && t.mudado ? [n].concat(s.filter((x) => x !== n)) : s).join(", ") + " — Editor" : (n ? n + " — " : "") + "Editor" }
    width: Math.min(1140, (Screen.width || 4000) - 80); height: Math.min(790, (Screen.height || 4000) - 172)
    minimumWidth: 560; minimumHeight: 360
    comLateral: false; alturaCabecalho: 0; alturaBotoes: 54; corConteudo: Tema.conteudo

    function pedido(p) { if (p[0] === "nova") Editor.nova(); else if (p[0] === "abrir") Editor.abrir(p.slice(1), true) }
    Connections { target: Unica; function onPediu(p) { jan.pedido(p); Unica.trazer(jan) } }
    Binding { target: Editor; property: "escuro"; value: Tema.escuro }
    Component.onCompleted: if (voltaram > 0) Qt.callLater(() => aviso.mostrar(voltaram === 1 ? "Trouxe de volta o que não tinha sido salvo" : "Trouxe de volta " + voltaram + " textos que não tinham sido salvos"))
    Connections { target: Editor; function onAviso(m) { aviso.mostrar(m) } function onAtualMudou() { Qt.callLater(jan.focar) } }
    function focar() { if (pg && !procurar.aberta) pg.focar(); abas.positionViewAtIndex(Editor.atual, ListView.Contain) }
    function escapou() { if (procurar.aberta) procurar.fechar() }

    // ─── guardar, fechar
    readonly property var tipos: [["Texto", ["*.txt"]], ["Markdown", ["*.md"]], ["Qualquer arquivo", ["*"]]]
    function caminhoDe(u) { return decodeURIComponent(String(u).replace(/^file:\/\//, "")) }
    function guardar(x, depois) { if (x.guardar()) { if (depois) depois(!x.mudado) } else guardarComo(x, depois) }
    function guardarComo(x, depois) {
        AbrirSalvar.salvar({ titulo: "Salvar", nome: x.nomeSugerido(), filtros: tipos, filtro: x.caminho === "" || /\.txt$/i.test(x.caminho) ? 0 : /\.md$/i.test(x.caminho) ? 1 : 2, em: x.caminho ? x.caminho.replace(/\/[^/]*$/, "") : "documentos" }, (u) => { x.guardar(caminhoDe(u)); if (depois) depois(!x.mudado) })
    }
    function abrirArquivo() { AbrirSalvar.abrir({ titulo: "Abrir", varios: true, filtros: [["Qualquer arquivo", ["*"]], ["Texto", ["*.txt", "*.md", "*.csv", "*.log"]]], em: t && t.caminho ? t.caminho.replace(/\/[^/]*$/, "") : "documentos" }, (l) => Editor.abrir(l.map((u) => caminhoDe(u)))) }
    function tirarAba(i) { Editor.fechar(i); if (Editor.quantas === 0) Editor.nova() }
    function fecharAba(i) { const x = Editor.a(i); if (!x) return; if (x.mudado) { Editor.atual = i; perguntar.abrir([x], () => tirarAba(i)) } else if (Editor.quantas === 1 && !x.caminho && !x.mudado) jan.close(); else tirarAba(i) }
    property bool podeFechar: false
    onClosing: (e) => {
        if (!e.accepted) return
        if (podeFechar) return
        const l = []; for (let i = 0; i < Editor.quantas; ++i) if (Editor.a(i).mudado) l.push(Editor.a(i))
        if (l.length) { e.accepted = false; perguntar.abrir(l, () => { podeFechar = true; Editor.sair(); jan.close() }) }
    }
    function imprimir() { const r = t.paraPdf(); folhaImp.pdf = r.caminho; folhaImp.paginas = r.paginas; folhaImp.abrir() }
    function exportar() { AbrirSalvar.salvar({ titulo: "Exportar em PDF", nome: t.nomeSugerido().replace(/\.[^.]*$/, "") + ".pdf", filtros: [["PDF", ["*.pdf"]]], em: "documentos" }, (u) => { t.paraPdf(caminhoDe(u)); aviso.mostrar("PDF salvo") }) }

    Plataforma.MenuBar {
        Plataforma.Menu { title: "Arquivo"
            Plataforma.MenuItem { text: "Novo"; shortcut: "Ctrl+N"; onTriggered: Editor.nova() }
            Plataforma.MenuItem { text: "Abrir…"; shortcut: "Ctrl+O"; onTriggered: jan.abrirArquivo() }
            Plataforma.MenuSeparator {}
            Plataforma.MenuItem { text: "Salvar"; shortcut: "Ctrl+S"; enabled: !!jan.t && !jan.t.soLeitura; onTriggered: jan.guardar(jan.t) }
            Plataforma.MenuItem { text: "Salvar como…"; shortcut: "Ctrl+Shift+S"; enabled: !!jan.t && !jan.t.soLeitura; onTriggered: jan.guardarComo(jan.t) }
            Plataforma.MenuSeparator {}
            Plataforma.MenuItem { text: "Exportar em PDF…"; onTriggered: jan.exportar() }
            Plataforma.MenuItem { text: "Imprimir…"; shortcut: "Ctrl+P"; onTriggered: jan.imprimir() }
            Plataforma.MenuSeparator {}
            Plataforma.MenuItem { text: "Mostrar na pasta"; enabled: !!jan.t && jan.t.caminho !== ""; onTriggered: Editor.mostrarNaPasta(jan.t.caminho) }
            Plataforma.MenuItem { text: "Fechar a aba"; shortcut: "Ctrl+W"; onTriggered: jan.fecharAba(Editor.atual) }
        }
        Plataforma.Menu { title: "Editar"
            Plataforma.MenuItem { text: "Desfazer\tCtrl+Z"; enabled: !!jan.pg && jan.pg.edicao.canUndo; onTriggered: jan.pg.edicao.undo() }
            Plataforma.MenuItem { text: "Refazer\tCtrl+Shift+Z"; enabled: !!jan.pg && jan.pg.edicao.canRedo; onTriggered: jan.pg.edicao.redo() }
            Plataforma.MenuSeparator {}
            Plataforma.MenuItem { text: "Recortar\tCtrl+X"; onTriggered: jan.pg.edicao.cut() }
            Plataforma.MenuItem { text: "Copiar\tCtrl+C"; onTriggered: jan.pg.edicao.copy() }
            Plataforma.MenuItem { text: "Colar\tCtrl+V"; onTriggered: jan.pg.edicao.paste() }
            Plataforma.MenuItem { text: "Selecionar tudo\tCtrl+A"; onTriggered: jan.pg.edicao.selectAll() }
            Plataforma.MenuSeparator {}
            Plataforma.MenuItem { text: "Buscar…"; shortcut: "Ctrl+F"; onTriggered: jan.abrirBusca(false) }
            Plataforma.MenuItem { text: "Buscar e trocar…"; shortcut: "Ctrl+H"; onTriggered: jan.abrirBusca(true) }
            Plataforma.MenuItem { text: "Ir para a linha…"; shortcut: "Ctrl+L"; onTriggered: irLinha.abrir() }
        }
        Plataforma.Menu { title: "Ver"
            Plataforma.MenuItem { text: "Letra maior"; shortcut: "Ctrl++"; onTriggered: Editor.tamanho += 1 }
            Plataforma.MenuItem { text: "Letra menor"; shortcut: "Ctrl+-"; onTriggered: Editor.tamanho -= 1 }
            Plataforma.MenuItem { text: "Tamanho normal"; shortcut: "Ctrl+0"; onTriggered: Editor.tamanho = 18 }
            Plataforma.MenuSeparator {}
            Plataforma.MenuItem { text: "Sublinhar palavras erradas"; checkable: true; checked: Editor.corretor; onTriggered: Editor.corretor = !Editor.corretor }
            Plataforma.MenuItem { text: "Números das linhas"; checkable: true; checked: Editor.numeros; onTriggered: Editor.numeros = !Editor.numeros }
            Plataforma.MenuItem { text: "Dobrar linhas compridas"; checkable: true; checked: Editor.quebrar; onTriggered: Editor.quebrar = !Editor.quebrar }
        }
        Plataforma.Menu { title: "Janela"
            Plataforma.MenuItem { text: "Minimizar"; shortcut: "Ctrl+M"; onTriggered: jan.showMinimized() }
            Plataforma.MenuItem { text: jan.maximizada ? "Restaurar" : "Ampliar"; onTriggered: jan.maximizada ? jan.showNormal() : jan.showMaximized() }
            Plataforma.MenuItem { text: "Fechar"; shortcut: "Ctrl+Q"; onTriggered: jan.close() }
        }
    }
    Shortcut { sequence: "Ctrl+T"; onActivated: Editor.nova() }
    Shortcut { sequences: ["Ctrl+Tab", "Ctrl+PgDown"]; onActivated: Editor.atual = (Editor.atual + 1) % Editor.quantas }
    Shortcut { sequences: ["Ctrl+Shift+Tab", "Ctrl+PgUp"]; onActivated: Editor.atual = (Editor.atual + Editor.quantas - 1) % Editor.quantas }
    Shortcut { sequence: "F3"; enabled: !!jan.pg; onActivated: if (procurar.aberta) jan.pg.achar(false, false); else jan.abrirBusca(false) }
    Shortcut { sequence: "Shift+F3"; enabled: procurar.aberta; onActivated: jan.pg.achar(true, false) }
    Shortcut { sequence: "Escape"; enabled: procurar.aberta && !letras.aberto; onActivated: procurar.fechar() }
    Shortcut { sequence: "Ctrl+="; onActivated: Editor.tamanho += 1 }
    function abrirBusca(comTroca) { const s = pg ? pg.edicao.selectedText : ""; procurar.abrir(comTroca, s && s.length < 80 && !/\u2029/.test(s) ? s : "") }

    // ─── alto: abas e botões
    Rectangle {
        id: alto
        width: parent.width; height: 54; topLeftRadius: jan.raio; topRightRadius: jan.raio; color: Tema.escuro ? "#17181E" : "#F1F2F6"; z: 3
        Arrasta { janela: jan; anchors.fill: parent }
        ListView {
            id: abas
            x: 12; y: 10; height: 38; width: Math.min(contentWidth, parent.width - 12 - 32 - 4 - 250); orientation: ListView.Horizontal; spacing: 4; clip: contentWidth > width; interactive: false; model: Editor.abas; currentIndex: Editor.atual
            move: Transition { NumberAnimation { property: "x"; duration: Tema.duracao; easing.type: Easing.OutCubic } }
            moveDisplaced: Transition { NumberAnimation { property: "x"; duration: Tema.duracao; easing.type: Easing.OutCubic } }
            WheelHandler { acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad; onWheel: (e) => { const d = e.angleDelta.y || e.angleDelta.x; abas.contentX = Math.max(0, Math.min(Math.max(0, abas.contentWidth - abas.width), abas.contentX - d * .6)) } }
            delegate: Aba {
                required property var pagina
                required property int index
                texto: pagina; atual: index === Editor.atual; lugar: index
                limite: Math.max(120, Math.min(240, (alto.width - 298) / Math.max(1, Editor.quantas) - 4))
                onEscolheu: { Editor.atual = index; jan.focar() } onFechar: jan.fecharAba(index); onMudar: (p) => Editor.mover(index, p)
                onMenu: { const eu = this, i = index, c = pagina.caminho, op = ["Fechar"], fz = [() => jan.fecharAba(i)]
                    if (Editor.quantas > 1) { op.push("Fechar as outras"); fz.push(() => jan.fecharOutras(i)) }
                    if (c) { op.push("-", "Mostrar na pasta", "Copiar o endereço"); fz.push(null, () => Editor.mostrarNaPasta(c), () => { Editor.copiar(c); aviso.mostrar("Endereço copiado") }) }
                    Tema.pedirMenu(eu, op, -1, (k) => fz[k]()) }
            }
        }
        BotaoTraco { x: abas.x + abas.width + 4; y: 12; traco: "mais"; tamanho: 15; cor: Tema.tx62; dica: "Nova aba"; onClicado: Editor.nova() }
        Row {
            anchors { right: parent.right; rightMargin: 89 } y: 12; spacing: 4
            BotaoTraco { traco: "desfaz"; dica: "Desfazer"; ativo: !!jan.pg && jan.pg.edicao.canUndo; onClicado: { jan.pg.edicao.undo(); jan.pg.focar() } }
            BotaoTraco { traco: "refaz"; dica: "Refazer"; ativo: !!jan.pg && jan.pg.edicao.canRedo; onClicado: { jan.pg.edicao.redo(); jan.pg.focar() } }
            BotaoTraco { traco: "busca"; dica: "Buscar no texto"; ligado: procurar.aberta; onClicado: procurar.aberta ? procurar.fechar() : jan.abrirBusca(false) }
            BotaoTraco { traco: "letra"; dica: "Letra e tamanho"; ligado: letras.aberto; onClicado: letras.aberto = !letras.aberto }
        }
    }
    function fecharOutras(i) {
        const fica = Editor.a(i), sujas = []; for (let k = 0; k < Editor.quantas; ++k) if (Editor.a(k) !== fica && Editor.a(k).mudado) sujas.push(Editor.a(k))
        const fazer = () => { for (let k = Editor.quantas - 1; k >= 0; --k) if (Editor.a(k) !== fica) Editor.fechar(k) }
        if (sujas.length) perguntar.abrir(sujas, fazer); else fazer()
    }

    // ─── avisos no alto do texto: mudou por fora, só leitura
    Rectangle {
        id: tarja
        readonly property bool fora: !!jan.t && jan.t.mudouPorFora
        readonly property string leitura: jan.t ? jan.t.motivo : ""
        anchors.top: alto.bottom; width: parent.width; height: fora || leitura ? 42 : 0; visible: height > 0; clip: true; z: 2
        color: fora ? (Tema.escuro ? "#4A3A12" : "#FFF3D1") : Tema.escuro ? "#23252E" : "#F6F7FA"
        Texto { anchors { left: parent.left; leftMargin: 22; verticalCenter: parent.verticalCenter; right: botoesTarja.left; rightMargin: 12 } elide: Text.ElideRight; tamanho: 13; text: tarja.fora ? "Outro programa mudou este arquivo enquanto você escrevia" : tarja.leitura }
        Row { id: botoesTarja; visible: tarja.fora; anchors { right: parent.right; rightMargin: 16; verticalCenter: parent.verticalCenter } spacing: 8
            Acao { secundario: true; texto: "Ficar com o meu"; onClicado: jan.t.ficarComOMeu() }
            Acao { texto: "Usar o de fora"; onClicado: jan.t.recarregar() } }
    }

    // ─── o texto
    Item {
        id: meio
        anchors { left: parent.left; right: parent.right; top: tarja.bottom; bottom: pe.top }
        Repeater { id: paginas; model: Editor.abas
            delegate: PaginaTexto { required property var pagina; required property int index; anchors.fill: parent; texto: pagina; jan: janela2.eu; visible: index === Editor.atual; procurando: procurar.aberta; buscado: procurar.texto; onMenu: (p, letra) => jan.menuTexto(p, letra) } }
        QtObject { id: janela2; readonly property var eu: jan }

        // aba nova e vazia: os últimos arquivos
        Column {
            id: ultimos
            readonly property var lista: { void Editor.quantas; return Editor.recentes.filter((c) => Editor.existe(c)).slice(0, 6) }
            visible: !!jan.pg && !!jan.t && jan.t.caminho === "" && jan.pg.edicao.length === 0 && !jan.t.mudado && lista.length > 0 && meio.height > 330
            x: jan.pg ? jan.pg.lado - 10 : 0; width: Math.min(460, meio.width - 2 * x); anchors { bottom: parent.bottom; bottomMargin: 26 }
            Texto { leftPadding: 10; text: "Abertos há pouco"; tamanho: 12.5; cor: Tema.tx62; height: 28 }
            Repeater { model: ultimos.visible ? ultimos.lista : []
                delegate: Rectangle { id: rec; required property string modelData; width: ultimos.width; height: 34; radius: 9; color: mr.containsMouse ? Tema.seg : "transparent"
                    Traco { id: ic; x: 11; anchors.verticalCenter: parent.verticalCenter; nome: "doc"; cor: Tema.tx62 }
                    Texto { id: rn; anchors { left: ic.right; leftMargin: 11; verticalCenter: parent.verticalCenter } text: rec.modelData.split("/").pop(); tamanho: 13.5; width: Math.min(implicitWidth, parent.width * .6); elide: Text.ElideRight }
                    Texto { anchors { left: rn.right; leftMargin: 10; right: parent.right; rightMargin: 10; verticalCenter: parent.verticalCenter } text: { const p = rec.modelData.split("/"); return p.length > 2 ? p[p.length - 2] : "" } tamanho: 12.5; cor: Tema.tx3; elide: Text.ElideRight }
                    Toque { id: mr; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: Editor.abrir([rec.modelData]) } } }
            Rectangle { width: ultimos.width; height: 34; radius: 9; color: ma2.containsMouse ? Tema.seg : "transparent"; Traco { x: 11; anchors.verticalCenter: parent.verticalCenter; nome: "pasta"; cor: Tema.tx62 } Texto { x: 40; anchors.verticalCenter: parent.verticalCenter; text: "Abrir outro arquivo"; tamanho: 13.5 } Toque { id: ma2; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: jan.abrirArquivo() } }
        }
        BarraProcurar { id: procurar; anchors { right: parent.right; rightMargin: 16 } pg: jan.pg; onFechou: if (jan.pg) { jan.pg.marcado = -1; jan.pg.focar() } onTrocou: (n) => aviso.mostrar(n === 1 ? "1 palavra trocada" : n + " palavras trocadas", "Desfazer") }
    }
    DropArea { anchors.fill: parent; keys: ["text/uri-list"]; onDropped: (d) => { if (d.hasUrls) { Editor.abrir(d.urls.map((u) => caminhoDe(u))); d.accept() } } }
    function menuTexto(p, letra) {
        const e = pg.edicao, w = t.palavraEm(letra), sel = e.selectionStart !== e.selectionEnd, op = [], fz = [], por = (n, f) => { op.push(n); fz.push(f) }
        if (w.errada && !t.soLeitura) { for (const s of w.sugestoes) por(s, () => t.trocarPalavra(w.de, w.ate, s)); if (!w.sugestoes.length) por("Sem sugestões", () => {}); por("-", null); por("Aprender “" + w.palavra + "”", () => t.ignorar(w.palavra)); por("-", null) }
        if (sel && !t.soLeitura) por("Recortar", () => e.cut()); if (sel) por("Copiar", () => e.copy()); if (e.canPaste) por("Colar", () => e.paste())
        por("Selecionar tudo", () => e.selectAll()); if (sel) { por("-", null); por("Buscar no texto", () => jan.abrirBusca(false)); por("Trocar no texto", () => jan.abrirBusca(true)) }
        ponto.x = p.x; ponto.y = p.y; Tema.pedirMenu(ponto, op, -1, (i) => fz[i]())
    }
    Item { id: ponto; width: 1; height: 1 }

    // ─── embaixo
    Item {
        id: pe
        anchors { left: parent.left; right: parent.right; bottom: parent.bottom } height: 38
        Rectangle { width: parent.width; height: 1; color: Tema.escuro ? Qt.rgba(1, 1, 1, .07) : Qt.rgba(28 / 255, 31 / 255, 38 / 255, .07) }
        Texto { anchors { left: parent.left; leftMargin: 22; verticalCenter: parent.verticalCenter } text: jan.t ? jan.t.resumo : ""; tamanho: 12.5; cor: Tema.tx62 }
        Row { anchors { right: parent.right; rightMargin: 22; verticalCenter: parent.verticalCenter } spacing: 20
            Texto { visible: text !== ""; text: { if (!jan.t || !jan.pg) return ""; const s = jan.t.procurar, n = jan.t.achados, c = s.length > 24 ? s.slice(0, 23) + "…" : s; return !s || (n < 2 && !procurar.aberta) ? "" : "“" + c + "”" + (n === 0 ? " não aparece" : n === 1 ? " aparece 1 vez" : " aparece " + Formato.milhar(n) + " vezes") } tamanho: 12.5; cor: Tema.tx62 }
            Texto { visible: text !== ""; text: { if (!jan.pg) return ""; const n = Math.abs(jan.pg.edicao.selectionEnd - jan.pg.edicao.selectionStart); return n > 0 && !(jan.t && jan.t.procurar) ? Formato.milhar(n) + (n === 1 ? " letra escolhida" : " letras escolhidas") : "" } tamanho: 12.5; cor: Tema.tx62 }
            Texto { visible: text !== ""; text: jan.t ? jan.t.formato : ""; tamanho: 12.5; cor: Tema.tx62 }
            Texto { text: "Linha " + Formato.milhar(jan.linhaAtual) + (jan.t && jan.t.codigo && jan.pg ? ", coluna " + jan.t.colunaDe(jan.pg.edicao.cursorPosition) : ""); tamanho: 12.5; cor: ml.containsMouse ? Tema.tx : Tema.tx62; Toque { id: ml; anchors { fill: parent; margins: -8 } hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: irLinha.abrir() } }
        }
    }

    // ─── por cima
    sobre: [
        LetraTamanho { id: letras; codigo: !!jan.t && jan.t.codigo; onAbertoChanged: if (!aberto && jan.pg) jan.pg.focar() },
        Folha {
            id: perguntar
            property var lista: []; property var depois: null
            largura: 400
            function abrir(l, f) { lista = l; depois = f; aberta = true; forceActiveFocus() }
            function seguir() { const falta = lista.filter((x) => x.mudado); if (!falta.length) { aberta = false; depois(); return } jan.guardar(falta[0], (ok) => { if (ok) Qt.callLater(perguntar.seguir); else perguntar.aberta = false }) }
            onFora: aberta = false; Keys.onEscapePressed: aberta = false;
            Texto { width: parent.width; wrapMode: Text.WordWrap; alturaLinha: 22; tamanho: 16; peso: 700; text: perguntar.lista.length === 1 ? "Salvar as mudanças em “" + perguntar.lista[0].nome + "”?" : "Salvar as mudanças em " + perguntar.lista.length + " textos?" }
            Texto { width: parent.width; wrapMode: Text.WordWrap; tamanho: 13; alturaLinha: 19; cor: Tema.tx62; text: perguntar.lista.length > 1 ? perguntar.lista.map((x) => x.nome).join(", ") : "Se não salvar, o que você escreveu se perde" }
            Item { width: 1; height: 2 }
            Item { width: parent.width; height: 30
                Acao { implicitHeight: 30; width: implicitWidth; height: 30; secundario: true; texto: "Não salvar"; onClicado: { perguntar.aberta = false; perguntar.depois() } }
                Row { anchors.right: parent.right; spacing: 8; Acao { implicitHeight: 30; secundario: true; texto: "Cancelar"; onClicado: perguntar.aberta = false } Acao { implicitHeight: 30; texto: perguntar.lista.length > 1 ? "Salvar todos" : "Salvar"; onClicado: perguntar.seguir() } } }
        },
        Folha {
            id: protegido; largura: 380; onFora: aberta = false; Keys.onEscapePressed: aberta = false
            Texto { text: "Este arquivo é protegido"; tamanho: 16; peso: 700 }
            Texto { width: parent.width; wrapMode: Text.WordWrap; tamanho: 13; alturaLinha: 19; cor: Tema.tx62; text: jan.t ? "“" + jan.t.nome + "” é do sistema. Para salvar, a Athena pede a sua senha" : "" }
            Row { anchors.right: parent.right; spacing: 8; Acao { implicitHeight: 30; secundario: true; texto: "Cancelar"; onClicado: protegido.aberta = false } Acao { implicitHeight: 30; texto: "Continuar"; onClicado: { protegido.aberta = false; jan.t.guardarComSenha() } } }
        },
        Folha {
            id: irLinha; largura: 300; onFora: aberta = false; Keys.onEscapePressed: aberta = false
            function abrir() { qualLinha.texto = ""; aberta = true; qualLinha.focar() }
            function ir() { const n = parseInt(qualLinha.texto); aberta = false; if (n > 0) jan.pg.linhaPara(n); else jan.pg.focar() }
            Texto { text: "Ir para a linha"; tamanho: 16; peso: 700 }
            Campo { id: qualLinha; width: parent.width; dica: "1 a " + (jan.t ? jan.t.linhas : 1); onConfirmado: irLinha.ir() }
            Row { anchors.right: parent.right; spacing: 8; Acao { implicitHeight: 30; secundario: true; texto: "Cancelar"; onClicado: irLinha.aberta = false } Acao { implicitHeight: 30; texto: "Ir"; onClicado: irLinha.ir() } }
        },
        FolhaImprimir { id: folhaImp; property string pdf; motor: Impressora; onPronto: (o) => Impressora.mandar(pdf, o, jan.t.nome) },
        AvisoBaixo { id: aviso; anchors.bottomMargin: 56; onApertou: jan.pg.edicao.undo() }
    ]
    Connections { target: Impressora; function onFoi(ok, m) { aviso.mostrar(m) } }
    Connections { target: jan.t; function onAviso(m) { if (m === "senha") protegido.aberta = true; else aviso.mostrar(m) } }
}
