import QtQuick

// Trilho do tempo: anos e meses; clicar pula, arrastar passeia
Item {
    id: t
    property real onda: 0
    signal ir(real y, bool jaja)
    width: 46
    readonly property string agora: Grade.dataEm(onda + 40)
    readonly property var marcas: {
        // quando não cabem todos os meses, ficam os anos e alguns meses, bem espalhados
        const l = Grade.marcas, cabem = Math.max(3, Math.floor(height / 24))
        if (l.length <= cabem) return l
        const anos = l.filter(m => m.ano)
        if (anos.length >= cabem) { const p = Math.ceil(anos.length / cabem); return anos.filter((m, i) => i % p === 0) }
        const passo = Math.ceil((l.length - anos.length) / (cabem - anos.length))
        let k = 0
        return l.filter(m => { if (m.ano) { k = 0; return true } return (k++) % passo === 0 })
    }
    readonly property int atual: {
        // a marca do mês que está no alto da tela (ou a última antes dele)
        let r = -1
        for (let i = 0; i < marcas.length; i++) if (marcas[i].y <= onda + 44 && !marcas[i].ano) r = i
        return r >= 0 ? r : Math.min(1, marcas.length - 1)
    }
    readonly property real passo: marcas.length > 1 ? Math.min(48, (height - 22) / (marcas.length - 1)) : 0
    Repeater {
        model: t.marcas
        delegate: Item {
            required property var modelData
            required property int index
            readonly property bool atual: index === t.atual
            width: t.width; height: 22; y: index * t.passo
            Rectangle { visible: parent.atual; anchors { right: parent.right; rightMargin: 0; verticalCenter: parent.verticalCenter } width: rot.width + 14; height: 21; radius: 7; color: Qt.darker(Tema.destaque, 1.15) }
            Text {
                id: rot
                anchors { right: parent.right; rightMargin: 7; verticalCenter: parent.verticalCenter }
                text: modelData.texto
                font { family: Tema.fonte; pixelSize: 11; weight: modelData.ano ? 700 : parent.atual ? 600 : 500 }
                color: parent.atual ? "#FFFFFF" : modelData.ano ? Tema.tx : Tema.tx62
            }
        }
    }
    function em(y, jaja) {
        if (!marcas.length) return
        const p = Math.max(0, Math.min(marcas.length - 1, y / Math.max(1, passo))), i = Math.floor(p), f = p - i
        const a = marcas[i].y, b = i + 1 < marcas.length ? marcas[i + 1].y : a
        ir(jaja ? a + (b - a) * f : marcas[Math.round(p)].y, jaja)
    }
    MouseArea {
        id: ma
        anchors.fill: parent
        property bool indo: false
        property real ay: 0
        cursorShape: Qt.PointingHandCursor
        onPressed: (e) => { ay = e.y; indo = false }
        onPositionChanged: (e) => { if (Math.abs(e.y - ay) > 4) indo = true; if (indo) t.em(e.y - 11, true) }
        onReleased: (e) => { if (!indo) t.em(e.y - 11, false); indo = false }
    }
    // balão com o mês, enquanto arrasta
    Rectangle {
        visible: ma.indo
        x: -width - 10; y: Math.max(0, Math.min(t.height - height, ma.mouseY - height / 2))
        width: bal.width + 24; height: 34; radius: 11; color: Qt.rgba(28 / 255, 30 / 255, 38 / 255, .92)
        Text {
            id: bal
            anchors.centerIn: parent
            readonly property var p: t.agora.split("-")
            text: p.length === 2 ? Qt.locale("pt_BR").standaloneMonthName(p[1] - 1) + " de " + p[0] : ""
            font { family: Tema.fonte; pixelSize: 14; weight: 600; capitalization: Font.Capitalize } color: "#FFFFFF"
        }
    }
}
