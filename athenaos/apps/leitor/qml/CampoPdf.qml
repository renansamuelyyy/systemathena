import QtQuick

// Campo de um formulário do PDF, para preencher ali mesmo
Item {
    id: c
    property var d
    property var valor
    property var doc
    property int pagina
    property real esc
    readonly property bool livre: !d.trava
    Rectangle { anchors.fill: parent; visible: c.livre && !carrega.active; color: ma.containsMouse ? Qt.rgba(52 / 255, 120 / 255, 246 / 255, .2) : Qt.rgba(52 / 255, 120 / 255, 246 / 255, .09); radius: 2 }
    function editar() { if (d.tipo === "texto") { carrega.active = true } }
    Toque {
        id: ma
        anchors.fill: parent; enabled: c.livre && !carrega.active; hoverEnabled: true; cursorShape: c.d.tipo === "texto" ? Qt.IBeamCursor : Qt.PointingHandCursor
        onClicked: { if (c.d.tipo === "texto") c.editar(); else if (c.d.tipo === "caixa") c.doc.preencher(c.pagina, c.d.id, !c.valor); else if (c.d.tipo === "bola") c.doc.preencher(c.pagina, c.d.id, true); else { const k = c.d, doc = c.doc, p = c.pagina; Tema.pedirMenu(c, k.opcoes, c.valor, (i) => doc.preencher(p, k.id, i)) } }
    }
    Loader {
        id: carrega
        anchors.fill: parent; active: false
        sourceComponent: Rectangle {
            color: "#FFFFFF"; border { width: 2; color: Tema.destaque }
            TextEdit { activeFocusOnTab: true
                id: te
                anchors { fill: parent; leftMargin: 4; rightMargin: 4 } clip: true
                verticalAlignment: c.d.linhas ? TextEdit.AlignTop : TextEdit.AlignVCenter; horizontalAlignment: c.d.alinha === 2 ? TextEdit.AlignRight : c.d.alinha === 4 ? TextEdit.AlignHCenter : TextEdit.AlignLeft
                wrapMode: c.d.linhas ? TextEdit.Wrap : TextEdit.NoWrap; textFormat: TextEdit.PlainText; text: c.valor; color: "#1C1F26"; selectionColor: "#C9DEFF"; selectedTextColor: "#1C1F26"
                font { family: "Liberation Sans"; pixelSize: Math.max(8, (c.d.tam > 1 ? c.d.tam * c.esc : c.d.linhas ? 12 * c.esc : Math.min(c.height * .66, 14 * c.esc))) }
                property bool saiu: false
                function acabar(vale) { if (saiu) return; saiu = true; const t = c.d.max > 0 ? text.slice(0, c.d.max) : text, l = carrega; if (vale && t !== c.valor) c.doc.preencher(c.pagina, c.d.id, t); if (l) l.active = false }
                onActiveFocusChanged: if (!activeFocus && carrega) acabar(true)
                Keys.onPressed: (e) => { if (e.key === Qt.Key_Escape) { acabar(false); e.accepted = true } else if ((e.key === Qt.Key_Return || e.key === Qt.Key_Enter) && !c.d.linhas) { acabar(true); e.accepted = true } }
                Component.onCompleted: { forceActiveFocus(); selectAll() }
            }
        }
    }
}
