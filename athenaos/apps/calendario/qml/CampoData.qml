import QtQuick

// Data: um clique abre o mês
Rectangle {
    id: c
    property date dia: new Date()
    property Item camada                  // onde o mês aparece (por cima da folha)
    signal mudou(date d)
    width: 168; height: 30; radius: 8; color: ma.containsMouse ? Tema.selecao : Tema.seg
    activeFocusOnTab: true
    border { width: activeFocus ? 2 : 0; color: Qt.rgba(Tema.destaque.r, Tema.destaque.g, Tema.destaque.b, .6) }
    Accessible.role: Accessible.ButtonMenu; Accessible.name: Datas.curta(dia)
    Keys.onUpPressed: mudou(Datas.mais(dia, 1))
    Keys.onDownPressed: mudou(Datas.mais(dia, -1))
    Keys.onSpacePressed: abrir()
    Keys.onReturnPressed: abrir()
    function abrir() { forceActiveFocus(); pop.mes = new Date(dia.getFullYear(), dia.getMonth(), 1); const p = c.mapToItem(camada, 0, height + 6); pop.x = Math.max(8, Math.min(camada.width - pop.width - 8, p.x)); pop.y = p.y + pop.height > camada.height - 8 ? p.y - height - 12 - pop.height : p.y; fundo.visible = true }
    Texto { anchors { left: parent.left; leftMargin: 10; verticalCenter: parent.verticalCenter } text: Datas.curta(c.dia); tamanho: 13 }
    MouseArea { id: ma; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: c.abrir() }
    MouseArea {
        id: fundo
        parent: c.camada; anchors.fill: parent; visible: false; z: 90
        onPressed: visible = false
        onWheel: (w) => {}
        Rectangle {
            id: pop
            property date mes: new Date()
            width: 244; height: 46 + mm.height + 14; radius: 14; color: Tema.menuFundo; border { width: 1; color: Tema.escuro ? Qt.rgba(1, 1, 1, .1) : Qt.rgba(0, 0, 0, .1) }
            BorderImage { z: -1; anchors { fill: parent; leftMargin: -40; rightMargin: -40; topMargin: -28; bottomMargin: -52 } border { left: 58; right: 58; top: 46; bottom: 70 } source: "image://sombra/barra" }
            MouseArea { anchors.fill: parent }
            Texto { x: 18; y: 23 - height / 2; text: Datas.maiuscula(Datas.meses[pop.mes.getMonth()]) + " " + pop.mes.getFullYear(); tamanho: 13.5; peso: 600 }
            Row { anchors { right: parent.right; rightMargin: 10 } y: 8; BotaoTraco { traco: "volta"; tamanho: 15; onClicado: pop.mes = Datas.maisMes(pop.mes, -1) } BotaoTraco { traco: "vai"; tamanho: 15; onClicado: pop.mes = Datas.maisMes(pop.mes, 1) } }
            MiniMes { id: mm; x: 12; y: 46; width: parent.width - 24; mes: pop.mes; escolhido: c.dia; alto: 28; corpo: 12.5; onClicado: (d) => { fundo.visible = false; c.mudou(d) } }
        }
    }
}
