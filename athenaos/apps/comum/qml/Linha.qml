import QtQuick

// Linha de cartão: texto 13 px à esquerda (padding 14), o que for passado fica à direita; divisória de meio pixel
Item {
    id: l
    property string titulo
    property string valor
    property bool ultima: false
    property bool clicavel: false
    default property alias direita: dir.data
    signal clicado()
    width: parent ? parent.width : 0
    height: 40

    Rectangle { anchors.fill: parent; color: Tema.passar; visible: l.clicavel && ma.containsMouse }
    Text {
        anchors { left: parent.left; leftMargin: 14; verticalCenter: parent.verticalCenter }
        width: Math.min(implicitWidth, parent.width - 28 - dir.width - (v.visible ? v.implicitWidth + 16 : 0))
        elide: Text.ElideRight
        text: l.titulo
        font { family: Tema.fonte; pixelSize: 13 }
        color: Tema.tx
    }
    Texto {
        id: v
        visible: l.valor !== ""
        anchors { right: parent.right; rightMargin: 14; verticalCenter: parent.verticalCenter }
        text: l.valor
        tamanho: 12.5
        cor: Tema.tx2
    }
    Row {
        id: dir
        anchors { right: parent.right; rightMargin: 14; verticalCenter: parent.verticalCenter }
        spacing: 8
    }
    Rectangle { visible: !l.ultima; anchors { left: parent.left; right: parent.right; bottom: parent.bottom } height: 1; color: Tema.linha }
    MouseArea { id: ma; anchors.fill: parent; enabled: l.clicavel; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: l.clicado(); z: -1 }
}
