import QtQuick
import QtQuick.Window
import org.kde.kirigami as Kirigami
import org.kde.plasma.plasmoid

// Quem está vendo a tela (desenho "Pedidos de permissão", faixa de cima): o app, o que ele vê, há quanto tempo e o "Parar".
// Uma faixa por app, no meio da tela, logo abaixo da barra.
Window {
    id: painel
    visible: false
    color: "transparent"
    flags: Qt.Popup | Qt.FramelessWindowHint
    property bool esc: false
    property real fechadaEm: 0
    readonly property rect miolo: Qt.rect(col.x, col.y, col.width, col.height)       // clique fora daqui fecha (barra: fora.h)
    property real agora: Date.now()
    FontMetrics { id: _fmPx; font.family: "Inter"; font.pixelSize: 100 }
    FontMetrics { id: _fmPt; font.family: "Inter"; font.pointSize: 75 }
    readonly property real kPt: _fmPt.height > 0 ? 0.75 * _fmPx.height / _fmPt.height : 0.75
    readonly property int mE: 50
    readonly property int mT: 14
    readonly property int mB: 60
    readonly property int larg: 500
    width: mE + larg + mE
    height: mT + col.height + mB
    readonly property color tx: esc ? "#F2F4F8" : "#1C1F26"
    readonly property color tx2: esc ? Qt.rgba(242 / 255, 244 / 255, 248 / 255, .78) : Qt.rgba(28 / 255, 31 / 255, 38 / 255, .8)
    readonly property var lista: Plasmoid.partilha ? Plasmoid.partilha.lista : []

    function abrir() {
        const l = transientParent ? transientParent.width : Screen.width
        x = Math.round((l - width) / 2)
        y = transientParent ? transientParent.height : 30
        agora = Date.now(); visible = true
        requestActivate()
    }
    function ha(d) {
        const m = Math.floor((agora - d) / 60000), h = Math.floor(m / 60)
        return m < 1 ? "Começou agora" : m === 1 ? "Há 1 minuto" : m < 60 ? "Há " + m + " minutos" : "Há " + h + (h === 1 ? " hora" : " horas") + (m % 60 ? " e " + (m % 60) + " min" : "")
    }
    function frase(p) { const o = p.o || "Um app"; return !p.controle ? o + " está vendo " + p.vendo : p.vendo ? o + " vê " + p.vendo + " e mexe no computador" : o + " está mexendo no computador" }
    property double abertaEm: 0    // (barra: fora.h e os ícones: um clique duplo conta como um)
    onVisibleChanged: if (visible) abertaEm = Date.now(); else fechadaEm = Date.now()
    onActiveChanged: if (!active) close()
    onListaChanged: if (visible && lista.length === 0) close()
    Shortcut { sequences: [StandardKey.Cancel]; onActivated: painel.close() }
    Timer { interval: 5000; repeat: true; running: painel.visible; onTriggered: painel.agora = Date.now() }

    Column {
        id: col
        x: painel.mE; y: painel.mT; width: painel.larg; spacing: 8
        Repeater {
            model: painel.lista.length
            delegate: Item {
                id: it
                required property int index
                readonly property var p: painel.lista[index] || ({})
                width: painel.larg; height: 60
                // sombra 0 18px 50px do desenho, em degraus
                Repeater { model: 24; delegate: Rectangle { required property int index; readonly property real a: index * 2 - 14; x: -a; y: 14 - a; width: it.width + 2 * a; height: it.height + 2 * a; radius: Math.max(4, 20 + a); color: Qt.rgba(0, 0, 0, 0.018 * Math.exp(-Math.pow((a - 4) / 16, 2))) } }
                Rectangle { anchors.fill: parent; radius: 20; color: painel.esc ? Qt.rgba(44 / 255, 46 / 255, 56 / 255, 0.97) : Qt.rgba(248 / 255, 249 / 255, 252 / 255, 0.97); border { width: 1; color: painel.esc ? Qt.rgba(1, 1, 1, 0.1) : Qt.rgba(0, 0, 0, 0.07) } }
                Kirigami.Icon { id: ic; x: 14; anchors.verticalCenter: parent.verticalCenter; width: 36; height: 36; source: it.p.icone || "application-x-executable"; roundToIconSize: false }
                Column { anchors { left: ic.right; leftMargin: 13; right: bt.left; rightMargin: 12; verticalCenter: parent.verticalCenter } spacing: 2
                    Text { width: parent.width; elide: Text.ElideRight; textFormat: Text.PlainText; text: painel.frase(it.p); color: painel.tx; font { family: "Inter"; pixelSize: 14; weight: 600 } }
                    Text { width: parent.width; elide: Text.ElideRight; text: painel.ha(it.p.desde || 0); color: painel.tx2; font { family: "Inter"; pixelSize: 13 } } }
                Rectangle { id: bt; anchors { right: parent.right; rightMargin: 12; verticalCenter: parent.verticalCenter } width: pt.implicitWidth + 36; height: 34; radius: 9
                    color: ma.pressed ? "#B92318" : ma.containsMouse ? "#E23A2E" : "#D92D20"
                    Accessible.role: Accessible.Button; Accessible.name: "Parar"
                    Text { id: pt; anchors.centerIn: parent; text: "Parar"; color: "#FFFFFF"; font { family: "Inter"; pixelSize: 13; weight: 500 } }
                    MouseArea { id: ma; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: Plasmoid.partilha.parar(it.p.id) } }
            }
        }
    }
}
