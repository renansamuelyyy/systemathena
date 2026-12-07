import QtQuick

// Força do sinal em 4 barrinhas (Wi-Fi e Bluetooth): 0 a 100
Row {
    id: s
    property int forca: 0
    property color cor: Tema.tx2
    spacing: 2
    height: 12
    Repeater {
        model: 4
        delegate: Rectangle {
            required property int index
            anchors.bottom: parent.bottom
            width: 3
            height: 3 + index * 3
            radius: 1
            color: s.cor
            opacity: s.forca > index * 25 ? 1 : .22
        }
    }
}
