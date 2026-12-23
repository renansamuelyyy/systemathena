import QtQuick

// Moldura do corte: cantos e lados para puxar, por dentro arrasta. "trava": proporção (0 = livre)
Item {
    id: c
    property real trava: 0
    readonly property rect r: Edicao.corte
    readonly property real x0: r.x * width
    readonly property real y0: r.y * height
    readonly property real w0: r.width * width
    readonly property real h0: r.height * height
    function por(x, y, w, h) { Edicao.corte = Qt.rect(x / width, y / height, w / width, h / height) }
    // o maior retângulo nessa proporção dentro do corte de agora (pelo meio)
    function encaixar(p) {
        if (!(p > 0)) return
        const cx = x0 + w0 / 2, cy = y0 + h0 / 2
        let w = w0, h = w / p
        if (h < h0) { h = h0; w = h * p }                       // cresce até onde a foto deixa
        const k = Math.min(1, width / w, height / h); w *= k; h *= k
        por(Math.max(0, Math.min(width - w, cx - w / 2)), Math.max(0, Math.min(height - h, cy - h / 2)), w, h)
        Edicao.passo()
    }
    component Escuro: Rectangle { color: Qt.rgba(14 / 255, 15 / 255, 19 / 255, .66) }
    Escuro { width: c.width; height: c.y0 }
    Escuro { y: c.y0 + c.h0; width: c.width; height: c.height - y }
    Escuro { y: c.y0; width: c.x0; height: c.h0 }
    Escuro { x: c.x0 + c.w0; y: c.y0; width: c.width - x; height: c.h0 }
    Rectangle {
        x: c.x0; y: c.y0; width: c.w0; height: c.h0
        color: "transparent"; border { width: 1.5; color: "#FFFFFF" }
        Repeater { model: 2; delegate: Rectangle { required property int index; x: parent.width * (index + 1) / 3; width: 1; height: parent.height; color: Qt.rgba(1, 1, 1, .34) } }
        Repeater { model: 2; delegate: Rectangle { required property int index; y: parent.height * (index + 1) / 3; height: 1; width: parent.width; color: Qt.rgba(1, 1, 1, .34) } }
        MouseArea {
            anchors.fill: parent; preventStealing: true; cursorShape: Qt.SizeAllCursor
            property real ax; property real ay; property real ox; property real oy
            onPressed: (e) => { const p = mapToItem(c, e.x, e.y); ax = p.x; ay = p.y; ox = c.x0; oy = c.y0 }
            onPositionChanged: (e) => { const p = mapToItem(c, e.x, e.y), w = c.w0, h = c.h0; c.por(Math.max(0, Math.min(c.width - w, ox + p.x - ax)), Math.max(0, Math.min(c.height - h, oy + p.y - ay)), w, h) }
            onReleased: Edicao.passo()
        }
    }
    Repeater {
        // -1 = esquerda/cima, 1 = direita/baixo, 0 = não mexe nesse sentido
        model: [[-1, -1], [1, -1], [-1, 1], [1, 1], [0, -1], [0, 1], [-1, 0], [1, 0]]
        delegate: Item {
            id: g
            required property var modelData
            readonly property int hx: modelData[0]
            readonly property int hy: modelData[1]
            readonly property bool canto: hx !== 0 && hy !== 0
            x: c.x0 + c.w0 * (hx + 1) / 2 - width / 2; y: c.y0 + c.h0 * (hy + 1) / 2 - height / 2
            width: canto ? 30 : hx ? 22 : Math.max(20, c.w0 - 50); height: canto ? 30 : hy ? 22 : Math.max(20, c.h0 - 50)
            Rectangle { visible: g.canto; x: g.hx < 0 ? 12 : 0; y: g.hy < 0 ? 12 : 15; width: 18; height: 4; radius: 2; color: "#FFFFFF" }
            Rectangle { visible: g.canto; x: g.hx < 0 ? 12 : 15; y: g.hy < 0 ? 12 : 0; width: 4; height: 18; radius: 2; color: "#FFFFFF" }
            Rectangle { visible: !g.canto; anchors.centerIn: parent; width: g.hx ? 4 : 26; height: g.hy ? 4 : 26; radius: 2; color: "#FFFFFF" }
            MouseArea {
                anchors.fill: parent; preventStealing: true
                cursorShape: g.canto ? (g.hx === g.hy ? Qt.SizeFDiagCursor : Qt.SizeBDiagCursor) : g.hx ? Qt.SizeHorCursor : Qt.SizeVerCursor
                property rect b
                onPressed: b = Qt.rect(c.x0, c.y0, c.w0, c.h0)
                onPositionChanged: (e) => {
                    const p = mapToItem(c, e.x, e.y), min = 28
                    let l = b.x, t = b.y, r = b.x + b.width, f = b.y + b.height
                    const px = Math.max(0, Math.min(c.width, p.x)), py = Math.max(0, Math.min(c.height, p.y))
                    if (g.hx < 0) l = Math.min(px, r - min); if (g.hx > 0) r = Math.max(px, l + min)
                    if (g.hy < 0) t = Math.min(py, f - min); if (g.hy > 0) f = Math.max(py, t + min)
                    let w = r - l, h = f - t
                    if (c.trava > 0) {
                        // o canto (ou o lado) oposto fica parado e a proporção não muda
                        const maxW = g.hx < 0 ? r : g.hx > 0 ? c.width - l : 2 * Math.min(b.x + b.width / 2, c.width - b.x - b.width / 2)
                        const maxH = g.hy < 0 ? f : g.hy > 0 ? c.height - t : 2 * Math.min(b.y + b.height / 2, c.height - b.y - b.height / 2)
                        w = g.canto ? Math.max(w, h * c.trava) : g.hx ? w : h * c.trava
                        w = Math.min(w, maxW, maxH * c.trava); h = w / c.trava
                        if (g.hx < 0) l = r - w; else if (g.hx === 0) l = b.x + b.width / 2 - w / 2
                        if (g.hy < 0) t = f - h; else if (g.hy === 0) t = b.y + b.height / 2 - h / 2
                    }
                    c.por(l, t, w, h)
                }
                onReleased: Edicao.passo()
            }
        }
    }
}
