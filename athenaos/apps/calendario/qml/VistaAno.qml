import QtQuick

// O ano: doze meses pequenos, com um ponto da cor do primeiro compromisso de cada dia
Flickable {
    id: v
    property var jan
    readonly property var cheios: { Agenda.versao; return Agenda.diasCheios(jan.data.getFullYear()) }
    readonly property int cols: width > 900 ? 4 : width > 620 ? 3 : 2
    readonly property real folga: 34
    readonly property real lar: (width - 48 - (cols - 1) * folga) / cols
    contentHeight: gr.height + 40; clip: true; boundsBehavior: Flickable.StopAtBounds
    function etiqueta() { return null }
    Grid {
        id: gr
        x: 24; y: 4; columns: v.cols; columnSpacing: v.folga
        rowSpacing: Math.max(14, (v.height - 4 - 24 - Math.ceil(12 / v.cols) * (30 + 22 + 6 * 27)) / Math.max(1, Math.ceil(12 / v.cols) - 1))
        Repeater {
            model: 12
            delegate: Item {
                id: me
                required property int index
                readonly property bool este: index === Agenda.hoje.getMonth() && v.jan.data.getFullYear() === Agenda.hoje.getFullYear()
                width: v.lar; height: 30 + 22 + 6 * 27
                Texto { x: v.lar / 14 - 4; text: Datas.maiuscula(Datas.meses[me.index]); tamanho: 16; peso: 700; cor: me.este ? Tema.destaque : Tema.tx; sublinhado: mt.containsMouse; MouseArea { id: mt; anchors { fill: parent; margins: -4 } hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: v.jan.irPara("mes", new Date(v.jan.data.getFullYear(), me.index, 1)) } }
                MiniMes { y: 30; width: parent.width; mes: new Date(v.jan.data.getFullYear(), me.index, 1); escolhido: v.jan.data; cheios: v.cheios; alto: 27; corpo: 12.5; onClicado: (d) => v.jan.irPara("dia", d) }
            }
        }
    }
}
