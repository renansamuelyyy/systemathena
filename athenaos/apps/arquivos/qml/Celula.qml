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
    property bool novo: false        // acabou de ser extraído ou criado (desenho "Uso de verdade", prancha 3)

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
        // selo "Novo": verde, 16 px de altura, cantos 8, texto 10/600 branco, no canto de cima à direita do ícone
        Rectangle {
            visible: c.novo
            z: 5
            anchors { right: parent.right; rightMargin: -10; top: parent.top; topMargin: -2 }
            height: 16; width: seloNovo.implicitWidth + 12; radius: 8
            color: "#34C759"
            Texto { id: seloNovo; anchors.centerIn: parent; text: "Novo"; tamanho: 10; peso: 600; cor: "#FFFFFF" }
        }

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

    readonly property Item areaDoIcone: caixa
    readonly property Item areaDoNome: rotulo
}
