import QtQuick
import QtQuick.Window

Window {
    id: jan
    width: 1060
    height: 700
    minimumWidth: 860
    minimumHeight: 560
    visible: true
    color: "transparent"
    flags: Qt.Window | Qt.FramelessWindowHint
    title: pagina ? pagina.nome : "Configurações"

    readonly property bool maximizada: visibility === Window.Maximized || visibility === Window.FullScreen
    readonly property int raio: maximizada ? 0 : Tema.raioJanela

    // páginas (só entram as que já funcionam de verdade)
    readonly property var grupos: [
        [{ id: "telas", nome: "Telas", icone: "mesa", cor: "#0A84FF", chaves: "monitor resolução escala luz noturna orientação hz" },
         { id: "som", nome: "Som", icone: "som", cor: "#FF2D55", chaves: "volume alto-falante fone microfone saída entrada" },
         { id: "multitarefa", nome: "Multitarefa", icone: "multi", cor: "#5E5CE6", chaves: "canto ativo encaixar bordas áreas de trabalho janelas" },
         { id: "aparencia", nome: "Aparência", icone: "contraste", cor: "#1C1C1E", chaves: "tema claro escuro automático cor destaque ícones vidro plano papel de parede fundo" },
         { id: "doca", nome: "Doca e área de trabalho", icone: "doca", cor: "#636366", chaves: "ícones animados motion ícone app trocar foto" }]
    ]
    readonly property var todas: grupos.reduce((a, g) => a.concat(g), [])
    property var pagina: null

    function abrir(id) {
        for (const p of todas) if (p.id === id || p.nome.toLowerCase() === String(id).toLowerCase()) { pagina = p; return }
    }
    Component.onCompleted: { abrir(paginaInicial || "aparencia"); if (!pagina) pagina = todas[0] }

    Binding { target: Tema; property: "escuro"; value: Ajustes.escuro }
    Binding { target: Tema; property: "destaque"; value: Ajustes.destaque }

    function preparar() {
        Tema.vidro = Janela.vidroDisponivel()
        Janela.preparar(jan, Tema.raioJanela, Tema.larguraLateral, Ajustes.escuro)
    }
    onVisibleChanged: if (visible) Qt.callLater(preparar)
    Connections { target: Ajustes; function onTemaMudou() { Qt.callLater(jan.preparar) } }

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
            atual: jan.pagina ? jan.pagina.id : ""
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
                    onPressed: Janela.mover(jan)
                    onDoubleClicked: jan.maximizada ? jan.showNormal() : jan.showMaximized()
                }
                Text {
                    anchors { left: parent.left; leftMargin: 28; verticalCenter: parent.verticalCenter }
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
                            color: modelData.cor
                            border { width: 1; color: Qt.rgba(0, 0, 0, .12) }
                            Rectangle {   // escurece de leve ao passar
                                anchors.fill: parent; radius: width / 2
                                color: "#000"; opacity: ma.containsMouse ? (ma.pressed ? .22 : .1) : 0
                            }
                            MouseArea {
                                id: ma
                                anchors.fill: parent; anchors.margins: -4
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
                contentHeight: carregador.height + 30
                boundsBehavior: Flickable.StopAtBounds
                flickDeceleration: 4000
                maximumFlickVelocity: 4500

                Loader {
                    id: carregador
                    x: 40
                    y: 6
                    width: rolagem.width - 80
                    source: jan.pagina ? ({ telas: "PaginaTelas.qml", som: "PaginaSom.qml", multitarefa: "PaginaMultitarefa.qml",
                                            aparencia: "PaginaAparencia.qml", doca: "PaginaDoca.qml" })[jan.pagina.id] : ""
                    onSourceChanged: { rolagem.contentY = 0; entrada.restart() }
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

        // contorno fino da janela
        Rectangle {
            anchors.fill: parent
            radius: jan.raio
            color: "transparent"
            border { width: 1; color: Tema.bordaJanela }
            visible: !jan.maximizada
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

        MouseArea { anchors.fill: parent; onPressed: camadaMenu.visible = false; onWheel: (w) => { camadaMenu.visible = false } }
        Rectangle {
            id: caixaMenu
            width: Math.max(180, coluna.implicitWidth + 12)
            height: coluna.implicitHeight + 12
            radius: 12
            color: Tema.menuFundo
            border { width: 1; color: Tema.cardBorda }
            Column {
                id: coluna
                x: 6; y: 6
                Repeater {
                    model: camadaMenu.opcoes
                    delegate: Rectangle {
                        required property var modelData
                        required property int index
                        width: Math.max(168, txt.implicitWidth + 44)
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
                            font { family: Tema.fonte; pixelSize: 13 }
                            color: maOp.containsMouse ? "#fff" : Tema.tx
                        }
                        MouseArea {
                            id: maOp
                            anchors.fill: parent
                            hoverEnabled: true
                            onClicked: { camadaMenu.visible = false; if (camadaMenu.escolhido) camadaMenu.escolhido(index) }
                        }
                    }
                }
            }
        }
        Connections {
            target: Tema
            function onPedirMenu(origem, opcoes, atual, escolhido) {
                camadaMenu.opcoes = opcoes
                camadaMenu.atual = atual
                camadaMenu.escolhido = escolhido
                const p = origem.mapToItem(corpo, 0, 0)
                // abre com o item atual em cima do botão (como os menus de escolha do sistema)
                let y = p.y + origem.height / 2 - 6 - 15 - Math.max(0, atual) * 30
                y = Math.max(8, Math.min(y, jan.height - caixaMenu.height - 8))
                caixaMenu.x = Math.max(8, Math.min(p.x + origem.width - caixaMenu.width + 10, jan.width - caixaMenu.width - 8))
                caixaMenu.y = y
                camadaMenu.visible = true
            }
        }
    }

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
