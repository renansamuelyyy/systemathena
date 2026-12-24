import QtQuick

// Botão dos desenhos novos: cantos 10, texto 13 px semi-negrito
Rectangle {
    id: b
    property string texto
    property color fundo
    property color cor
    signal clicado()
    radius: 10
    color: fundo
    opacity: m.pressed ? .75 : m.containsMouse ? .92 : 1
    Accessible.role: Accessible.Button
    Accessible.name: texto
    Text { anchors { fill: parent; leftMargin: 8; rightMargin: 8 } horizontalAlignment: Text.AlignHCenter; verticalAlignment: Text.AlignVCenter; elide: Text.ElideRight; text: b.texto; font { family: "Inter"; pixelSize: 13; weight: 600 } color: b.cor }
    MouseArea { id: m; anchors.fill: parent; hoverEnabled: true; onClicked: b.clicado() }
}
