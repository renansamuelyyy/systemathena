import QtQuick
import QtQuick.Effects

// Um item na grade (desenho): célula de 132 px de altura, 6 px em cima, caixa do ícone de 78 px (ícone de 74,
// foto de 76 × 56 com borda branca de 3 px e sombra), 7 px, nome. Escolhido: fundo da célula (cantos 12)
// e o nome na cor de destaque.
Item {
    id: c
    // do modelo
    required property int index
    required property string nome
    required property url url
    required property string icone
    required property bool ehPasta
    required property bool ehImagem
    required property string caminho
    required property bool selecionado
    required property bool oculto
    required property var etiquetas

    property bool editando: false
    property bool alvoDeSoltura: false
    signal renomeado(string novo)
    signal edicaoCancelada()

    function tocarMotion() { motion.tocar() }

    // fundo da célula escolhida (a célula inteira, cantos 12)
    Rectangle {
        anchors.fill: parent
        radius: 12
        color: c.alvoDeSoltura ? Qt.rgba(Tema.destaque.r, Tema.destaque.g, Tema.destaque.b, .14) : (c.selecionado ? Tema.celulaSel : "transparent")
        border { width: c.alvoDeSoltura ? 1.5 : 0; color: Tema.destaque }
    }

    // caixa do ícone: 78 × 78, 6 px abaixo do topo
    Item {
        id: caixa
        x: Math.round((c.width - 78) / 2); y: 6
        width: 78; height: 78
        opacity: c.oculto ? .55 : 1

        Image {
            id: icone
            visible: !c.ehImagem || foto.status !== Image.Ready
            anchors.centerIn: parent
            width: 74; height: 74
            sourceSize: Qt.size(148, 148)
            source: "image://icone/" + c.icone
            asynchronous: true
            smooth: true
            mipmap: true
        }
        PastaMotion { id: motion; anchors.fill: icone; alvo: icone }

        // foto: 76 × 56, cantos 6, borda branca de 3 px e sombra 0 2px 6px rgba(0,0,0,.25)
        Item {
            visible: c.ehImagem && foto.status === Image.Ready
            anchors.centerIn: parent
            width: 76; height: 56
            Rectangle {
                id: moldura
                anchors.fill: parent; anchors.margins: -3
                radius: 9
                color: "#FFFFFF"
                layer.enabled: parent.visible
                layer.effect: MultiEffect { shadowEnabled: true; shadowColor: Qt.rgba(0, 0, 0, .25); shadowVerticalOffset: 2; shadowBlur: .5; blurMax: 12; autoPaddingEnabled: true }
            }
            Image {
                id: foto
                anchors.fill: parent
                source: c.ehImagem ? "image://miniatura/" + encodeURIComponent(c.caminho) : ""
                sourceSize: Qt.size(152, 112)
                asynchronous: true
                cache: true
                smooth: true
                visible: false
            }
            Rectangle { id: recorte; anchors.fill: parent; radius: 6; visible: false; layer.enabled: true }
            MultiEffect { anchors.fill: parent; source: foto; maskEnabled: true; maskSource: recorte; maskThresholdMin: .5; maskSpreadAtMin: 1 }
        }
    }

    // etiquetas: bolinhas de 8 px antes do nome (como no desenho da lateral)
    Row {
        visible: c.etiquetas.length > 0 && !c.editando
        anchors { horizontalCenter: parent.horizontalCenter; top: caixa.bottom; topMargin: -4 }
        spacing: -3
        Repeater {
            model: c.etiquetas
            delegate: Rectangle {
                required property var modelData
                width: 9; height: 9; radius: 4.5
                color: modelData
                border { width: 1.5; color: Tema.conteudo }
            }
        }
    }

    // nome (7 px abaixo da caixa)
    Rotulo {
        id: rotulo
        visible: !c.editando
        anchors.horizontalCenter: parent.horizontalCenter
        y: caixa.y + 78 + 7
        texto: c.nome
        escolhido: c.selecionado
        cor: c.oculto ? Tema.tx2 : Tema.tx
    }

    // renomear no lugar: o nome vira um campo (Enter confirma, Esc desiste)
    Rectangle {
        id: campo
        visible: c.editando
        anchors.horizontalCenter: parent.horizontalCenter
        y: caixa.y + 78 + 5
        width: 124
        height: Math.max(20, entrada.contentHeight / 2 + 6)
        radius: 5
        color: Tema.conteudo
        border { width: 1.5; color: Tema.destaque }
        Item {
            anchors.fill: parent; anchors.margins: 4
            clip: true
            TextEdit {
                id: entrada
                width: parent.width * 2
                scale: .5
                transformOrigin: Item.TopLeft
                font { family: Tema.fonte; pixelSize: 25 }
                color: Tema.tx
                selectionColor: Tema.destaque
                selectedTextColor: "#FFFFFF"
                horizontalAlignment: TextEdit.AlignHCenter
                wrapMode: TextEdit.WrapAtWordBoundaryOrAnywhere
                Keys.onReturnPressed: (e) => { e.accepted = true; c.renomeado(text) }
                Keys.onEnterPressed: (e) => { e.accepted = true; c.renomeado(text) }
                Keys.onEscapePressed: (e) => { e.accepted = true; c.edicaoCancelada() }
                onActiveFocusChanged: if (!activeFocus && c.editando) c.renomeado(text)
            }
        }
    }
    function comecarEdicao() {
        entrada.text = c.nome
        entrada.forceActiveFocus()
        // escolhe o nome sem a extensão (como no KDE e no macOS)
        const p = c.ehPasta ? -1 : c.nome.lastIndexOf(".")
        entrada.select(0, p > 0 ? p : c.nome.length)
    }
    onEditandoChanged: { console.warn("athena-arquivos: editando", c.index, c.editando); if (editando) comecarEdicao() }
    // a célula pode nascer já editando (pasta nova que entrou na lista depois do pedido)
    Component.onCompleted: if (editando) Qt.callLater(comecarEdicao)

    readonly property Item areaDoIcone: caixa
    readonly property Item areaDoNome: rotulo
}
