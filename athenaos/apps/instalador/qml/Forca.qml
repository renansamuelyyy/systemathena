import QtQuick

// Medidor da força da senha: 4 barrinhas de 5 px e o nome (Fraca, Média, Forte, Muito forte)
Row {
    id: f
    property int nivel: 0
    readonly property var cores: ["#FF3B30", "#FF9500", "#34C759", "#34C759"]
    readonly property var nomes: ["Fraca", "Média", "Forte", "Muito forte"]
    width: parent ? parent.width : 0
    spacing: 10
    Row {
        width: f.width - nome.implicitWidth - 10
        anchors.verticalCenter: parent.verticalCenter
        spacing: 4
        Repeater {
            model: 4
            delegate: Rectangle { required property int index; width: (parent.width - 12) / 4; height: 5; radius: 2.5
                color: index < f.nivel ? f.cores[f.nivel - 1] : Tema.seg }
        }
    }
    Text { id: nome; text: f.nivel > 0 ? f.nomes[f.nivel - 1] : ""; font { family: Tema.fonte; pixelSize: 12; weight: 600 } color: f.nivel > 0 ? f.cores[f.nivel - 1] : Tema.tx3 }
}
