import QtQuick
import QtQuick.Shapes
import "Simbolos.js" as Simbolos

// Símbolo da barra no tamanho certo (Simbolos.js, 1 unidade = 1 px): até quatro partes, [nome, opacidade]
Shape {
    id: s
    property color cor
    property var partes: []
    preferredRendererType: Shape.CurveRenderer
    component Parte: ShapePath {
        id: parte
        required property int n
        readonly property var p: s.partes.length > n ? s.partes[n] : null
        strokeColor: "transparent"
        fillColor: p ? (p[1] < 1 ? Qt.alpha(s.cor, p[1] * s.cor.a) : s.cor) : "transparent"
        fillRule: ShapePath.OddEvenFill
        PathSvg { path: parte.p ? Simbolos.d[parte.p[0]] : "M0 0" }
    }
    Parte { n: 0 }
    Parte { n: 1 }
    Parte { n: 2 }
    Parte { n: 3 }
}
