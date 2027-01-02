import QtQuick
import QtQuick.Shapes

// Desenhar a assinatura uma vez; ela fica guardada para as próximas
Folha {
    id: f
    largura: 540
    signal pronta(var a)
    property var tracos: []
    property var agora: []
    function abrir() { tracos = []; agora = []; aberta = true; forceActiveFocus() }
    // tira os quinas do movimento da mão
    function macio(t) { let p = t; for (let k = 0; k < 2 && p.length > 2; ++k) { const r = [p[0]]; for (let i = 0; i + 1 < p.length; ++i) { const a = p[i], b = p[i + 1]; r.push(Qt.point(a.x * .75 + b.x * .25, a.y * .75 + b.y * .25), Qt.point(a.x * .25 + b.x * .75, a.y * .25 + b.y * .75)) } r.push(p[p.length - 1]); p = r } return p }
    function fechar() {
        let x0 = 1e9, y0 = 1e9, x1 = -1e9, y1 = -1e9; for (const t of tracos) for (const p of t) { x0 = Math.min(x0, p.x); y0 = Math.min(y0, p.y); x1 = Math.max(x1, p.x); y1 = Math.max(y1, p.y) }
        const w = Math.max(8, x1 - x0), h = Math.max(8, y1 - y0), a = { prop: w / h, tracos: tracos.map((t) => { const r = []; for (const p of t) r.push(Math.round((p.x - x0) / w * 1e4) / 1e4, Math.round((p.y - y0) / h * 1e4) / 1e4); return r }) }
        aberta = false; pronta(a)
    }
    onFora: aberta = false
    onAbertaChanged: Uso.desenhando = aberta
    chave: () => String(tracos.length); mudou: () => tracos.length > 0                // o desenho também não se perde num clique torto
    Texto { text: "Sua assinatura"; tamanho: 16; peso: 700 }
    Texto { width: parent.width; wrapMode: Text.WordWrap; tamanho: 13; alturaLinha: 19; cor: Tema.tx62; text: "Desenhe com o mouse, o touchpad ou o dedo. É o desenho da assinatura, e não um certificado digital" }
    Rectangle {
        width: parent.width; height: 210; radius: 12; color: "#FFFFFF"; border { width: 1; color: Tema.escuro ? "transparent" : Qt.rgba(0, 0, 0, .1) }
        Rectangle { x: 30; y: 156; width: parent.width - 60; height: 1; color: Qt.rgba(28 / 255, 31 / 255, 38 / 255, .18) }
        Texto { visible: !f.tracos.length && !f.agora.length; anchors { horizontalCenter: parent.horizontalCenter } y: 166; text: "Assine aqui em cima da linha"; tamanho: 12.5; cor: "#8A8D96" }
        Shape { anchors.fill: parent; preferredRendererType: Shape.CurveRenderer
            ShapePath { strokeColor: "#1F3C88"; strokeWidth: 3; fillColor: "transparent"; capStyle: ShapePath.RoundCap; joinStyle: ShapePath.RoundJoin; PathMultiline { paths: f.agora.length > 1 ? f.tracos.concat([f.agora]) : f.tracos } } }
        MouseArea { anchors.fill: parent; cursorShape: Qt.CrossCursor; preventStealing: true
            onPressed: (e) => f.agora = [Qt.point(e.x, e.y)]
            onPositionChanged: (e) => { const l = f.agora, u = l[l.length - 1], x = Math.max(3, Math.min(width - 3, e.x)), y = Math.max(3, Math.min(height - 3, e.y)); if (!u || Math.abs(x - u.x) + Math.abs(y - u.y) < 2.5) return; f.agora = l.concat([Qt.point(x, y)]) }
            onReleased: { if (f.agora.length === 1) { const p = f.agora[0]; f.tracos = f.tracos.concat([[p, Qt.point(p.x + 1, p.y + 1)]]) } else if (f.agora.length > 1) f.tracos = f.tracos.concat([f.macio(f.agora)]); f.agora = [] } }
    }
    Item { width: parent.width; height: 30
        Acao { height: 30; width: implicitWidth; secundario: true; ativo: f.tracos.length > 0; texto: "Limpar"; onClicado: f.tracos = [] }
        Row { anchors.right: parent.right; spacing: 8; Acao { implicitHeight: 30; secundario: true; texto: "Cancelar"; onClicado: f.aberta = false } Acao { implicitHeight: 30; ativo: f.tracos.length > 0; texto: "Usar"; onClicado: f.fechar() } } }
}
