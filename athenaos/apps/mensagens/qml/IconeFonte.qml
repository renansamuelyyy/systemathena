import QtQuick

// Ícone de quem mandou o aviso: o do app (tema) ou o quadradinho com a inicial (sites e apps do celular)
Item {
    id: f
    property var dados: ({})
    property int lado: 40
    width: lado; height: lado
    readonly property int raio: lado >= 40 ? 10 : (lado >= 24 ? 6 : 5)
    Image {
        visible: !!f.dados.icone
        anchors.fill: parent
        sourceSize: Qt.size(f.lado * 2, f.lado * 2)
        source: f.dados.icone ? "image://icone/" + f.dados.icone : ""
        asynchronous: true
        smooth: true
    }
    Rectangle {
        visible: !f.dados.icone
        anchors.fill: parent
        radius: f.raio
        color: f.dados.cor || "#8E8E93"
        Text {
            anchors.centerIn: parent
            text: f.dados.letra || "?"
            font { family: Tema.fonte; pixelSize: Math.round(f.lado / 2); weight: 700 }
            color: "#FFFFFF"
        }
    }
}
