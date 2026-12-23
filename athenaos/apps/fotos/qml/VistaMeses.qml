import QtQuick

// Meses e Anos: capas grandes, com as fotos de cada período
ListView {
    id: v
    property bool anos: false
    signal escolheu(string chave)
    readonly property int versao: Fotos.versao
    function encher() { const y = contentY; model = anos ? Fotos.anos() : Fotos.meses(width > 900 ? 3 : 2); contentY = Math.min(y, Math.max(0, contentHeight - height)) }
    onVersaoChanged: if (visible) espera.restart()
    onVisibleChanged: if (visible) encher()
    onAnosChanged: { encher(); positionViewAtBeginning() }
    onWidthChanged: espera.restart()
    Timer { id: espera; interval: 60; onTriggered: if (v.visible) v.encher() }
    clip: true
    boundsBehavior: Flickable.StopAtBounds
    leftMargin: 24; rightMargin: 24; bottomMargin: 24
    cacheBuffer: 500
    delegate: Item {
        id: linha
        required property var modelData
        width: v.width - 48
        height: modelData.altura * (modelData.ano ? 1 : Math.max(.7, Math.min(1.15, v.width / 1140))) + (modelData.ano ? 0 : 12)
        Text { visible: !!modelData.ano; y: 6; text: modelData.ano || ""; font { family: Tema.fonte; pixelSize: 26; weight: 700; letterSpacing: -.5 } color: Tema.tx }
        Row {
            id: fila
            visible: !modelData.ano
            spacing: 12
            width: parent.width; height: parent.height - 12
            readonly property var cs: modelData.cartoes || []
            readonly property real pesos: cs.reduce((s, c) => s + c.peso, 0)
            Repeater {
                model: fila.cs
                delegate: Item {
                    id: c
                    required property var modelData
                    width: Math.floor((fila.width - 12 * (fila.cs.length - 1)) * modelData.peso / fila.pesos)
                    height: fila.height
                    readonly property int extras: modelData.capas.length - 1
                    readonly property real lado: extras > 0 ? Math.round(width / 3.6) : 0
                    Accessible.role: Accessible.Button
                    Accessible.name: modelData.nome + ", " + modelData.n + " fotos"
                    FotoRedonda { width: c.width - (c.lado ? c.lado + 3 : 0); height: c.height; raio: 0; endereco: c.modelData.capas[0] || "" }
                    Column {
                        x: c.width - c.lado; spacing: 3
                        Repeater { model: c.extras; delegate: FotoRedonda { required property int index; width: c.lado; height: (c.height - 3 * (c.extras - 1)) / c.extras; raio: 0; endereco: c.modelData.capas[index + 1] } }
                    }
                    Rectangle { anchors { left: parent.left; right: parent.right; bottom: parent.bottom } height: Math.min(150, parent.height * .55); gradient: Gradient { GradientStop { position: 0; color: "transparent" } GradientStop { position: 1; color: Qt.rgba(0, 0, 0, .70) } } }
                    Rectangle { anchors.fill: parent; color: "#FFFFFF"; opacity: mc.containsMouse ? .08 : 0; Behavior on opacity { NumberAnimation { duration: 140 } } }
                    Column {
                        x: 22; anchors { bottom: parent.bottom; bottomMargin: 17 }
                        spacing: 3
                        Text { text: c.modelData.nome; font { family: Tema.fonte; pixelSize: c.modelData.grande ? 46 : 33; weight: 700; letterSpacing: -1 } color: "#FFFFFF" }
                        Text { text: Formato.milhar(c.modelData.n) + (c.modelData.n === 1 ? " foto" : " fotos"); font { family: Tema.fonte; pixelSize: 13; weight: 500 } color: "#FFFFFF" }
                    }
                    BorderImage { anchors.fill: parent; source: "image://cantos/" + String(Tema.conteudo).slice(-6) + "/18"; border { left: 18; right: 18; top: 18; bottom: 18 } }
                    MouseArea { id: mc; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: v.escolheu(c.modelData.chave) }
                }
            }
        }
    }
}
