import QtQuick

// A lateral dos apps novos: ícone de 30 e nome no alto, os itens embaixo (rola se não couber)
Item {
    id: nv
    property var janela
    property string icone
    property string nome
    default property alias itens: col.data
    property alias rodape: pe.data
    anchors.fill: parent
    Arrasta { janela: nv.janela; width: parent.width; height: 54 }
    Image { x: 18; y: 14; width: 30; height: 30; sourceSize: Qt.size(90, 90); source: "image://icone/" + nv.icone }
    Texto { x: 58; y: 29 - height / 2; text: nv.nome; tamanho: 16; peso: 700 }
    Flickable {
        anchors { left: parent.left; right: parent.right; top: parent.top; topMargin: 54; bottom: pe.top }
        contentHeight: col.height + 10; clip: true; boundsBehavior: Flickable.StopAtBounds
        Column { id: col; width: parent.width }
    }
    Item { id: pe; anchors { left: parent.left; right: parent.right; bottom: parent.bottom } height: childrenRect.height }
}
