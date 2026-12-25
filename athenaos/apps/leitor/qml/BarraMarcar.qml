import QtQuick

// A barra que flutua embaixo: marcar com quatro cores, escrever, assinar e o tamanho
Item {
    id: b
    property var v
    property var doc
    signal assinar(Item de)
    signal tamanhos(Item de)
    readonly property var cores: [["#FFD43B", "#FFE27A"], ["#7FD48E", "#BFE8C6"], ["#8CC2FF", "#C3E0FF"], ["#FF9FB2", "#FFCDD7"]]
    property int qual: 0
    width: l.width + 22; height: 54
    Sombra { de: fundo; raio: 20; desce: 12; borrao: 34; forca: .22 }
    Rectangle { id: fundo; anchors.fill: parent; radius: 20; color: Tema.escuro ? Qt.rgba(44 / 255, 46 / 255, 56 / 255, .97) : Qt.rgba(252 / 255, 252 / 255, 254 / 255, .97); border { width: 1; color: Tema.escuro ? Qt.rgba(1, 1, 1, .1) : Qt.rgba(0, 0, 0, .07) } MouseArea { anchors.fill: parent; acceptedButtons: Qt.AllButtons; onWheel: (w) => {} } }
    component Risco: Item { width: 9; height: 22; anchors.verticalCenter: parent.verticalCenter; Rectangle { x: 4; width: 1; height: 22; color: Tema.escuro ? Qt.rgba(1, 1, 1, .16) : Qt.rgba(28 / 255, 31 / 255, 38 / 255, .14) } }
    component Mm: Item { id: mm; property string sinal; signal clicado(); width: 28; height: 30; anchors.verticalCenter: parent.verticalCenter; Rectangle { anchors.fill: parent; radius: 9; color: mz.containsMouse ? Tema.seg : "transparent" } Texto { anchors.centerIn: parent; text: mm.sinal; tamanho: 18; peso: 500 } MouseArea { id: mz; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: mm.clicado() } }
    Row {
        id: l; x: 8; anchors.verticalCenter: parent.verticalCenter; spacing: 8
        Rectangle {
            readonly property bool usa: b.v && b.v.ferramenta === "marcar"
            width: tm.x + tm.width + 14; height: 38; radius: 13; color: usa ? "#2A6AE8" : mm1.containsMouse ? Tema.seg : "transparent"; opacity: b.doc.podeMarcar ? 1 : .4
            Traco { id: im; x: 14; anchors.verticalCenter: parent.verticalCenter; nome: "marca"; tamanho: 17; cor: parent.usa ? "#FFFFFF" : Tema.tx }
            Texto { id: tm; x: 39; anchors.verticalCenter: parent.verticalCenter; text: "Marcar"; tamanho: 13; peso: 600; cor: parent.usa ? "#FFFFFF" : Tema.tx }
            MouseArea { id: mm1; anchors.fill: parent; hoverEnabled: true; enabled: b.doc.podeMarcar; cursorShape: Qt.PointingHandCursor; onClicked: { b.v.largarSolto(); if (b.doc.temSelecao) b.doc.marcar(b.v.cor); else b.v.ferramenta = parent.usa ? "" : "marcar" } }
        }
        Repeater {
            model: b.cores
            delegate: Item { required property var modelData; required property int index; width: 22; height: 22; anchors.verticalCenter: parent.verticalCenter
                Rectangle { visible: b.qual === index; anchors { fill: parent; margins: -4 } radius: 15; color: Tema.escuro ? "#F2F4F8" : "#1C1F26" }
                Rectangle { visible: b.qual === index; anchors { fill: parent; margins: -2 } radius: 13; color: Tema.escuro ? "#2C2E38" : "#FFFFFF" }
                Rectangle { anchors.fill: parent; radius: 11; color: modelData[0] }
                MouseArea { anchors { fill: parent; margins: -4 } cursorShape: Qt.PointingHandCursor; onClicked: { b.qual = index; b.v.cor = modelData[1]; if (b.doc.temSelecao) b.doc.marcar(b.v.cor); else if (b.doc.podeMarcar) b.v.ferramenta = "marcar" } } }
        }
        Risco {}
        BotaoTraco { anchors.verticalCenter: parent.verticalCenter; traco: "lapis"; dica: "Escrever"; dicaAcima: true; ativo: b.doc.podeMarcar; ligado: !!b.v && b.v.ferramenta === "escrever"; onClicado: { b.v.largarSolto(); b.v.ferramenta = b.v.ferramenta === "escrever" ? "" : "escrever"; b.v.forceActiveFocus() } }
        BotaoTraco { id: ba; anchors.verticalCenter: parent.verticalCenter; traco: "pincel"; dica: "Assinar"; dicaAcima: true; ativo: b.doc.podeMarcar; onClicado: { b.v.largarSolto(); b.v.ferramenta = ""; b.assinar(ba) } }
        Risco {}
        Mm { sinal: "−"; onClicado: b.v.passo(-1) }
        Item { id: pc; width: 42; height: 30; anchors.verticalCenter: parent.verticalCenter; Texto { anchors.centerIn: parent; text: b.v ? Math.round(b.v.zoom * 100) + "%" : ""; tamanho: 13; peso: 500; recursos: ({ "tnum": 1 }) } MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: b.tamanhos(pc) } }
        Mm { sinal: "+"; onClicado: b.v.passo(1) }
    }
}
