import QtQuick
import QtQuick.Window

// Um compromisso numa casa do mês (23 px, cantos 7, a cor dele a 12% e uma bolinha). Dá para arrastar para outro dia.
Rectangle {
    id: e
    property var d: ({})
    property bool escolhido: false
    property bool cheio: true
    signal clicado()
    signal menu(Item de)
    signal editar()
    signal soltou(real x, real y)          // na janela
    signal arrastando(real x, real y)
    height: 23; radius: 7
    readonly property color base: d.cor || Tema.destaque
    color: escolhido ? base : Qt.rgba(base.r, base.g, base.b, (Tema.escuro ? .24 : .12) + (ma.containsMouse ? .08 : 0))
    opacity: ma.puxando ? .4 : 1
    Accessible.role: Accessible.Button; Accessible.name: (d.titulo || "") + (d.hora ? ", " + d.hora : "")
    Rectangle { id: bola; x: 8; anchors.verticalCenter: parent.verticalCenter; width: 7; height: 7; radius: 3.5; color: e.escolhido ? "#FFFFFF" : e.base }
    Texto { id: t; x: 22; anchors.verticalCenter: parent.verticalCenter; width: Math.min(implicitWidth, e.width - 30 - (h.visible ? h.implicitWidth + 6 : 0)); elide: Text.ElideRight; text: e.d.titulo || ""; tamanho: 12; peso: 500; cor: e.escolhido ? "#FFFFFF" : Tema.tx }
    Texto { id: h; visible: !!e.d.hora && t.implicitWidth + implicitWidth + 36 <= e.width; anchors { right: parent.right; rightMargin: 8; verticalCenter: parent.verticalCenter } text: e.d.hora || ""; tamanho: 11.5; cor: e.escolhido ? "#FFFFFF" : Tema.tx62 }
    Rectangle {
        id: leva
        parent: e.Window.contentItem; visible: ma.puxando; z: 400; width: e.width; height: 25; radius: 8; color: e.base
        Texto { anchors { left: parent.left; right: parent.right; margins: 10; verticalCenter: parent.verticalCenter } elide: Text.ElideRight; text: e.d.titulo || ""; tamanho: 12; peso: 600; cor: "#FFFFFF" }
    }
    MouseArea {
        id: ma
        property bool puxando: false
        property real x0; property real y0
        anchors.fill: parent; hoverEnabled: true; acceptedButtons: Qt.LeftButton | Qt.RightButton; preventStealing: true
        onPressed: (m) => { x0 = m.x; y0 = m.y }
        onPositionChanged: (m) => {
            if (!(pressedButtons & Qt.LeftButton) || e.d.fixo) return
            if (!puxando && Math.abs(m.x - x0) + Math.abs(m.y - y0) > 8) puxando = true
            if (puxando) { const p = mapToItem(leva.parent, m.x, m.y); leva.x = p.x - x0; leva.y = p.y - 12; e.arrastando(p.x, p.y) }
        }
        onReleased: (m) => { if (puxando) { puxando = false; const p = mapToItem(leva.parent, m.x, m.y); e.soltou(p.x, p.y) } }
        onCanceled: puxando = false
        onClicked: (m) => { if (m.button === Qt.RightButton) { canto.x = m.x; canto.y = m.y; e.menu(canto) } else e.clicado() }
        onDoubleClicked: (m) => { if (m.button === Qt.LeftButton && !e.d.fixo) e.editar() }
        Item { id: canto; width: 1; height: 1 }
    }
}
