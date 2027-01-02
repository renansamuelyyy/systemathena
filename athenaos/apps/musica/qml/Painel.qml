import QtQuick

// À direita: a letra da música ou a fila
Item {
    id: p
    property var jan
    Rectangle { width: 1; height: parent.height; color: Tema.linha6 }
    Segmentos { x: 20; y: 13; opcoes: ["Letra", "Fila"]; tamanho: 13; atual: p.jan.painel === "fila" ? 1 : 0; onEscolhido: (i) => p.jan.painel = i ? "fila" : "letra" }
    // ─── letra
    ListView {
        id: le
        visible: p.jan.painel === "letra"
        anchors { fill: parent; topMargin: 60; leftMargin: 20; rightMargin: 14; bottomMargin: 8 }
        clip: true; boundsBehavior: Flickable.StopAtBounds; model: Tocador.letra; bottomMargin: 110; topMargin: 8
        readonly property bool tempo: Tocador.letra.length > 0 && Tocador.letra[0].t >= 0
        property bool mexeu: false
        onMovementStarted: { mexeu = true; volta.restart() }
        Timer { id: volta; interval: 5000; onTriggered: le.mexeu = false }
        Connections { target: Tocador; function onLinhaMudou() { if (le.tempo && !le.mexeu && Tocador.linhaDaLetra >= 0) { an.from = le.contentY; le.positionViewAtIndex(Tocador.linhaDaLetra, ListView.Center); an.to = le.contentY; le.contentY = an.from; an.restart() } } function onAtualMudou() { le.contentY = -8 } }
        NumberAnimation { id: an; target: le; property: "contentY"; duration: 320; easing.type: Easing.OutCubic }
        delegate: Text {
            required property var modelData
            required property int index
            readonly property bool agora: Tocador.linhaDaLetra === index
            width: le.width - 10; topPadding: 5; bottomPadding: 5; wrapMode: Text.Wrap; textFormat: Text.PlainText; text: modelData.texto || (le.tempo ? "♪" : " ")
            font { family: Tema.fonte; pixelSize: le.tempo ? 18 : 15; weight: le.tempo ? 600 : 400 } color: !le.tempo || agora ? Tema.tx : Tema.tx3
            Behavior on color { ColorAnimation { duration: 200 } }
            Toque { anchors.fill: parent; enabled: le.tempo; cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor; onClicked: { le.mexeu = false; Tocador.buscar(parent.modelData.t + .02) } }
        }
        Rolagem { alvo: le }
    }
    Texto { visible: p.jan.painel === "letra" && !Tocador.letra.length; x: 20; y: 70; width: parent.width - 40; wrapMode: Text.WordWrap; tamanho: 13.5; alturaLinha: 20; cor: Tema.tx62; text: Tocador.atual < 0 ? "A letra da música que estiver tocando aparece aqui" : "Esta música não traz a letra. Um arquivo .lrc com o mesmo nome, na mesma pasta, aparece aqui" }
    // ─── fila
    Item {
        visible: p.jan.painel === "fila"
        anchors { fill: parent; topMargin: 56 }
        Row {
            x: 20; y: 4; spacing: 4
            BotaoTraco { traco: "embaralha"; dica: Tocador.misturar ? "Não misturar" : "Misturar"; cor: Tocador.misturar ? Tema.destaque : Tema.tx; ligado: Tocador.misturar; onClicado: Tocador.misturar = !Tocador.misturar }
            BotaoTraco { traco: "repete"; dica: ["Repetir a fila", "Repetir esta música", "Não repetir"][Tocador.repetir]; cor: Tocador.repetir ? Tema.destaque : Tema.tx; ligado: Tocador.repetir > 0; onClicado: Tocador.repetir = Tocador.repetir + 1; Rectangle { visible: Tocador.repetir === 2; x: 20; y: 3; width: 12; height: 12; radius: 6; color: Tema.destaque; Texto { anchors.centerIn: parent; text: "1"; tamanho: 9; peso: 700; cor: "#FFFFFF" } } }
        }
        Texto { anchors { right: parent.right; rightMargin: 20 } y: 11; visible: Tocador.naFila > 1; text: "Limpar"; tamanho: 13; peso: 500; cor: Tema.escuro ? "#8FB6FF" : "#1F5FD6"; Toque { anchors { fill: parent; margins: -8 } cursorShape: Qt.PointingHandCursor; onClicked: Tocador.limparFila() } }
        ListView {
            id: fi
            property real sobreY: -1
            anchors { fill: parent; topMargin: 44; bottomMargin: 8 } clip: true; reuseItems: true; boundsBehavior: Flickable.StopAtBounds; bottomMargin: 110
            model: p.jan.modeloFila
            function arrumar(de, y) { const k = Math.max(0, Math.min(count - 1, Math.floor(y / 52))); if (k !== de) p.jan.modeloFila.mover(de, k) }
            Component.onCompleted: if (Tocador.indice > 3) positionViewAtIndex(Tocador.indice, ListView.Center)
            delegate: Rectangle {
                id: it
                required property int index
                required property string titulo
                required property string artista
                required property string capa
                required property int fid
                readonly property bool esta: index === Tocador.indice
                x: 10; width: fi.width - 20; height: 52; radius: 10; color: esta ? Qt.rgba(52 / 255, 120 / 255, 246 / 255, Tema.escuro ? .2 : .1) : mi.containsMouse || mx.containsMouse ? Tema.passar : "transparent"
                opacity: index < Tocador.indice ? .55 : mi.puxa ? .5 : 1
                Capa { x: 10; anchors.verticalCenter: parent.verticalCenter; width: 36; height: 36; raio: 8; capa: it.capa }
                Texto { x: 56; y: 10; width: parent.width - 56 - 34; elide: Text.ElideRight; text: it.titulo; tamanho: 13; peso: it.esta ? 600 : 500 }
                Texto { x: 56; y: 28; width: parent.width - 56 - 34; elide: Text.ElideRight; text: it.artista; tamanho: 12; cor: Tema.tx62 }
                MouseArea { id: mi; anchors.fill: parent; hoverEnabled: true; acceptedButtons: Qt.LeftButton | Qt.RightButton; preventStealing: puxa; property bool puxa: false; property real y0; onPressed: (m) => { y0 = m.y } onPositionChanged: (m) => { if (pressedButtons & Qt.LeftButton && !Uso.dedo) { if (!puxa && Math.abs(m.y - y0) > 8) puxa = true; if (puxa) fi.sobreY = mapToItem(fi.contentItem, 0, m.y).y } } onReleased: { if (puxa) { puxa = false; const y = fi.sobreY; fi.sobreY = -1; fi.arrumar(it.index, y) } } onCanceled: { puxa = false; fi.sobreY = -1 } onClicked: (m) => { if (m.button === Qt.RightButton) { cq.x = m.x; cq.y = m.y; p.jan.menuDaFaixa(cq, it.fid, "fila", it.index) } } onDoubleClicked: Tocador.irPara(it.index); Item { id: cq; width: 1; height: 1 } }
                Traco { visible: mi.containsMouse || mx.containsMouse; anchors { right: parent.right; rightMargin: 12; verticalCenter: parent.verticalCenter } nome: "x"; tamanho: 13; cor: Tema.tx62; Toque { id: mx; anchors { fill: parent; margins: -8 } hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: Tocador.tirarDaFila(it.index); onDoubleClicked: {} } }
            }
            Rectangle { visible: fi.sobreY >= 0; parent: fi.contentItem; x: 10; width: fi.width - 20; height: 2; radius: 1; color: Tema.destaque; z: 20; y: Math.max(0, Math.min(fi.count, Math.round(fi.sobreY / 52))) * 52 - 1 }
            Rolagem { alvo: fi }
        }
        Texto { visible: Tocador.naFila === 0; x: 20; y: 54; width: parent.width - 40; wrapMode: Text.WordWrap; tamanho: 13.5; alturaLinha: 20; cor: Tema.tx62; text: "O que for tocar em seguida aparece aqui" }
    }
}
