import QtQuick

// Uma peça do ícone (imagem já com a sombra), com o movimento: escala e giro em torno de (ox, oy), depois desloca.
// Unidades do desenho: 0..1024.
Image {
    id: peca
    required property real k          // tamanho / 1024
    property var p: ({})              // tx, ty, rot, sx, sy, ox, oy, op
    width: parent ? parent.width : 0
    height: parent ? parent.height : 0
    sourceSize: Qt.size(width * Screen.devicePixelRatio, height * Screen.devicePixelRatio)
    smooth: true
    mipmap: true
    asynchronous: false
    cache: true
    opacity: p.op !== undefined ? p.op : 1
    transform: [
        Scale { origin.x: (peca.p.ox !== undefined ? peca.p.ox : 512) * peca.k; origin.y: (peca.p.oy !== undefined ? peca.p.oy : 512) * peca.k
                xScale: peca.p.sx !== undefined ? peca.p.sx : 1; yScale: peca.p.sy !== undefined ? peca.p.sy : 1 },
        Rotation { origin.x: (peca.p.ox !== undefined ? peca.p.ox : 512) * peca.k; origin.y: (peca.p.oy !== undefined ? peca.p.oy : 512) * peca.k
                   angle: peca.p.rot !== undefined ? peca.p.rot : 0 },
        Translate { x: (peca.p.tx !== undefined ? peca.p.tx : 0) * peca.k; y: (peca.p.ty !== undefined ? peca.p.ty : 0) * peca.k }
    ]
}
