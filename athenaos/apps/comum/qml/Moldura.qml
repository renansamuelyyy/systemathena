import QtQuick
import QtQuick.Window

// Janela dos apps da Athena, como no desenho: sem barra de título do sistema, cantos de 22 px, sombra do KWin
// desenhada sob medida, lateral de 262 px (opcional), cabeçalho branco de 51 px e os três botões à direita
// (amarelo minimiza, verde amplia, vermelho fecha).
Window {
    id: jan
    // em tela pequena (ou com escala alta) a janela nasce menor, para caber entre a barra (30) e a doca (131)
    width: Math.min(1060, Math.max(minimumWidth, (Screen.width || 4000) - 40))
    height: Math.min(700, Math.max(minimumHeight, (Screen.height || 4000) - 172))
    minimumWidth: 760
    minimumHeight: Math.min(520, (Screen.height || 4000) - 172)
    visible: true
    color: "transparent"
    flags: Qt.Window | Qt.FramelessWindowHint

    property bool comLateral: true
    property int larguraLateral: Tema.larguraLateral
    property int alturaCabecalho: 51                    // 0 = sem cabeçalho (o conteúdo vai até o alto; os botões ficam por cima)
    property int alturaBotoes: alturaCabecalho || 51
    property int margemBotoes: 18
    property bool sempreEscuro: false                   // Calculadora e Terminal: escuros também no tema claro
    property int cantos: Tema.raioJanela                // a Calculadora tem cantos de 26 no desenho
    property bool tamanhoFixo: false                    // sem bordas para redimensionar nem tela cheia
    signal ampliou()                                    // o botão verde numa janela de tamanho fixo
    property bool linhaCabecalho: true
    property int margemCabecalho: 28
    property color corConteudo: Tema.conteudo2
    default property alias conteudo: area.data          // abaixo do cabeçalho
    property alias lateral: lateralConteudo.data        // dentro da lateral
    property alias cabecalho: cabConteudo.data          // dentro do cabeçalho (de 28 px até antes dos botões)
    property alias sobre: camadaSobre.data              // por cima de tudo (folhas, janelinhas)
    readonly property alias areaConteudo: area
    readonly property bool maximizada: visibility === Window.Maximized || visibility === Window.FullScreen
    readonly property int raio: maximizada ? 0 : jan.cantos

    Binding { target: Tema; property: "escuro"; value: jan.sempreEscuro || Aparencia.escuro }
    Binding { target: Tema; property: "destaque"; value: Aparencia.destaque }

    function preparar() { Janela.preparar(jan, jan.cantos, Tema.escuro) }
    onVisibleChanged: if (visible) Qt.callLater(preparar)
    Connections { target: Aparencia; function onMudou() { Qt.callLater(jan.preparar) } }

    // com uma folha aberta por cima, o Tab e os cliques ficam nela (uma barrinha com "solta: true" não prende nada)
    readonly property bool coberta: { for (let i = 0; i < camadaSobre.children.length; ++i) if (camadaSobre.children[i].aberta === true && camadaSobre.children[i].solta !== true) return true; return false }
    // cartão solto por cima da janela (o de uma marca no PDF, o das assinaturas): qualquer clique fora dele, ou Esc, fecha.
    // Sem isto a janela inteira ficava parada, sem ter como sair.
    readonly property Item cartaoAberto: { for (let i = camadaSobre.children.length - 1; i >= 0; --i) if (camadaSobre.children[i].aberta === true && camadaSobre.children[i].cartao === true) return camadaSobre.children[i]; return null }
    Shortcut { sequences: ["Esc"]; enabled: !!jan.cartaoAberto && !jan.comVeu; onActivated: jan.cartaoAberto.aberta = false }
    readonly property bool comVeu: { for (let i = 0; i < camadaSobre.children.length; ++i) if (camadaSobre.children[i].aberta === true && camadaSobre.children[i].veu === true) return true; return false }
    // fechar a janela com algo escrito numa folha: primeiro fecha só a folha, que avisa e deixa voltar
    property double folhaSaiu: 0
    onClosing: (e) => { if (Date.now() - folhaSaiu < 1200) { e.accepted = false; return } for (let i = 0; i < camadaSobre.children.length; ++i) { const c = camadaSobre.children[i]; if (c.aberta === true && c.veu === true) { if (!c.podeSair()) { e.accepted = false; if (!c.aberta) folhaSaiu = Date.now() } else if (c.sair) c.sair() } } }
    property Item ultimoFoco: null
    onActiveFocusItemChanged: { let i = activeFocusItem; while (i && i !== corpo) i = i.parent; if (i) ultimoFoco = activeFocusItem }
    onCobertaChanged: if (!coberta) Qt.callLater(() => { let i = jan.activeFocusItem; while (i && i !== corpo && i !== camadaSobre) i = i.parent; if (!i && ultimoFoco && ultimoFoco.visible) ultimoFoco.forceActiveFocus() })
    Item {
        id: corpo
        enabled: !jan.coberta
        anchors.fill: parent

        Rectangle {
            id: lat
            visible: jan.comLateral
            width: jan.comLateral ? jan.larguraLateral : 0
            anchors { left: parent.left; top: parent.top; bottom: parent.bottom }
            color: Tema.lateral
            topLeftRadius: jan.raio
            bottomLeftRadius: jan.raio
            Rectangle { anchors { right: parent.right; top: parent.top; bottom: parent.bottom } width: 1; color: Tema.linha6; z: 2 }
            MouseArea {   // arrastar pelo alto da lateral move a janela (não há barra de título)
                anchors { left: parent.left; right: parent.right; top: parent.top }
                height: 14
                onPressed: (e) => { px = e.x; py = e.y; indo = false }
                onPositionChanged: (e) => { if (!indo && Math.abs(e.x - px) + Math.abs(e.y - py) > 5) { indo = true; Janela.mover(jan) } }
                property real px: 0; property real py: 0; property bool indo: false
            }
            Item { id: lateralConteudo; anchors.fill: parent }
        }

        Rectangle {
            id: direita
            anchors { left: lat.right; right: parent.right; top: parent.top; bottom: parent.bottom }
            color: jan.corConteudo
            topRightRadius: jan.raio
            bottomRightRadius: jan.raio
            topLeftRadius: jan.comLateral ? 0 : jan.raio
            bottomLeftRadius: jan.comLateral ? 0 : jan.raio

            Rectangle {
                id: cabecalho
                anchors { left: parent.left; right: parent.right; top: parent.top }
                height: jan.alturaCabecalho
                visible: height > 0
                color: Tema.conteudo
                topRightRadius: jan.raio
                topLeftRadius: jan.comLateral ? 0 : jan.raio
                Rectangle { visible: jan.linhaCabecalho; anchors { left: parent.left; right: parent.right; bottom: parent.bottom } height: 1; color: Tema.linha6 }
                MouseArea {
                    anchors.fill: parent
                    onPressed: (e) => { px = e.x; py = e.y; indo = false }
                    onPositionChanged: (e) => { if (!indo && Math.abs(e.x - px) + Math.abs(e.y - py) > 5) { indo = true; Janela.mover(jan) } }
                    property real px: 0; property real py: 0; property bool indo: false
                    onDoubleClicked: if (jan.tamanhoFixo) jan.ampliou(); else jan.maximizada ? jan.showNormal() : jan.showMaximized()
                }
                Item {
                    id: cabConteudo
                    anchors { left: parent.left; leftMargin: jan.margemCabecalho; right: parent.right; rightMargin: 120; top: parent.top; bottom: parent.bottom }
                }
            }
            Item {
                id: area
                anchors { left: parent.left; right: parent.right; top: cabecalho.bottom; bottom: parent.bottom }
                clip: true
            }
        }
    }

    MouseArea { z: 89; anchors.fill: parent; enabled: !!jan.cartaoAberto; visible: enabled; acceptedButtons: Qt.AllButtons; onPressed: jan.cartaoAberto.aberta = false; onWheel: (w) => {} }
    Item { id: camadaSobre; anchors.fill: parent; z: 90 }
    // com uma folha aberta, minimizar, ampliar e fechar continuam valendo: ficam por cima do véu
    BotoesJanela {
        z: jan.comVeu ? 95 : 1
        janela: jan
        fixa: jan.tamanhoFixo
        onAmpliou: jan.ampliou()
        anchors { right: parent.right; rightMargin: jan.margemBotoes; top: parent.top; topMargin: Math.floor((jan.alturaBotoes - 13) / 2) }
    }

    // ─── menu flutuante (Tema.pedirMenu)
    Item {
        id: camadaMenu
        anchors.fill: parent
        visible: false
        z: 100
        property var opcoes: []
        property int atual: -1
        property var escolhido: null
        // o mesmo menu da área de trabalho: cada ação com o seu desenho (numa lista de escolha, no lugar deles vai o certo)
        readonly property var desenhos: [[/Arquivos$|na pasta$/, "pasta"], [/^Abrir( |$)/, "abrir"], [/^Ver( |$)/, "ver"], [/papel de parede/, "imagem"], [/^(Editar|Corrigir|Escrever)|nome/, "renomear"], [/^Copiar/, "copiar"], [/^Colar/, "colar"], [/^Recortar/, "recortar"], [/^Duplicar/, "duplicar"],
            [/^Apagar|Lixeira/, "lixeira"], [/^(Tirar|Não)/, "tirar"], [/^(Compartilhar|Enviar)/, "compartilhar"], [/^Imprimir/, "imprimir"], [/^(Restaurar|Voltar|Girar|Atualizar)/, "restaurar"], [/avorita|urtir/, "coracao"], [/^(Fixar|Desafixar)/, "pino"],
            [/^(Pôr|Nov|Adicionar|Criar)/, "mais"], [/^Mover|pasta|Arquivos/, "pasta"], [/^(Selecionar|Marcar)/, "todos"], [/^(Tocar|Misturar)/, "tocar"], [/^(Salvar|Guardar)/, "salvar"], [/^Ângulos/, "restaurar"], [/^Dividir/, "janela"], [/^(Fechar|Parar|Limpar)/, "tirar"], [/^(Mais detalhes|Detalhes|Informações)/, "info"], [/^Buscar/, "busca"], [/^(Ver|Olhar|Mostrar)/, "ver"]]
        function desenho(t) { const d = desenhos.find((x) => x[0].test(t)); return d ? "menu-" + d[1] : "" }
        readonly property bool comDesenho: { if (atual >= 0) return false; const l = opcoes.filter((o) => o !== "-"); return l.length > 0 && l.filter((o) => desenho(String(o))).length >= l.length * .6 }
        // teclado: setas, Enter e Esc; ao fechar, o foco volta para onde estava
        property int marcada: -1
        property double abriuEm: 0
        property var focoAntes: null
        onVisibleChanged: {
            abriuEm = Date.now(); if (!visible) Uso.folhaFechou = abriuEm        // (o segundo clique de um clique duplo não escolhe sem ver, nem passa para o que estava atrás)
            if (visible) { marcada = -1; focoAntes = jan.activeFocusItem; forceActiveFocus() }
            else if (focoAntes) { if (activeFocus) focoAntes.forceActiveFocus(); focoAntes = null }
        }
        function andar(n) { let k = marcada; for (let i = 0; i < opcoes.length; i++) { k = (k + n + opcoes.length) % opcoes.length; if (opcoes[k] !== "-") break } marcada = k }
        Keys.onPressed: (e) => {
            e.accepted = true
            if (e.key === Qt.Key_Escape) visible = false
            else if (e.key === Qt.Key_Down) andar(1)
            else if (e.key === Qt.Key_Up) { if (marcada < 0) marcada = 0; andar(-1) }
            else if ((e.key === Qt.Key_Return || e.key === Qt.Key_Enter || e.key === Qt.Key_Space) && marcada >= 0) { const k = marcada; visible = false; if (escolhido) escolhido(k) }
        }
        MouseArea { anchors.fill: parent; acceptedButtons: Qt.AllButtons; onPressed: if (Date.now() - camadaMenu.abriuEm > 400) camadaMenu.visible = false; onWheel: (w) => { camadaMenu.visible = false } }
        Sombra { de: caixaMenu; raio: 14; desce: 10; borrao: 30; forca: Tema.escuro ? .45 : .2 }
        Rectangle {
            id: caixaMenu
            property real ancora: 0
            property real maior: 168            // o item mais largo dá a largura de todos
            x: Math.max(8, Math.min(ancora, jan.width - width - 8))
            width: maior + 12
            height: Math.min(coluna.implicitHeight + 12, jan.height - 16)
            radius: 14
            color: Tema.menuFundo
            border { width: 1; color: Tema.contorno }
            Flickable {
            id: rolaMenu
            anchors { fill: parent; margins: 6 }
            contentHeight: coluna.implicitHeight; clip: contentHeight > height; interactive: clip; boundsBehavior: Flickable.StopAtBounds
            Column {
                id: coluna
                Repeater {
                    model: camadaMenu.opcoes
                    delegate: Rectangle {
                        required property var modelData
                        required property int index
                        readonly property bool separador: modelData === "-"
                        readonly property real quer: separador ? 0 : txt.implicitWidth + (camadaMenu.comDesenho ? 52 : 44)
                        onQuerChanged: if (quer > caixaMenu.maior) caixaMenu.maior = quer
                        width: caixaMenu.maior
                        height: separador ? 9 : 30
                        radius: 8
                        readonly property bool acesa: !separador && (maOp.containsMouse || camadaMenu.marcada === index)
                        color: acesa ? Tema.destaque : "transparent"
                        Rectangle { visible: parent.separador; anchors.centerIn: parent; width: parent.width - 16; height: 1; color: Tema.linha6 }
                        Simbolo {
                            anchors { left: parent.left; leftMargin: 8; verticalCenter: parent.verticalCenter }
                            nome: "check"; tamanho: 13
                            cor: parent.acesa ? "#fff" : Tema.tx
                            visible: index === camadaMenu.atual
                        }
                        Simbolo {
                            visible: camadaMenu.comDesenho && nome !== ""
                            anchors { left: parent.left; leftMargin: 10; verticalCenter: parent.verticalCenter }
                            nome: parent.separador ? "" : camadaMenu.desenho(String(modelData)); tamanho: 15
                            cor: parent.acesa ? "#fff" : Tema.tx
                        }
                        Text {
                            id: txt
                            visible: !parent.separador
                            anchors { left: parent.left; leftMargin: camadaMenu.comDesenho ? 35 : camadaMenu.atual >= 0 ? 28 : 12; verticalCenter: parent.verticalCenter }
                            text: parent.separador ? "" : modelData
                            font { family: Tema.fonte; pixelSize: 13; weight: 500 }
                            color: parent.acesa ? "#fff" : Tema.tx
                        }
                        MouseArea {
                            id: maOp
                            anchors.fill: parent
                            enabled: !parent.separador
                            hoverEnabled: true
                            onEntered: camadaMenu.marcada = -1
                            onClicked: { if (Date.now() - camadaMenu.abriuEm < 400) return; camadaMenu.visible = false; if (camadaMenu.escolhido) camadaMenu.escolhido(index) }
                        }
                    }
                }
            }
            }
        }
        Connections {
            target: Tema
            function onPedirMenu(origem, opcoes, atual, escolhido) {
                caixaMenu.maior = 168
                camadaMenu.opcoes = []
                camadaMenu.opcoes = opcoes
                camadaMenu.atual = atual
                camadaMenu.escolhido = escolhido
                const p = origem.mapToItem(corpo, 0, 0)
                // altura contada pelas opções: a caixa só se ajusta depois
                const alt = Math.min(jan.height - 16, opcoes.reduce((s, o) => s + (o === "-" ? 9 : 30), 12))
                let y = atual >= 0 ? p.y + origem.height / 2 - 6 - 15 - atual * 30 : p.y + origem.height + 4
                if (atual < 0 && y + alt > jan.height - 8 && p.y - alt - 6 > 8) y = p.y - alt - 6      // sem lugar embaixo: abre para cima
                y = Math.max(8, Math.min(y, jan.height - alt - 8))
                caixaMenu.ancora = p.x
                caixaMenu.y = y
                camadaMenu.visible = true
                rolaMenu.contentY = Math.max(0, Math.min(alt < jan.height - 16 ? 0 : opcoes.length * 30 + 12 - alt, atual * 30 - alt / 2 + 15))
            }
        }
    }

    // ─── bordas para redimensionar
    Repeater {
        model: jan.maximizada || jan.tamanhoFixo ? [] : [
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
            z: 200
            onPressed: Janela.redimensionar(jan, modelData.b)
        }
    }
}
