import QtQuick
import QtQuick.Shapes

// Gráfico de linha do desenho: linha de 1,8 px e área embaixo com 14% da cor
Shape {
    id: c
    property var valores: []
    property real maximo: 100
    property color cor: "#0A84FF"
    property bool preencher: true
    property real espessura: 1.8
    preferredRendererType: Shape.CurveRenderer
    readonly property string caminho: {
        const n = valores.length
        if (n < 2 || width <= 0) return ""
        const m = maximo > 0 ? maximo : 1
        let s = ""
        for (let i = 0; i < n; i++) {
            const x = i * width / (n - 1)
            const y = height - Math.max(0, Math.min(1, valores[i] / m)) * (height - espessura) - espessura / 2
            s += (i ? " L " : "M ") + x.toFixed(2) + " " + y.toFixed(2)
        }
        return s
    }
    ShapePath {
        strokeWidth: -1
        fillColor: c.preencher && c.caminho ? Qt.rgba(c.cor.r, c.cor.g, c.cor.b, .14) : "transparent"
        PathSvg { path: c.caminho ? c.caminho + " L " + c.width + " " + c.height + " L 0 " + c.height + " Z" : "" }
    }
    ShapePath {
        strokeColor: c.caminho ? c.cor : "transparent"
        strokeWidth: c.espessura
        fillColor: "transparent"
        joinStyle: ShapePath.RoundJoin
        capStyle: ShapePath.RoundCap
        PathSvg { path: c.caminho }
    }
}
