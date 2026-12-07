import QtQuick

// Texto em tamanho fracionado (12,5 px, 11,5 px do desenho): o Qt só aceita pixels inteiros, então desenha no
// dobro (25, 23 px) e reduz à metade — fica no tamanho exato.
Item {
    id: t
    property alias text: txt.text
    property real tamanho: 12.5
    property int peso: 400
    property color cor: "white"
    property alias elide: txt.elide
    property alias wrapMode: txt.wrapMode
    property alias maximumLineCount: txt.maximumLineCount
    property alias horizontalAlignment: txt.horizontalAlignment
    implicitWidth: txt.implicitWidth / 2
    implicitHeight: txt.implicitHeight / 2
    height: implicitHeight
    Text {
        renderType: Text.CurveRendering
        id: txt
        width: t.width * 2
        scale: .5
        transformOrigin: Item.TopLeft
        color: t.cor
        textFormat: Text.PlainText
        font { family: "Inter"; pixelSize: Math.round(t.tamanho * 2); weight: t.peso }
    }
}
