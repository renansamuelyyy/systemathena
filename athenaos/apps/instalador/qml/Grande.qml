import QtQuick

// Título da tela (22/700) e a explicação (13, entrelinha 19, até 640 px)
Column {
    property string titulo
    property string texto
    width: parent ? parent.width : 0
    spacing: 6
    bottomPadding: 16
    Text { x: 2; y: 2; text: parent.titulo; font { family: Tema.fonte; pixelSize: 22; weight: 700; letterSpacing: -0.2 } color: Tema.tx }
    Texto { x: 2; width: Math.min(640, parent.width - 4); text: parent.texto; tamanho: 13; cor: Tema.tx2; wrapMode: Text.WordWrap; alturaLinha: 19 }
}
