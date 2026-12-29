import QtQuick

// O mês: dias da semana em cima e as casas embaixo, com os compromissos de cada dia
Item {
    id: v
    property var jan
    readonly property var casas: { Agenda.versao; return Agenda.mes(jan.visto.getFullYear(), jan.visto.getMonth() + 1) }
    readonly property int linhas: casas.length / 7
    readonly property real lar: width / 7
    readonly property real alt: grade.height / linhas
    readonly property color risco: Tema.escuro ? Qt.rgba(1, 1, 1, .08) : Qt.rgba(28 / 255, 31 / 255, 38 / 255, .08)
    property int sobre: -1
    function casaEm(x, y) { const p = grade.mapFromItem(jan.contentItem, x, y); if (p.x < 0 || p.y < 0 || p.x >= grade.width || p.y >= grade.height) return -1; return Math.floor(p.y / alt) * 7 + Math.floor(p.x / lar) }
    // onde está a etiqueta de um compromisso (para o cartão sair de perto dela)
    function etiqueta(uid, rid) { for (let i = 0; i < rep.count; ++i) { const c = rep.itemAt(i); if (!c) continue; for (let j = 0; j < c.eti.count; ++j) { const e = c.eti.itemAt(j); if (e && e.d.uid === uid && (!rid || e.d.rid === rid)) return e } } return null }
    Repeater {
        model: Datas.semanaNaOrdem
        delegate: Texto { required property string modelData; required property int index; x: index * v.lar + 12; y: 0; text: v.lar < 76 ? modelData.slice(0, 3) : modelData; tamanho: 12.5; peso: 500; cor: Tema.tx62 }
    }
    Item {
        id: grade
        anchors { fill: parent; topMargin: 23 }
        clip: true
        Repeater {
            id: rep
            model: v.casas
            delegate: Item {
                id: c
                required property var modelData
                required property int index
                readonly property alias eti: et
                readonly property date dia: new Date(modelData.data)
                readonly property var ev: modelData.eventos
                readonly property int cabem: Math.max(0, Math.floor((height - 8 - 27 - 4) / 27))
                readonly property int mostra: ev.length <= cabem ? ev.length : Math.max(0, cabem - 1)
                x: Math.round((index % 7) * v.lar); y: Math.round(Math.floor(index / 7) * v.alt); width: Math.round((index % 7 + 1) * v.lar) - x; height: Math.round((Math.floor(index / 7) + 1) * v.alt) - y
                Rectangle { anchors.fill: parent; color: v.sobre === c.index ? Qt.rgba(Tema.destaque.r, Tema.destaque.g, Tema.destaque.b, .14) : c.modelData.hoje ? Qt.rgba(52 / 255, 120 / 255, 246 / 255, Tema.escuro ? .1 : .05) : "transparent" }
                Rectangle { width: parent.width; height: 1; color: v.risco }
                Rectangle { visible: c.index % 7 > 0; width: 1; height: parent.height; color: v.risco }
                MouseArea {
                    anchors.fill: parent; acceptedButtons: Qt.LeftButton | Qt.RightButton
                    onClicked: (m) => { v.jan.fecharCartao(); v.jan.data = c.dia; if (m.button === Qt.RightButton) { cq.x = m.x; cq.y = m.y; Tema.pedirMenu(cq, ["Novo compromisso neste dia", "Ver o dia"], -1, (i) => i === 0 ? v.jan.novo(c.dia, true) : v.jan.irPara("dia", c.dia)) } }
                    onDoubleClicked: v.jan.novo(c.dia, true)
                    Item { id: cq; width: 1; height: 1 }
                }
                Rectangle {
                    id: num
                    x: 8; y: 8; width: Math.max(27, tn.implicitWidth + 10); height: 27; radius: 13.5
                    color: c.modelData.hoje ? Tema.destaque : Datas.igual(c.dia, v.jan.data) ? Tema.selecao : mn.containsMouse ? Tema.passar : "transparent"
                    Texto { id: tn; anchors.centerIn: parent; text: c.modelData.dia; tamanho: 14; peso: c.modelData.hoje ? 700 : 500; cor: c.modelData.hoje ? "#FFFFFF" : c.modelData.fora ? Tema.tx3 : Tema.tx }
                    Toque { id: mn; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: v.jan.irPara("dia", c.dia) }
                }
                Repeater {
                    id: et
                    model: c.ev.slice(0, c.mostra)
                    delegate: Etiqueta {
                        required property var modelData
                        required property int index
                        d: modelData; x: 8; y: 39 + index * 27; width: c.width - 16
                        escolhido: v.jan.aberto && v.jan.aberto.uid === d.uid && v.jan.aberto.rid === d.rid
                        onClicado: v.jan.abrirCartao(d, this)
                        onEditar: v.jan.editar(d)
                        onMenu: (de) => v.jan.menuDe(de, d, this)
                        onArrastando: (x, y) => { v.sobre = v.casaEm(x, y) }
                        onSoltou: (x, y) => { const k = v.casaEm(x, y); v.sobre = -1; if (k >= 0) { const n = Math.round((v.casas[k].data - c.modelData.data) / 86400000); v.jan.mover(d, n) } }
                    }
                }
                Texto {
                    visible: c.ev.length > c.mostra
                    x: 10; y: 39 + c.mostra * 27 + 3; text: (c.mostra ? "e mais " : "") + (c.ev.length - c.mostra) + (c.mostra ? "" : c.ev.length > 1 ? " compromissos" : " compromisso"); tamanho: 12; peso: 500; cor: mm.containsMouse ? Tema.tx : Tema.tx62
                    Toque { id: mm; anchors { fill: parent; margins: -4 } hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: v.jan.irPara("dia", c.dia) }
                }
            }
        }
    }
    WheelHandler { property real soma: 0; acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad; onWheel: (w) => { soma += w.angleDelta.y; if (Math.abs(soma) >= 120) { v.jan.andar(soma > 0 ? -1 : 1); soma = 0 } } }
}
