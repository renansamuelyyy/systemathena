import QtQuick

// Nome de grupo na lateral ("Apps", "Do navegador"…): 600 11px, margem 14 8 4
Text {
    width: parent ? parent.width : 0
    leftPadding: 8; topPadding: 14; bottomPadding: 4
    font { family: Tema.fonte; pixelSize: 11; weight: 600 }
    color: Tema.tx3
}
