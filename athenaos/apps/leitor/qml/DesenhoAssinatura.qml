import QtQuick
import QtQuick.Shapes

Shape {
    id: s
    property var a: ({ tracos: [] })
    preferredRendererType: Shape.CurveRenderer
    ShapePath { strokeColor: "#1F3C88"; strokeWidth: 1.8; fillColor: "transparent"; capStyle: ShapePath.RoundCap; joinStyle: ShapePath.RoundJoin; PathMultiline { paths: s.a.tracos.map((t) => { const r = []; for (let i = 0; i + 1 < t.length; i += 2) r.push(Qt.point(t[i] * s.width, t[i + 1] * s.height)); return r }) } }
}
