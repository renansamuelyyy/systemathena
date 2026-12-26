import QtQuick

// O miolo do pedido de permissão (desenho "Pedidos de permissão"): o app com o selo do que ele quer, a frase e os dois botões
Item {
    id: p
    property string icone
    property string selo
    property color cor: "#8E8E93"
    property string titulo
    property string texto
    property bool pronta: true
    readonly property real altura: col.implicitHeight + 20 + 36
    signal nao()
    signal sim()
    function focar() { bNao.forceActiveFocus() }          // Enter sem querer não permite nada
    Column {
        id: col
        width: parent.width
        Item { width: 66; height: 58
            Image { width: 54; height: 54; sourceSize: Qt.size(108, 108); source: p.icone ? "image://icone/" + p.icone : "" }
            Rectangle { x: 33; y: 27; width: 34; height: 34; radius: 11; color: Tema.escuro ? "#262831" : "#FDFDFE"
                Quadradinho { anchors.centerIn: parent; lado: 28; simbolo: p.selo; color: p.cor; proporcao: .66 } } }
        Item { width: 1; height: 16 }
        Text { width: parent.width; text: p.titulo; textFormat: Text.PlainText; wrapMode: Text.Wrap; font { family: Tema.fonte; pointSize: 12.375; weight: 650 } lineHeight: 21; lineHeightMode: Text.FixedHeight; color: Tema.tx }
        Item { width: 1; height: 6 }
        Texto { width: parent.width; text: p.texto; wrapMode: Text.Wrap; tamanho: 13.5; alturaLinha: 20; cor: Tema.tx62 }
    }
    Row { spacing: 10; width: parent.width; anchors.bottom: parent.bottom
        Botao { id: bNao; width: (p.width - 10) / 2; height: 36; texto: "Não permitir"; onClicado: if (p.pronta) p.nao() }
        Botao { width: (p.width - 10) / 2; height: 36; texto: "Permitir"; tipo: "azul"; onClicado: if (p.pronta) p.sim() } }
}
