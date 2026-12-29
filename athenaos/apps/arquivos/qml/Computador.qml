import QtQuick

// "Este computador" (desenho 25): cada disco com o que sobra, as pastas da pessoa e, num link, a raiz do sistema.
Flickable {
    id: pc
    signal ir(url url)
    signal trancado(var disco)
    signal soltarEm(var urls, url destino, bool copiar)
    signal menuDe(var disco, Item de, real x, real y)       // botão direito (ou a tecla Menu)
    property string marcado: ""       // um clique escolhe, dois abrem, como no resto do Arquivos
    // o disco ou a pasta que está escolhido, para o menu do app e o Alt+Enter
    readonly property var escolhido: {
        if (!visible || !marcado) return null
        if (marcado.startsWith("pasta:")) return { url: marcado.slice(6), montado: true }
        return Sistema.discos.find(d => "disco:" + (d.udi || "athena") === marcado) || null
    }
    function seta(e, de, dx, dy) { if (e.modifiers & (Qt.AltModifier | Qt.ControlModifier)) { e.accepted = false; return } andar(de, dx, dy) }
    // as setas andam entre os discos e as pastas, para o mais perto naquele lado
    function andar(de, dx, dy) {
        const l = [], meio = (o) => o.mapToItem(tudo, o.width / 2, o.height / 2), a = meio(de); let melhor = null, dist = 1e9
        for (const r of [repDiscos, repPastas]) for (let i = 0; i < r.count; ++i) if (r.itemAt(i)) l.push(r.itemAt(i).alvo)
        for (const o of l) { if (o === de) continue; const b = meio(o), ex = (b.x - a.x) * dx + (b.y - a.y) * dy, lado = Math.abs((b.x - a.x) * dy) + Math.abs((b.y - a.y) * dx); if (ex > 4 && ex + lado * 2 < dist) { dist = ex + lado * 2; melhor = o } }
        if (melhor) melhor.forceActiveFocus(Qt.TabFocusReason)
    }
    function abrirDisco(d) { d.montado ? ir(d.url) : d.trancado ? trancado(d) : Sistema.montar(d.udi) }
    onVisibleChanged: { marcado = ""; if (visible) Sistema.lerDiscos() }
    property string dica: ""          // o que foi digitado na busca (Enter procura)
    contentHeight: tudo.height + 24
    boundsBehavior: Flickable.StopAtBounds
    clip: true
    Component.onCompleted: Sistema.lerDiscos()
    Timer { interval: 5000; repeat: true; running: pc.visible; onTriggered: Sistema.lerDiscos() }        // copiar ou apagar muda o que sobra

    Rectangle { width: pc.width; height: Math.max(pc.height, pc.contentHeight); color: Tema.escuro ? "#1E2027" : "#F4F4F7"; z: -1; MouseArea { anchors.fill: parent; onClicked: pc.marcado = "" } }

    component Rotulo: Text { font { family: Tema.fonte; pixelSize: 13; weight: 650 } color: Tema.tx }

    Column {
        id: tudo
        x: 28; y: 26; width: pc.width - 56
        Rotulo { text: "Discos"; x: 2; bottomPadding: 8 }
        Grid {
            id: grade
            width: parent.width; columns: width >= 560 ? 2 : 1; spacing: 14
            Repeater {
                id: repDiscos
                model: Sistema.discos
                delegate: Rectangle {
                    id: d
                    required property var modelData
                    readonly property real cheio: modelData.total > 0 ? 1 - modelData.livre / modelData.total : 0
                    width: (grade.width - (grade.columns - 1) * 14) / grade.columns; height: 100; radius: 18
                    color: maD.pressed ? Tema.sel : Tema.escuro ? (maD.containsMouse ? "#2E3039" : "#282A32") : (maD.containsMouse ? "#FBFBFD" : "#FFFFFF")
                    readonly property string chave: "disco:" + (modelData.udi || "athena")
                    border { width: soltaD.containsDrag || pc.marcado === chave ? 2 : 1; color: soltaD.containsDrag || pc.marcado === chave ? Tema.destaque : Tema.contorno }
                    Rectangle { x: 16; y: 16; width: 46; height: 46; radius: 11; color: d.modelData.cor; Simbolo { anchors.centerIn: parent; nome: d.modelData.icone; tamanho: 25; cor: "#FFFFFF" } }
                    Text { x: 75; y: 23; width: (ej.visible ? ej.x - 10 : parent.width - 16) - x; elide: Text.ElideRight; text: d.modelData.nome; font { family: Tema.fonte; pixelSize: 14; weight: 600 } color: Tema.tx }
                    Texto { x: 75; y: 42; width: (ej.visible ? ej.x - 10 : parent.width - 16) - x; elide: Text.ElideRight; tamanho: 12.5; cor: Tema.tx2; text: d.modelData.sub }
                    Rectangle {
                        visible: d.modelData.total > 0 && d.modelData.montado
                        x: 16; y: 79; width: parent.width - 32; height: 7; radius: 3.5; color: Tema.escuro ? Qt.rgba(1, 1, 1, .12) : "#E9E9ED"
                        Rectangle { width: Math.max(7, parent.width * d.cheio); height: 7; radius: 3.5; color: d.cheio > .9 ? "#E5484D" : Tema.destaque; Behavior on width { NumberAnimation { duration: 300; easing.type: Easing.OutCubic } } }
                    }
                    readonly property Item alvo: maD
                    Toque {
                        Keys.onLeftPressed: (e) => pc.seta(e, maD, -1, 0); Keys.onRightPressed: (e) => pc.seta(e, maD, 1, 0); Keys.onUpPressed: (e) => pc.seta(e, maD, 0, -1); Keys.onDownPressed: (e) => pc.seta(e, maD, 0, 1)
                        id: maD; nome: d.modelData.nome; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.ArrowCursor; acceptedButtons: Qt.LeftButton | Qt.RightButton
                        onClicked: (m) => { if (!m) { pc.abrirDisco(d.modelData); return } forceActiveFocus(); pc.marcado = d.chave; if (m.button === Qt.RightButton) pc.menuDe(d.modelData, maD, m.x, m.y) }       // (sem mouse: veio do Enter)
                        onDoubleClicked: (m) => { if (m.button === Qt.LeftButton) pc.abrirDisco(d.modelData) }
                        onActiveFocusChanged: if (activeFocus) pc.marcado = d.chave
                        Keys.onMenuPressed: pc.menuDe(d.modelData, maD, 30, 70)
                    }
                    DropArea { id: soltaD; anchors.fill: parent; enabled: d.modelData.montado; keys: ["text/uri-list"]; onDropped: (ev) => { pc.soltarEm(ev.urls, d.modelData.url, true); ev.acceptProposedAction() } }
                    Rectangle {
                        id: ej
                        visible: d.modelData.ejetavel && d.modelData.montado
                        x: parent.width - 16 - 30; y: 24; width: 30; height: 30; radius: 8; color: maE.containsMouse ? Tema.passar : "transparent"
                        Simbolo { anchors.centerIn: parent; nome: "ejetar"; tamanho: 16; cor: Tema.tx2 }
                        Toque { id: maE; nome: "Ejetar " + d.modelData.nome; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: Sistema.ejetar(d.modelData.udi) }
                    }
                }
            }
        }

        Rotulo { text: "Suas pastas"; x: 2; topPadding: 26; bottomPadding: 14 }
        Grid {
            id: pastas
            readonly property var l: Sistema.lugares
            readonly property int cabem: Math.max(3, Math.min(6, Math.floor(width / 118)))
            width: parent.width; columns: cabem; rowSpacing: 18
            Repeater {
                id: repPastas
                model: [{ n: "Área de trabalho", u: pastas.l.mesa, i: "user-desktop" }, { n: "Documentos", u: pastas.l.documentos, i: "folder-documents" }, { n: "Downloads", u: pastas.l.downloads, i: "folder-download" },
                        { n: "Imagens", u: pastas.l.imagens, i: "folder-pictures" }, { n: "Músicas", u: pastas.l.musicas, i: "folder-music" }, { n: "Vídeos", u: pastas.l.videos, i: "folder-videos" }]
                delegate: Item {
                    id: p
                    required property var modelData
                    width: pastas.width / pastas.columns; height: 106
                    readonly property string chave: "pasta:" + modelData.u
                    Rectangle { anchors { fill: parent; leftMargin: 4; rightMargin: 4 } radius: 12; color: soltaP.containsDrag || pc.marcado === p.chave ? Qt.rgba(Tema.destaque.r, Tema.destaque.g, Tema.destaque.b, .18) : maP.containsMouse ? Tema.passar : "transparent" }
                    Image { anchors.horizontalCenter: parent.horizontalCenter; y: 4; width: 76; height: 76; sourceSize: Qt.size(152, 152); source: "image://icone/" + p.modelData.i }
                    Text { anchors.horizontalCenter: parent.horizontalCenter; y: 82; width: parent.width - 12; horizontalAlignment: Text.AlignHCenter; elide: Text.ElideRight; text: p.modelData.n; font { family: Tema.fonte; pixelSize: 13; weight: 500 } color: Tema.tx }
                    readonly property Item alvo: maP
                    Toque {
                        Keys.onLeftPressed: (e) => pc.seta(e, maP, -1, 0); Keys.onRightPressed: (e) => pc.seta(e, maP, 1, 0); Keys.onUpPressed: (e) => pc.seta(e, maP, 0, -1); Keys.onDownPressed: (e) => pc.seta(e, maP, 0, 1)
                        id: maP; nome: p.modelData.n; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.ArrowCursor; acceptedButtons: Qt.LeftButton | Qt.RightButton
                        onClicked: (m) => { if (!m) { pc.ir(p.modelData.u); return } forceActiveFocus(); pc.marcado = p.chave; if (m.button === Qt.RightButton) pc.menuDe({ url: p.modelData.u, montado: true, nome: p.modelData.n }, maP, m.x, m.y) }
                        onDoubleClicked: (m) => { if (m.button === Qt.LeftButton) pc.ir(p.modelData.u) }
                        onActiveFocusChanged: if (activeFocus) pc.marcado = p.chave
                        Keys.onMenuPressed: pc.menuDe({ url: p.modelData.u, montado: true, nome: p.modelData.n }, maP, 30, 70)
                    }
                    DropArea { id: soltaP; anchors.fill: parent; keys: ["text/uri-list"]; onDropped: (ev) => { pc.soltarEm(ev.urls, p.modelData.u, ev.proposedAction === Qt.CopyAction); ev.acceptProposedAction() } }
                }
            }
        }

        Item { width: 1; height: 20 }
        Row {
            spacing: 8
            Text {
                id: raiz; text: "Arquivos do sistema"; font { family: Tema.fonte; pixelSize: 13; weight: 600; underline: maR.containsMouse } color: Tema.escuro ? Qt.lighter(Tema.destaque, 1.25) : Tema.destaque
                Toque { id: maR; nome: raiz.text; anchors { fill: parent; margins: -5 } hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: pc.ir("file:///") }
            }
            Text { text: "para quem sabe o que está fazendo"; font { family: Tema.fonte; pixelSize: 13 } color: Tema.tx2 }
        }
    }
    Rectangle {
        visible: pc.dica !== ""
        anchors.horizontalCenter: parent.horizontalCenter; y: pc.contentY + 10; width: td.implicitWidth + 28; height: 32; radius: 16; color: Tema.menuFundo; border { width: 1; color: Tema.contorno }
        Text { id: td; anchors.centerIn: parent; text: "Enter procura “" + pc.dica + "” nas suas pastas"; font { family: Tema.fonte; pixelSize: 13 } color: Tema.tx }
    }
}
