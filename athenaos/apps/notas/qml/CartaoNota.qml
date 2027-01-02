import QtQuick
import QtQuick.Window

// Uma nota na lista: título, duas linhas do texto, a data e a foto (54 px)
Rectangle {
    id: c
    property var d: ({})
    property bool atual: false
    readonly property string idNota: d.id || ""
    signal clicado()
    signal menu(Item de)
    height: tx.height + 26; radius: 14
    color: atual ? (Tema.escuro ? "#4A3F1B" : "#FFF3C4") : ma.containsMouse && !ma.drag.active ? Tema.passar : "transparent"
    Accessible.role: Accessible.ListItem; Accessible.name: d.titulo || ""
    readonly property color suave: Tema.escuro ? Tema.tx62 : Qt.rgba(28 / 255, 31 / 255, 38 / 255, .64)
    Column {
        id: tx
        x: 14; y: 13; width: parent.width - 28 - (c.d.foto ? 66 : 0)
        Texto { width: parent.width; text: c.d.titulo || ""; elide: Text.ElideRight; tamanho: 14; peso: 600 }
        Text { width: parent.width; topPadding: 3; visible: text !== ""; text: c.d.trecho || ""; textFormat: Text.PlainText; wrapMode: Text.Wrap; maximumLineCount: 2; elide: Text.ElideRight; font { family: Tema.fonte; pixelSize: 13 } color: c.suave; lineHeightMode: Text.FixedHeight; lineHeight: 18.2 }
        Row {
            topPadding: 6; spacing: 5
            Traco { visible: !!c.d.fixada; anchors.verticalCenter: qd.verticalCenter; nome: "pino"; tamanho: 12; grossura: 1.8; cor: c.suave }
            Traco { visible: !!c.d.trancada; anchors.verticalCenter: qd.verticalCenter; nome: "cadeado"; tamanho: 12; grossura: 1.8; cor: c.suave }
            Texto { id: qd; text: c.d.quando || ""; tamanho: 12; cor: c.suave }
        }
    }
    FotoNota { visible: !!c.d.foto; anchors { right: parent.right; rightMargin: 14; top: parent.top; topMargin: 13 } width: 54; height: 54; raio: 10; arquivo: c.d.foto || "" }
    Item { id: canto; x: ma.mouseX; y: ma.mouseY; width: 1; height: 1 }
    // arrastar até uma pasta: o que anda é uma etiqueta com o nome
    Rectangle {
        id: leva
        parent: c.Window.contentItem; visible: ma.drag.active; z: 300; width: Math.min(220, le.implicitWidth + 24); height: 30; radius: 9; color: "#FFD43B"
        Texto { id: le; anchors.centerIn: parent; width: Math.min(implicitWidth, 196); elide: Text.ElideRight; text: c.d.titulo || ""; tamanho: 13; peso: 600; cor: "#1C1F26" }
        Drag.active: ma.drag.active; Drag.keys: ["nota"]; Drag.source: c; Drag.hotSpot.x: 10; Drag.hotSpot.y: 10
    }
    MouseArea {
        id: ma
        anchors.fill: parent; hoverEnabled: true; acceptedButtons: Qt.LeftButton | Qt.RightButton
        drag.target: Uso.dedo ? null : leva; drag.threshold: 12        // (com o dedo, deslizar rola a lista; para mudar de pasta, segurar)
        onPressed: (e) => { const p = mapToItem(leva.parent, e.x, e.y); leva.x = p.x - 10; leva.y = p.y - 10 }
        onReleased: if (drag.active) leva.Drag.drop()
        onClicked: (e) => e.button === Qt.RightButton ? c.menu(canto) : c.clicado()
    }
}
