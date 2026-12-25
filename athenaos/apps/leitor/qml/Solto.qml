import QtQuick
import QtQuick.Shapes

// Texto ou assinatura solto em cima da página: arrasta, muda de tamanho e de cor, apaga. Ao largar, vira parte do PDF.
Item {
    id: s
    property var v
    property bool ativo: false
    property bool esperando: false      // já entregue; fica até a página redesenhada chegar
    property int pagina: 0
    property string nome; property string tipo; property var tracos: []
    property color cor: "#1C1F26"
    property real tam: 13
    property real grossura: 1.7
    property real rx; property real ry; property real rw: .1; property real rh: .1
    property real ultimoTam: 13
    property color ultimaCor: "#1C1F26"
    readonly property bool texto: tipo === "texto"
    readonly property real pw: v.nPag ? v.larg[pagina] * v.esc : 1
    readonly property real ph: v.nPag ? v.alt[pagina] * v.esc : 1
    visible: ativo || esperando; z: 20
    x: v.nPag ? v.xPag(pagina) + rx * pw : 0; y: v.nPag ? v.topo(pagina) + ry * ph : 0
    width: texto ? Math.max(tam * v.esc * .6, ed.width) : rw * pw; height: texto ? ed.height : rh * ph

    function receber(m, novo) {
        if (ativo) largar(); esperando = false
        pagina = m.pagina; nome = m.nome; tipo = m.tipo; cor = m.cor; tam = m.tam; grossura = m.grossura; tracos = m.tracos || []; rx = m.x; ry = m.y; rw = m.w; rh = m.h; ed.text = m.texto || ""; novoTexto = novo; ativo = true
        if (texto && novo) { ed.forceActiveFocus() } else forceActiveFocus()
    }
    property bool novoTexto: false
    component Letrona: Rectangle { id: le; property int tam; signal clicado(); width: 28; height: 28; radius: 8; color: ml.containsMouse ? Tema.seg : "transparent"; Texto { anchors.centerIn: parent; text: "A"; tamanho: le.tam; peso: 600 } MouseArea { id: ml; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: le.clicado() } }
    function dados(some) { return { pagina: pagina, nome: nome, tipo: tipo, texto: ed.text.replace(/\s+$/, ""), tam: tam, cor: cor, grossura: grossura, tracos: tracos, x: rx, y: ry, w: texto ? Math.min(1 - rx, (ed.width * 1.06 + 4 * v.esc) / pw) : rw, h: texto ? ed.height / ph : rh, apagar: some } }
    function largar() { if (!ativo) return; const d = dados(false); if (texto) { ultimoTam = tam; ultimaCor = cor } ativo = false; esperando = !texto || d.texto !== ""; some.restart(); v.forceActiveFocus(); v.doc.soltar(d) }
    function apagar() { if (!ativo) return; const d = dados(true); ativo = false; v.forceActiveFocus(); v.doc.soltar(d) }
    function chegou(p) { if (esperando && p === pagina) esperando = false }
    Timer { id: some; interval: 1500; onTriggered: s.esperando = false }
    function mover(dx, dy) { rx = Math.max(0, Math.min(1 - Math.min(1, width / pw), rx + dx)); ry = Math.max(0, Math.min(1 - Math.min(1, height / ph), ry + dy)) }

    Rectangle { visible: s.ativo; anchors { fill: parent; margins: -6 } color: Qt.rgba(52 / 255, 120 / 255, 246 / 255, .05); radius: 5; border { width: 1.5; color: Tema.destaque } }
    MouseArea { id: pega; enabled: s.ativo; anchors { fill: parent; margins: -10 } cursorShape: Qt.SizeAllCursor; preventStealing: true; property real x0; property real y0; onPressed: (e) => { x0 = e.x; y0 = e.y; if (!s.texto) s.forceActiveFocus() } onPositionChanged: (e) => s.mover((e.x - x0) / s.pw, (e.y - y0) / s.ph) }
    TextEdit {
        id: ed
        visible: s.texto; enabled: s.ativo
        readonly property real maximo: (1 - s.rx) * s.pw - 4
        width: Math.min(implicitWidth, maximo); wrapMode: implicitWidth > maximo ? TextEdit.Wrap : TextEdit.NoWrap
        textFormat: TextEdit.PlainText; font { family: "Liberation Sans"; pixelSize: Math.max(1, s.tam * s.v.esc) } color: s.cor; selectByMouse: true; selectionColor: "#C9DEFF"; selectedTextColor: s.cor
        Keys.onPressed: (e) => { if (e.key === Qt.Key_Escape) { s.largar(); e.accepted = true } }
    }
    Shape {
        visible: !s.texto; anchors.fill: parent; preferredRendererType: Shape.CurveRenderer
        ShapePath { strokeColor: s.cor; strokeWidth: s.grossura * s.v.esc; fillColor: "transparent"; capStyle: ShapePath.RoundCap; joinStyle: ShapePath.RoundJoin; PathMultiline { paths: s.texto ? [] : s.tracos.map((t) => t.map((p) => Qt.point(p.x * s.width, p.y * s.height))) } }
    }
    Rectangle {     // canto que muda o tamanho
        visible: s.ativo && !s.texto; x: parent.width; y: parent.height; width: 13; height: 13; radius: 6.5; color: "#FFFFFF"; border { width: 2; color: Tema.destaque }
        MouseArea { anchors { fill: parent; margins: -8 } cursorShape: Qt.SizeFDiagCursor; preventStealing: true; onPositionChanged: (e) => { const w = Math.max(24, Math.min((1 - s.rx) * s.pw, mapToItem(s, e.x, e.y).x)), prop = (s.rw * s.pw) / (s.rh * s.ph); if (w / prop > (1 - s.ry) * s.ph) return; s.rw = w / s.pw; s.rh = w / prop / s.ph } }
    }
    Rectangle {     // botõezinhos
        visible: s.ativo; height: 40; width: l.width + 16; radius: 13; color: Tema.escuro ? "#2C2E38" : "#FFFFFF"; border { width: 1; color: Tema.escuro ? Qt.rgba(1, 1, 1, .1) : Qt.rgba(0, 0, 0, .09) }
        x: Math.max(8 - s.x + s.v.rolo.contentX, Math.min(-8, s.v.rolo.contentX + s.v.width - width - 12 - s.x)); y: s.y - s.v.rolo.contentY > 58 ? -54 : s.height + 16
        MouseArea { anchors.fill: parent }
        Row { id: l; x: 8; anchors.verticalCenter: parent.verticalCenter; spacing: 6
            Repeater { model: ["#1C1F26", "#1F3C88", "#C62828"]; delegate: Rectangle { required property string modelData; anchors.verticalCenter: parent.verticalCenter; width: 20; height: 20; radius: 10; color: modelData; border { width: Qt.colorEqual(s.cor, modelData) ? 0 : 0 } Rectangle { anchors { fill: parent; margins: -3 } radius: 13; color: "transparent"; border { width: 2; color: Tema.destaque } visible: Qt.colorEqual(s.cor, modelData) } MouseArea { anchors { fill: parent; margins: -3 } cursorShape: Qt.PointingHandCursor; onClicked: s.cor = modelData } } }
            Item { width: 2; height: 1 }
            Letrona { visible: s.texto; tam: 12; onClicado: s.tam = Math.max(6, s.tam - 1) }
            Letrona { visible: s.texto; tam: 18; onClicado: s.tam = Math.min(72, s.tam + 1) }
            BotaoTraco { traco: "lixo"; dica: "Apagar"; onClicado: s.apagar() }
            BotaoTraco { traco: "ok"; dica: "Pronto"; cor: Tema.destaque; onClicado: s.largar() }
        }
    }
    Keys.onPressed: (e) => {
        const d = e.modifiers & Qt.ShiftModifier ? 10 : 1; e.accepted = true
        if (e.key === Qt.Key_Escape || e.key === Qt.Key_Return) largar(); else if (e.key === Qt.Key_Delete || e.key === Qt.Key_Backspace) apagar(); else if (e.key === Qt.Key_Left) mover(-d / pw, 0); else if (e.key === Qt.Key_Right) mover(d / pw, 0); else if (e.key === Qt.Key_Up) mover(0, -d / ph); else if (e.key === Qt.Key_Down) mover(0, d / ph); else e.accepted = false
    }
}
