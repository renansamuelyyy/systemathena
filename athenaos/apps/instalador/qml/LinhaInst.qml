import QtQuick

// Linha de cartão com quadradinho, título, explicação, valor e o que vier à direita (chave, escolha…)
Item {
    id: l
    property string titulo
    property string sub
    property string simbolo
    property color cor: "#8E8E93"
    property string valor
    property bool ultima: false
    default property alias direita: dir.data
    width: parent ? parent.width : 0
    height: sub ? Math.max(60, col.implicitHeight + 22) : 46
    Quadradinho { id: q; visible: l.simbolo !== ""; x: 16; anchors.verticalCenter: parent.verticalCenter; lado: 24; radius: 6; simbolo: l.simbolo; color: l.cor; proporcao: 15 / 24 }
    Column {
        id: col
        x: q.visible ? 50 : 16
        anchors.verticalCenter: parent.verticalCenter
        width: l.width - x - 16 - (v.visible ? v.implicitWidth + 10 : 0) - (dir.width > 0 ? dir.width + 10 : 0)
        spacing: 2
        Text { width: parent.width; elide: Text.ElideRight; text: l.titulo; font { family: Tema.fonte; pixelSize: 13; weight: l.sub ? 500 : 400 } color: Tema.tx }
        Texto { visible: l.sub !== ""; width: parent.width; text: l.sub; tamanho: 11.5; cor: Tema.tx2; wrapMode: Text.WordWrap; alturaLinha: 15 }
    }
    Text { id: v; visible: l.valor !== ""; anchors { right: dir.left; rightMargin: dir.width > 0 ? 10 : 0; verticalCenter: parent.verticalCenter }
           text: l.valor; font { family: Tema.fonte; pixelSize: 13 } color: Tema.tx2 }
    Row { id: dir; anchors { right: parent.right; rightMargin: 16; verticalCenter: parent.verticalCenter } spacing: 8 }
    Rectangle { visible: !l.ultima; anchors { left: parent.left; right: parent.right; bottom: parent.bottom } height: 1; color: Tema.linha6 }
}
