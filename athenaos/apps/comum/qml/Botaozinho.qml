import QtQuick

// Botão de texto na cor de destaque (ex.: "Marcar tudo como lido"): 600 13px
Item {
    id: b
    property string texto
    property color cor: Tema.destaque
    signal clicado()
    implicitWidth: t.implicitWidth
    implicitHeight: 18
    width: implicitWidth; height: implicitHeight
    opacity: ma.pressed ? .6 : (ma.containsMouse ? .85 : 1)
    Text { id: t; anchors.verticalCenter: parent.verticalCenter; text: b.texto; font { family: Tema.fonte; pixelSize: 13; weight: 600 } color: b.cor }
    MouseArea { id: ma; anchors.fill: parent; anchors.margins: -4; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: b.clicado() }
}
