import QtQuick

// Ver como lista: cabeçalho com as colunas (clicar ordena), linhas de 28 px, ícone de 18, escolhido na cor de destaque.
ListView {
    id: l
    property var pasta
    property int editando: -1
    signal abrirItem(int i)
    signal menuItem(int i, real x, real y)
    signal menuVazio(real x, real y)
    signal renomear(int i, string novo)
    function guardarNome() { if (l.editando >= 0) l.renomear(l.editando, entrada.text) }
    signal soltarEm(var urls, url destino, bool copiar)
    signal zoom(int passo)
    WheelHandler { acceptedModifiers: Qt.ControlModifier; acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad; property real soma: 0; onWheel: (e) => { soma += e.angleDelta.y; if (Math.abs(soma) >= 120) { l.zoom(soma > 0 ? 1 : -1); soma = 0 } } }

    // janela estreita: o nome é o último a encolher; saem primeiro o tipo, depois o tamanho, depois a data
    readonly property int larguraData: width - 48 - 172 >= 190 ? 172 : 0
    readonly property int larguraTamanho: width - 48 - 172 - 86 >= 220 ? 86 : 0
    readonly property int larguraTipo: width - 48 - 172 - 86 - 110 >= 220 ? Math.min(170, Math.max(110, width * .18)) : 0
    readonly property int larguraNome: width - 24 - larguraData - larguraTamanho - larguraTipo - 24

    function mostrar(i) { if (i >= 0) positionViewAtIndex(i, ListView.Contain) }

    clip: true
    boundsBehavior: Flickable.StopAtBounds
    topMargin: 6; bottomMargin: 10
    highlightFollowsCurrentItem: false
    keyNavigationEnabled: false
    reuseItems: true
    headerPositioning: ListView.OverlayHeader

    header: Rectangle {
        width: l.width; height: 28
        z: 3
        color: Tema.conteudo
        Rectangle { anchors.bottom: parent.bottom; width: parent.width; height: 1; color: Tema.linha }
        Row {
            x: 24
            height: parent.height
            Repeater {
                model: [{ t: "Nome", o: 0, w: l.larguraNome }, { t: "Modificado", o: 1, w: l.larguraData },
                        { t: "Tamanho", o: 2, w: l.larguraTamanho }, { t: "Tipo", o: 3, w: l.larguraTipo }]
                delegate: Item {
                    required property var modelData
                    width: modelData.w; height: 28; visible: width > 0
                    Text {
                        x: 8; anchors.verticalCenter: parent.verticalCenter
                        text: parent.modelData.t
                        font { family: Tema.fonte; pixelSize: 12; weight: l.pasta && l.pasta.ordem === parent.modelData.o ? 650 : 500 }
                        color: l.pasta && l.pasta.ordem === parent.modelData.o ? Tema.tx : Tema.tx3
                    }
                    MouseArea { anchors.fill: parent; onClicked: if (l.pasta) l.pasta.ordem = parent.modelData.o }
                }
            }
        }
    }

    delegate: Item {
        id: d
        required property int index
        required property var model
        width: l.width
        height: 28
        readonly property bool escolhido: d.model.selecionado

        Rectangle {
            x: 14; width: parent.width - 28; height: parent.height
            radius: 6
            color: d.escolhido ? Tema.destaque : (alvo.containsDrag ? Qt.rgba(Tema.destaque.r, Tema.destaque.g, Tema.destaque.b, .18)
                                                 : (d.index % 2 ? Tema.passar : "transparent"))
        }
        Row {
            x: 24
            height: parent.height
            opacity: d.model.oculto ? .6 : 1
            Item {
                width: l.larguraNome; height: parent.height
                Image {
                    id: ic
                    x: 8; anchors.verticalCenter: parent.verticalCenter
                    width: 18; height: 18
                    sourceSize: Qt.size(36, 36)
                    source: "image://icone/" + d.model.icone
                    asynchronous: true
                }
                Text {
                    visible: l.editando !== d.index
                    anchors { left: ic.right; leftMargin: 8; right: parent.right; rightMargin: 8; verticalCenter: parent.verticalCenter }
                    text: d.model.nome
                    elide: Text.ElideMiddle
                    font { family: Tema.fonte; pixelSize: 13 }
                    color: d.escolhido ? "#FFFFFF" : Tema.tx
                }
            }
            Repeater {
                model: [{ v: d.model.modificado, w: l.larguraData }, { v: d.model.tamanho, w: l.larguraTamanho }, { v: d.model.tipo, w: l.larguraTipo }]
                delegate: Text {
                    required property var modelData
                    width: modelData.w; height: 28
                    leftPadding: 8; rightPadding: 8
                    verticalAlignment: Text.AlignVCenter
                    text: modelData.v || ""
                    elide: Text.ElideRight
                    font { family: Tema.fonte; pixelSize: 12 }
                    color: d.escolhido ? Qt.rgba(1, 1, 1, .85) : Tema.tx2
                }
            }
        }
        Item { id: fantasma }
        Drag.active: area.drag.active
        Drag.dragType: Drag.Automatic
        Drag.supportedActions: Qt.MoveAction | Qt.CopyAction | Qt.LinkAction
        Drag.proposedAction: Qt.MoveAction
        Drag.imageSource: "image://icone/" + d.model.icone

        MouseArea {
            id: area
            anchors.fill: parent
            acceptedButtons: Qt.LeftButton | Qt.RightButton
            preventStealing: !Uso.dedo
            drag.target: Uso.dedo ? null : fantasma
            drag.threshold: 6
            property bool soltarSelecao: false
            onPressed: (m) => {
                l.forceActiveFocus()
                if (l.editando >= 0 && l.editando !== d.index) l.editando = -1
                soltarSelecao = false
                if (Uso.dedo && m.button === Qt.LeftButton) return          // pode ser para rolar: escolhe ao soltar
                if (m.button === Qt.RightButton) { if (!d.escolhido) l.pasta.selecionar(d.index, 0); return }
                if (m.modifiers & Qt.ShiftModifier) l.pasta.selecionar(d.index, 2)
                else if (m.modifiers & Qt.ControlModifier) l.pasta.selecionar(d.index, 1)
                else if (!d.escolhido) l.pasta.selecionar(d.index, 0)
                else soltarSelecao = true
                // o que vai no arrasto é lido aqui, já com a escolha certa (lido na criação da linha, ia vazio)
                d.Drag.mimeData = { "text/uri-list": l.pasta.textoSelecionadas().join("\r\n") + "\r\n" }
            }
            onCanceled: { soltarSelecao = false; fantasma.x = 0; fantasma.y = 0 }
            onReleased: { if (soltarSelecao && !drag.active) l.pasta.selecionar(d.index, 0); fantasma.x = 0; fantasma.y = 0 }
            onClicked: (m) => { if (m.button === Qt.RightButton) { const p = mapToItem(l, m.x, m.y); l.menuItem(d.index, p.x, p.y) } else if (Uso.dedo) l.pasta.selecionar(d.index, 0) }
            onDoubleClicked: (m) => { if (m.button === Qt.LeftButton) l.abrirItem(d.index) }
        }
        DropArea {
            id: alvo
            anchors.fill: parent
            enabled: d.model.ehPasta && !d.escolhido
            keys: ["text/uri-list"]
            onDropped: (ev) => { l.soltarEm(ev.urls, d.model.url, ev.proposedAction === Qt.CopyAction); ev.acceptProposedAction() }
        }
    }

    MouseArea {
        parent: l.contentItem; x: l.contentX; y: l.contentY; width: l.width; height: l.height        // (dentro do que rola: fora dele, a lista pegava o clique antes)
        z: -1
        acceptedButtons: Qt.LeftButton | Qt.RightButton
        onPressed: (m) => { l.forceActiveFocus(); l.editando = -1; if (!(Uso.dedo && m.button === Qt.LeftButton) && !(m.modifiers & (Qt.ControlModifier | Qt.ShiftModifier))) l.pasta.limparSelecao() }
        onClicked: (m) => { if (m.button === Qt.RightButton) l.menuVazio(m.x, m.y); else if (Uso.dedo) l.pasta.limparSelecao() }
    }
    DropArea {
        parent: l
        anchors.fill: parent
        z: -2
        keys: ["text/uri-list"]
        onDropped: (ev) => { l.soltarEm(ev.urls, l.pasta.url, ev.proposedAction === Qt.CopyAction); ev.acceptProposedAction() }
    }
    Barra { alvo: l }

    // renomear: campo por cima do nome (fora da lista, para a lista não tirar o foco dele)
    Rectangle {
        id: editor
        parent: l.parent
        z: 30
        visible: l.editando >= 0
        readonly property Item linha: l.editando >= 0 ? l.itemAtIndex(l.editando) : null
        readonly property point p: linha && l.contentY > -1e9 ? linha.mapToItem(l.parent, 24 + 30, 3) : Qt.point(-1000, -1000)
        x: p.x; y: p.y
        width: l.larguraNome - 38
        height: 22; radius: 5
        color: Tema.conteudo
        border { width: 1.5; color: Tema.destaque }
        function comecar() {
            const it = l.pasta.item(l.editando)
            entrada.text = it.nome || ""
            entrada.forceActiveFocus()
            const p = it.ehPasta ? -1 : entrada.text.lastIndexOf(".")
            entrada.select(0, p > 0 ? p : entrada.text.length)
        }
        Connections { target: l; function onEditandoChanged() { if (l.editando >= 0) Qt.callLater(editor.comecar) } }
        TextInput {
            id: entrada
            anchors { fill: parent; leftMargin: 6; rightMargin: 6 }
            verticalAlignment: TextInput.AlignVCenter
            font { family: Tema.fonte; pixelSize: 13 }
            color: Tema.tx
            selectionColor: Tema.destaque
            selectedTextColor: "#FFFFFF"
            clip: true
            onAccepted: if (l.editando >= 0) l.renomear(l.editando, text)
            Keys.onEscapePressed: { l.editando = -1; l.forceActiveFocus() }
            onActiveFocusChanged: if (!activeFocus && l.editando >= 0 && editor.visible) l.renomear(l.editando, text)
        }
    }
}
