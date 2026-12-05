import QtQuick

// Uma peça do ícone (imagem já com a sombra), com o movimento: escala e giro em torno de (ox, oy), depois desloca.
// Unidades do desenho: 0..1024.
Image {
    id: peca
    required property real k          // tamanho / 1024
    property var p: ({})              // tx, ty, rot, sx, sy, ox, oy, op, gv
    property var degrade: null        // [ya, yb]: com gv > 0, o topo da peça se apaga aos poucos
    property bool revelar: false      // com rx < 1024, só aparece até x = rx (traço sendo escrito); com lx > 0, só a partir de lx
    layer.enabled: (degrade !== null && (p.gv || 0) > 0) || (revelar && ((p.rx !== undefined && p.rx < 1024) || (p.lx || 0) > 0))
    layer.effect: ShaderEffect {
        property real gv: peca.p.gv || 0
        property real ya: peca.degrade ? peca.degrade[0] : 0
        property real yb: peca.degrade ? peca.degrade[1] : 1
        property real rx: peca.revelar && peca.p.rx !== undefined ? peca.p.rx : 4096
        property real lx: peca.revelar && peca.p.lx !== undefined ? peca.p.lx : 0
        property real lw: peca.revelar && peca.p.lw !== undefined ? peca.p.lw : 8
        fragmentShader: Qt.resolvedUrl("shaders/degrade.frag.qsb")
    }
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
