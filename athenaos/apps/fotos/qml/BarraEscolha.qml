import QtQuick

// Barra flutuante das fotos escolhidas
Rectangle {
    id: b
    property int n: 0
    property var acoes: []            // [{texto, cor?, acao}]
    signal soltar()
    readonly property bool aberta: n > 0
    readonly property bool solta: true         // as fotos continuam recebendo o teclado
    width: linha.width + 26; height: 48; radius: 16
    color: Tema.escuro ? Qt.rgba(70 / 255, 73 / 255, 86 / 255, .97) : Qt.rgba(28 / 255, 30 / 255, 38 / 255, .92)
    opacity: aberta ? 1 : 0
    visible: opacity > 0
    transform: Translate { y: b.aberta ? 0 : 14; Behavior on y { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } } }
    Behavior on opacity { NumberAnimation { duration: 140 } }
    Rectangle { z: -1; anchors.fill: parent; anchors.margins: -1; anchors.topMargin: 3; anchors.bottomMargin: -7; radius: 20; color: Qt.rgba(0, 0, 0, .10) }
    MouseArea { anchors.fill: parent }
    property int ultimo: 1
    onNChanged: if (n > 0) ultimo = n
    Row {
        id: linha
        x: 18; anchors.verticalCenter: parent.verticalCenter
        spacing: 4
        Text { anchors.verticalCenter: parent.verticalCenter; rightPadding: 8; text: b.ultimo === 1 ? "1 escolhida" : b.ultimo + " escolhidas"; font { family: Tema.fonte; pixelSize: 13; weight: 600 } color: "#FFFFFF" }
        Repeater {
            model: b.acoes
            delegate: Rectangle {
                id: a
                required property var modelData
                width: ta.width + 24; height: 34; radius: 10
                color: ma.containsMouse ? Qt.rgba(1, 1, 1, .14) : "transparent"
                Text { id: ta; anchors.centerIn: parent; text: a.modelData.texto; font { family: Tema.fonte; pixelSize: 13; weight: 500 } color: a.modelData.cor || "#FFFFFF" }
                MouseArea { id: ma; anchors.fill: parent; hoverEnabled: true; onClicked: a.modelData.acao(a) }
            }
        }
        Rectangle {
            width: 32; height: 32; radius: 10; anchors.verticalCenter: parent.verticalCenter
            color: mx.containsMouse ? Qt.rgba(1, 1, 1, .24) : Qt.rgba(1, 1, 1, .12)
            Accessible.role: Accessible.Button; Accessible.name: "Soltar a escolha"
            Simbolo { anchors.centerIn: parent; nome: "fechar"; tamanho: 16; cor: "#FFFFFF" }
            MouseArea { id: mx; anchors.fill: parent; hoverEnabled: true; onClicked: b.soltar() }
        }
    }
}
