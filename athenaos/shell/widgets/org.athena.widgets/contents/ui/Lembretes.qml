import QtQuick

// Lembretes (desenho): quantos são, em azul, e a lista com um círculo para marcar como feito (cabem três; o resto rola).
// Marcar risca e espera alguns segundos: clicar de novo desfaz. Clicar no título adiciona um lembrete; tudo fica salvo.
Item {
    id: raiz
    property var conf
    // tamanhos fracionados do desenho (11,5 e 12,5 px): o Qt só aceita pixel inteiro, então convertemos para pontos
    // medindo a fonte de verdade (o DPI de fonte do sistema pode não ser 96)
    FontMetrics { id: _fmPx; font.family: "Inter"; font.pixelSize: 100 }
    FontMetrics { id: _fmPt; font.family: "Inter"; font.pointSize: 75 }
    readonly property real kPt: _fmPt.height > 0 ? 0.75 * _fmPx.height / _fmPt.height : 0.75

    readonly property var itens: conf.itens || []
    function salvar(l) { conf.itens = l }
    // marcados: saem da lista depois de 5 segundos sem mexer
    property var feitos: []
    property string aberto: ""        // um texto que não cabe: clicar nele mostra tudo
    function marcar(t) { const l = feitos.slice(), i = l.indexOf(t); if (i >= 0) l.splice(i, 1); else l.push(t); feitos = l; if (l.length) tira.restart(); else tira.stop() }
    Timer { id: tira; interval: 5000; onTriggered: { const f = raiz.feitos.slice(); raiz.salvar(raiz.itens.filter((x) => { const i = f.indexOf(x); if (i < 0) return true; f.splice(i, 1); return false })); raiz.feitos = [] } }

    Cartao {
        anchors.fill: parent
        id: c

        Item {
            id: topo
            width: parent.width; height: 30
            Text {
                id: numero
                text: raiz.itens.length - raiz.feitos.length
                color: c.acento
                font.family: "Inter"; font.pixelSize: 26; font.weight: 650
                font.features: { "tnum": 1, "cv11": 1 }
            }
            Text {
                anchors.right: parent.right
                anchors.baseline: numero.baseline
                text: novo.visible ? "Enter salva" : raiz.feitos.length ? "Desfazer" : "Lembretes"
                color: c.tx2
                font.family: "Inter"; font.pixelSize: 12; font.weight: 600
            }
            MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: (m) => { if (raiz.feitos.length && m.x > width / 2) { tira.stop(); raiz.feitos = [] } else { novo.visible = true; novo.forceActiveFocus() } } }
        }
        Column {
            y: topo.height + 2
            width: parent.width
            TextInput { activeFocusOnTab: true
                id: novo
                visible: false; clip: true
                width: parent.width; height: 26
                verticalAlignment: TextInput.AlignVCenter
                color: c.tx; font.family: "Inter"; font.pointSize: 12.5 * raiz.kPt; font.hintingPreference: Font.PreferNoHinting
                Text { visible: !novo.text; anchors.verticalCenter: parent.verticalCenter; text: "Novo lembrete"; color: c.tx2; font: novo.font }
                Keys.onReturnPressed: { if (text.trim()) raiz.salvar([text.trim()].concat(raiz.itens)); text = ""; visible = false }
                Keys.onEscapePressed: { text = ""; visible = false }
                onActiveFocusChanged: if (!activeFocus && !text.trim()) { text = ""; visible = false }      // com algo escrito, fica à espera
            }
            ListView {
                id: lista
                width: parent.width + 6; height: Math.max(0, c.height - 28 - topo.height - 2 - (novo.visible ? novo.height : 0) + 8); visible: raiz.itens.length > 0
                clip: true; boundsBehavior: Flickable.StopAtBounds; model: raiz.itens
                // o que falta ver: um fio à direita, só quando não cabe
                Rectangle { visible: lista.contentHeight > lista.height + 1; parent: lista; anchors.right: parent.right; width: 3; radius: 1.5; color: Qt.alpha(c.tx, .22); height: Math.max(14, lista.height * lista.visibleArea.heightRatio); y: lista.height * lista.visibleArea.yPosition }
                delegate: Item {
                    id: um
                    required property string modelData
                    required property int index
                    readonly property bool feito: raiz.feitos.indexOf(modelData) >= 0
                    width: lista.width - 6; height: Math.max(28, tl.implicitHeight + 11)
                    Rectangle {
                        y: 8; width: 12; height: 12; radius: 6
                        color: um.feito ? c.acento : area.containsMouse ? Qt.alpha(c.acento, 0.25) : "transparent"
                        border.width: 1.5; border.color: c.acento
                        MouseArea { id: area; anchors.fill: parent; anchors.margins: -8; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; Accessible.role: Accessible.CheckBox; Accessible.name: um.modelData; onClicked: raiz.marcar(um.modelData) }
                    }
                    MouseArea { x: 21; width: parent.width - 21; height: parent.height; onClicked: raiz.aberto = raiz.aberto === um.modelData ? "" : um.modelData }
                    Text {
                        id: tl
                        x: 21; width: parent.width - 21; elide: Text.ElideRight; wrapMode: Text.Wrap; maximumLineCount: raiz.aberto === um.modelData ? 12 : 1
                        anchors.verticalCenter: parent.verticalCenter
                        text: um.modelData
                        color: um.feito ? c.tx2 : c.tx; font.family: "Inter"; font.pointSize: 12.5 * raiz.kPt; font.hintingPreference: Font.PreferNoHinting; font.strikeout: um.feito
                    }
                    Rectangle { anchors.bottom: parent.bottom; width: parent.width; height: 1; color: Qt.alpha(c.linha, c.linha.a * 0.5) }
                }
            }
            Text {
                visible: raiz.itens.length === 0 && !novo.visible
                width: parent.width; height: 60
                verticalAlignment: Text.AlignVCenter
                wrapMode: Text.Wrap
                text: "Toque no número para adicionar um lembrete"
                color: c.tx2; font.family: "Inter"; font.pixelSize: 12
            }
        }
    }
}
