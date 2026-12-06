import QtQuick

Text {
    property bool primeiro: false
    width: parent ? parent.width : 0
    topPadding: primeiro ? 14 : 22
    bottomPadding: 8
    leftPadding: 2
    font { family: Tema.fonte; pixelSize: 13; weight: 650 }
    color: Tema.tx
}
