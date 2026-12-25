import QtQuick

// Álbuns numa linha (Chegaram há pouco) ou em grade: capas de 162, o que sobra vira espaço entre elas
Item {
    id: g
    property var jan
    property var albuns: []
    property int linhas: 0                 // 0 = todas
    property bool redondas: false          // artistas
    readonly property int cols: Math.max(2, Math.floor((width + 20) / 182))
    readonly property real vao: cols > 1 ? Math.min(40, (width - cols * 162) / (cols - 1)) : 0
    readonly property real passo: albuns.length >= cols || linhas !== 1 ? (width - 162) / (cols - 1) : 162 + vao
    readonly property int mostra: linhas > 0 ? Math.min(albuns.length, linhas * cols) : albuns.length
    height: Math.ceil(mostra / cols) * 226 - 20
    Repeater {
        model: g.mostra
        delegate: Item {
            id: a
            required property int index
            readonly property var d: g.albuns[index]
            x: (index % g.cols) * g.passo; y: Math.floor(index / g.cols) * 226; width: 162; height: 206
            activeFocusOnTab: true
            Accessible.role: Accessible.Button; Accessible.name: d.nome + ", " + (d.artista || d.sub)
            Keys.onReturnPressed: abrir()
            function abrir() { g.redondas ? g.jan.ir("artista:" + d.nome) : g.jan.ir("album:" + d.chave) }
            Item {
                width: 162; height: 162
                Sombra { raio: g.redondas ? 81 : 14; desce: 8; borrao: 20; forca: Tema.escuro ? .34 : .16 }
                Capa { anchors.fill: parent; raio: 14; redonda: g.redondas; capa: a.d.capa }
                Rectangle { visible: a.activeFocus; anchors { fill: parent; margins: -3 } radius: g.redondas ? 84 : 17; color: "transparent"; border { width: 2; color: Tema.destaque } }
                MouseArea { id: m; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; acceptedButtons: Qt.LeftButton | Qt.RightButton; onClicked: (e) => { if (e.button === Qt.RightButton) { cc.x = e.x; cc.y = e.y; g.jan.menuDoAlbum(cc, g.redondas ? "artista:" + a.d.nome : "album:" + a.d.chave) } else a.abrir() } Item { id: cc; width: 1; height: 1 } }
                Rectangle { visible: m.containsMouse || mt.containsMouse; anchors { right: parent.right; bottom: parent.bottom; margins: g.redondas ? 6 : 10 } width: 40; height: 40; radius: 20; color: mt.containsMouse ? Tema.destaque : Qt.rgba(20 / 255, 22 / 255, 28 / 255, .82); Traco { anchors { centerIn: parent; horizontalCenterOffset: 1 } nome: "play"; tamanho: 18; cor: "#FFFFFF" } MouseArea { id: mt; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: g.jan.tocarOrigem(g.redondas ? "artista:" + a.d.nome : "album:" + a.d.chave) } }
            }
            Texto { y: 172; width: 162; elide: Text.ElideRight; horizontalAlignment: g.redondas ? Text.AlignHCenter : Text.AlignLeft; text: a.d.nome; tamanho: 13.5; peso: 600 }
            Texto { y: 190; width: 162; elide: Text.ElideRight; horizontalAlignment: g.redondas ? Text.AlignHCenter : Text.AlignLeft; text: g.redondas ? a.d.sub : a.d.artista; tamanho: 12.5; cor: Tema.tx62 }
        }
    }
}
