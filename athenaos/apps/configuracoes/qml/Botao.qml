import QtQuick

// Botão de texto na cor de destaque (ex.: "+ Adicionar foto")
Item {
    id: b
    property string texto
    property string icone: ""
    signal clicado()
    implicitWidth: r.implicitWidth
    implicitHeight: 24
    opacity: ma.pressed ? .6 : (ma.containsMouse ? .85 : 1)
    Row {
        id: r
        anchors.verticalCenter: parent.verticalCenter
        spacing: 4
        Simbolo { visible: b.icone !== ""; nome: b.icone; tamanho: 14; cor: Tema.destaque; anchors.verticalCenter: parent.verticalCenter }
        Text { text: b.texto; font { family: Tema.fonte; pixelSize: 13; weight: Font.DemiBold } color: Tema.destaque; anchors.verticalCenter: parent.verticalCenter }
    }
    MouseArea { id: ma; anchors.fill: parent; anchors.margins: -4; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: b.clicado() }
}
