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

    required property bool ehVideo
    property real tam: 78             // lado da caixa do ícone (zoom): 78 é o do desenho
    readonly property real k: tam / 78
    readonly property bool temMini: ehImagem || ehVideo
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
        x: Math.round((c.width - c.tam) / 2); y: 6
        width: c.tam; height: c.tam
        opacity: c.oculto ? .55 : 1

        Image {
            id: icone
            visible: !c.temMini || foto.status !== Image.Ready
            anchors.centerIn: parent
            width: Math.round(74 * c.k); height: width
            sourceSize: Qt.size(width * 2, width * 2)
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
            visible: c.temMini && foto.status === Image.Ready
            anchors.centerIn: parent
            width: Math.round(76 * c.k); height: Math.round(56 * c.k)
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
                source: c.ehImagem ? "image://miniatura/" + encodeURIComponent(c.caminho) : c.ehVideo ? "image://miniatura/video:" + encodeURIComponent(c.caminho) : ""
                sourceSize: Qt.size(Math.round(152 * c.k), Math.round(112 * c.k))
                asynchronous: true
                cache: true
                smooth: true
                visible: false
            }
            Rectangle { id: recorte; anchors.fill: parent; radius: 6; visible: false; layer.enabled: true }
            MultiEffect { anchors.fill: parent; source: foto; maskEnabled: true; maskSource: recorte; maskThresholdMin: .5; maskSpreadAtMin: 1 }
            // vídeo: o triângulo de tocar no canto
            Rectangle {
                visible: c.ehVideo
                readonly property int l: Math.round(Math.max(16, Math.min(34, 20 * c.k)))
                anchors { left: parent.left; bottom: parent.bottom; margins: Math.round(4 * Math.min(2, c.k)) }
                width: l; height: l; radius: l / 2; color: Qt.rgba(0, 0, 0, .58)
                Simbolo { anchors.centerIn: parent; anchors.horizontalCenterOffset: parent.l * .04; nome: "play"; tamanho: Math.round(parent.l * .56); cor: "#FFFFFF" }
            }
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
        y: caixa.y + c.tam + 7
        largura: Math.max(96, Math.min(c.width - 6, Math.max(128, c.tam + 30)))
        texto: c.nome
        escolhido: c.selecionado
        cor: c.oculto ? Tema.tx2 : Tema.tx
    }

    readonly property Item areaDoIcone: caixa
    readonly property Item areaDoNome: rotulo
}
