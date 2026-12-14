import QtQuick

// Caixa de aviso colorida (azul, laranja, vermelho, verde): quadradinho, título 12,5/600 e explicação 12
Rectangle {
    id: a
    property string titulo
    property string texto
    property color cor: "#3478F6"
    property string simbolo: "inst-info"
    width: parent ? parent.width : 0
    height: col.implicitHeight + 22
    radius: 11
    color: Qt.rgba(cor.r, cor.g, cor.b, .11)
    Quadradinho { x: 13; y: 11; lado: 22; simbolo: a.simbolo; color: a.cor; proporcao: 14 / 22 }
    Column {
        id: col
        x: 45; y: 11; width: a.width - 45 - 13
        spacing: 2
        Texto { width: parent.width; text: a.titulo; tamanho: 12.5; peso: 600; cor: Tema.tx; wrapMode: Text.WordWrap }
        Texto { width: parent.width; text: a.texto; tamanho: 12; cor: Tema.tx2; wrapMode: Text.WordWrap; alturaLinha: 16 }
    }
}
