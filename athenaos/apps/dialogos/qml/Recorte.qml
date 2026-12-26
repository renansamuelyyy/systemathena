import QtQuick
import QtQuick.Window

// "Um pedaço": a foto da tela, onde a pessoa arrasta para marcar. Dá para mover, puxar pelos cantos e pelos lados
Item {
    id: r
    property var telas: []
    property int vez: 0
    property real altura: 410
    property int qual: 0
    readonly property var t: telas[qual] || ({ w: 16, h: 9, x: 0, y: 0, escala: 1, nome: "" })
    readonly property real razao: Math.min(width / t.w, altura / t.h)          // da tela de verdade para a foto
    readonly property bool valendo: marca.width / razao >= 64 && marca.height / razao >= 64
    signal aceitar()
    height: Math.round(t.h * razao)
    activeFocusOnTab: visible
    onQualChanged: marca.zerar()
    function par(v) { return Math.round(v / 2) * 2 }
    function fonte() { const x = par(marca.x / razao), y = par(marca.y / razao); return { tipo: "pedaco", tela: t.nome, x: t.x + x, y: t.y + y, w: Math.min(par(marca.width / razao), t.w - x), h: Math.min(par(marca.height / razao), t.h - y), escala: t.escala } }
    Keys.onPressed: (e) => {
        const p = (e.modifiers & Qt.ShiftModifier ? 1 : 10) * razao; e.accepted = true
        if (e.key === Qt.Key_Return || e.key === Qt.Key_Enter) return aceitar()
        if (!valendo) { e.accepted = false; return }
        if (e.key === Qt.Key_Left) marca.x = Math.max(0, marca.x - p); else if (e.key === Qt.Key_Right) marca.x = Math.min(q.width - marca.width, marca.x + p)
        else if (e.key === Qt.Key_Up) marca.y = Math.max(0, marca.y - p); else if (e.key === Qt.Key_Down) marca.y = Math.min(q.height - marca.height, marca.y + p); else e.accepted = false
    }
    Item {
        id: q
        anchors.horizontalCenter: parent.horizontalCenter
        width: Math.round(r.t.w * r.razao); height: r.height
        Rectangle { anchors.fill: parent; radius: 12; color: Tema.escuro ? "#15171D" : "#DDE1E8" }
        Image { anchors.fill: parent; cache: false; visible: Partilha.temImagem(r.t.nome) || r.vez > 0; sourceSize: Qt.size(width * Screen.devicePixelRatio, height * Screen.devicePixelRatio); source: r.visible && r.t.nome ? "image://captura/" + Math.round(12 * Screen.devicePixelRatio) + "/" + encodeURIComponent(r.t.nome) + "?" + r.qual + "-" + r.vez : "" }
        // o que fica de fora escurece
        Rectangle { visible: !r.valendo && !area.pressed; anchors.fill: parent; radius: 12; color: Qt.rgba(10 / 255, 12 / 255, 22 / 255, .38) }
        Item { anchors.fill: parent; visible: marca.width > 0; clip: true
            component F: Rectangle { color: Qt.rgba(10 / 255, 12 / 255, 22 / 255, .55) }
            F { width: parent.width; height: marca.y; topLeftRadius: 12; topRightRadius: 12 }
            F { y: marca.y + marca.height; width: parent.width; height: parent.height - y; bottomLeftRadius: 12; bottomRightRadius: 12 }
            F { y: marca.y; width: marca.x; height: marca.height }
            F { x: marca.x + marca.width; y: marca.y; width: parent.width - x; height: marca.height } }
        Rectangle { id: dica; visible: marca.width === 0 && !area.pressed; anchors.centerIn: parent; width: dt.implicitWidth + 32; height: 36; radius: 18; color: Qt.rgba(28 / 255, 30 / 255, 38 / 255, .86)
            Texto { id: dt; anchors.centerIn: parent; text: "Arraste para marcar o pedaço que vai aparecer"; tamanho: 13.5; peso: 500; cor: "#FFFFFF" } }
        MouseArea {
            id: area
            anchors.fill: parent; cursorShape: Qt.CrossCursor; preventStealing: true
            property real ax; property real ay
            function l(v, m) { return Math.max(0, Math.min(m, v)) }
            onPressed: (e) => { r.forceActiveFocus(); ax = l(e.x, width); ay = l(e.y, height); marca.x = ax; marca.y = ay; marca.width = 0; marca.height = 0 }
            onPositionChanged: (e) => { if (!pressed) return; const x = l(e.x, width), y = l(e.y, height); marca.x = Math.min(ax, x); marca.y = Math.min(ay, y); marca.width = Math.abs(x - ax); marca.height = Math.abs(y - ay) }
            onReleased: if (!r.valendo) marca.zerar()
        }
        Item {
            id: marca
            function zerar() { x = 0; y = 0; width = 0; height = 0 }
            visible: width > 0
            Rectangle { anchors { fill: parent; margins: -1 } color: "transparent"; border { width: 2; color: "#FFFFFF" } }
            MouseArea { anchors.fill: parent; enabled: r.valendo && !area.pressed; cursorShape: Qt.SizeAllCursor; preventStealing: true; drag { target: marca; minimumX: 0; minimumY: 0; maximumX: q.width - marca.width; maximumY: q.height - marca.height; threshold: 0 } onPressed: r.forceActiveFocus(); onDoubleClicked: r.aceitar() }
            Rectangle { visible: marca.width > 60; anchors.horizontalCenter: parent.horizontalCenter; y: marca.y + marca.height + 34 < q.height ? parent.height + 8 : parent.height - 34; width: tm.implicitWidth + 20; height: 26; radius: 13; color: Qt.rgba(28 / 255, 30 / 255, 38 / 255, .9)
                Texto { id: tm; anchors.centerIn: parent; tamanho: 12.5; peso: 500; cor: "#FFFFFF"; text: { const f = marca.width >= 0 && marca.height >= 0 ? r.fonte() : null; return f ? Math.round(f.w * f.escala) + " × " + Math.round(f.h * f.escala) : "" } } }
            Repeater {      // oito alças: h e v dizem que lados cada uma puxa
                model: r.valendo && !area.pressed ? [[-1, -1], [0, -1], [1, -1], [1, 0], [1, 1], [0, 1], [-1, 1], [-1, 0]] : []
                delegate: Rectangle { required property var modelData; readonly property int h: modelData[0]; readonly property int v: modelData[1]; width: 11; height: 11; radius: 5.5; color: "#FFFFFF"; border { width: 1; color: Qt.rgba(0, 0, 0, .25) }
                    x: (h + 1) / 2 * marca.width - 5.5; y: (v + 1) / 2 * marca.height - 5.5
                    MouseArea { anchors { fill: parent; margins: -6 } preventStealing: true; cursorShape: parent.h === 0 ? Qt.SizeVerCursor : parent.v === 0 ? Qt.SizeHorCursor : parent.h === parent.v ? Qt.SizeFDiagCursor : Qt.SizeBDiagCursor
                        property real e0; property real d0; property real c0; property real b0; property real mx; property real my
                        onPressed: (e) => { const g = mapToItem(q, e.x, e.y); mx = g.x; my = g.y; e0 = marca.x; c0 = marca.y; d0 = marca.x + marca.width; b0 = marca.y + marca.height; r.forceActiveFocus() }
                        onPositionChanged: (e) => { const g = mapToItem(q, e.x, e.y), m = 64 * r.razao; let a = e0, b = c0, c = d0, d = b0
                            if (parent.h < 0) a = Math.max(0, Math.min(d0 - m, e0 + g.x - mx)); if (parent.h > 0) c = Math.min(q.width, Math.max(e0 + m, d0 + g.x - mx))
                            if (parent.v < 0) b = Math.max(0, Math.min(b0 - m, c0 + g.y - my)); if (parent.v > 0) d = Math.min(q.height, Math.max(c0 + m, b0 + g.y - my))
                            marca.x = a; marca.y = b; marca.width = c - a; marca.height = d - b } } } }
        }
        Segmentos { visible: r.telas.length > 1; anchors { top: parent.top; horizontalCenter: parent.horizontalCenter; topMargin: 10 } color: Tema.escuro ? "#33363F" : "#E9ECF1"; opcoes: r.telas.map((x) => x.rotulo); atual: r.qual; onEscolhido: (i) => r.qual = i }
        Rectangle { anchors { fill: parent; margins: -3 } visible: r.activeFocus && Dialogo.teclado; radius: 15; color: "transparent"; border { width: 2; color: Tema.destaque } }
    }
    Accessible.role: Accessible.Graphic; Accessible.name: "Pedaço da tela"
}
