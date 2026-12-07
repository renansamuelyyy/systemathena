import QtQuick

// Cartão de aviso no meio da página (sem adaptador, desligado…): ícone, título e explicação
Cartao {
    id: av
    property string icone
    property color cor: "#8E8E93"
    property string titulo
    property string texto
    preenchimento: 22
    Column {
        width: parent.width
        spacing: 10
        Rectangle {
            anchors.horizontalCenter: parent.horizontalCenter
            width: 44; height: 44; radius: 11
            color: av.cor
            Simbolo { anchors.centerIn: parent; nome: av.icone; tamanho: 26; cor: "#fff" }
        }
        Text {
            width: parent.width
            horizontalAlignment: Text.AlignHCenter
            text: av.titulo
            font { family: Tema.fonte; pixelSize: 14; weight: 650 }
            color: Tema.tx
        }
        Text {
            width: parent.width
            visible: av.texto !== ""
            horizontalAlignment: Text.AlignHCenter
            wrapMode: Text.Wrap
            text: av.texto
            font { family: Tema.fonte; pixelSize: 13 }
            color: Tema.tx2
        }
    }
}
