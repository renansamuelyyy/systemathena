import QtQuick

// Texto em tamanho fracionado (11,5 px, 12,5 px do desenho). O Qt arredonda a fonte para pixels inteiros
// (11 ou 13), o que deixa as linhas 4% mais curtas ou mais longas que no desenho; aqui o texto é desenhado
// no dobro do tamanho (23, 25 px, inteiros) e reduzido à metade: fica no tamanho exato, sem arredondar.
Item {
    id: t
    property alias text: txt.text
    property real tamanho: 13
    property int peso: 400
    property color cor: Tema.tx
    property alias elide: txt.elide
    property alias wrapMode: txt.wrapMode
    property alias horizontalAlignment: txt.horizontalAlignment
    property alias recursos: txt.font.features
    property alias sublinhado: txt.font.underline
    property real espaco: 0             // entre as letras, em px do desenho
    readonly property bool fracionado: Math.round(tamanho) !== tamanho
    readonly property real fator: fracionado ? .5 : 1
    property real leftPadding: 0
    property real topPadding: 0
    property real alturaLinha: 0        // entrelinha do desenho em px (0 = a da fonte)

    implicitWidth: txt.implicitWidth * fator + leftPadding
    implicitHeight: txt.implicitHeight * fator + topPadding
    height: implicitHeight

    Text {
        id: txt
        x: t.leftPadding; y: t.topPadding
        width: t.width > 0 ? (t.width - t.leftPadding) / t.fator : undefined
        scale: t.fator
        transformOrigin: Item.TopLeft
        renderType: t.fracionado || t.peso === 500 ? Text.QtRendering : Text.NativeRendering       // o peso 500 sai grosso demais no desenho nativo
        font { family: Tema.fonte; pixelSize: Math.round(t.tamanho / t.fator); weight: t.peso; letterSpacing: t.espaco / t.fator }
        color: t.cor
        lineHeightMode: t.alturaLinha > 0 ? Text.FixedHeight : Text.ProportionalHeight
        lineHeight: t.alturaLinha > 0 ? t.alturaLinha / t.fator : 1
    }
}
