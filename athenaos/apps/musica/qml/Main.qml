import QtQuick
import QtQuick.Window
import Qt.labs.platform as Plataforma
import Athena.Musica.Pecas

// Música (desenho): lateral de 220; à direita a página, a letra ou a fila, e a barra do que está tocando
Moldura {
    id: jan
    title: "Música"
    width: Math.min(1360, (Screen.width || 4000) - 80); height: Math.min(832, (Screen.height || 4000) - 172)
    minimumWidth: 860; minimumHeight: Math.min(560, (Screen.height || 4000) - 172)
    larguraLateral: 220; alturaCabecalho: 0; alturaBotoes: 56
    corConteudo: Tema.conteudo

    readonly property var eu: jan
    property string pagina: "ouvir"
    property var antes: []
    property string painel: ""                 // "", letra, fila
    property alias modeloFila: mf
    readonly property string raiz: pagina.split(":")[0]
    Faixas { id: mf; origem: "fila" }

    function ir(p) { if (busca.texto) busca.texto = ""; if (p === pagina) return; antes = antes.concat([pagina]).slice(-40); pagina = p }
    function voltar() { if (busca.texto) { busca.texto = ""; return } if (!antes.length) return; const a = antes.slice(), p = a.pop(); antes = a; pagina = p }
    function idsDe(o) { of.origem = o; const l = of.ids(); of.origem = ""; return l }
    Faixas { id: of }
    function tocarOrigem(o) { Tocador.tocar(idsDe(o), 0, o) }
    function misturarOrigem(o) { Tocador.tocarMisturado(idsDe(o), o) }
    function porNumaLista(de, ids) { const l = Acervo.listas.map((x) => x.nome); Qt.callLater(() => Tema.pedirMenu(de, l.concat(l.length ? ["-"] : [], ["Nova lista…"]), -1, (i) => i < l.length ? Acervo.porNaLista(l[i], ids) : nomeLista.abrir("", ids))) }
    function menuDaFaixa(de, id, o, linha) {
        const f = Acervo.mapa(id), op = [], faz = [], por = (t, fn) => { op.push(t); faz.push(fn) }
        if (o === "fila") por("Tocar agora", () => Tocador.irPara(linha)); else { por("Tocar em seguida", () => Tocador.emSeguida([id])); por("Pôr no fim da fila", () => Tocador.porNoFim([id])) }
        por("Pôr numa lista…", () => porNumaLista(de, [id])); por(f.curtida ? "Descurtir" : "Curtir", () => Acervo.curtir(id)); por("-", null)
        if (f.chave && pagina !== "album:" + f.chave) por("Ver o álbum", () => ir("album:" + f.chave))
        if (f.artista && raiz !== "artista") por("Ver o artista", () => ir("artista:" + (f.dono || f.artista)))
        por("Mostrar na pasta", () => Acervo.mostrarNaPasta(id)); if (!f.fora) por("Corrigir os dados…", () => corrigir.abrir(f))
        por("-", null)
        if (o === "fila") por("Tirar da fila", () => Tocador.tirarDaFila(linha)); else if (o.startsWith("lista:")) por("Tirar desta lista", () => Acervo.tirarDaLista(o.slice(6), linha))
        por("Mandar para a Lixeira", () => apagar.perguntar(f))
        Tema.pedirMenu(de, op, -1, (i) => faz[i]())
    }
    function menuDoAlbum(de, o) { Tema.pedirMenu(de, ["Tocar", "Misturar", "Tocar em seguida", "Pôr no fim da fila", "Pôr numa lista…"], -1, (i) => { if (i === 0) tocarOrigem(o); else if (i === 1) misturarOrigem(o); else if (i === 2) Tocador.emSeguida(idsDe(o)); else if (i === 3) Tocador.porNoFim(idsDe(o)); else porNumaLista(de, idsDe(o)) }) }
    function menuDaLista(de, n) { Tema.pedirMenu(de, ["Tocar", "Misturar", "Tocar em seguida", "-", "Mudar o nome…", "Apagar a lista"], -1, (i) => { const o = "lista:" + n; if (i === 0) tocarOrigem(o); else if (i === 1) misturarOrigem(o); else if (i === 2) Tocador.emSeguida(idsDe(o)); else if (i === 4) nomeLista.abrir(n, []); else { if (pagina === o) ir("ouvir"); Acervo.apagarLista(n) } }) }
    function escolherPasta() { AbrirSalvar.abrir({ titulo: "Escolher uma pasta com músicas", botao: "Usar esta pasta", pasta: true, em: "casa" }, (l) => Acervo.porPasta(l[0])) }

    function pedido(p) {
        if (p[0] === "comando") { if (p[1] === "tocar") Tocador.tocarOuPausar(); else if (p[1] === "proxima") Tocador.proxima(); else Tocador.anterior(); return false }
        if (p[0] === "tocar") { const l = p.slice(1).filter((c) => /\.m3u8?$/i.test(c)); if (l.length) { const n = Acervo.trazerLista("file://" + encodeURI(l[0])); if (n) { ir("lista:" + n); tocarOrigem("lista:" + n) } } else Tocador.tocarArquivos(p.slice(1)) }
        return true
    }
    Connections { target: Unica; function onPediu(p) { if (jan.pedido(p)) Unica.trazer(jan) } }
    Connections { target: Tocador; function onAviso(t) { aviso.mostrar(t) } function onMostrar() { Unica.trazer(jan) } }
    Connections { target: Acervo; function onAviso(t, d) { aviso.mostrar(t, d ? "Desfazer" : "") } }
    Component.onCompleted: if (pedidoInicial.length) pedido(pedidoInicial)

    Plataforma.MenuBar {
        Plataforma.Menu { title: "Arquivo"
            Plataforma.MenuItem { text: "Nova lista…"; shortcut: "Ctrl+N"; onTriggered: nomeLista.abrir("", []) }
            Plataforma.MenuItem { text: "Abrir músicas…"; shortcut: "Ctrl+O"; onTriggered: AbrirSalvar.abrir({ titulo: "Abrir músicas", em: "musicas", varios: true, filtros: [["Músicas", ["*.mp3", "*.flac", "*.ogg", "*.oga", "*.opus", "*.m4a", "*.aac", "*.wav", "*.wma", "*.aiff", "*.ape", "*.wv", "*.mka"]]] }, (l) => Tocador.tocarArquivos(l.map((u) => decodeURIComponent(String(u).replace("file://", ""))))) }
            Plataforma.MenuItem { text: "Trazer uma lista…"; onTriggered: AbrirSalvar.abrir({ titulo: "Trazer uma lista", em: "musicas", filtros: [["Listas", ["*.m3u", "*.m3u8"]]] }, (l) => { const n = Acervo.trazerLista(l[0]); if (n) jan.ir("lista:" + n) }) }
            Plataforma.MenuSeparator {}
            Plataforma.MenuItem { text: "Usar mais uma pasta…"; onTriggered: jan.escolherPasta() }
            Plataforma.MenuItem { text: "Procurar músicas novas"; enabled: !Acervo.lendo; onTriggered: { Acervo.ler(); aviso.mostrar("Procurando nas suas pastas") } }
        }
        Plataforma.Menu { title: "Controles"
            Plataforma.MenuItem { text: Tocador.tocando ? "Pausar" : "Tocar"; enabled: Tocador.atual >= 0; onTriggered: Tocador.tocarOuPausar() }
            Plataforma.MenuItem { text: "Próxima"; shortcut: "Ctrl+Right"; enabled: Tocador.temProxima; onTriggered: Tocador.proxima() }
            Plataforma.MenuItem { text: "Anterior"; shortcut: "Ctrl+Left"; enabled: Tocador.atual >= 0; onTriggered: Tocador.anterior() }
            Plataforma.MenuSeparator {}
            Plataforma.MenuItem { text: "Misturar"; checkable: true; checked: Tocador.misturar; onTriggered: Tocador.misturar = !Tocador.misturar }
            Plataforma.Menu { title: "Repetir"
                Plataforma.MenuItem { text: "Não repetir"; checkable: true; checked: Tocador.repetir === 0; onTriggered: Tocador.repetir = 0 }
                Plataforma.MenuItem { text: "A fila"; checkable: true; checked: Tocador.repetir === 1; onTriggered: Tocador.repetir = 1 }
                Plataforma.MenuItem { text: "Esta música"; checkable: true; checked: Tocador.repetir === 2; onTriggered: Tocador.repetir = 2 }
            }
            Plataforma.MenuItem { text: "Volume parecido entre as músicas"; checkable: true; checked: Tocador.igualar; onTriggered: Tocador.igualar = !Tocador.igualar }
            Plataforma.MenuSeparator {}
            Plataforma.Menu { title: Tocador.paraEm > 0 ? "Parar sozinho (faltam " + Tocador.paraEm + " min)" : "Parar sozinho"
                Plataforma.MenuItem { text: "Desligado"; checkable: true; checked: Tocador.paraEm === 0; onTriggered: Tocador.pararDaquiA(0) }
                Plataforma.MenuItem { text: "No fim desta música"; checkable: true; checked: Tocador.paraEm === -1; onTriggered: Tocador.pararDaquiA(-1) }
                Plataforma.MenuItem { text: "Em 15 minutos"; onTriggered: Tocador.pararDaquiA(15) }
                Plataforma.MenuItem { text: "Em 30 minutos"; onTriggered: Tocador.pararDaquiA(30) }
                Plataforma.MenuItem { text: "Em 1 hora"; onTriggered: Tocador.pararDaquiA(60) }
            }
        }
        Plataforma.Menu { title: "Ver"
            Plataforma.MenuItem { text: "Voltar"; shortcut: "Alt+Left"; enabled: jan.antes.length > 0; onTriggered: jan.voltar() }
            Plataforma.MenuItem { text: "Buscar"; shortcut: "Ctrl+F"; onTriggered: busca.focar() }
            Plataforma.MenuItem { text: "Letra"; shortcut: "Ctrl+L"; checkable: true; checked: jan.painel === "letra"; onTriggered: jan.painel = jan.painel === "letra" ? "" : "letra" }
            Plataforma.MenuItem { text: "Fila"; shortcut: "Ctrl+U"; checkable: true; checked: jan.painel === "fila"; onTriggered: jan.painel = jan.painel === "fila" ? "" : "fila" }
        }
        Plataforma.Menu { title: "Janela"
            Plataforma.MenuItem { text: "Minimizar"; shortcut: "Ctrl+M"; onTriggered: jan.showMinimized() }
            Plataforma.MenuItem { text: jan.maximizada ? "Restaurar" : "Ampliar"; onTriggered: jan.maximizada ? jan.showNormal() : jan.showMaximized() }
            Plataforma.MenuItem { text: "Fechar"; shortcut: StandardKey.Close; onTriggered: jan.close() }
        }
    }
    Shortcut { sequence: "Space"; enabled: !busca.digitando && !nomeLista.aberta && !corrigir.aberta; onActivated: Tocador.tocarOuPausar() }

    // ─── lateral
    lateral: Nav {
        janela: jan; icone: "org.kde.elisa"; nome: "Música"
        Repeater {
            model: [["ouvir", "Ouvir agora", "play"], ["musicas", "Músicas", "musica"], ["albuns", "Álbuns", "disco"], ["artistas", "Artistas", "pessoa"], ["pastas", "Pastas", "pasta"]]
            delegate: NavItem { required property var modelData; nome: modelData[1]; traco: modelData[2]; atual: !busca.texto && (jan.pagina === modelData[0] || (modelData[0] === "albuns" && jan.raiz === "album") || (modelData[0] === "artistas" && jan.raiz === "artista") || (modelData[0] === "pastas" && jan.raiz === "pasta")); onClicado: jan.ir(modelData[0]) }
        }
        NavGrupo { text: "Listas" }
        NavItem { nome: "Curtidas"; traco: "coracao"; atual: !busca.texto && jan.pagina === "curtidas"; numero: Acervo.curtidas || ""; onClicado: jan.ir("curtidas"); aceita: "musica"; onSoltaram: (o) => { if (!o.curtida) Acervo.curtir(o.fid) } }
        Repeater {
            model: Acervo.listas
            delegate: NavItem { id: il; required property var modelData; nome: modelData.nome; traco: "lista"; tem2: true; atual: !busca.texto && jan.pagina === "lista:" + modelData.nome; onClicado: jan.ir("lista:" + modelData.nome); onMenu: jan.menuDaLista(il, modelData.nome); aceita: "musica"; onSoltaram: (o) => Acervo.porNaLista(modelData.nome, [o.fid]) }
        }
        NavItem { nome: "Nova lista"; traco: "mais"; onClicado: nomeLista.abrir("", []); aceita: "musica"; onSoltaram: (o) => nomeLista.abrir("", [o.fid]) }
    }

    // ─── a página
    readonly property int larPainel: painel ? 320 : 0
    Item {
        id: corpoPag
        width: parent.width - jan.larPainel; height: parent.height
        Arrasta { janela: jan; width: parent.width; height: 56 }
        BotaoTraco { visible: jan.antes.length > 0 || busca.texto !== ""; x: 20; y: 13; traco: "volta"; dica: "Voltar"; onClicado: jan.voltar() }
        Loader {
            id: pag
            anchors { fill: parent; topMargin: 56 }
            sourceComponent: Acervo.total === 0 && !busca.texto && !Tocador.naFila ? pVazio : busca.texto ? pBusca : jan.raiz === "ouvir" ? pOuvir : jan.raiz === "musicas" ? pMusicas : jan.raiz === "albuns" ? pAlbuns : jan.raiz === "artistas" ? pArtistas : jan.raiz === "artista" ? pArtista : jan.raiz === "pastas" || jan.raiz === "pasta" ? pPastas : pLista
        }
    }
    Painel { visible: jan.painel !== ""; anchors { right: parent.right; top: parent.top; bottom: parent.bottom } width: 320; jan: eu }
    CampoBusca { id: busca; anchors { right: parent.right; rightMargin: (jan.painel ? jan.larPainel + 20 : 18 + 55 + 14) } y: 13; width: 200; onTextoChanged: esperaBusca.restart() }
    property string procurado: ""
    Timer { id: esperaBusca; interval: 160; onTriggered: jan.procurado = busca.texto }
    Rectangle { visible: barra.visible; width: corpoPag.width - 12; height: 120; anchors.bottom: parent.bottom; anchors.bottomMargin: 0; bottomRightRadius: jan.painel ? 0 : jan.raio; gradient: Gradient { GradientStop { position: 0; color: Qt.rgba(Tema.conteudo.r, Tema.conteudo.g, Tema.conteudo.b, 0) } GradientStop { position: .55; color: Tema.conteudo } GradientStop { position: 1; color: Tema.conteudo } } }
    BarraTocando { id: barra; visible: Acervo.total > 0 || Tocador.naFila > 0; anchors { left: parent.left; right: parent.right; bottom: parent.bottom; leftMargin: 28; rightMargin: 28; bottomMargin: 20 } jan: eu; z: 20 }

    component Cabeca: Item {   // título grande das páginas de lista
        property string nome
        property string sub
        property alias acoes: ac.data
        width: parent ? parent.width : 0; height: 84
        Text { x: 28; y: 2; text: parent.nome; font { family: Tema.fonte; pixelSize: 32; weight: 700; letterSpacing: -.9 } color: Tema.tx; elide: Text.ElideRight; width: parent.width - 56 - ac.width - 20 }
        Texto { x: 28; y: 46; text: parent.sub; tamanho: 14; cor: Tema.tx62 }
        Row { id: ac; anchors { right: parent.right; rightMargin: 28 } y: 12; spacing: 10 }
    }

    Component {
        id: pVazio
        Item {
            Column {
                anchors.centerIn: parent; anchors.verticalCenterOffset: -40; width: 420; spacing: 14
                Image { anchors.horizontalCenter: parent.horizontalCenter; width: 96; height: 96; sourceSize: Qt.size(192, 192); source: "image://icone/org.kde.elisa" }
                Texto { width: parent.width; horizontalAlignment: Text.AlignHCenter; text: Acervo.lendo ? "Procurando suas músicas" : "Suas músicas aparecem aqui"; tamanho: 22; peso: 700 }
                Texto { width: parent.width; horizontalAlignment: Text.AlignHCenter; wrapMode: Text.WordWrap; tamanho: 14; alturaLinha: 21; cor: Tema.tx62; text: Acervo.lendo && Acervo.lidas ? Acervo.lidas + " até agora" : "Ponha os arquivos na pasta Músicas, ou escolha a pasta onde eles já estão" }
                Row { visible: !Acervo.lendo; anchors.horizontalCenter: parent.horizontalCenter; spacing: 10; BotaoGrande { texto: "Escolher uma pasta"; traco: "pasta"; onClicado: jan.escolherPasta() } BotaoGrande { texto: "Abrir a pasta Músicas"; traco: "musica"; forte: false; onClicado: Acervo.abrirPastaDeMusicas() } }
            }
        }
    }
    Component {
        id: pOuvir
        Flickable {
            id: fo
            readonly property var c: { Acervo.versao; return Acervo.continuar() }
            readonly property var novos: { Acervo.versao; return Acervo.albuns("chegaram", "", 12) }
            readonly property var ouvidos: { Acervo.versao; return Acervo.albuns("ouvidos", "", 12) }
            contentHeight: co.height + 116; clip: true; boundsBehavior: Flickable.StopAtBounds
            Column {
                id: co
                width: parent.width
                Destaque {
                    id: dq
                    visible: !!fo.c.nome
                    x: 28; width: parent.width - 56
                    olho: fo.c.parou ? "Continue de onde parou" : "Comece por aqui"; nome: fo.c.nome || ""; sub: fo.c.sub || ""; capa: fo.c.capa || ""
                    onTocar: fo.c.parou ? Tocador.continuarDe(fo.c.origem, fo.c.id) : jan.tocarOrigem(fo.c.origem)
                    onMisturar: jan.misturarOrigem(fo.c.origem)
                    subClicavel: true; onClicouSub: jan.ir(fo.c.origem)
                }
                Item { width: 1; height: 22 }
                // a que tocava, a de antes e a de depois
                Repeater {
                    model: Faixas { id: fc; origem: fo.c.origem || "" }
                    delegate: Loader {
                        id: lo
                        required property int index
                        required property int fid
                        required property string titulo
                        required property string artista
                        required property string album
                        required property string capa
                        required property string chave
                        required property string tempo
                        required property bool curtida
                        required property int numero
                        readonly property int eixo: Math.max(0, fc.linhaDe(fo.c.id))
                        readonly property int de: Math.max(0, Math.min(eixo - 1, fc.contagem - 3))
                        active: index >= de && index < de + 3; visible: active
                        x: 14; width: co.width - 28; height: active ? 42 : 0
                        sourceComponent: LinhaFaixa { jan: eu; index: lo.index; fid: lo.fid; titulo: lo.titulo; artista: lo.artista; album: lo.album; capa: lo.capa; chave: lo.chave; tempo: lo.tempo; curtida: lo.curtida; numero: lo.numero; onTocar: Tocador.tocar(fc.ids(), lo.index, fo.c.origem); onMenu: (de) => jan.menuDaFaixa(de, lo.fid, fo.c.origem, lo.index) }
                    }
                }
                component Titulo2: Item { property alias texto: t2.text; property bool ver: false; signal clicado(); x: 28; width: co.width - 56; height: 56; Texto { id: t2; y: 20; tamanho: 20; peso: 700; espaco: -.4 } Texto { visible: parent.ver; anchors.right: parent.right; y: 25; text: "Ver todos"; tamanho: 13; peso: 500; cor: Tema.escuro ? "#8FB6FF" : "#1F5FD6"; MouseArea { anchors { fill: parent; margins: -8 } cursorShape: Qt.PointingHandCursor; onClicked: parent.parent.clicado() } } }
                Titulo2 { visible: fo.novos.length > 0; texto: "Chegaram há pouco"; ver: true; onClicado: { jan.ordemAlbuns = "chegaram"; jan.ir("albuns") } }
                GradeAlbuns { x: 28; width: co.width - 56; jan: eu; linhas: 1; albuns: fo.novos }
                Titulo2 { visible: fo.ouvidos.length > 1; texto: "Ouvidos há pouco" }
                GradeAlbuns { visible: fo.ouvidos.length > 1; x: 28; width: co.width - 56; jan: eu; linhas: 1; albuns: fo.ouvidos }
                Titulo2 { visible: ou.count > 2; texto: "As que o senhor mais ouve" }
                Repeater { id: ou; model: Faixas { id: fv; origem: "ouvidas"; limite: 5 } delegate: LinhaFaixa { visible: ou.count > 2; jan: eu; mostraCapa: true; x: 14; width: co.width - 28; onTocar: Tocador.tocar(fv.ids(), index, "ouvidas"); onMenu: (de) => jan.menuDaFaixa(de, fid, "ouvidas", index) } }
            }
            Rolagem { alvo: fo; fundo: 104 }
        }
    }
    property string ordemAlbuns: "nome"
    readonly property var ordens: [["nome", "Nome"], ["artista", "Artista"], ["ano", "Ano"], ["chegaram", "Chegaram há pouco"]]
    Component {
        id: pAlbuns
        Flickable {
            id: fa
            readonly property var l: { Acervo.versao; return Acervo.albuns(jan.ordemAlbuns) }
            contentHeight: ga.y + ga.height + 116; clip: true; boundsBehavior: Flickable.StopAtBounds
            Cabeca { nome: "Álbuns"; sub: fa.l.length === 1 ? "1 álbum" : fa.l.length + " álbuns"; acoes: Rectangle { id: bo; width: to.width + 44; height: 30; radius: 9; y: 6; color: mo.containsMouse ? Tema.selecao : Tema.seg; Texto { id: to; x: 12; anchors.verticalCenter: parent.verticalCenter; text: jan.ordens.find((o) => o[0] === jan.ordemAlbuns)[1]; tamanho: 13; peso: 500 } Traco { anchors { right: parent.right; rightMargin: 10; verticalCenter: parent.verticalCenter } nome: "baixo"; tamanho: 13; grossura: 1.8; cor: Tema.tx62 } MouseArea { id: mo; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: Tema.pedirMenu(bo, jan.ordens.map((o) => o[1]), jan.ordens.findIndex((o) => o[0] === jan.ordemAlbuns), (i) => { jan.ordemAlbuns = jan.ordens[i][0] }) } } }
            GradeLonga { id: ga; x: 28; y: 92; width: parent.width - 56; jan: eu; itens: fa.l; vista: fa }
            Rolagem { alvo: fa; fundo: 104 }
        }
    }
    Component {
        id: pArtistas
        Flickable {
            id: fr
            readonly property var l: { Acervo.versao; return Acervo.artistas() }
            contentHeight: gr.y + gr.height + 116; clip: true; boundsBehavior: Flickable.StopAtBounds
            Cabeca { nome: "Artistas"; sub: fr.l.length === 1 ? "1 artista" : fr.l.length + " artistas" }
            GradeLonga { id: gr; x: 28; y: 92; width: parent.width - 56; jan: eu; redondas: true; itens: fr.l; vista: fr }
            Rolagem { alvo: fr; fundo: 104 }
        }
    }
    Component {
        id: pMusicas
        ListaFaixas {
            id: lm
            jan: eu; origem: "todas"; ordem: jan.ordemMusicas; contrario: jan.contrarioMusicas; mostraCapa: true; mostraAlbum: true; bottomMargin: 112
            header: Column {
                width: lm.width
                Cabeca { nome: "Músicas"; sub: { Acervo.versao; return Acervo.tempo("todas") } acoes: [BotaoGrande { texto: "Tocar"; traco: "play"; onClicado: lm.tocar(0) }, BotaoGrande { texto: "Misturar"; traco: "embaralha"; forte: false; onClicado: jan.misturarOrigem("todas") }] }
                Item {
                    id: cab
                    width: parent.width; height: 30
                    readonly property real w: lm.width - 28
                    readonly property bool cabe: w > 720
                    readonly property real la: w < 560 ? 120 : cabe ? Math.min(240, (w - 100) * .24) : 170
                    readonly property real xa: 14 + w - 14 - 46 - (cabe ? 2 : 1) * la - (cabe ? 16 : 0)
                    component Coluna: Texto { property string chave; tamanho: 12; peso: jan.ordemMusicas === chave ? 600 : 500; cor: jan.ordemMusicas === chave ? Tema.tx : Tema.tx62; anchors.verticalCenter: parent.verticalCenter; Traco { visible: jan.ordemMusicas === parent.chave; x: parent.implicitWidth + 4; anchors.verticalCenter: parent.verticalCenter; nome: jan.contrarioMusicas ? "baixo" : "cima"; tamanho: 11; grossura: 2; cor: Tema.tx } MouseArea { anchors { fill: parent; margins: -7 } cursorShape: Qt.PointingHandCursor; onClicked: { if (jan.ordemMusicas === parent.chave) jan.contrarioMusicas = !jan.contrarioMusicas; else { jan.contrarioMusicas = false; jan.ordemMusicas = parent.chave } } } }
                    Coluna { x: 28 + 44; text: "Nome"; chave: "titulo" }
                    Coluna { x: cab.xa; text: "Artista"; chave: "artista" }
                    Coluna { visible: cab.cabe; x: cab.xa + cab.la + 16; text: "Álbum"; chave: "album" }
                    Coluna { x: parent.width - 28 - width; text: "Tempo"; chave: "tempo" }
                    Rectangle { x: 28; width: parent.width - 56; height: 1; anchors.bottom: parent.bottom; color: Tema.linha6 }
                }
            }
        }
    }
    property string ordemMusicas: "titulo"
    property bool contrarioMusicas: false
    Component {   // álbum, curtidas ou uma lista
        id: pLista
        ListaFaixas {
            id: ll
            readonly property string tipo: jan.raiz
            readonly property string qual: jan.pagina.slice(tipo.length + 1)
            readonly property var al: { Acervo.versao; return tipo === "album" ? Acervo.album(qual) : ({}) }
            jan: eu; origem: jan.pagina; pelaPosicao: tipo !== "album"; mostraCapa: tipo !== "album"; mostraAlbum: tipo !== "album"; arrumavel: tipo === "lista"; bottomMargin: 112
            vazio: tipo === "curtidas" ? "Toque no coração de uma música e ela aparece aqui" : tipo === "lista" ? "Esta lista está vazia. Arraste músicas até o nome dela na lateral, ou use “Pôr numa lista…” com o botão direito" : ""
            header: Column {
                width: ll.width
                Destaque {
                    x: 28; width: parent.width - 56; lista: ll.tipo !== "album"; vazia: ll.count === 0
                    nome: ll.tipo === "album" ? ll.al.nome || "" : ll.tipo === "curtidas" ? "Curtidas" : ll.qual
                    sub: ll.tipo === "album" ? ll.al.sub || "" : (Acervo.versao, Acervo.tempo(jan.pagina))
                    capa: { Acervo.versao; return ll.tipo === "album" ? ll.qual : Acervo.capaDe(jan.pagina) }
                    subClicavel: ll.tipo === "album" && ll.al.artista !== "Vários artistas"; onClicouSub: jan.ir("artista:" + ll.al.artista)
                    onTocar: { if (Tocador.origem === jan.pagina && Tocador.atual >= 0) Tocador.tocarAgora(); else ll.tocar(0) } onMisturar: jan.misturarOrigem(jan.pagina)
                    extra: BotaoTraco { id: mp; anchors.verticalCenter: parent.verticalCenter; traco: "pontos"; width: 42; height: 42; radius: 21; fundo: Tema.escuro ? Qt.rgba(1, 1, 1, .1) : Qt.rgba(0, 0, 0, .06); onClicado: ll.tipo === "lista" ? jan.menuDaLista(mp, ll.qual) : jan.menuDoAlbum(mp, jan.pagina) }
                }
                Item { width: 1; height: 22 }
            }
            footer: Item { width: ll.width; height: rp.visible ? 44 : 0; Texto { id: rp; visible: ll.tipo === "album" && ll.count > 0; x: 28; y: 14; text: { Acervo.versao; return Acervo.tempo(jan.pagina) } tamanho: 12.5; cor: Tema.tx62 } }
        }
    }
    Component {
        id: pArtista
        ListaFaixas {
            id: lr
            readonly property string nome: jan.pagina.slice(8)
            readonly property var al: { Acervo.versao; return Acervo.albuns("ano", nome) }
            jan: eu; origem: jan.pagina; mostraCapa: true; mostraAlbum: true; bottomMargin: 112
            header: Column {
                width: lr.width
                Destaque { x: 28; width: parent.width - 56; nome: lr.nome; sub: { Acervo.versao; return Acervo.tempo(jan.pagina) } capa: { Acervo.versao; return Acervo.capaDe(jan.pagina) } onTocar: lr.tocar(0); onMisturar: jan.misturarOrigem(jan.pagina) }
                Texto { visible: lr.al.length > 0; x: 28; topPadding: 26; height: implicitHeight + 12; text: "Álbuns"; tamanho: 20; peso: 700; espaco: -.4 }
                GradeAlbuns { visible: lr.al.length > 0; x: 28; width: parent.width - 56; jan: eu; albuns: lr.al }
                Texto { x: 28; topPadding: 26; height: implicitHeight + 10; text: "Músicas"; tamanho: 20; peso: 700; espaco: -.4 }
            }
        }
    }
    Component {
        id: pPastas
        ListaFaixas {
            id: lp
            readonly property var d: { Acervo.versao; return Acervo.pasta(jan.raiz === "pasta" ? jan.pagina.slice(6) : "") }
            jan: eu; origem: d.caminho ? "pasta:" + d.caminho : ""; bottomMargin: 112
            vazio: ""
            header: Column {
                width: lp.width
                Cabeca { nome: lp.d.nome; sub: { Acervo.versao; return lp.d.caminho ? Acervo.tempo("tudoEm:" + lp.d.caminho) : "Onde o Música procura" } acoes: [BotaoGrande { visible: !!lp.d.caminho; texto: "Tocar"; traco: "play"; onClicado: jan.tocarOrigem("tudoEm:" + lp.d.caminho) }, BotaoGrande { texto: "Usar mais uma pasta"; traco: "mais"; forte: false; onClicado: jan.escolherPasta() }] }
                Row {
                    visible: lp.d.migalhas.length > 1; x: 28; height: 30; spacing: 6
                    Repeater { model: lp.d.migalhas; delegate: Row { id: mi; required property var modelData; required property int index; spacing: 6; Traco { visible: mi.index > 0; anchors.verticalCenter: parent.verticalCenter; nome: "vai"; tamanho: 11; cor: Tema.tx3 } Texto { anchors.verticalCenter: parent.verticalCenter; text: mi.modelData.nome; tamanho: 13; peso: mi.index === lp.d.migalhas.length - 1 ? 600 : 400; cor: mi.index === lp.d.migalhas.length - 1 ? Tema.tx : Tema.tx62; MouseArea { anchors { fill: parent; margins: -6 } cursorShape: Qt.PointingHandCursor; onClicked: jan.ir(mi.modelData.caminho ? "pasta:" + mi.modelData.caminho : "pastas") } } } }
                }
                Repeater {
                    model: lp.d.dentro
                    delegate: Rectangle {
                        id: pt
                        required property var modelData
                        x: 14; width: lp.width - 28; height: 48; radius: 10; color: mpt.containsMouse ? Tema.passar : "transparent"
                        Rectangle { x: 14; anchors.verticalCenter: parent.verticalCenter; width: 32; height: 32; radius: 8; color: Qt.rgba(Tema.destaque.r, Tema.destaque.g, Tema.destaque.b, .12); Traco { anchors.centerIn: parent; nome: "pasta"; tamanho: 18; cor: Tema.destaque } }
                        Texto { x: 60; anchors.verticalCenter: parent.verticalCenter; width: parent.width - 220; elide: Text.ElideRight; text: pt.modelData.nome; tamanho: 13.5; peso: 500 }
                        Texto { anchors { right: parent.right; rightMargin: 14; verticalCenter: parent.verticalCenter } text: pt.modelData.falta ? "Não está ligada agora" : pt.modelData.sub; tamanho: 13; cor: Tema.tx62 }
                        MouseArea { id: mpt; anchors.fill: parent; hoverEnabled: true; acceptedButtons: Qt.LeftButton | Qt.RightButton; onClicked: (m) => { if (m.button === Qt.LeftButton) { jan.ir("pasta:" + pt.modelData.caminho); return } const raizDela = Acervo.pastas.indexOf(pt.modelData.caminho) >= 0, o = "tudoEm:" + pt.modelData.caminho; cpt.x = m.x; cpt.y = m.y; Tema.pedirMenu(cpt, ["Tocar", "Misturar", "Tocar em seguida"].concat(raizDela && Acervo.pastas.length > 1 ? ["-", "Não procurar mais nesta pasta"] : []), -1, (i) => { if (i === 0) jan.tocarOrigem(o); else if (i === 1) jan.misturarOrigem(o); else if (i === 2) Tocador.emSeguida(jan.idsDe(o)); else Acervo.tirarPasta(pt.modelData.caminho) }) } Item { id: cpt; width: 1; height: 1 } }
                    }
                }
                Item { width: 1; height: 8 }
            }
        }
    }
    Component {
        id: pBusca
        ListaFaixas {
            id: lb
            readonly property var r: { Acervo.versao; return Acervo.buscar(jan.procurado) }
            jan: eu; origem: "busca:" + jan.procurado; mostraCapa: true; mostraAlbum: true; bottomMargin: 112
            vazio: jan.procurado && !(r.albuns || []).length && !(r.artistas || []).length ? "Nada encontrado para “" + jan.procurado + "”" : ""
            header: Column {
                width: lb.width
                component Tb: Texto { x: 28; topPadding: 6; height: implicitHeight + 14; tamanho: 20; peso: 700; espaco: -.4 }
                Tb { visible: (lb.r.artistas || []).length > 0; text: "Artistas" }
                GradeAlbuns { visible: (lb.r.artistas || []).length > 0; x: 28; width: parent.width - 56; jan: eu; linhas: 1; redondas: true; albuns: lb.r.artistas || [] }
                Tb { visible: (lb.r.albuns || []).length > 0; topPadding: 22; text: "Álbuns" }
                GradeAlbuns { visible: (lb.r.albuns || []).length > 0; x: 28; width: parent.width - 56; jan: eu; linhas: 1; albuns: lb.r.albuns || [] }
                Tb { visible: lb.count > 0; topPadding: 22; text: "Músicas" }
            }
        }
    }
    MouseArea { anchors.fill: parent; acceptedButtons: Qt.BackButton; z: 200; onClicked: jan.voltar() }

    sobre: [
        AvisoBaixo { id: aviso; anchors.bottomMargin: 108; onApertou: Acervo.desfazer() },
        Folha {
            id: nomeLista
            property string velho: ""
            property var ids: []
            function abrir(n, l) { velho = n; ids = l; cn.texto = n; ja.visible = false; aberta = true; cn.focar() }
            function ir() { const n = cn.texto.trim(); if (!n) return; if (velho) { const era = jan.pagina === "lista:" + velho; if (!Acervo.mudarNomeDaLista(velho, n)) { ja.visible = true; return } if (era) jan.pagina = "lista:" + n.replace(/\//g, "-") } else { const x = Acervo.novaLista(n, ids); if (x && !ids.length) jan.ir("lista:" + x) } aberta = false }
            onFora: aberta = false
            Texto { text: nomeLista.velho ? "Mudar o nome da lista" : "Nova lista"; tamanho: 16; peso: 700 }
            Campo { id: cn; width: parent.width; dica: "Nome da lista"; onConfirmado: nomeLista.ir(); Keys.onEscapePressed: nomeLista.aberta = false }
            Texto { id: ja; visible: false; text: "Já existe uma lista com esse nome"; tamanho: 12.5; cor: "#D92D20" }
            Row { anchors.right: parent.right; spacing: 8; Acao { texto: "Cancelar"; secundario: true; onClicado: nomeLista.aberta = false } Acao { texto: nomeLista.velho ? "Mudar" : "Criar"; onClicado: nomeLista.ir() } }
        },
        Folha {
            id: corrigir
            property int qual: -1
            function abrir(f) { qual = f.id; c1.texto = f.titulo; c2.texto = f.artista === "Artista desconhecido" ? "" : f.artista; c3.texto = f.album; c4.texto = f.ano || ""; c5.texto = f.numero || ""; aberta = true; c1.focar() }
            function ir() { aberta = false; if (Acervo.corrigir(qual, { titulo: c1.texto.trim(), artista: c2.texto.trim(), album: c3.texto.trim(), ano: Number(c4.texto) || 0, numero: Number(c5.texto) || 0 })) aviso.mostrar("Dados corrigidos no arquivo") }
            onFora: aberta = false
            component Lc: Row { property alias nome: rt.text; property alias texto: ce.texto; property int lar: 262; function focar() { ce.focar() } spacing: 10; height: 30; Texto { id: rt; width: 68; anchors.verticalCenter: parent.verticalCenter; horizontalAlignment: Text.AlignRight; tamanho: 13; cor: Tema.tx62 } Campo { id: ce; width: parent.lar; onConfirmado: corrigir.ir(); Keys.onEscapePressed: corrigir.aberta = false } }
            Texto { text: "Corrigir os dados"; tamanho: 16; peso: 700 }
            Lc { id: c1; nome: "Nome" }
            Lc { id: c2; nome: "Artista" }
            Lc { id: c3; nome: "Álbum" }
            Lc { id: c4; nome: "Ano"; lar: 80 }
            Lc { id: c5; nome: "Número"; lar: 80 }
            Row { anchors.right: parent.right; spacing: 8; Acao { texto: "Cancelar"; secundario: true; onClicado: corrigir.aberta = false } Acao { texto: "Guardar"; onClicado: corrigir.ir() } }
        },
        Folha {
            id: apagar
            property var f: ({})
            function perguntar(x) { f = x; aberta = true }
            onFora: aberta = false
            Texto { width: parent.width; wrapMode: Text.WordWrap; text: "Mandar “" + (apagar.f.titulo || "") + "” para a Lixeira?"; tamanho: 16; peso: 700 }
            Texto { width: parent.width; wrapMode: Text.WordWrap; text: "O arquivo sai da sua pasta de músicas. Dá para trazer de volta pela Lixeira."; tamanho: 12.5; cor: Tema.tx62 }
            Row { anchors.right: parent.right; spacing: 8; Acao { texto: "Cancelar"; secundario: true; onClicado: apagar.aberta = false } Acao { texto: "Mandar para a Lixeira"; onClicado: { apagar.aberta = false; Acervo.paraLixeira(apagar.f.id) } } }
        }
    ]
}
