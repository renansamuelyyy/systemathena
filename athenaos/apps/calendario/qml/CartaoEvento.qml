import QtQuick

// O cartão de um compromisso, ao lado da etiqueta dele (350 px, cantos 20)
Rectangle {
    id: c
    property var jan
    property var d: null
    signal editar()
    width: 350; height: col.height + 36; radius: 20; z: 60
    visible: opacity > 0; opacity: d && aberto ? 1 : 0; scale: aberto ? 1 : .96
    property bool aberto: false
    Behavior on opacity { NumberAnimation { duration: 130 } }
    Behavior on scale { NumberAnimation { duration: 160; easing.type: Easing.OutCubic } }
    color: Tema.card
    border { width: 1; color: Tema.escuro ? Qt.rgba(1, 1, 1, .1) : Qt.rgba(0, 0, 0, .08) }
    BorderImage { z: -1; anchors { fill: parent; leftMargin: -40; rightMargin: -40; topMargin: -28; bottomMargin: -52 } border { left: 58; right: 58; top: 46; bottom: 70 } source: "image://sombra/barra" }
    MouseArea { anchors.fill: parent; acceptedButtons: Qt.AllButtons; onWheel: (w) => {} }
    function perto(item) {
        const p = item.mapToItem(parent, 0, 0), L = parent.width, A = parent.height
        x = p.x + item.width + 12 + width < L - 12 ? p.x + item.width + 12 : p.x - 12 - width > 12 ? p.x - 12 - width : Math.max(12, Math.min(L - width - 12, p.x))
        y = Math.max(64, Math.min(A - height - 14, p.y - 60))
    }
    component Linha: Row {
        property string traco
        property alias texto: tl.text
        property alias cor: tl.color
        property bool link: false
        signal clicado()
        width: parent.width; spacing: 14; visible: texto !== ""
        Traco { y: 1; nome: parent.traco; tamanho: 17; cor: Tema.tx62 }
        Text { id: tl; width: parent.width - 31; wrapMode: Text.Wrap; maximumLineCount: 6; elide: Text.ElideRight; textFormat: Text.PlainText; font { family: Tema.fonte; pixelSize: 13; underline: parent.link && ml.containsMouse } color: Tema.tx; lineHeightMode: Text.FixedHeight; lineHeight: 19; MouseArea { id: ml; anchors.fill: parent; enabled: parent.parent.link; hoverEnabled: enabled; cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor; onClicked: parent.parent.clicado() } }
    }
    Column {
        id: col
        x: 20; y: 18; width: parent.width - 40; spacing: 11
        Item {
            width: parent.width; height: Math.max(30, tt.height + 4)
            Rectangle { id: b; width: 12; height: 12; radius: 6; y: 9; color: c.d ? c.d.cor : "transparent" }
            Text { id: tt; x: 22; y: 15 - 10; width: parent.width - 22 - (c.d && !c.d.fixo ? 40 : 0); wrapMode: Text.Wrap; maximumLineCount: 3; elide: Text.ElideRight; textFormat: Text.PlainText; text: c.d ? c.d.titulo : ""; font { family: Tema.fonte; pixelSize: 17; weight: 700 } color: Tema.tx }
            BotaoTraco { visible: !!c.d && !c.d.fixo; anchors.right: parent.right; anchors.rightMargin: -6; traco: "lapis"; tamanho: 16; dica: "Editar"; onClicado: c.editar() }
        }
        Linha { traco: "relogio"; texto: c.d ? c.d.quando : "" }
        Linha { traco: "repete"; texto: c.d && c.d.repetir && c.d.repetir.tipo !== "nao" ? (c.d.repetir.tipo === "outra" ? "Se repete" : Datas.textoRepete(c.d.repetir.tipo, new Date(c.d.ini), c.d.repetir.dias)) + (c.d.repetir.ate ? ", até " + Datas.curta(new Date(c.d.repetir.ate)) : "") : "" }
        Linha { traco: "pino"; texto: c.d ? c.d.onde || "" : ""; link: true; onClicado: /^https?:\/\//.test(texto) ? Qt.openUrlExternally(texto) : Qt.openUrlExternally("geo:0,0?q=" + encodeURIComponent(texto)) }
        Linha { traco: "pessoa"; texto: c.d ? c.d.quem || "" : "" }
        Linha { traco: "sino"; texto: c.d && c.d.avisoMin < 1 << 30 ? (c.d.diaTodo ? "Avisar " + Datas.textoAviso(c.d.avisoMin, true).replace(/^./, (x) => x.toLowerCase()) : c.d.avisoMin === 0 ? "Avisar na hora" : "Avisar " + Datas.textoAviso(c.d.avisoMin, false)) : "" }
        Linha { traco: "letra"; texto: c.d ? c.d.notas || "" : "" }
        Linha { traco: "calendario"; texto: c.d && c.d.calNome && c.jan.variosCalendarios ? c.d.calNome : "" }
    }
}
