import QtQuick

// Informações da foto: nome (dá para mudar), cores, detalhes do arquivo e da câmera
Rectangle {
    id: p
    property int foto: -1
    property int versao: Fotos.versao
    readonly property var d: { versao; return foto >= 0 ? Fotos.detalhes(foto) : ({}) }
    signal aviso(string texto)
    width: 296
    height: col.height + 34
    radius: 18
    color: Qt.rgba(26 / 255, 17 / 255, 13 / 255, .62)
    MouseArea { anchors.fill: parent; onWheel: (w) => {} }
    onFotoChanged: { nome.focus = false; erro.text = "" }
    Column {
        id: col
        x: 18; y: 18; width: parent.width - 36
        TextInput { activeFocusOnTab: true
            id: nome
            width: parent.width
            text: p.d.titulo || ""
            readOnly: !!p.d.apagada
            font { family: Tema.fonte; pixelSize: 17; weight: 700 }
            color: "#FFFFFF"; selectionColor: Tema.destaque; selectedTextColor: "#FFFFFF"
            clip: true; selectByMouse: true
            onActiveFocusChanged: if (activeFocus) selectAll(); else text = Qt.binding(() => p.d.titulo || "")
            Keys.onEscapePressed: { focus = false }
            onAccepted: { const e = Fotos.renomear(p.foto, text); erro.text = e; if (!e) focus = false }
            HoverHandler { cursorShape: Qt.IBeamCursor }
            Rectangle { visible: nome.activeFocus; z: -1; anchors.fill: parent; anchors.margins: -5; radius: 7; color: Qt.rgba(0, 0, 0, .3); border { width: 1; color: Qt.rgba(1, 1, 1, .35) } }
        }
        Text { id: erro; visible: text !== ""; width: parent.width; topPadding: 6; wrapMode: Text.Wrap; font { family: Tema.fonte; pixelSize: 12 } color: "#FFB4AE" }
        Text { visible: !erro.visible; topPadding: 4; text: p.d.apagada ? "Está em Apagadas" : nome.activeFocus ? "Enter guarda o nome novo" : "Clique no nome para mudar"; font { family: Tema.fonte; pixelSize: 12 } color: Qt.rgba(1, 1, 1, .8) }
        Item { width: 1; height: 14 }
        Recorte {
            width: parent.width; height: cores.visible ? 34 : 0
            raio: 9
            Row {
                id: cores
                visible: (p.d.cores || []).length > 0
                readonly property real soma: (p.d.cores || []).reduce((s, c) => s + c.peso, 0)
                Repeater { model: p.d.cores || []; delegate: Rectangle { required property var modelData; width: 260 * modelData.peso / cores.soma; height: 34; color: modelData.cor
                    Toque { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: { copia.text = parent.modelData.cor; copia.selectAll(); copia.copy(); p.aviso("Cor " + parent.modelData.cor + " copiada") } } } }
            }
            TextInput { id: copia; visible: false }
        }
        Item { width: 1; height: 14 }
        Repeater {
            model: p.d.linhas || []
            delegate: Item {
                id: l
                required property var modelData
                width: col.width; height: Math.max(33, vl.height + 17)
                Rectangle { width: parent.width; height: 1; color: Qt.rgba(1, 1, 1, .13) }
                Text { id: nl; y: 9; text: l.modelData.nome; font { family: Tema.fonte; pixelSize: 12 } color: Qt.rgba(1, 1, 1, .78) }
                Text { id: vl; y: 9; anchors.right: parent.right; width: Math.min(implicitWidth, parent.width - nl.width - 14); horizontalAlignment: Text.AlignRight; wrapMode: Text.Wrap; maximumLineCount: 3; elide: Text.ElideRight; text: l.modelData.valor; font { family: Tema.fonte; pixelSize: 12; weight: 500 } color: "#FFFFFF" }
            }
        }
        Rectangle { width: parent.width; height: 1; color: Qt.rgba(1, 1, 1, .13) }
        Item { width: 1; height: 12 }
        Row {
            spacing: 8
            BotaoVidro { width: 142; height: 34; radius: 10; texto: "Mostrar na pasta"; onClicado: Fotos.mostrarNoArquivos(p.foto) }
            BotaoVidro { width: 126; height: 34; radius: 10; visible: !p.d.video && !p.d.apagada; texto: "Papel de parede"; onClicado: Fotos.papelDeParede(p.foto) }
        }
        Item { width: 1; height: 8; visible: mapa.visible || orig.visible }
        BotaoVidro { id: mapa; visible: !!p.d.local; width: 260; height: 34; radius: 10; texto: "Ver no mapa onde foi tirada"; onClicado: Fotos.verNoMapa(p.d.lat, p.d.lon) }
        Item { width: 1; height: 8; visible: mapa.visible && orig.visible }
        BotaoVidro { id: orig; visible: !!p.d.editada; width: 260; height: 34; radius: 10; texto: "Voltar à original"; onClicado: Edicao.voltarAOriginal(p.foto) }
    }
}
