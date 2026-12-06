import QtQuick

// Linha de cartão: título (e explicação, se houver) à esquerda, controle à direita.
Item {
    id: l
    property string titulo
    property string sub
    property string icone: ""          // quadradinho colorido à esquerda (opcional)
    property color corIcone: "#8E8E93"
    property bool ultima: false
    property bool clicavel: false
    default property alias direita: dir.data
    signal clicado()

    width: parent ? parent.width : 0
    height: Math.max(sub ? 58 : 46, textos.implicitHeight + 22)

    Rectangle { anchors.fill: parent; anchors.margins: 1; radius: 12; color: Tema.passar; visible: l.clicavel && ma.containsMouse }

    Rectangle {
        id: quad
        visible: l.icone !== ""
        anchors { left: parent.left; leftMargin: 16; verticalCenter: parent.verticalCenter }
        width: 24; height: 24; radius: 6
        color: l.corIcone
        Simbolo { anchors.centerIn: parent; nome: l.icone; tamanho: 15; cor: "#fff" }
    }
    Column {
        id: textos
        anchors { left: quad.visible ? quad.right : parent.left; leftMargin: quad.visible ? 10 : 16
                  right: dir.left; rightMargin: 16; verticalCenter: parent.verticalCenter }
        spacing: 2
        Text { width: parent.width; text: l.titulo; wrapMode: Text.Wrap; font { family: Tema.fonte; pixelSize: 13; weight: l.sub ? Font.Medium : Font.Normal } color: Tema.tx }
        Text { width: parent.width; visible: l.sub !== ""; text: l.sub; wrapMode: Text.Wrap; font { family: Tema.fonte; pointSize: 8.625 } color: Tema.tx2; lineHeight: 1.1 }
    }
    Row {
        id: dir
        anchors { right: parent.right; rightMargin: 16; verticalCenter: parent.verticalCenter }
        spacing: 8
    }
    Rectangle {
        visible: !l.ultima
        anchors { left: parent.left; leftMargin: 16; right: parent.right; bottom: parent.bottom }
        height: 1
        color: Tema.linha
    }
    MouseArea { id: ma; anchors.fill: parent; enabled: l.clicavel; hoverEnabled: true; onClicked: l.clicado(); z: -1 }
}
