import QtQuick

// Botõezinhos de escolher um (proporção do corte, letra…) no editor
Flow {
    id: e
    property var opcoes: []
    property int atual: 0
    signal escolheu(int i)
    width: parent ? parent.width : 0
    spacing: 5
    Repeater {
        model: e.opcoes
        delegate: Rectangle {
            required property var modelData
            required property int index
            width: t.width + 13; height: 30; radius: 9
            color: index === e.atual ? Qt.rgba(1, 1, 1, .24) : m.containsMouse ? Qt.rgba(1, 1, 1, .13) : Qt.rgba(1, 1, 1, .07)
            Text { id: t; anchors.centerIn: parent; text: modelData.nome || modelData; font { family: modelData.fonte || Tema.fonte; pixelSize: 13; weight: index === e.atual ? 600 : 500 } color: "#F2F4F8" }
            MouseArea { id: m; anchors.fill: parent; hoverEnabled: true; onClicked: e.escolheu(index) }
        }
    }
}
