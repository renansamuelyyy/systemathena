import QtQuick
import QtQuick.Window
import Qt.labs.platform as Plataforma

// Loja (desenho): lateral de 220 com as seções e o disco; à direita a busca e a página
Moldura {
    id: jan
    title: "Loja"
    width: Math.min(1360, (Screen.width || 4000) - 80); height: Math.min(832, (Screen.height || 4000) - 172)
    minimumWidth: 820; minimumHeight: Math.min(560, (Screen.height || 4000) - 172)
    larguraLateral: 220; alturaCabecalho: 0; alturaBotoes: 58
    corConteudo: Tema.conteudo

    readonly property var eu: jan
    readonly property var secoes: [["jogos", "Jogos", "jogo"], ["criar", "Criar", "pincel"], ["trabalho", "Trabalho e estudo", "trabalho"], ["musica", "Música e vídeo", "filme"], ["ferramentas", "Ferramentas", "engre"]]
    readonly property var ordens: [["", "Mais baixados"], ["nota", "Melhores notas"], ["novos", "Atualizados há pouco"], ["nome", "Nome"]]
    // cada dia, um; as fotos são os papéis de parede da Athena
    readonly property var destaques: [
        { id: "org.stellarium.Stellarium", foto: "estrelas", olho: "Para ver o céu hoje à noite", texto: "Mostra as estrelas, os planetas e os satélites que estão em cima da sua casa agora, com o nome de cada um." },
        { id: "org.shotcut.Shotcut", foto: "praia", olho: "Para montar o vídeo da viagem", texto: "Corta, junta e põe música nos vídeos do celular. Cada pedaço continua onde você deixou." },
        { id: "org.kiwix.desktop", foto: "passaros", olho: "Para consultar longe do sinal", texto: "Baixe a Wikipédia inteira uma vez e leia em qualquer lugar, mesmo sem internet." },
        { id: "com.rafaelmardojai.Blanket", foto: "floresta", olho: "Para se concentrar", texto: "Chuva, vento, passarinhos ou uma cafeteria: escolha o som de fundo e estude em paz." },
        { id: "org.kde.krita", foto: "aurora", olho: "Para pintar na tela", texto: "Pincéis que respondem à mão, camadas e quadrinhos. Feito por quem desenha, para quem desenha." },
        { id: "org.gottcode.FocusWriter", foto: "poste", olho: "Para escrever à noite", texto: "Uma folha em branco e mais nada na tela. O texto fica guardado enquanto você escreve." },
        { id: "net.supertuxkart.SuperTuxKart", foto: "montanhas", olho: "Para jogar com a família", texto: "Corrida de kart com o pinguim e os amigos dele, na mesma tela ou pela internet." },
        { id: "app.organicmaps.desktop", foto: "arco", olho: "Para viajar sem sinal", texto: "Mapas do mundo todo no seu computador, com rotas e trilhas que funcionam sem internet." }]
    readonly property var leves: ["org.supertuxproject.SuperTux", "org.localsend.localsend_app", "org.gottcode.FocusWriter", "org.videolan.VLC", "com.github.xournalpp.xournalpp", "org.keepassxc.KeePassXC", "com.github.jeromerobert.pdfarranger", "org.atheme.audacious", "org.kde.kpat", "org.geany.Geany", "com.abisource.AbiWord", "org.qbittorrent.qBittorrent", "net.ankiweb.Anki", "org.gimp.GIMP", "org.gnome.Mines", "org.kiwix.desktop", "net.supertuxkart.SuperTuxKart", "org.gnome.Chess", "com.rafaelmardojai.Blanket"]
    readonly property var jogosLeves: ["org.kde.kpat", "org.openttd.OpenTTD", "com.github.k4zmu2a.spacecadetpinball", "org.gnome.Mines", "org.gnome.Chess"]
    readonly property var estudo: ["org.onlyoffice.desktopeditors", "net.ankiweb.Anki", "org.geogebra.GeoGebra", "com.github.jeromerobert.pdfarranger"]
    readonly property var doDia: { Catalogo.versao; const n = Math.floor((Date.now() - new Date().getTimezoneOffset() * 60000) / 86400000), l = destaques; for (let i = 0; i < l.length; ++i) { const d = l[(n + i) % l.length]; if (Catalogo.linha(d.id).id) return d } return ({}) }

    property string pagina: "inicio"
    property var antes: []                 // [página, onde estava]
    property real voltarPara: -1
    property string ordem: ""
    property var parteDe: ({})
    readonly property string raiz: pagina.split(":")[0]
    readonly property string qual: pagina.slice(raiz.length + 1)
    function posicao() { const i = pag.item; return !i ? 0 : i.vista ? i.vista.contentY : i.contentY || 0 }
    function ir(p) { if (p === pagina && !busca.texto) return; antes = antes.concat([[busca.texto ? "busca:" + busca.texto : pagina, posicao()]]).slice(-40); voltarPara = -1; if (p !== "busca") busca.texto = ""; pagina = p }
    function voltar() { if (!antes.length) { busca.texto = ""; return } const a = antes.slice(), u = a.pop(); antes = a; voltarPara = u[1]; if (u[0].startsWith("busca:")) { busca.texto = u[0].slice(6); procurado = busca.texto; pagina = "inicio" } else { busca.texto = ""; procurado = ""; pagina = u[0] } }
    function daLateral(p) { antes = []; voltarPara = -1; busca.texto = ""; pagina = p }
    function nomeDe(p) { const r = p.split(":")[0], q = p.slice(r.length + 1); return r === "inicio" ? "Início" : r === "s" ? (secoes.find((s) => s[0] === q) || ["", ""])[1] : r === "app" ? Catalogo.linha(q).nome || "Voltar" : r === "busca" ? "Busca" : r === "mais" ? "Os mais baixados" : r === "leves" ? "Leves" : r === "instalados" ? "Instalados" : r === "atualizacoes" ? "Atualizações" : r === "baixando" ? "Baixando" : "Voltar" }
    function tirar(id, nome) { folha.perguntar(id, nome) }
    function ampliar(l, i) { telas.abrir(l, i) }
    function pedido(p) {
        if (!p.length) return; if (p[0] === "app") ir("app:" + p[1]); else if (p[0] === "pagina") daLateral(p[1]); else if (p[0] === "tipo") ir("tipo:" + p[1]); else if (p[0] === "busca") { busca.texto = p[1]; procurado = p[1]; busca.focar() }
    }
    Connections { target: Unica; function onPediu(p) { jan.pedido(p); Unica.trazer(jan) } }
    Connections { target: Motor; function onAviso(t) { aviso.mostrar(t) } function onTerminou(id, nome, tipo, certo, erro) { if (certo) aviso.mostrar(tipo === "instalar" ? nome + " está pronto" : tipo === "tirar" ? nome + " foi tirado" : nome + " atualizado", tipo === "instalar" ? "Abrir" : ""); if (certo && tipo === "instalar") aviso.app = id } }
    Component.onCompleted: { pedido(pedidoInicial); Qt.callLater(() => { if (!Catalogo.pronto) Motor.renovarCatalogo(true) }); depois.start() }
    Timer { id: depois; interval: 6000; onTriggered: { Motor.renovarCatalogo(false); if (jan.raiz !== "atualizacoes") Motor.procurarAtualizacoes(false) } }

    Plataforma.MenuBar {
        Plataforma.Menu { title: "Apps"
            Plataforma.MenuItem { text: "Procurar atualizações"; enabled: !Motor.procurando; onTriggered: { jan.daLateral("atualizacoes"); Motor.procurarAtualizacoes(true) } }
            Plataforma.MenuItem { text: Motor.atualizandoCatalogo ? "Buscando apps novos…" : "Buscar apps novos"; enabled: !Motor.atualizandoCatalogo; onTriggered: Motor.renovarCatalogo(true) }
            Plataforma.MenuSeparator {}
            Plataforma.MenuItem { text: "Permissões dos apps…"; onTriggered: Motor.abrirPermissoes() }
        }
        Plataforma.Menu { title: "Ver"
            Plataforma.MenuItem { text: "Voltar"; shortcut: "Alt+Left"; enabled: jan.antes.length > 0; onTriggered: jan.voltar() }
            Plataforma.MenuItem { text: "Buscar"; shortcut: "Ctrl+F"; onTriggered: busca.focar() }
            Plataforma.MenuSeparator {}
            Plataforma.MenuItem { text: "Início"; shortcut: "Ctrl+1"; onTriggered: jan.daLateral("inicio") }
            Plataforma.MenuItem { text: "Instalados"; shortcut: "Ctrl+2"; onTriggered: jan.daLateral("instalados") }
            Plataforma.MenuItem { text: "Atualizações"; shortcut: "Ctrl+3"; onTriggered: jan.daLateral("atualizacoes") }
        }
        Plataforma.Menu { title: "Janela"
            Plataforma.MenuItem { text: "Minimizar"; shortcut: "Ctrl+M"; onTriggered: jan.showMinimized() }
            Plataforma.MenuItem { text: jan.maximizada ? "Restaurar" : "Ampliar"; onTriggered: jan.maximizada ? jan.showNormal() : jan.showMaximized() }
            Plataforma.MenuItem { text: "Fechar"; shortcut: StandardKey.Close; onTriggered: jan.close() }
        }
    }
    Shortcut { sequences: ["Back", "Backspace"]; enabled: !busca.digitando && !folha.aberta && !telas.aberta && jan.antes.length > 0; onActivated: jan.voltar() }

    // ─── lateral
    lateral: Nav {
        janela: jan; icone: "athena-loja"; nome: "Loja"
        NavItem { nome: "Início"; traco: "estrela"; atual: !busca.texto && (jan.pagina === "inicio" || jan.raiz === "mais" || jan.raiz === "leves"); onClicado: jan.daLateral("inicio") }
        Repeater { model: jan.secoes; delegate: NavItem { required property var modelData; nome: modelData[1]; traco: modelData[2]; atual: !busca.texto && jan.pagina === "s:" + modelData[0]; onClicado: jan.daLateral("s:" + modelData[0]) } }
        NavGrupo { text: "Seu computador" }
        NavItem { visible: Motor.trabalhos.length > 0; height: visible ? 32 : 0; nome: "Baixando"; traco: "baixar"; numero: Motor.trabalhos.length || ""; atual: !busca.texto && jan.pagina === "baixando"; onClicado: jan.daLateral("baixando") }
        NavItem { nome: "Instalados"; traco: "check"; numero: Motor.instalados.length || ""; atual: !busca.texto && jan.pagina === "instalados"; onClicado: jan.daLateral("instalados") }
        NavItem { nome: "Atualizações"; traco: "atualiza"; numero: Motor.quantasAtualizacoes || ""; atual: !busca.texto && jan.pagina === "atualizacoes"; onClicado: jan.daLateral("atualizacoes") }
        rodape: Item {
            width: parent.width; height: 74
            Rectangle {
                x: 14; width: parent.width - 28; height: 57; radius: 14; color: Tema.card; border { width: 1; color: Tema.linha6 }
                Texto { x: 14; y: 12; width: parent.width - 28; elide: Text.ElideRight; text: Motor.aoVivo ? Formato.disco(Motor.livre) + " " + Motor.onde : Formato.disco(Motor.livre) + " livres " + Motor.onde; tamanho: 13; peso: 500 }
                Rectangle { x: 14; y: 37; width: parent.width - 28; height: 6; radius: 3; color: Tema.escuro ? Qt.rgba(1, 1, 1, .12) : Qt.rgba(28/255, 31/255, 38/255, .08); Rectangle { readonly property real usado: Motor.cabe > 0 ? 1 - Motor.livre / Motor.cabe : 0; width: Math.max(6, parent.width * usado); height: 6; radius: 3; color: usado > .92 ? "#E5484D" : Tema.destaque } }
            }
        }
    }

    // ─── a página
    Item {
        anchors.fill: parent
        Arrasta { janela: jan; width: parent.width; height: 58 }
        // busca (no início e nas listas) ou o caminho de volta (na página de um app)
        Rectangle {
            id: busca
            property alias texto: campo.text
            readonly property alias digitando: campo.activeFocus
            function focar() { visivel = true; campo.forceActiveFocus(); campo.selectAll() }
            property bool visivel: false
            readonly property bool cabe: jan.raiz !== "app" || texto !== "" || digitando || visivel
            visible: cabe
            x: vt.visible ? vt.x + vt.width + 14 : 28; y: 11; width: Math.min(460, parent.width - x - 110); height: 36; radius: 12
            color: Tema.escuro ? Qt.rgba(1, 1, 1, .08) : Qt.rgba(0, 0, 0, .055); border { width: campo.activeFocus ? 2 : 0; color: Tema.destaque }
            Traco { id: lu; x: 13; anchors.verticalCenter: parent.verticalCenter; nome: "busca"; tamanho: 16; grossura: 1.8; cor: Tema.tx62 }
            TextInput { activeFocusOnTab: true
                id: campo
                anchors { left: lu.right; leftMargin: 9; right: x1.left; rightMargin: 6; verticalCenter: parent.verticalCenter } font { family: Tema.fonte; pixelSize: 14 } color: Tema.tx; selectionColor: Tema.destaque; selectedTextColor: "#FFFFFF"; clip: true
                Accessible.name: "Buscar apps e jogos"
                Keys.onEscapePressed: { if (text) text = ""; else { focus = false; busca.visivel = false } }
                Keys.onReturnPressed: { jan.procurado = text; if (text && pag.item && pag.item.achados && pag.item.achados.length) jan.ir("app:" + pag.item.achados[0].id) }
                Keys.onDownPressed: nextItemInFocusChain().forceActiveFocus()
                onTextChanged: { if (!text) jan.procurado = ""; else espera.restart() }
                onActiveFocusChanged: if (!activeFocus && !text) busca.visivel = false
                Text { anchors.fill: parent; text: "Buscar apps e jogos"; font: campo.font; color: Tema.tx62; visible: !campo.text && !campo.preeditText }
            }
            Traco { id: x1; visible: campo.text !== ""; width: visible ? 14 : 0; anchors { right: parent.right; rightMargin: 12; verticalCenter: parent.verticalCenter } nome: "x"; tamanho: 13; cor: Tema.tx62; Toque { anchors { fill: parent; margins: -6 } cursorShape: Qt.PointingHandCursor; onClicked: { campo.text = ""; campo.forceActiveFocus() } } }
            MouseArea { anchors.fill: parent; z: -1; cursorShape: Qt.IBeamCursor; onClicked: campo.forceActiveFocus() }
        }
        Item {
            id: vt
            visible: jan.antes.length > 0 && !busca.texto; x: 26; y: 14; width: lv.width + 14; height: 30
            Rectangle { anchors { fill: parent; leftMargin: -6 } radius: 9; color: mv.containsMouse ? Tema.seg : "transparent" }
            Row { id: lv; anchors.verticalCenter: parent.verticalCenter; spacing: 6; Traco { anchors.verticalCenter: parent.verticalCenter; nome: "volta"; tamanho: 16; grossura: 1.7 } Texto { anchors.verticalCenter: parent.verticalCenter; text: jan.antes.length ? jan.nomeDe(jan.antes[jan.antes.length - 1][0]) : ""; tamanho: 13.5; peso: 500 } }
            Toque { id: mv; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; Accessible.role: Accessible.Button; Accessible.name: "Voltar"; onClicked: jan.voltar() }
        }
        BotaoTraco { visible: !busca.cabe; anchors { right: parent.right; rightMargin: 100 } y: 14; traco: "busca"; dica: "Buscar"; onClicado: busca.focar() }
        Timer { id: espera; interval: 140; onTriggered: { if (campo.text && !jan.procurado) jan.voltarPara = -1; jan.procurado = campo.text } }
        Loader {
            id: pag
            anchors { fill: parent; topMargin: 58 }
            sourceComponent: !Catalogo.pronto ? pVazio : jan.procurado ? pBusca : jan.raiz === "inicio" ? pInicio : jan.raiz === "app" ? pApp : jan.raiz === "instalados" ? pMeus : jan.raiz === "atualizacoes" ? pNovas : jan.raiz === "baixando" ? pAndando : pLista
            onLoaded: if (jan.voltarPara > 0) { const y = jan.voltarPara, v = item.vista || item; Qt.callLater(() => { v.contentY = Math.min(y, Math.max(0, v.contentHeight - v.height)) }); jan.voltarPara = -1 }
        }
        // trocar de app ou de seção com a mesma página aberta: monta de novo, do alto
        Connections { target: jan; function onPaginaChanged() { if (jan.raiz === "app") campo.focus = false; if (!campo.activeFocus) busca.visivel = false; pag.active = false; pag.active = true } }
    }
    property string procurado: ""
    Component { id: pInicio; PaginaInicio { jan: eu } }
    Component { id: pApp; PaginaApp { jan: eu; app: jan.qual } }
    Component { id: pMeus; PaginaMeus { jan: eu } }
    Component { id: pNovas; PaginaNovas { jan: eu } }
    Component { id: pAndando; PaginaAndando { jan: eu } }
    Component { id: pBusca; PaginaBusca { jan: eu; texto: jan.procurado } }
    Component { id: pLista; PaginaLista { jan: eu; secao: jan.raiz === "s" ? jan.qual : ""; titulo: jan.raiz === "s" ? jan.nomeDe(jan.pagina) : jan.raiz === "mais" ? "Os mais baixados" : jan.raiz === "leves" ? "Leves" : "Abrem este arquivo"; sub: jan.raiz === "mais" ? "No Flathub, no último mês" : jan.raiz === "leves" ? "Para PC com pouca memória" : ""; numerar: jan.raiz === "mais"; fixos: { Catalogo.versao; return jan.raiz === "s" ? null : jan.raiz === "mais" ? Catalogo.lista("", "", "", 100) : jan.raiz === "leves" ? Catalogo.porIds(jan.leves) : Catalogo.queAbrem(jan.qual) } } }
    Component {
        id: pVazio
        Item { Column { anchors.centerIn: parent; anchors.verticalCenterOffset: -40; width: 420; spacing: 14
            Image { anchors.horizontalCenter: parent.horizontalCenter; width: 96; height: 96; sourceSize: Qt.size(192, 192); source: "image://icone/athena-loja" }
            Texto { width: parent.width; horizontalAlignment: Text.AlignHCenter; text: Motor.atualizandoCatalogo ? "Arrumando as prateleiras" : "A Loja precisa de internet"; tamanho: 22; peso: 700 }
            Texto { width: parent.width; horizontalAlignment: Text.AlignHCenter; wrapMode: Text.WordWrap; tamanho: 14; alturaLinha: 21; cor: Tema.tx62; text: Motor.atualizandoCatalogo ? "Só na primeira vez, leva menos de um minuto" : "Conecte na barra do alto e tente de novo" }
            Pilula { visible: !Motor.atualizandoCatalogo; anchors.horizontalCenter: parent.horizontalCenter; texto: "Tentar de novo"; forte: true; onClicado: Motor.renovarCatalogo(true) } } }
    }
    sobre: [
        VerTelas { id: telas; cantos: jan.raio },
        FolhaTirar { id: folha },
        AvisoBaixo { id: aviso; property string app; anchors.bottomMargin: 30; onApertou: Motor.abrir(app) }
    ]
}
