import QtQuick

// Título de seção com algo à direita (valor, botão, segmentos)
Item {
    id: c
    property alias texto: t.text
    property int acima: 20
    default property alias direita: dir.data
    width: parent ? parent.width : 0
    height: acima + Math.max(18, dir.height) + 8
    Text { id: t; x: 2; anchors { bottom: parent.bottom; bottomMargin: 8 } font { family: Tema.fonte; pixelSize: 13; weight: 650 } color: Tema.tx }
    Row { id: dir; anchors { right: parent.right; rightMargin: 2; bottom: parent.bottom; bottomMargin: 6 } spacing: 10 }
}
