import QtQuick
import QtQuick.Window

// Uma música numa lista (42 px, cantos 10)
Item {
    id: l
    property var jan
    required property int index
    required property int fid
    required property string titulo
    required property string artista
    required property string album
    required property string capa
    required property string chave
    required property string tempo
    required property bool curtida
    required property int numero
    property bool escolhida: false
    property bool mostraCapa: false
    property bool mostraAlbum: false
    property bool pelaPosicao: true            // o número é a posição na lista (e não o da faixa)
    property bool arrumavel: false             // dá para arrastar para outro lugar da lista
    property Item lista: null
    readonly property bool desta: Tocador.atual === fid
    readonly property bool sobre: ma.containsMouse || mc.containsMouse || mp.containsMouse || mt.containsMouse
    readonly property bool cabeAlbum: mostraAlbum && cx.width > 720
    signal tocar()
    signal escolher()
    signal menu(Item de)
    property int folga: 0                      // espaço dos lados
    height: 42; width: parent ? parent.width : 0
    Accessible.role: Accessible.ListItem; Accessible.name: titulo + ", " + artista
    Rectangle {
    id: cx
    x: l.folga; width: l.width - 2 * l.folga; height: 42; radius: 10
    color: l.desta ? Qt.rgba(52 / 255, 120 / 255, 246 / 255, Tema.escuro ? .2 : .1) : l.escolhida ? Tema.selecao : l.sobre ? Tema.passar : "transparent"
    opacity: ma.puxando ? .5 : 1
    Item {
        id: n
        x: 14; width: l.mostraCapa ? 44 : 30; height: parent.height
        Capa { visible: l.mostraCapa; anchors.verticalCenter: parent.verticalCenter; width: 32; height: 32; raio: 7; capa: l.mostraCapa ? l.capa : "" }
        Rectangle { visible: l.mostraCapa && (l.desta || l.sobre); anchors.verticalCenter: parent.verticalCenter; width: 32; height: 32; radius: 7; color: Qt.rgba(0, 0, 0, .45) }
        Texto { visible: !l.mostraCapa && !l.desta && !l.sobre; anchors.verticalCenter: parent.verticalCenter; text: l.pelaPosicao ? l.index + 1 : l.numero || ""; tamanho: 13.5; cor: Tema.tx62; recursos: ({ "tnum": 1 }) }
        Traco { id: ic; visible: l.desta || l.sobre; anchors.verticalCenter: parent.verticalCenter; x: l.mostraCapa ? 8 : 0; nome: l.sobre ? (l.desta && Tocador.tocando ? "pausa" : "play") : "som"; tamanho: l.mostraCapa ? 16 : 15; grossura: 1.7; cor: l.mostraCapa ? "#FFFFFF" : l.desta ? Tema.destaque : Tema.tx }
        MouseArea { id: mt; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: l.desta ? Tocador.tocarOuPausar() : l.tocar() }
    }
    Texto { x: 14 + n.width; anchors.verticalCenter: parent.verticalCenter; width: ar.x - x - 14 - (co.visible ? 26 : 0); elide: Text.ElideRight; text: l.titulo; tamanho: 13.5; peso: l.desta ? 600 : 400 }
    Traco { id: co; visible: l.curtida || l.sobre; x: ar.x - 32; anchors.verticalCenter: parent.verticalCenter; nome: "coracao"; tamanho: 16; cheio: l.curtida; cor: l.curtida ? "#E0245E" : Tema.tx62; z: 3; MouseArea { id: mc; anchors { fill: parent; margins: -8 } hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: Acervo.curtir(l.fid) } }
    Texto { id: ar; x: cx.width - 14 - 46 - (l.cabeAlbum ? 2 : 1) * width - (l.cabeAlbum ? 16 : 0); anchors.verticalCenter: parent.verticalCenter; width: cx.width < 560 ? 120 : l.cabeAlbum ? Math.min(240, (cx.width - 100) * .24) : 170; elide: Text.ElideRight; text: l.artista; tamanho: 13.5; cor: Tema.tx62 }
    Texto { visible: l.cabeAlbum; x: ar.x + ar.width + 16; anchors.verticalCenter: parent.verticalCenter; width: ar.width; elide: Text.ElideRight; text: l.album; tamanho: 13.5; cor: Tema.tx62 }
    Texto { visible: !(l.sobre); anchors { right: parent.right; rightMargin: 14; verticalCenter: parent.verticalCenter } text: l.tempo; tamanho: 13.5; cor: Tema.tx62; recursos: ({ "tnum": 1 }) }
    Traco { id: ps; visible: l.sobre; anchors { right: parent.right; rightMargin: 16; verticalCenter: parent.verticalCenter } nome: "pontos"; tamanho: 18; cor: Tema.tx62; z: 3; MouseArea { id: mp; anchors { fill: parent; margins: -8 } hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: l.menu(ps) } }
    Rectangle {   // o que anda com o mouse
        id: leva
        parent: l.Window.contentItem; visible: ma.puxando; z: 400; width: Math.min(260, le.implicitWidth + 44); height: 32; radius: 10; color: Tema.destaque
        Traco { x: 10; anchors.verticalCenter: parent.verticalCenter; nome: "musica"; tamanho: 15; cor: "#FFFFFF" }
        Texto { id: le; x: 32; anchors.verticalCenter: parent.verticalCenter; width: Math.min(implicitWidth, 216); elide: Text.ElideRight; text: l.titulo; tamanho: 13; peso: 600; cor: "#FFFFFF" }
        Drag.active: ma.puxando; Drag.keys: ["musica"]; Drag.source: l; Drag.hotSpot.x: 8; Drag.hotSpot.y: 8
    }
    MouseArea {
        id: ma
        property bool puxando: false
        property real x0; property real y0
        anchors { fill: parent; leftMargin: 14 + n.width } hoverEnabled: true; acceptedButtons: Qt.LeftButton | Qt.RightButton; preventStealing: puxando
        onPressed: (m) => { x0 = m.x; y0 = m.y; if (m.button === Qt.LeftButton) l.escolher() }
        onPositionChanged: (m) => {
            if (!(pressedButtons & Qt.LeftButton)) return
            if (!puxando && Math.abs(m.x - x0) + Math.abs(m.y - y0) > 10) puxando = true
            if (puxando) { const p = mapToItem(leva.parent, m.x, m.y); leva.x = p.x - 8; leva.y = p.y - 8; if (l.lista && l.arrumavel) l.lista.sobreY = mapToItem(l.lista.contentItem, m.x, m.y).y }
        }
        onReleased: (m) => { if (!puxando) return; const foi = leva.Drag.drop(); puxando = false; if (l.lista) { const y = l.lista.sobreY; l.lista.sobreY = -1; if (foi === Qt.IgnoreAction && l.arrumavel && y >= 0) { const p = mapToItem(l.lista, m.x, m.y); if (p.x > 0 && p.x < l.lista.width) l.lista.arrumar(l.index, y) } } }
        onCanceled: { puxando = false; if (l.lista) l.lista.sobreY = -1 }
        onClicked: (m) => { if (m.button === Qt.RightButton) { l.escolher(); cn.x = m.x; cn.y = m.y; l.menu(cn) } }
        onDoubleClicked: (m) => { if (m.button === Qt.LeftButton) l.tocar() }
        Item { id: cn; width: 1; height: 1 }
    }
}
}
