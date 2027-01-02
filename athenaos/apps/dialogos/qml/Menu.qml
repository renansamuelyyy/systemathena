import QtQuick

// Menu das janelas do sistema: aparece dentro da própria janela, embaixo de quem pediu. opções: [{nome, icone (tema), traco, linha}]
Item {
    id: m
    anchors.fill: parent
    visible: false
    z: 100
    property var opcoes: []
    property int atual: -1
    property var escolhido: null
    property int marcada: -1
    property Item antes: null
    property real largura: 200
    function abrir(origem, ops, at, feito) {
        opcoes = ops; atual = at; escolhido = feito; marcada = at
        const p = origem.mapToItem(m.parent, 0, 0)
        largura = Math.max(200, origem.width)
        const alt = ops.reduce((s, o) => s + (o.linha ? 9 : 32), 12)
        caixa.x = Math.max(8, Math.min(p.x, m.parent.width - largura - 8))
        const embaixo = p.y + origem.height + 4
        cabe = Math.min(alt, m.parent.height - 16)
        caixa.y = Math.max(8, Math.min(embaixo, m.parent.height - cabe - 8))
        antes = m.Window.window ? m.Window.window.activeFocusItem : null
        abriuEm = Date.now(); visible = true; forceActiveFocus()
    }
    property real cabe: 100
    property double abriuEm: 0              // o segundo clique de um clique duplo não escolhe sem ver, nem fecha
    function fechar() { visible = false; Uso.folhaFechou = Date.now(); if (antes) antes.forceActiveFocus() }
    function pegar(i) { const f = escolhido; fechar(); if (f) f(i) }
    function andar(n) { let k = marcada; for (let i = 0; i < opcoes.length; ++i) { k = (k + n + opcoes.length) % opcoes.length; if (!opcoes[k].linha) break } marcada = k; lista.positionViewAtIndex(k, ListView.Contain) }
    Keys.onPressed: (e) => {
        e.accepted = true
        if (e.key === Qt.Key_Escape) fechar()
        else if (e.key === Qt.Key_Down) andar(1)
        else if (e.key === Qt.Key_Up) andar(-1)
        else if ((e.key === Qt.Key_Return || e.key === Qt.Key_Enter || e.key === Qt.Key_Space) && marcada >= 0) pegar(marcada)
    }
    MouseArea { anchors.fill: parent; acceptedButtons: Qt.AllButtons; hoverEnabled: true; onPressed: if (Date.now() - m.abriuEm > 400) m.fechar(); onWheel: (w) => {} }
    Rectangle { anchors { fill: caixa; margins: -1; topMargin: 3; bottomMargin: -5 } radius: 13; color: Qt.rgba(0, 0, 0, .10) }
    Rectangle {
        id: caixa
        width: m.largura; height: m.cabe
        radius: 12
        color: Tema.escuro ? "#2C2E38" : "#FFFFFF"
        border { width: 1; color: Tema.escuro ? Qt.rgba(1, 1, 1, .12) : Qt.rgba(0, 0, 0, .1) }
        ListView {
            id: lista
            anchors { fill: parent; margins: 6 }
            clip: true
            boundsBehavior: Flickable.StopAtBounds
            interactive: contentHeight > height
            model: m.opcoes
            delegate: Rectangle {
                required property var modelData
                required property int index
                readonly property bool acesa: !modelData.linha && m.marcada === index
                width: lista.width; height: modelData.linha ? 9 : 32
                radius: 8
                color: acesa ? (Tema.escuro ? Qt.rgba(1, 1, 1, .12) : Qt.rgba(0, 0, 0, .06)) : "transparent"
                Rectangle { visible: !!modelData.linha; anchors.centerIn: parent; width: parent.width - 12; height: 1; color: Tema.linha6 }
                Image { id: fig; visible: !!modelData.icone; x: 8; width: 20; height: 20; anchors.verticalCenter: parent.verticalCenter; sourceSize: Qt.size(40, 40); source: modelData.icone ? "image://icone/" + modelData.icone : "" }
                Traco { visible: !!modelData.traco; x: 9; tamanho: 17; anchors.verticalCenter: parent.verticalCenter; nome: modelData.traco || ""; cor: Tema.destaque }
                Text {
                    visible: !modelData.linha
                    anchors { left: parent.left; leftMargin: modelData.icone || modelData.traco ? 37 : 10; right: parent.right; rightMargin: 28; verticalCenter: parent.verticalCenter }
                    text: modelData.nome || ""; elide: Text.ElideRight
                    font { family: Tema.fonte; pixelSize: 13; weight: index === m.atual ? 600 : 400 }
                    color: Tema.tx
                }
                Traco { visible: index === m.atual && !modelData.linha; anchors { right: parent.right; rightMargin: 9; verticalCenter: parent.verticalCenter } nome: "ok"; tamanho: 13; grossura: 2.4; cor: Tema.destaque }
                MouseArea { anchors.fill: parent; enabled: !modelData.linha; hoverEnabled: true; onEntered: m.marcada = index; onClicked: if (Date.now() - m.abriuEm > 400) m.pegar(index) }
            }
        }
    }
}
