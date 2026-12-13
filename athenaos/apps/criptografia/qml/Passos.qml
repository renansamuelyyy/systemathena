import QtQuick

// Passos da criação do cofre forte: bolinhas numeradas (as feitas viram "check") ligadas por traços
Row {
    id: p
    property var nomes: ["Tipo", "Chaves", "Recuperação"]
    property int atual: 0
    spacing: 8
    Repeater {
        model: p.nomes
        delegate: Row {
            required property var modelData
            required property int index
            spacing: 8
            Row {
                spacing: 6
                anchors.verticalCenter: parent.verticalCenter
                Rectangle {
                    width: 18; height: 18; radius: 9
                    color: index <= p.atual ? "#3478F6" : Tema.chaveOff
                    Simbolo { visible: index < p.atual; anchors.centerIn: parent; nome: "check"; tamanho: 12; cor: "#FFFFFF" }
                    Text { visible: index >= p.atual; anchors.centerIn: parent; text: index + 1; font { family: Tema.fonte; pixelSize: 11; weight: 600 } color: "#FFFFFF" }
                }
                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    text: modelData
                    font { family: Tema.fonte; pixelSize: 12; weight: index === p.atual ? 600 : 500 }
                    color: index <= p.atual ? Tema.tx : Tema.tx3
                }
            }
            Rectangle { visible: index < p.nomes.length - 1; anchors.verticalCenter: parent.verticalCenter; width: 24; height: 1; color: Tema.chaveOff }
        }
    }
}
