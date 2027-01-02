import QtQml
import QtQuick
import QtQuick.Effects
import QtQuick.Window
import Qt.labs.platform as Plataforma

Window {
    id: jan
    // em tela pequena (ou com escala alta) a janela nasce menor, para caber entre a barra (30) e a doca (131)
    width: Math.min(1060, Math.max(minimumWidth, (Screen.width || 4000) - 40))
    height: Math.min(700, Math.max(minimumHeight, (Screen.height || 4000) - 172))
    minimumWidth: 860
    minimumHeight: Math.min(560, (Screen.height || 4000) - 172)
    visible: true
    color: "transparent"
    flags: Qt.Window | Qt.FramelessWindowHint
    title: pagina ? pagina.nome : "Configurações"

    readonly property bool maximizada: visibility === Window.Maximized || visibility === Window.FullScreen
    readonly property int raio: maximizada ? 0 : Tema.raioJanela

    // páginas na ordem e nos grupos do desenho
    readonly property var grupos: [
        [{ id: "wifi", nome: "Wi-Fi", icone: "lat-wifi", cor: "#0A84FF", pagina: "PaginaWifi.qml", chaves: "internet rede sem fio senha modo avião" },
         { id: "rede", nome: "Rede", icone: "lat-rede", cor: "#0A84FF", pagina: "PaginaRede.qml", chaves: "cabo ethernet vpn proxy internet" },
         { id: "bluetooth", nome: "Bluetooth", icone: "lat-bt", cor: "#0A84FF", pagina: "PaginaBluetooth.qml", chaves: "fone mouse teclado sem fio parear" }],
        [{ id: "telas", nome: "Telas", icone: "lat-mesa", cor: "#0A84FF", pagina: "PaginaTelas.qml", chaves: "monitor resolução escala luz noturna orientação hz" },
         { id: "som", nome: "Som", icone: "lat-som", cor: "#FF2D55", pagina: "PaginaSom.qml", chaves: "volume alto-falante fone microfone saída entrada" },
         { id: "energia", nome: "Energia", icone: "lat-bateria", cor: "#30D158", pagina: "PaginaEnergia.qml", chaves: "bateria suspender economia tela desligar tampa desempenho" },
         { id: "multitarefa", nome: "Multitarefa", icone: "lat-multi", cor: "#5E5CE6", pagina: "PaginaMultitarefa.qml", chaves: "canto ativo encaixar bordas áreas de trabalho janelas" },
         { id: "aparencia", nome: "Aparência", icone: "lat-contraste", cor: "#1C1C1E", pagina: "PaginaAparencia.qml", chaves: "cores tema" },
         { id: "papel", nome: "Papel de parede", icone: "lat-imagem", cor: "#30B0C7", pagina: "PaginaPapel.qml", chaves: "fundo foto imagem bloqueio" },
         { id: "doca", nome: "Doca e área de trabalho", icone: "lat-doca", cor: "#636366", pagina: "PaginaDoca.qml", chaves: "ícones animados motion ícone app trocar foto" }],
        [{ id: "apps", nome: "Apps", icone: "lat-apps", cor: "#5E5CE6", pagina: "PaginaApps.qml", chaves: "padrão navegador abrir com" },
         { id: "notificacoes", nome: "Notificações", icone: "lat-sino", cor: "#FF3B30", pagina: "PaginaNotificacoes.qml", chaves: "avisos não perturbe" },
         { id: "busca", nome: "Busca", icone: "lat-busca", cor: "#8E8E93", pagina: "PaginaBusca.qml", chaves: "procurar pesquisa" },
         { id: "contas", nome: "Contas online", icone: "lat-nuvem", cor: "#0A84FF", pagina: "PaginaContas.qml", chaves: "google nextcloud conta" },
         { id: "compartilhamento", nome: "Compartilhamento", icone: "lat-compartilhar", cor: "#0A84FF", pagina: "PaginaCompartilhamento.qml", chaves: "celular arquivos rede" },
         { id: "copia", nome: "Cópia de segurança", icone: "seg-caixa", cor: "#5E5CE6", pagina: "PaginaCopia.qml", chaves: "backup restaurar versão versões hd pendrive salvar arquivos" },
         { id: "bemestar", nome: "Bem-estar", icone: "lat-coracao", cor: "#FF2D55", pagina: "PaginaBemEstar.qml", chaves: "tempo de uso pausa" }],
        [{ id: "mouse", nome: "Mouse e touchpad", icone: "lat-mouse", cor: "#8E8E93", pagina: "PaginaMouse.qml", chaves: "ponteiro velocidade gestos rolagem" },
         { id: "teclado", nome: "Teclado", icone: "lat-teclado", cor: "#8E8E93", pagina: "PaginaTeclado.qml", chaves: "atalhos layout abnt idioma" },
         { id: "impressoras", nome: "Impressoras", icone: "lat-impressora", cor: "#8E8E93", pagina: "PaginaImpressoras.qml", chaves: "imprimir scanner" }],
        [{ id: "acessibilidade", nome: "Acessibilidade", icone: "lat-pessoa", cor: "#0A84FF", pagina: "PaginaAcessibilidade.qml", chaves: "zoom leitor de tela contraste" },
         { id: "privacidade", nome: "Privacidade e segurança", icone: "lat-mao", cor: "#0A84FF", pagina: "PaginaPrivacidade.qml", chaves: "bloqueio senha tela" },
         { id: "sistema", nome: "Sistema", icone: "lat-info", cor: "#8E8E93", pagina: "PaginaSistema.qml", chaves: "sobre versão atualizações" }]
    ]
    readonly property var todas: grupos.reduce((a, g) => a.concat(g), [])
    // páginas de dentro: abrem a partir de uma página da lateral, com "voltar" no cabeçalho
    readonly property var dentro: [
        { id: "atalhos", nome: "Atalhos", pai: "teclado", pagina: "PaginaAtalhos.qml" },
        { id: "widgets", nome: "Widgets", pai: "doca", pagina: "PaginaWidgets.qml" },
        { id: "permissoes", nome: "Permissões dos apps", pai: "privacidade", pagina: "PaginaPermissoes.qml" },
        { id: "idioma", nome: "Idioma, formatos e fuso", pai: "sistema", pagina: "PaginaIdioma.qml" }
    ]
    readonly property var paiDaPagina: pagina && pagina.pai ? todas.find((p) => p.id === pagina.pai) : null
    property string pedidoDaPagina: ""       // "permissoes:org.mozilla.firefox" → o que vem depois dos dois pontos
    property var pagina: null

    property string ajuste: ""               // "privacidade#Mudar a senha…" → o que vem depois do #
    function abrir(id) {
        const r = String(id).split("#"); id = r[0] === "cores" ? "aparencia" : r[0]; ajuste = r.slice(1).join("#"); if (ajuste) rolagem.procurar()
        const q = String(id).split(":"); id = q[0]; pedidoDaPagina = q.slice(1).join(":")
        for (const p of todas.concat(dentro)) if (p.id === id || p.nome.toLowerCase() === String(id).toLowerCase()) { pagina = p; return }
    }
    // "--pagina papel@fim" abre a página já rolada até o fim (usado pelo teste para fotografar o fim da página)
    property bool rolarAoFim: false
    Component.onCompleted: {
        const pedido = String(paginaInicial || "aparencia").split("@")
        rolarAoFim = pedido[1] === "fim"
        abrir(pedido[0]); if (!pagina) abrir("aparencia")
        if (fotoInicial.toString() !== "") Tema.fotoParaAjustar = fotoInicial
    }

    Binding { target: Tema; property: "escuro"; value: Ajustes.escuro }
    Binding { target: Tema; property: "destaque"; value: Ajustes.destaque }

    function preparar() { Janela.preparar(jan, Tema.raioJanela, Ajustes.escuro) }
    onVisibleChanged: if (visible) Qt.callLater(preparar)
    Connections { target: Ajustes; function onTemaMudou() { Qt.callLater(jan.preparar) } }

    // ─── menus do app na barra do topo (Editar, Ver, Janela, Ajuda), como no desenho
    Plataforma.MenuBar {
        Plataforma.Menu {
            title: "Editar"
            Plataforma.MenuItem { text: "Buscar"; shortcut: StandardKey.Find; onTriggered: lateral.focarBusca() }
        }
        Plataforma.Menu {
            id: menuVer
            title: "Ver"
            Instantiator {
                model: jan.todas
                delegate: Plataforma.MenuItem {
                    required property var modelData
                    text: modelData.nome
                    checkable: true
                    checked: jan.pagina && jan.pagina.id === modelData.id
                    onTriggered: jan.abrir(modelData.id)
                }
                onObjectAdded: (i, o) => menuVer.insertItem(i, o)
                onObjectRemoved: (i, o) => menuVer.removeItem(o)
            }
        }
        Plataforma.Menu {
            title: "Janela"
            Plataforma.MenuItem { text: "Minimizar"; shortcut: "Ctrl+M"; onTriggered: jan.showMinimized() }
            Plataforma.MenuItem { text: jan.maximizada ? "Restaurar" : "Ampliar"; onTriggered: jan.maximizada ? jan.showNormal() : jan.showMaximized() }
            Plataforma.MenuSeparator {}
            Plataforma.MenuItem { text: "Fechar"; shortcut: StandardKey.Close; onTriggered: jan.close() }
        }
    }

    // ─── corpo da janela
    Item {
        id: corpo
        anchors.fill: parent

        Lateral {
            id: lateral
            width: Tema.larguraLateral
            anchors { left: parent.left; top: parent.top; bottom: parent.bottom }
            raio: jan.raio
            grupos: jan.grupos
            atual: jan.pagina ? jan.pagina.pai || jan.pagina.id : ""
            onEscolhido: (id) => jan.abrir(id)
        }

        Rectangle {
            id: conteudo
            anchors { left: lateral.right; right: parent.right; top: parent.top; bottom: parent.bottom }
            color: Tema.conteudo2
            topRightRadius: jan.raio
            bottomRightRadius: jan.raio

            // cabeçalho: título da página e os três botões (amarelo minimiza, verde amplia, vermelho fecha)
            Rectangle {
                id: cabecalho
                anchors { left: parent.left; right: parent.right; top: parent.top }
                height: 52
                color: Tema.conteudo
                topRightRadius: jan.raio
                Rectangle { anchors { left: parent.left; right: parent.right; bottom: parent.bottom } height: 1; color: Tema.linha }

                MouseArea {
                    anchors.fill: parent
                    onPressed: (e) => { px = e.x; py = e.y; indo = false }
                    onPositionChanged: (e) => { if (!indo && Math.abs(e.x - px) + Math.abs(e.y - py) > 5) { indo = true; Janela.mover(jan) } }
                    property real px: 0; property real py: 0; property bool indo: false
                    onDoubleClicked: jan.maximizada ? jan.showNormal() : jan.showMaximized()
                }
                // página de dentro: "‹ Teclado │ Atalhos"
                Item {
                    id: volta
                    visible: !!jan.paiDaPagina
                    x: 24; width: rv.width + 12; height: parent.height
                    function ir() { jan.abrir(jan.pagina.pai) }
                    activeFocusOnTab: visible
                    Accessible.role: Accessible.Button; Accessible.name: "Voltar para " + (jan.paiDaPagina ? jan.paiDaPagina.nome : "")
                    Keys.onReturnPressed: ir()
                    Keys.onSpacePressed: ir()
                    Rectangle { visible: mvolta.containsMouse || volta.activeFocus; anchors.verticalCenter: parent.verticalCenter; width: parent.width; height: 30; radius: 8; color: Tema.passar }
                    Row { id: rv; x: 4; anchors.verticalCenter: parent.verticalCenter; spacing: 4
                        Simbolo { nome: "chevron"; rotation: 180; tamanho: 15; cor: Tema.tx2; anchors.verticalCenter: parent.verticalCenter }
                        Text { text: jan.paiDaPagina ? jan.paiDaPagina.nome : ""; font { family: Tema.fonte; pixelSize: 14; weight: 500 } color: Tema.tx2 } }
                    MouseArea { id: mvolta; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: volta.ir() }
                    Rectangle { x: parent.width + 6; anchors.verticalCenter: parent.verticalCenter; width: 1; height: 16; color: Tema.escuro ? Qt.rgba(1, 1, 1, .16) : Qt.rgba(0, 0, 0, .12) }
                }
                Text {
                    anchors { left: parent.left; leftMargin: volta.visible ? volta.x + volta.width + 20 : 28; verticalCenter: parent.verticalCenter }
                    text: jan.pagina ? jan.pagina.nome : ""
                    font { family: Tema.fonte; pixelSize: 16; weight: Font.Bold }
                    color: Tema.tx
                }
                Row {
                    id: botoes
                    anchors { right: parent.right; rightMargin: 16; verticalCenter: parent.verticalCenter }
                    spacing: 8
                    Repeater {
                        model: [{ cor: "#FEBC2E", acao: "min" }, { cor: "#28C840", acao: "max" }, { cor: "#FF5F57", acao: "fechar" }]
                        delegate: Rectangle {
                            required property var modelData
                            width: 13; height: 13; radius: 6.5
                            color: jan.active || ma.containsMouse ? modelData.cor : Tema.escuro ? "#4B4E59" : "#D2D4DA"
                            border { width: 1; color: Qt.rgba(0, 0, 0, .06) }
                            Rectangle {   // escurece de leve ao passar
                                anchors.fill: parent; radius: width / 2
                                color: "#000"; opacity: ma.containsMouse ? (ma.pressed ? .22 : .1) : 0
                            }
                            MouseArea {
                                id: ma
                                anchors { fill: parent; leftMargin: -4; rightMargin: -4; topMargin: -10; bottomMargin: -10 }
                                hoverEnabled: true
                                onClicked: modelData.acao === "min" ? jan.showMinimized()
                                         : modelData.acao === "max" ? (jan.maximizada ? jan.showNormal() : jan.showMaximized())
                                         : jan.close()
                            }
                        }
                    }
                }
            }

            // página atual
            Flickable {
                id: rolagem
                anchors { left: parent.left; right: parent.right; top: cabecalho.bottom; bottom: parent.bottom }
                clip: true
                contentHeight: carregador.height + 6 + 24
                boundsBehavior: Flickable.StopAtBounds
                flickDeceleration: 4000
                maximumFlickVelocity: 4500

                // o ajuste achado na busca: rola até o texto dele e pisca um fundo claro atrás da linha
                function procurar() { procura.restart() }
                function acharTexto(o, t) {
                    if (!o || o.visible === false) return null
                    for (const k of ["titulo", "text", "texto"]) if (o[k] !== undefined && typeof o[k] === "string" && lateral.simples(o[k]).startsWith(t)) return o
                    for (const f of o.children || []) { const r = acharTexto(f, t); if (r) return r }
                    return null
                }
                function irAte(nome) {
                    const o = acharTexto(carregador.item, lateral.simples(nome).replace(/…$/, "")); if (!o) return
                    const q = o.mapToItem(rolagem.contentItem, 0, 0); marca.y = q.y - (o.height < 34 ? 6 : 0); marca.height = o.height + (o.height < 34 ? 12 : 0)
                    contentY = Math.max(0, Math.min(contentHeight - height, q.y - height * .3)); pisca.restart()
                }
                // quem recebe o foco do teclado fica à vista
                Connections { target: jan; function onActiveFocusItemChanged() {
                    const f = jan.activeFocusItem; let p = f; while (p && p !== carregador) p = p.parent
                    if (!p || !f) return
                    const y = f.mapToItem(rolagem.contentItem, 0, 0).y; if (y < rolagem.contentY + 12) rolagem.contentY = Math.max(0, y - 40); else if (y + f.height > rolagem.contentY + rolagem.height - 12) rolagem.contentY = Math.min(rolagem.contentHeight - rolagem.height, y + f.height + 40 - rolagem.height)
                } }
                Rectangle { id: marca; x: 34; width: rolagem.width - 68; radius: 12; z: 2; color: Tema.destaque; opacity: 0; SequentialAnimation on opacity { id: pisca; running: false; NumberAnimation { to: .2; duration: 160 } PauseAnimation { duration: 700 } NumberAnimation { to: 0; duration: 500 } } }

                Loader {
                    id: carregador
                    x: 40
                    y: 6
                    width: rolagem.width - 80
                    // se um pedaço do sistema que a página usa faltar, ela diz (nunca fica em branco)
                    property bool falhou: false
                    source: jan.pagina ? (falhou ? "PaginaFalhou.qml" : jan.pagina.pagina) : ""
                    onStatusChanged: if (status === Loader.Error && !falhou) { console.warn("athena-configuracoes: página", source, "não carregou"); Qt.callLater(() => carregador.falhou = true) }
                    onLoaded: {
                        if (item && item.hasOwnProperty("pedido")) item.pedido = jan.pedidoDaPagina
                        if (item && item.hasOwnProperty("info")) item.info = jan.pagina
                        if (jan.rolarAoFim) fimDaPagina.start()
                        if (jan.ajuste) rolagem.procurar()
                    }
                    Timer { id: procura; interval: 60; onTriggered: rolagem.irAte(jan.ajuste) }
                    Timer { id: fimDaPagina; interval: 700; onTriggered: { jan.rolarAoFim = false; rolagem.contentY = Math.max(0, rolagem.contentHeight - rolagem.height) } }
                    onSourceChanged: { rolagem.contentY = 0; entrada.restart() }
                    Connections { target: jan; function onPaginaChanged() { carregador.falhou = false; if (carregador.item && carregador.item.hasOwnProperty("info")) carregador.item.info = jan.pagina } }
                    NumberAnimation { id: entrada; target: carregador; property: "opacity"; from: 0; to: 1; duration: Tema.duracao; easing.type: Easing.OutCubic }
                }

                // barra de rolagem fina, só enquanto rola
                Rectangle {
                    parent: rolagem
                    anchors.right: parent.right; anchors.rightMargin: 3
                    width: 6; radius: 3
                    visible: rolagem.contentHeight > rolagem.height
                    y: rolagem.visibleArea.yPosition * rolagem.height + 3
                    height: Math.max(30, rolagem.visibleArea.heightRatio * rolagem.height - 6)
                    color: Tema.tx3
                    opacity: rolagem.moving ? .8 : 0
                    Behavior on opacity { NumberAnimation { duration: 300 } }
                }
            }
        }

    }

    // ─── menu flutuante (listas de escolha)
    Item {
        id: camadaMenu
        anchors.fill: parent
        visible: false
        z: 100
        property var opcoes: []
        property int atual: -1
        property var escolhido: null
        property real maior: 0          // a opção mais comprida
        property real px: 0             // onde termina o botão que abriu, e o meio dele
        property real py: 0
        // o segundo clique de um clique duplo não escolhe sem ver, nem passa para o que estava atrás
        property double abriuEm: 0
        onVisibleChanged: { abriuEm = Date.now(); if (!visible) Uso.folhaFechou = abriuEm }

        Shortcut { sequence: "Escape"; enabled: camadaMenu.visible; onActivated: camadaMenu.visible = false }
        MouseArea { anchors.fill: parent; onPressed: if (Date.now() - camadaMenu.abriuEm > 400) camadaMenu.visible = false; onWheel: (w) => { camadaMenu.visible = false } }
        Rectangle {
            id: caixaMenu
            width: Math.min(jan.width - 16, Math.max(180, camadaMenu.maior + 12))
            height: coluna.implicitHeight + 12
            // abre com o item atual em cima do botão (como os menus de escolha do sistema), sem sair da janela
            x: Math.max(8, Math.min(camadaMenu.px - width + 10, jan.width - width - 8))
            y: Math.max(8, Math.min(camadaMenu.py - 21 - Math.max(0, camadaMenu.atual) * 30, jan.height - height - 8))
            radius: 14
            color: Tema.menuFundo
            border { width: 1; color: Tema.contorno }
            layer.enabled: true
            layer.effect: MultiEffect { shadowEnabled: true; shadowColor: Qt.rgba(0, 0, 0, Tema.escuro ? .5 : .24); shadowVerticalOffset: 10; shadowBlur: 1; blurMax: 32; autoPaddingEnabled: true }
            Column {
                id: coluna
                x: 6; y: 6
                Repeater {
                    model: camadaMenu.opcoes
                    delegate: Rectangle {
                        required property var modelData
                        required property int index
                        width: caixaMenu.width - 12
                        Component.onCompleted: camadaMenu.maior = Math.max(camadaMenu.maior, txt.implicitWidth + 44)
                        height: 30
                        radius: 7
                        color: maOp.containsMouse ? Tema.destaque : "transparent"
                        Simbolo {
                            anchors { left: parent.left; leftMargin: 8; verticalCenter: parent.verticalCenter }
                            nome: "check"; tamanho: 13
                            cor: maOp.containsMouse ? "#fff" : Tema.tx
                            visible: index === camadaMenu.atual
                        }
                        Text {
                            id: txt
                            anchors { left: parent.left; leftMargin: 28; verticalCenter: parent.verticalCenter }
                            text: modelData
                            font { family: Tema.fonte; pixelSize: 13; weight: 500 }
                            color: maOp.containsMouse ? "#fff" : Tema.tx
                        }
                        MouseArea {
                            id: maOp
                            anchors.fill: parent
                            hoverEnabled: true
                            onClicked: { if (Date.now() - camadaMenu.abriuEm < 400) return; camadaMenu.visible = false; if (camadaMenu.escolhido) camadaMenu.escolhido(index) }
                        }
                    }
                }
            }
        }
        Connections {
            target: Tema
            function onPedirMenu(origem, opcoes, atual, escolhido) {
                camadaMenu.maior = 0
                camadaMenu.opcoes = []
                camadaMenu.opcoes = opcoes
                camadaMenu.atual = atual
                camadaMenu.escolhido = escolhido
                const p = origem.mapToItem(corpo, 0, 0)
                camadaMenu.px = p.x + origem.width
                camadaMenu.py = p.y + origem.height / 2
                camadaMenu.visible = true
            }
        }
    }

    // ─── folhas das páginas (Tema.abrirFolha)
    Loader {
        id: folhas
        anchors.fill: parent; z: 41
        active: false
        property string arquivo: ""
        property var dados: ({})
        property var focoAntes: null
        source: active ? arquivo : ""
        onLoaded: { item.dados = dados; item.fechou.connect(() => { folhas.active = false; if (focoAntes) focoAntes.forceActiveFocus(); focoAntes = null }) }
        Connections { target: Tema
            function onAbrirFolha(arquivo, dados) { folhas.active = false; folhas.focoAntes = jan.activeFocusItem; folhas.arquivo = arquivo; folhas.dados = dados || ({}); folhas.active = true }
            function onIrPara(pagina) { jan.abrir(pagina) }
        }
    }

    // ─── "Ajustar a foto" (Sistema › foto da conta), por cima da janela toda
    FolhaFoto { id: folhaFoto }
    FolhaCor { id: folhaCor }
    // com uma folha aberta, minimizar, ampliar e fechar continuam valendo: ficam por cima do véu
    BotoesJanela {
        z: 45; visible: folhas.active || folhaFoto.visible || folhaCor.visible; janela: jan
        x: { void jan.width; return visible ? botoes.mapToItem(parent, 0, 0).x : 0 } y: { void jan.height; return visible ? botoes.mapToItem(parent, 0, 0).y : 0 }
    }
    onClosing: (e) => { if (folhas.item && folhas.item.podeSair && !folhas.item.podeSair()) e.accepted = false }

    // ─── bordas para redimensionar (a janela não tem moldura do sistema)
    Repeater {
        model: jan.maximizada ? [] : [
            { b: Qt.LeftEdge, x: 0, y: 12, w: 5, h: -24, c: Qt.SizeHorCursor }, { b: Qt.RightEdge, x: -5, y: 12, w: 5, h: -24, c: Qt.SizeHorCursor },
            { b: Qt.TopEdge, x: 12, y: 0, w: -24, h: 5, c: Qt.SizeVerCursor }, { b: Qt.BottomEdge, x: 12, y: -5, w: -24, h: 5, c: Qt.SizeVerCursor },
            { b: Qt.TopEdge | Qt.LeftEdge, x: 0, y: 0, w: 12, h: 12, c: Qt.SizeFDiagCursor }, { b: Qt.BottomEdge | Qt.RightEdge, x: -12, y: -12, w: 12, h: 12, c: Qt.SizeFDiagCursor },
            { b: Qt.TopEdge | Qt.RightEdge, x: -12, y: 0, w: 12, h: 12, c: Qt.SizeBDiagCursor }, { b: Qt.BottomEdge | Qt.LeftEdge, x: 0, y: -12, w: 12, h: 12, c: Qt.SizeBDiagCursor }]
        delegate: MouseArea {
            required property var modelData
            x: modelData.x < 0 ? jan.width + modelData.x : modelData.x
            y: modelData.y < 0 ? jan.height + modelData.y : modelData.y
            width: modelData.w <= 0 ? jan.width + modelData.w : modelData.w
            height: modelData.h <= 0 ? jan.height + modelData.h : modelData.h
            cursorShape: modelData.c
            z: 50
            onPressed: Janela.redimensionar(jan, modelData.b)
        }
    }
}
