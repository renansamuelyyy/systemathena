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
    default property alias conteudo: area.data          // abaixo do cabeçalho
    property alias lateral: lateralConteudo.data        // dentro da lateral
    property alias cabecalho: cabConteudo.data          // dentro do cabeçalho (de 28 px até antes dos botões)
    property alias sobre: camadaSobre.data              // por cima de tudo (folhas, janelinhas)
    readonly property alias areaConteudo: area
    readonly property bool maximizada: visibility === Window.Maximized || visibility === Window.FullScreen
    readonly property int raio: maximizada ? 0 : Tema.raioJanela

    Binding { target: Tema; property: "escuro"; value: Aparencia.escuro }
    Binding { target: Tema; property: "destaque"; value: Aparencia.destaque }

    function preparar() { Janela.preparar(jan, Tema.raioJanela, Tema.escuro) }
    onVisibleChanged: if (visible) Qt.callLater(preparar)
    Connections { target: Aparencia; function onMudou() { Qt.callLater(jan.preparar) } }

    Item {
        id: corpo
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
            color: Tema.conteudo2
            topRightRadius: jan.raio
            bottomRightRadius: jan.raio
            topLeftRadius: jan.comLateral ? 0 : jan.raio
            bottomLeftRadius: jan.comLateral ? 0 : jan.raio

            Rectangle {
                id: cabecalho
                anchors { left: parent.left; right: parent.right; top: parent.top }
                height: 51
                color: Tema.conteudo
                topRightRadius: jan.raio
                topLeftRadius: jan.comLateral ? 0 : jan.raio
                Rectangle { anchors { left: parent.left; right: parent.right; bottom: parent.bottom } height: 1; color: Tema.linha6 }
                MouseArea {
                    anchors.fill: parent
                    onPressed: (e) => { px = e.x; py = e.y; indo = false }
                    onPositionChanged: (e) => { if (!indo && Math.abs(e.x - px) + Math.abs(e.y - py) > 5) { indo = true; Janela.mover(jan) } }
                    property real px: 0; property real py: 0; property bool indo: false
                    onDoubleClicked: jan.maximizada ? jan.showNormal() : jan.showMaximized()
                }
                Item {
                    id: cabConteudo
                    anchors { left: parent.left; leftMargin: 28; right: parent.right; rightMargin: 120; top: parent.top; bottom: parent.bottom }
                }
            }
            Item {
                id: area
                anchors { left: parent.left; right: parent.right; top: cabecalho.bottom; bottom: parent.bottom }
                clip: true
            }
        }

        Row {
            anchors { right: parent.right; rightMargin: 18; top: parent.top; topMargin: 19 }
            spacing: 8
            Repeater {
                model: [{ cor: "#FEBC2E", acao: "min" }, { cor: "#28C840", acao: "max" }, { cor: "#FF5F57", acao: "fechar" }]
                delegate: Rectangle {
                    required property var modelData
                    width: 13; height: 13; radius: 6.5
                    color: modelData.cor
                    border { width: 1; color: Qt.rgba(0, 0, 0, .06) }
                    Rectangle { anchors.fill: parent; radius: width / 2; color: "#000"; opacity: ma.containsMouse ? (ma.pressed ? .22 : .1) : 0 }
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

    Item { id: camadaSobre; anchors.fill: parent; z: 90 }

    // ─── menu flutuante (Tema.pedirMenu)
    Item {
        id: camadaMenu
        anchors.fill: parent
        visible: false
        z: 100
        property var opcoes: []
        property int atual: -1
        property var escolhido: null
        MouseArea { anchors.fill: parent; acceptedButtons: Qt.AllButtons; onPressed: camadaMenu.visible = false; onWheel: (w) => { camadaMenu.visible = false } }
        Rectangle {
            id: caixaMenu
            width: Math.max(180, coluna.implicitWidth + 12)
            height: coluna.implicitHeight + 12
            radius: 12
            color: Tema.menuFundo
            border { width: 1; color: Tema.contorno }
            Column {
                id: coluna
                x: 6; y: 6
                Repeater {
                    model: camadaMenu.opcoes
                    delegate: Rectangle {
                        required property var modelData
                        required property int index
                        readonly property bool separador: modelData === "-"
                        width: Math.max(168, txt.implicitWidth + 44)
                        height: separador ? 9 : 30
                        radius: 7
                        color: !separador && maOp.containsMouse ? Tema.destaque : "transparent"
                        Rectangle { visible: parent.separador; anchors.centerIn: parent; width: parent.width - 16; height: 1; color: Tema.linha6 }
                        Simbolo {
                            anchors { left: parent.left; leftMargin: 8; verticalCenter: parent.verticalCenter }
                            nome: "check"; tamanho: 13
                            cor: maOp.containsMouse ? "#fff" : Tema.tx
                            visible: index === camadaMenu.atual
                        }
                        Text {
                            id: txt
                            visible: !parent.separador
                            anchors { left: parent.left; leftMargin: 28; verticalCenter: parent.verticalCenter }
                            text: parent.separador ? "" : modelData
                            font { family: Tema.fonte; pixelSize: 13 }
                            color: maOp.containsMouse ? "#fff" : Tema.tx
                        }
                        MouseArea {
                            id: maOp
                            anchors.fill: parent
                            enabled: !parent.separador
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
                let y = atual >= 0 ? p.y + origem.height / 2 - 6 - 15 - atual * 30 : p.y + origem.height + 4
                y = Math.max(8, Math.min(y, jan.height - caixaMenu.height - 8))
                caixaMenu.x = Math.max(8, Math.min(p.x, jan.width - caixaMenu.width - 8))
                caixaMenu.y = y
                camadaMenu.visible = true
            }
        }
    }

    // ─── bordas para redimensionar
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
            z: 200
            onPressed: Janela.redimensionar(jan, modelData.b)
        }
    }
}
