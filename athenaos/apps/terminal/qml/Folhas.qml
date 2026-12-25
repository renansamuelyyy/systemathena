import QtQuick
import Athena.Terminal.Pecas

// Uma aba: um terminal, ou até três lado a lado
Item {
    id: f
    property var primeiro: [""]         // [pasta, comando…]
    property ListModel paineis: ListModel {}
    property var tela: null             // a que está com o teclado
    property bool chamou: false
    property int conta: 0
    signal vazia()
    signal menu(var t, real x, real y)
    signal zoom(int n)
    signal feito(string nome, int s, int cod)
    function por(p) { paineis.append({ pedido: JSON.stringify(p), num: ++conta, parte: 1 }) }
    function dividir() { if (paineis.count < 3) por([tela ? tela.pasta : ""]) }
    function tirar(n) { for (let i = 0; i < paineis.count; ++i) if (paineis.get(i).num === n) { paineis.remove(i); break } if (!paineis.count) vazia(); else Qt.callLater(() => { const k = rep.itemAt(Math.min(rep.count - 1, 0)); if (k) k.focar() }) }
    function focar() { if (tela) tela.forceActiveFocus() }
    function telas() { const r = []; for (let i = 0; i < rep.count; ++i) if (rep.itemAt(i)) r.push(rep.itemAt(i).t); return r }
    function ocupadas() { return telas().filter((t) => t.rodando !== "" && !t.acabou) }
    Component.onCompleted: por(primeiro)
    Row {
        id: linha
        anchors.fill: parent
        readonly property real soma: { let s = 0; for (let i = 0; i < f.paineis.count; ++i) s += f.paineis.get(i).parte; return Math.max(.1, s) }
        property int versao: 0
        Repeater {
            id: rep
            model: f.paineis
            delegate: Item {
                id: pa
                required property string pedido
                required property int num
                required property int index
                required property real parte
                readonly property alias t: te
                function focar() { te.forceActiveFocus() }
                height: linha.height; width: { void linha.versao; return linha.width * parte / linha.soma }
                Rectangle { visible: pa.index > 0; width: 1; height: parent.height - 12; color: Qt.rgba(1, 1, 1, .12) }
                Tela {
                    id: te
                    anchors { fill: parent; leftMargin: 28; rightMargin: f.paineis.count > 1 ? 14 : 28; topMargin: 18; bottomMargin: 8 }
                    clip: true; tamanho: Terminal.tamanho; opacity: f.paineis.count > 1 && f.tela !== te ? .62 : 1
                    Behavior on opacity { NumberAnimation { duration: 120 } }
                    property bool espera: false
                    onFocou: { f.tela = te; f.chamou = false }
                    onTerminou: (cod, rapido) => { if (espera || !rapido) f.tirar(pa.num); else espera = true }
                    onMenu: (x, y) => f.menu(te, x, y)
                    onZoom: (n) => f.zoom(n)
                    onSino: f.chamou = true
                    onFeito: (n, s, c) => { f.chamou = true; f.feito(n, s, c) }
                    onLinkMudou: if (!link) dl.stop()
                    onUsou: if (f.tela !== te) f.tela = te
                    Timer { id: dl }
                    Component.onCompleted: { const p = JSON.parse(pa.pedido); f.tela = te; Qt.callLater(() => { te.iniciar(p[0], p.slice(1)); te.forceActiveFocus() }) }
                    TapHandler { acceptedModifiers: Qt.ControlModifier; onTapped: if (te.link) Qt.openUrlExternally(te.link) }
                    DropArea { anchors.fill: parent; onDropped: (d) => { if (d.hasUrls) te.colarTexto(d.urls.map((u) => "'" + decodeURIComponent(String(u).replace(/^file:\/\//, "")).replace(/'/g, "'\\''") + "'").join(" ") + " "); else if (d.hasText) te.colarTexto(d.text); te.forceActiveFocus() } }
                }
                Texto { visible: te.espera; anchors { left: parent.left; leftMargin: 28; bottom: parent.bottom; bottomMargin: 12 } text: "O programa terminou com erro. Aperte Enter para fechar"; tamanho: 13; cor: Qt.rgba(1, 1, 1, .6) }
                // onde está: barrinha à direita
                Rectangle { visible: te.rolavel > 0 && !te.tomada; anchors { right: parent.right; rightMargin: 5 } width: 5; radius: 2.5; color: Qt.rgba(1, 1, 1, .24); readonly property real util: pa.height - 16; height: Math.max(28, util * te.height / (te.height + te.rolavel)); y: 8 + (util - height) * (1 - te.rolado / Math.max(1, te.rolavel)); opacity: te.rolado > 0 || mb.containsMouse || mb.pressed ? 1 : 0; Behavior on opacity { NumberAnimation { duration: 160 } }
                    MouseArea { id: mb; anchors { fill: parent; leftMargin: -7; rightMargin: -5 } hoverEnabled: true; preventStealing: true; property real y0; onPressed: (e) => { y0 = e.y } onPositionChanged: (e) => { if (pressed) te.rolado -= (e.y - y0) * te.rolavel / Math.max(1, parent.util - parent.height) } } }
                MouseArea { visible: pa.index > 0; x: -4; width: 9; height: parent.height; cursorShape: Qt.SplitHCursor; preventStealing: true
                    onPositionChanged: (e) => { if (!pressed) return; const esq = f.paineis.get(pa.index - 1), eu = f.paineis.get(pa.index), px = mapToItem(linha, e.x, 0).x, x0 = rep.itemAt(pa.index - 1).x, w = rep.itemAt(pa.index - 1).width + pa.width, s = esq.parte + eu.parte, k = Math.max(.15, Math.min(.85, (px - x0) / w)); f.paineis.setProperty(pa.index - 1, "parte", s * k); f.paineis.setProperty(pa.index, "parte", s * (1 - k)); linha.versao++ } }
            }
        }
    }
}
