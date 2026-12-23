import QtQuick

// Aviso rápido embaixo ("Foi para Apagadas"), com Desfazer quando dá
Rectangle {
    id: r
    property string texto: ""
    property bool desfaz: false
    signal desfazer()
    function mostrar(t, d) { texto = t; desfaz = d; aberto = true; sumir.interval = d ? 7000 : 3500; sumir.restart() }
    property bool aberto: false
    width: l.width + 32; height: 38; radius: 13
    color: Tema.escuro ? "#4A4D59" : "#1C1E26"
    opacity: aberto ? 1 : 0
    visible: opacity > 0
    Behavior on opacity { NumberAnimation { duration: 180 } }
    Row {
        id: l
        x: 16; anchors.verticalCenter: parent.verticalCenter; spacing: 14
        Text { text: r.texto; font { family: Tema.fonte; pixelSize: 13; weight: 500 } color: "#FFFFFF" }
        Text {
            visible: r.desfaz; text: "Desfazer"; font { family: Tema.fonte; pixelSize: 13; weight: 600 } color: "#8DB4FF"
            MouseArea { anchors.fill: parent; anchors.margins: -9; cursorShape: Qt.PointingHandCursor; onClicked: { r.aberto = false; r.desfazer() } }
        }
    }
    Timer { id: sumir; onTriggered: r.aberto = false }
}
