import QtQuick

// Nome debaixo do ícone (desenho): 12,5 px, centralizado, até 128 px de largura, altura de linha 1,25,
// 1 px em cima e embaixo e 7 dos lados; escolhido = fundo da cor de destaque, texto branco, cantos 6.
// O Qt arredonda o tamanho da fonte para pixels inteiros: o texto é desenhado em 25 px e reduzido à metade.
Item {
    id: r
    property string texto
    property int largura: 128
    property bool escolhido: false
    property bool aberto: escolhido            // escolhido mostra o nome inteiro (até 4 linhas)
    property color cor: Tema.tx
    readonly property int maxLinhas: aberto ? 4 : 2
    readonly property real alturaLinha: 12.5 * 1.25

    width: largura
    implicitHeight: fundo.height

    Rectangle {
        id: fundo
        anchors.horizontalCenter: parent.horizontalCenter
        width: Math.min(r.largura, Math.round(txt.contentWidth / 2 + 14))
        height: Math.round(txt.lineCount * r.alturaLinha + 2)
        radius: 6
        color: r.escolhido ? Tema.destaque : "transparent"
    }
    Text {
        id: txt
        x: Math.round((r.width - (r.largura - 14)) / 2)
        y: 1
        width: (r.largura - 14) * 2
        scale: .5
        transformOrigin: Item.TopLeft
        text: r.texto
        horizontalAlignment: Text.AlignHCenter
        wrapMode: Text.WrapAtWordBoundaryOrAnywhere
        maximumLineCount: r.maxLinhas
        elide: Text.ElideRight
        lineHeightMode: Text.FixedHeight
        lineHeight: 25 * 1.25
        renderType: Text.QtRendering
        font { family: Tema.fonte; pixelSize: 25 }
        color: r.escolhido ? "#FFFFFF" : r.cor
    }
}
