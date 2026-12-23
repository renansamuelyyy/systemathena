import QtQuick

// Tela sem fotos: diz o que fazer
Column {
    id: v
    property string simbolo: "biblioteca"
    property string titulo
    property string texto
    property string botao: ""
    signal clicado()
    width: 380; spacing: 10
    Simbolo { anchors.horizontalCenter: parent.horizontalCenter; nome: v.simbolo; tamanho: 46; cor: Tema.tx3 }
    Text { width: parent.width; horizontalAlignment: Text.AlignHCenter; wrapMode: Text.Wrap; text: v.titulo; font { family: Tema.fonte; pixelSize: 19; weight: 700; letterSpacing: -.3 } color: Tema.tx }
    Text { width: parent.width; horizontalAlignment: Text.AlignHCenter; wrapMode: Text.Wrap; lineHeight: 1.25; text: v.texto; font { family: Tema.fonte; pixelSize: 13 } color: Tema.tx62 }
    Item { width: 1; height: 2; visible: v.botao !== "" }
    Acao { visible: v.botao !== ""; anchors.horizontalCenter: parent.horizontalCenter; texto: v.botao; implicitHeight: 32; onClicado: v.clicado() }
}
