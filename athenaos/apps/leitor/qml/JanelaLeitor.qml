import QtQuick
import QtQuick.Window
import Qt.labs.platform as Plataforma

// 12. Leitor de PDF (desenho): as páginas ao lado, a página no meio e a barra de marcar embaixo
Moldura {
    id: jan
    property var doc
    readonly property bool aberto: doc.estado === "aberto"
    property bool verLado: true
    property bool verSumario: false
    title: (doc.mudado ? "● " : "") + (doc.nome && aberto ? doc.nome + " — " : "") + "Leitor"
    width: Math.min(1360, (Screen.width || 4000) - 80); height: Math.min(832, (Screen.height || 4000) - 172)
    minimumWidth: 640; minimumHeight: 420
    comLateral: aberto && verLado && width > 700; larguraLateral: 178; alturaCabecalho: 0; alturaBotoes: 56
    corConteudo: aberto ? (Tema.escuro ? "#131419" : "#E7E9EE") : Tema.conteudo
    function avisar(t) { aviso.mostrar(t) }
    function caminhoDe(u) { return decodeURIComponent(String(u).replace(/^file:\/\//, "")) }

    Connections { target: Leitor; function onTrazer(d) { if (d === jan.doc) Unica.trazer(jan) } function onAviso(t) { if (jan.active) aviso.mostrar(t) } }
    Connections { target: Impressora; function onFoi(ok, m) { if (jan.active) aviso.mostrar(m) } }
    Connections { target: jan.doc; function onAbriu() { jan.voltar() } function onAviso(t) { if (t === "sem-permissao") { aviso.mostrar("Não dá para mudar este arquivo. Salve uma cópia"); jan.salvarComo(jan.depois) } else aviso.mostrar(t) } }
    // onde parou da outra vez
    property string lido: ""
    function voltar() { if (!aberto || lido === doc.caminho) return; lido = doc.caminho; const l = Leitor.lembrado(doc.caminho); if (l.giro) doc.girar(l.giro); Qt.callLater(() => { if (l.modo === "livre" && l.zoom) vista.porZoom(l.zoom); else if (l.modo === "inteira") vista.usarModo("inteira"); if (l.pagina !== undefined && l.pagina < doc.paginas) vista.irPara(l.pagina, l.y || 0); lembra.pronto = true; lembra.restart(); vista.forceActiveFocus() }) }
    Component.onCompleted: voltar()
    Timer { id: lembra; property bool pronto: false; interval: 900; onTriggered: jan.lembrar() }
    function lembrar() { if (aberto && lembra.pronto && vista.nPag) { const p = vista.pagEm(vista.rolo.contentY + 40); Leitor.lembrar(doc.caminho, { pagina: p, y: Math.max(0, (vista.rolo.contentY + 30 - vista.topo(p)) / (vista.alt[p] * vista.esc)), zoom: vista.zoom, modo: vista.modo, giro: doc.giro, paginas: doc.paginas }) } }

    // ─── salvar e fechar
    property var depois: null
    function salvar(f) { vista.largarSolto(); depois = f || null; if (doc.salvar()) { depois = null; if (f) f(); else aviso.mostrar("Salvo") } }
    function salvarComo(f) { vista.largarSolto(); AbrirSalvar.salvar({ titulo: "Salvar uma cópia", nome: doc.nome, filtros: [["PDF", ["*.pdf"]]], em: doc.caminho.replace(/\/[^/]*$/, "") }, (u) => { depois = null; if (doc.salvar(caminhoDe(u))) { lido = doc.caminho; Leitor.lembrar(doc.caminho, { quando: 1 }); if (f) f(); else aviso.mostrar("Salvo") } }) }
    function abrirArquivo() { AbrirSalvar.abrir({ titulo: "Abrir", varios: true, filtros: [["PDF", ["*.pdf", "*.PDF"]]], em: doc.caminho ? doc.caminho.replace(/\/[^/]*$/, "") : "documentos" }, (l) => Leitor.abrir(l.map((u) => caminhoDe(u)), doc)) }
    property bool podeFechar: false
    onClosing: (e) => { if (!e.accepted) return; if (vista.temSolto) vista.largarSolto(); if (doc.mudado && !podeFechar) { e.accepted = false; perguntar.aberta = true; perguntar.forceActiveFocus(); return } lembrar(); const d = doc; Qt.callLater(() => Leitor.fechou(d)) }
    function sair() { podeFechar = true; jan.close() }
    function imprimir() { vista.largarSolto(); folhaImp.pdf = doc.paraImprimir(); folhaImp.abrir() }
    function compartilhar(de) {
        vista.largarSolto(); const c = doc.caminho, op = ["Copiar o arquivo", "Enviar por e-mail"], fz = [() => { Leitor.copiarArquivo(c); aviso.mostrar("Arquivo copiado. Cole onde quiser") }, () => Leitor.enviarPorEmail(c)]
        if (Leitor.temCelular) { op.push("Enviar para o celular"); fz.push(() => Leitor.enviarAoCelular(c)) }
        op.push("-", "Imprimir…", "Salvar uma cópia…", "Mostrar na pasta"); fz.push(null, () => jan.imprimir(), () => jan.salvarComo(), () => Leitor.mostrarNaPasta(c))
        const faz = () => Tema.pedirMenu(de, op, -1, (i) => { if (i < 3 && doc.mudado && i !== op.indexOf("-")) jan.salvar(fz[i]); else fz[i]() }); faz()
    }

    Plataforma.MenuBar {
        Plataforma.Menu { title: "Arquivo"
            Plataforma.MenuItem { text: "Abrir…"; shortcut: "Ctrl+O"; onTriggered: jan.abrirArquivo() }
            Plataforma.MenuSeparator {}
            Plataforma.MenuItem { text: "Salvar"; shortcut: "Ctrl+S"; enabled: jan.doc.mudado || vista.temSolto; onTriggered: jan.salvar() }
            Plataforma.MenuItem { text: "Salvar uma cópia…"; shortcut: "Ctrl+Shift+S"; enabled: jan.aberto; onTriggered: jan.salvarComo() }
            Plataforma.MenuSeparator {}
            Plataforma.MenuItem { text: "Imprimir…"; shortcut: "Ctrl+P"; enabled: jan.aberto; onTriggered: jan.imprimir() }
            Plataforma.MenuItem { text: "Mostrar na pasta"; enabled: jan.aberto; onTriggered: Leitor.mostrarNaPasta(jan.doc.caminho) }
        }
        Plataforma.Menu { title: "Editar"
            Plataforma.MenuItem { text: "Desfazer"; shortcut: "Ctrl+Z"; enabled: jan.doc.podeDesfazer && !vista.temSolto; onTriggered: jan.doc.desfazer() }
            Plataforma.MenuItem { text: "Refazer"; shortcut: "Ctrl+Shift+Z"; enabled: jan.doc.podeRefazer && !vista.temSolto; onTriggered: jan.doc.refazer() }
            Plataforma.MenuSeparator {}
            Plataforma.MenuItem { text: "Copiar"; enabled: jan.doc.temSelecao; onTriggered: jan.doc.copiar() }
            Plataforma.MenuItem { text: "Selecionar tudo"; shortcut: "Ctrl+A"; enabled: jan.aberto; onTriggered: jan.doc.tudo() }
            Plataforma.MenuSeparator {}
            Plataforma.MenuItem { text: "Buscar…"; shortcut: "Ctrl+F"; enabled: jan.aberto; onTriggered: busca.focar() }
        }
        Plataforma.Menu { title: "Ver"
            Plataforma.MenuItem { text: "Ampliar"; shortcut: "Ctrl++"; enabled: jan.aberto; onTriggered: vista.passo(1) }
            Plataforma.MenuItem { text: "Reduzir"; shortcut: "Ctrl+-"; enabled: jan.aberto; onTriggered: vista.passo(-1) }
            Plataforma.MenuItem { text: "Largura da janela"; shortcut: "Ctrl+0"; enabled: jan.aberto; onTriggered: vista.usarModo("largura") }
            Plataforma.MenuItem { text: "Página inteira"; shortcut: "Ctrl+9"; enabled: jan.aberto; onTriggered: vista.usarModo("inteira") }
            Plataforma.MenuSeparator {}
            Plataforma.MenuItem { text: "Girar a página"; shortcut: "Ctrl+R"; enabled: jan.aberto; onTriggered: jan.doc.girar() }
            Plataforma.MenuItem { text: "Páginas ao lado"; checkable: true; checked: jan.verLado; shortcut: "F7"; enabled: jan.aberto; onTriggered: jan.verLado = !jan.verLado }
            Plataforma.MenuItem { text: "Ir para a página…"; shortcut: "Ctrl+G"; enabled: jan.aberto; onTriggered: irPag.abrir() }
            Plataforma.MenuItem { text: "Apresentar em tela cheia"; shortcut: "F5"; enabled: jan.aberto; onTriggered: apresenta.abrir() }
        }
        Plataforma.Menu { title: "Janela"
            Plataforma.MenuItem { text: "Minimizar"; shortcut: "Ctrl+M"; onTriggered: jan.showMinimized() }
            Plataforma.MenuItem { text: jan.maximizada ? "Restaurar" : "Ampliar"; onTriggered: jan.maximizada ? jan.showNormal() : jan.showMaximized() }
            Plataforma.MenuItem { text: "Fechar"; shortcut: StandardKey.Close; onTriggered: jan.close() }
        }
    }
    Shortcut { sequence: "Ctrl+C"; enabled: jan.doc.temSelecao && !vista.temSolto; onActivated: jan.doc.copiar() }
    Shortcut { sequence: "Ctrl+="; onActivated: vista.passo(1) }
    Shortcut { sequence: "F3"; enabled: jan.doc.achados > 0; onActivated: jan.achar(false) }
    Shortcut { sequence: "Shift+F3"; enabled: jan.doc.achados > 0; onActivated: jan.achar(true) }

    // ─── lateral: miniaturas ou sumário
    lateral: [
        Arrasta { janela: jan; width: parent.width; height: 18 },
        ListView {
            id: mini
            visible: !jan.verSumario; anchors { fill: parent; bottomMargin: pes.height } clip: true; boundsBehavior: Flickable.StopAtBounds; model: jan.aberto && jan.verLado ? vista.nPag : 0; spacing: 14; topMargin: 18; bottomMargin: 18; cacheBuffer: 200; currentIndex: vista.atual
            onHeightChanged: Qt.callLater(() => mini.positionViewAtIndex(mini.currentIndex, ListView.Contain))
            onCurrentIndexChanged: if (!moving) positionViewAtIndex(currentIndex, ListView.Contain)
            Rolagem { alvo: mini }
            delegate: Item {
                id: mi
                required property int index
                readonly property bool esta: index === vista.atual
                readonly property real aw: Math.min(112, 170 * vista.larg[index] / vista.alt[index])
                width: 178; height: caixa.height + 7 + 15
                Sombra { visible: !mi.esta; de: caixa; raio: 5; desce: 2; borrao: 6; forca: .1 }
                Rectangle { visible: mi.esta; anchors { fill: caixa; margins: -3 } radius: 8; color: Tema.destaque }
                Rectangle { id: caixa; anchors.horizontalCenter: parent.horizontalCenter; width: Math.round(mi.aw); height: Math.round(mi.aw * vista.alt[mi.index] / vista.larg[mi.index]); radius: 5; color: "#FFFFFF"
                    Image { id: im; anchors { fill: parent; margins: 1 } asynchronous: true; cache: false; retainWhileLoading: true; property int versao: jan.doc.rev(mi.index); source: "image://pdf/" + jan.doc.id + "/" + mi.index + "/" + versao + "/" + jan.doc.giro + "/" + Math.round(caixa.width * Math.max(1, Screen.devicePixelRatio)) }
                    Rectangle { visible: !mi.esta; anchors.fill: parent; radius: 5; color: "transparent"; border { width: 1; color: Qt.rgba(0, 0, 0, .12) } } }
                Connections { target: jan.doc; function onPaginaMudou(p) { if (p === mi.index) im.versao = jan.doc.rev(p) } }
                Texto { anchors { horizontalCenter: parent.horizontalCenter; top: caixa.bottom; topMargin: 7 } text: mi.index + 1; tamanho: 12; peso: mi.esta ? 600 : 400; cor: mi.esta ? Tema.tx : Tema.tx62 }
                Toque { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: { vista.irPara(mi.index, 0); vista.forceActiveFocus() } }
            }
        },
        ListView {
            id: suma
            visible: jan.verSumario; anchors { fill: parent; topMargin: 16; bottomMargin: pes.height } clip: true; boundsBehavior: Flickable.StopAtBounds; model: jan.verSumario ? jan.doc.sumario : []
            readonly property int onde: { let r = -1; const l = jan.doc.sumario; for (let i = 0; i < l.length; ++i) if (l[i].pagina >= 0 && l[i].pagina <= vista.atual) r = i; return r }
            Rolagem { alvo: suma }
            delegate: Item { id: ls; required property var modelData; required property int index; width: 178; height: 32
                Rectangle { anchors { fill: parent; leftMargin: 8; rightMargin: 8; topMargin: 1; bottomMargin: 1 } radius: 8; color: suma.onde === ls.index ? Tema.selecao : ms.containsMouse ? Tema.passar : "transparent" }
                Texto { anchors { left: parent.left; leftMargin: 16 + Math.min(4, ls.modelData.nivel) * 10; right: parent.right; rightMargin: 14; verticalCenter: parent.verticalCenter } elide: Text.ElideRight; text: ls.modelData.nome; tamanho: ls.modelData.nivel ? 12.5 : 13; peso: ls.modelData.nivel ? 400 : 500; cor: ls.modelData.nivel ? Tema.tx62 : Tema.tx }
                Toque { id: ms; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: if (ls.modelData.pagina >= 0) { vista.irPara(ls.modelData.pagina, ls.modelData.y); vista.forceActiveFocus() } } }
        },
        Item { id: pes; anchors { left: parent.left; right: parent.right; bottom: parent.bottom } height: jan.doc.sumario.length ? 52 : 0; visible: height > 0; Rectangle { width: parent.width; height: 1; color: Tema.linha6 } Segmentos { anchors.centerIn: parent; tamanho: 12; folga: 11; opcoes: ["Páginas", "Sumário"]; atual: jan.verSumario ? 1 : 0; onEscolhido: (i) => jan.verSumario = i === 1 } }
    ]

    // ─── a página
    Item {
        anchors.fill: parent; visible: jan.aberto
        Vista { id: vista; anchors { fill: parent; topMargin: 57 } doc: jan.doc; jan: janela2.eu; onMenu: (de, px, py, p, x, y) => jan.menuPagina(de, px, py, p, x, y); onAbrirPop: (de, p, x, y) => pop.abrir(de, p, x, y); onFecharPop: { pop.aberta = false; assinaturas.aberta = false } onAndou: { if (pop.aberta) pop.aberta = false; lembra.restart() } }
        QtObject { id: janela2; readonly property var eu: jan }
        BarraMarcar { id: barra; v: vista; doc: jan.doc; anchors { horizontalCenter: parent.horizontalCenter; bottom: parent.bottom; bottomMargin: 22 } onAssinar: (de) => { if (Leitor.assinaturas.length) assinaturas.aberta = !assinaturas.aberta; else assinar.abrir() } onTamanhos: (de) => { const z = [.5, .75, 1, 1.25, 1.5, 2, 3, 4]; Tema.pedirMenu(de, ["Largura da janela", "Página inteira", "-"].concat(z.map((k) => Math.round(k * 100) + "%")), -1, (i) => { if (i === 0) vista.usarModo("largura"); else if (i === 1) vista.usarModo("inteira"); else vista.porZoom(z[i - 3]) }) } }
    }
    Item {
        id: alto
        width: parent.width; height: 57; visible: jan.aberto
        Rectangle { width: parent.width; height: 56; color: Tema.conteudo; topRightRadius: jan.raio; topLeftRadius: jan.comLateral ? 0 : jan.raio }
        Rectangle { y: 56; width: parent.width; height: 1; color: Tema.escuro ? Qt.rgba(1, 1, 1, .07) : Qt.rgba(28 / 255, 31 / 255, 38 / 255, .07) }
        Arrasta { janela: jan; anchors.fill: parent }
        Texto { id: tn; x: 20; y: 12; width: Math.min(implicitWidth, res.x - 40); elide: Text.ElideMiddle; text: jan.doc.nome; tamanho: 14; peso: 600 }
        Rectangle { visible: jan.doc.mudado; x: tn.x + tn.width + 8; y: tn.y + 6; width: 7; height: 7; radius: 3.5; color: Tema.destaque }
        Texto { x: 20; y: 31; text: "Página " + (vista.atual + 1) + " de " + jan.doc.paginas; tamanho: 12; cor: mp.containsMouse ? Tema.tx : Tema.tx62; Toque { id: mp; anchors { fill: parent; margins: -4 } hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: irPag.abrir() } }
        Row { id: res; visible: jan.doc.procurado !== ""; anchors { right: bc.left; rightMargin: 14; verticalCenter: alto.verticalCenter }
            Texto { anchors.verticalCenter: parent.verticalCenter; text: jan.doc.achados ? (jan.doc.achado >= 0 ? (jan.doc.achado + 1) + " de " : "") + Formato.milhar(jan.doc.achados) + "  " : jan.doc.procurando ? "Procurando  " : "Nada encontrado"; tamanho: 12.5; cor: Tema.tx62 }
            BotaoTraco { visible: jan.doc.achados > 0; traco: "cima"; tamanho: 15; dica: "Anterior"; onClicado: jan.achar(true) }
            BotaoTraco { visible: jan.doc.achados > 0; traco: "baixo"; tamanho: 15; dica: "Próximo"; onClicado: jan.achar(false) } }
        BotaoTraco { id: bc; anchors { right: bg.left; rightMargin: 6 } y: 13; traco: "comp"; dica: "Compartilhar"; onClicado: jan.compartilhar(bc) }
        BotaoTraco { id: bg; anchors { right: busca.left; rightMargin: 6 } y: 13; traco: "girar"; dica: "Girar a página"; onClicado: jan.doc.girar() }
        CampoBusca { id: busca; anchors { right: parent.right; rightMargin: 93 } y: 13; width: jan.width < 860 ? 150 : 210; dica: jan.width < 860 ? "Buscar" : "Buscar no documento"; onTextoChanged: tb.restart(); onConfirmado: { if (tb.running) { tb.stop(); jan.procurar() } else jan.achar(false) } }
        Timer { id: tb; interval: 280; onTriggered: jan.procurar() }
        Connections { target: jan.doc; function onAchadosMudaram() { if (jan.doc.achado < 0 && jan.doc.achados > 0 && !jan.foi) { jan.foi = true; const k = jan.doc.irAchado(false, vista.atual); if (k.pagina !== undefined) vista.mostrar(k) } } }
    }
    property bool foi: false
    function procurar() { foi = false; doc.procurar(busca.texto) }
    function achar(voltar) { const k = doc.irAchado(voltar); if (k.pagina !== undefined) vista.mostrar(k) }
    function menuPagina(de, px, py, p, x, y) {
        const op = [], fz = [], por = (n, f) => { op.push(n); fz.push(f) }, l = doc.link(p, x, y)
        if (doc.temSelecao) { por("Copiar", () => doc.copiar()); if (doc.podeMarcar) por("Marcar", () => doc.marcar(vista.cor)); por("Buscar no documento", () => { busca.texto = doc.textoEscolhido().slice(0, 80) }); por("-", null) }
        if (l.url) { por("Abrir o endereço", () => Qt.openUrlExternally(l.url)); por("-", null) }
        if (doc.podeMarcar && !doc.giro) por("Escrever aqui", () => vista.novoTexto(p, x, y))
        por("Girar a página", () => doc.girar()); por("Imprimir…", () => jan.imprimir()); por("Selecionar tudo", () => doc.tudo())
        ponto.parent = de; ponto.x = px; ponto.y = py; Tema.pedirMenu(ponto, op, -1, (i) => fz[i]())
    }
    Item { id: ponto; width: 1; height: 1 }

    // ─── sem PDF, com senha, estragado
    Loader { anchors.fill: parent; active: jan.doc.estado === "vazio"; sourceComponent: Comeco { onEscolher: jan.abrirArquivo() } }
    Arrasta { visible: !jan.aberto; janela: jan; width: parent.width; height: 50 }
    Column {
        visible: jan.doc.estado === "senha" || jan.doc.estado === "ruim"; anchors.centerIn: parent; spacing: 12; width: 320
        readonly property bool senha: jan.doc.estado === "senha"
        Traco { anchors.horizontalCenter: parent.horizontalCenter; nome: parent.senha ? "cadeado" : "alerta"; tamanho: 44; grossura: 1.2; cor: Tema.tx62 }
        Texto { width: parent.width; horizontalAlignment: Text.AlignHCenter; text: parent.senha ? "Este PDF tem senha" : "Não consegui abrir este PDF"; tamanho: 20; peso: 700 }
        Texto { width: parent.width; horizontalAlignment: Text.AlignHCenter; wrapMode: Text.WordWrap; tamanho: 13; alturaLinha: 19; cor: Tema.tx62; text: parent.senha ? jan.doc.nome : "O arquivo está estragado ou não é um PDF: " + jan.doc.nome }
        Campo { id: cs; visible: parent.senha; width: parent.width; segredo: true; dica: "Senha"; onVisibleChanged: if (visible) focar(); Component.onCompleted: if (visible) focar(); onConfirmado: { errou.visible = false; const t = texto; jan.doc.abrir(jan.doc.caminho, t); if (jan.doc.estado === "senha") { errou.visible = true; focar() } else texto = "" } }
        Texto { id: errou; visible: false; width: parent.width; horizontalAlignment: Text.AlignHCenter; text: "Senha errada"; tamanho: 12.5; cor: "#D92D20" }
        Acao { anchors.horizontalCenter: parent.horizontalCenter; implicitHeight: 32; texto: parent.senha ? "Abrir" : "Abrir outro"; onClicado: parent.senha ? cs.confirmado() : jan.abrirArquivo() }
    }
    DropArea { anchors.fill: parent; keys: ["text/uri-list"]; onDropped: (d) => { if (d.hasUrls) { Leitor.abrir(d.urls.map((u) => caminhoDe(u)), jan.doc); d.accept() } } }

    // ─── por cima
    sobre: [
        // cartão de um trecho marcado: cor, comentário, copiar, apagar
        Item {
            id: pop
            property bool aberta: false
            readonly property bool cartao: true        // clique fora ou Esc fecham (Moldura)
            property var m: ({})
            function abrir(de, p, x, y) { m = jan.doc.marcaEm(p, x, y); if (!m.nome) return; const a = de.mapToItem(jan.contentItem, m.x * de.width, m.y * de.height), w = m.w * de.width, h = m.h * de.height; pop.x = Math.max(jan.comLateral ? 190 : 12, Math.min(jan.width - width - 12, a.x + w / 2 - width / 2)); pop.y = a.y - height - 10 > 64 ? a.y - height - 10 : Math.min(jan.height - height - 90, a.y + h + 10); aberta = true }
            width: Math.max(lp.width + 20, m.texto ? 280 : 0); height: 44 + (m.texto ? tc.height + 14 : 0); visible: aberta
            Sombra { de: fp; raio: 14; desce: 6; borrao: 22; forca: .2 }
            Rectangle { id: fp; anchors.fill: parent; radius: 14; color: Tema.escuro ? "#2C2E38" : "#FFFFFF"; border { width: 1; color: Tema.escuro ? Qt.rgba(1, 1, 1, .1) : Qt.rgba(0, 0, 0, .08) } MouseArea { anchors.fill: parent } }
            Texto { id: tc; visible: !!pop.m.texto; x: 14; y: 12; width: parent.width - 28; wrapMode: Text.WordWrap; text: pop.m.texto || ""; tamanho: 13; alturaLinha: 19 }
            Row { id: lp; x: 10; anchors { bottom: parent.bottom; bottomMargin: 7 } height: 30; spacing: 8
                Repeater { model: barra.cores; delegate: Rectangle { required property var modelData; anchors.verticalCenter: parent.verticalCenter; width: 20; height: 20; radius: 10; color: modelData[0]; Rectangle { visible: Qt.colorEqual(pop.m.cor || "#000", modelData[1]); anchors { fill: parent; margins: -3 } radius: 13; color: "transparent"; border { width: 2; color: Tema.tx } } Toque { anchors { fill: parent; margins: -4 } cursorShape: Qt.PointingHandCursor; onClicked: { jan.doc.mudarMarca(pop.m.pagina, pop.m.nome, { cor: modelData[1] }); pop.aberta = false } } } }
                Item { width: 1; height: 1 }
                BotaoTraco { traco: "legenda"; dica: "Comentário"; onClicado: { pop.aberta = false; comentar.abrir(pop.m) } }
                BotaoTraco { traco: "lixo"; dica: "Tirar a marca"; onClicado: { jan.doc.apagarMarca(pop.m.pagina, pop.m.nome); pop.aberta = false } }
            }
        },
        // assinaturas guardadas
        Item {
            id: assinaturas
            property bool aberta: false
            readonly property bool cartao: true
            visible: aberta; width: 236; height: ca.height + 20
            x: { void barra.x; void jan.width; return Math.round((jan.comLateral ? 178 : 0) + barra.x + barra.width / 2 - 20) } y: jan.height - 22 - 54 - height - 10
            Sombra { de: fa; raio: 16; desce: 8; borrao: 26; forca: .2 }
            Rectangle { id: fa; anchors.fill: parent; radius: 16; color: Tema.escuro ? "#2C2E38" : "#FFFFFF"; border { width: 1; color: Tema.escuro ? Qt.rgba(1, 1, 1, .1) : Qt.rgba(0, 0, 0, .08) } MouseArea { anchors.fill: parent } }
            Column { id: ca; x: 10; y: 10; width: parent.width - 20; spacing: 6
                Repeater { model: Leitor.assinaturas
                    delegate: Rectangle { id: ra; required property var modelData; required property int index; width: ca.width; height: 64; radius: 10; color: "#FFFFFF"; border { width: mra.containsMouse ? 2 : 1; color: mra.containsMouse ? Tema.destaque : Qt.rgba(0, 0, 0, .1) }
                        DesenhoAssinatura { anchors.centerIn: parent; a: ra.modelData; readonly property real k: Math.min(170 / ra.modelData.prop, 44); height: k; width: k * ra.modelData.prop }
                        Toque { id: mra; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: { assinaturas.aberta = false; vista.porAssinatura(ra.modelData) } }
                        Rectangle { visible: mra.containsMouse || mx.containsMouse; anchors { right: parent.right; top: parent.top; margins: 5 } width: 20; height: 20; radius: 10; color: mx.containsMouse ? "#E5E7EC" : "#F1F2F6"; Traco { anchors.centerIn: parent; nome: "x"; tamanho: 10; grossura: 2; cor: "#5D6067" } MouseArea { id: mx; anchors.fill: parent; hoverEnabled: true; onClicked: Leitor.apagarAssinatura(ra.index) } } } }
                Rectangle { width: ca.width; height: 34; radius: 9; color: mna.containsMouse ? Tema.seg : "transparent"; Traco { x: 10; anchors.verticalCenter: parent.verticalCenter; nome: "mais"; tamanho: 15; cor: Tema.tx62 } Texto { x: 34; anchors.verticalCenter: parent.verticalCenter; text: "Nova assinatura"; tamanho: 13 } Toque { id: mna; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: { assinaturas.aberta = false; assinar.abrir() } } }
            }
        },
        FolhaAssinar { id: assinar; onPronta: (a) => { Leitor.guardarAssinatura(a); vista.porAssinatura(a) } },
        Folha {
            id: comentar; largura: 380; property var m: ({}); onFora: aberta = false; Keys.onEscapePressed: aberta = false
            function abrir(x) { m = x; txc.text = x.texto || ""; aberta = true; txc.forceActiveFocus() }
            Texto { text: "Comentário"; tamanho: 16; peso: 700 }
            Rectangle { width: parent.width; height: 120; radius: 10; color: Tema.seg; border { width: txc.activeFocus ? 2 : 0; color: Tema.destaque } Flickable { anchors { fill: parent; margins: 10 } clip: true; contentHeight: txc.height; TextEdit { activeFocusOnTab: true; id: txc; width: parent.width; height: Math.max(100, implicitHeight); wrapMode: TextEdit.Wrap; textFormat: TextEdit.PlainText; font { family: Tema.fonte; pixelSize: 14 } color: Tema.tx; selectionColor: Tema.destaque; selectedTextColor: "#FFFFFF" } } }
            Row { anchors.right: parent.right; spacing: 8; Acao { implicitHeight: 30; secundario: true; texto: "Cancelar"; onClicado: comentar.aberta = false } Acao { implicitHeight: 30; texto: "Pronto"; onClicado: { comentar.aberta = false; jan.doc.mudarMarca(comentar.m.pagina, comentar.m.nome, { texto: txc.text.trim() }) } } }
        },
        Folha {
            id: irPag; largura: 300; onFora: aberta = false; Keys.onEscapePressed: aberta = false
            function abrir() { qp.texto = ""; aberta = true; qp.focar() }
            function ir() { const n = parseInt(qp.texto); aberta = false; vista.forceActiveFocus(); if (n > 0) vista.irPara(Math.min(n, jan.doc.paginas) - 1, 0) }
            Texto { text: "Ir para a página"; tamanho: 16; peso: 700 }
            Campo { id: qp; width: parent.width; dica: "1 a " + jan.doc.paginas; onConfirmado: irPag.ir() }
            Row { anchors.right: parent.right; spacing: 8; Acao { implicitHeight: 30; secundario: true; texto: "Cancelar"; onClicado: irPag.aberta = false } Acao { implicitHeight: 30; texto: "Ir"; onClicado: irPag.ir() } }
        },
        Folha {
            id: perguntar; largura: 410; onFora: aberta = false; Keys.onEscapePressed: aberta = false;
            Texto { width: parent.width; wrapMode: Text.WordWrap; alturaLinha: 22; tamanho: 16; peso: 700; text: "Salvar as mudanças em “" + jan.doc.nome + "”?" }
            Texto { width: parent.width; wrapMode: Text.WordWrap; tamanho: 13; alturaLinha: 19; cor: Tema.tx62; text: jan.doc.assinado ? "Este PDF tem assinatura digital. Salvar aqui pode fazer ela deixar de valer; para não correr o risco, salve uma cópia" : "Se não salvar, as marcas e o que você escreveu se perdem" }
            Item { width: 1; height: 2 }
            Item { width: parent.width; height: 30
                Acao { width: implicitWidth; height: 30; secundario: true; texto: "Não salvar"; onClicado: { perguntar.aberta = false; jan.sair() } }
                Row { anchors.right: parent.right; spacing: 8; Acao { implicitHeight: 30; secundario: true; texto: jan.doc.assinado ? "Salvar uma cópia" : "Cancelar"; onClicado: { perguntar.aberta = false; if (jan.doc.assinado) jan.salvarComo(jan.sair) } } Acao { implicitHeight: 30; texto: "Salvar"; onClicado: { perguntar.aberta = false; jan.salvar(jan.sair) } } } }
        },
        FolhaImprimir { id: folhaImp; property string pdf; motor: Impressora; paginas: jan.doc.paginas; onPronto: (o) => Impressora.mandar(pdf, o, jan.doc.nome) },
        Rectangle {
            id: apresenta
            property int p: 0
            property bool cheiaAntes: false
            function abrir() { vista.largarSolto(); p = vista.atual; cheiaAntes = jan.maximizada; visible = true; jan.showFullScreen(); forceActiveFocus() }
            function fechar() { visible = false; if (cheiaAntes) jan.showMaximized(); else jan.showNormal(); vista.irPara(p, 0); vista.forceActiveFocus() }
            function ir(n) { p = Math.max(0, Math.min(jan.doc.paginas - 1, p + n)) }
            visible: false; anchors.fill: parent; color: "#000000"
            readonly property real prop: visible && vista.nPag ? vista.larg[p] / vista.alt[p] : 1
            readonly property int w: Math.round(Math.min(width, height * prop))
            Image { anchors.centerIn: parent; width: apresenta.w; height: Math.round(apresenta.w / apresenta.prop); asynchronous: true; cache: false; retainWhileLoading: true; source: apresenta.visible && apresenta.width > 600 ? "image://pdf/" + jan.doc.id + "/" + apresenta.p + "/" + jan.doc.rev(apresenta.p) + "/" + jan.doc.giro + "/" + Math.round(apresenta.w * Screen.devicePixelRatio) : "" }
            MouseArea { anchors.fill: parent; acceptedButtons: Qt.LeftButton | Qt.RightButton; hoverEnabled: true; cursorShape: parado.running ? Qt.ArrowCursor : Qt.BlankCursor; onPositionChanged: parado.restart(); onClicked: (e) => apresenta.ir(e.button === Qt.RightButton ? -1 : 1); onWheel: (e) => { if (!espW.running) { espW.start(); apresenta.ir(e.angleDelta.y > 0 ? -1 : 1) } } }
            Timer { id: parado; interval: 1800 } Timer { id: espW; interval: 220 }
            Keys.onPressed: (e) => { e.accepted = true; if (e.key === Qt.Key_Escape || e.key === Qt.Key_F5) fechar(); else if ([Qt.Key_Right, Qt.Key_Down, Qt.Key_Space, Qt.Key_PageDown, Qt.Key_Return].includes(e.key)) ir(1); else if ([Qt.Key_Left, Qt.Key_Up, Qt.Key_PageUp, Qt.Key_Backspace].includes(e.key)) ir(-1); else if (e.key === Qt.Key_Home) p = 0; else if (e.key === Qt.Key_End) p = jan.doc.paginas - 1 }
        },
        AvisoBaixo { id: aviso }
    ]
}
