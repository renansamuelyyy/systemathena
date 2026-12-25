import QtQuick

// O que a busca achou, os melhores primeiro
Item {
    id: p
    property var jan
    property string texto
    readonly property var achados: { Catalogo.versao; return Catalogo.procurar(texto) }
    readonly property var igual: Catalogo.parecidoCom(texto)
    readonly property alias vista: g
    Column {
        id: cab
        x: 28; width: parent.width - 56
        Text { width: parent.width; text: p.achados.length ? "“" + p.texto + "”" : "Nada com “" + p.texto + "”"; elide: Text.ElideRight; font { family: Tema.fonte; pixelSize: 26; weight: 700; letterSpacing: -.7 } color: Tema.tx; height: 44 }
        Rectangle {
            visible: !!p.igual.nome; width: parent.width; height: visible ? ti.implicitHeight + 26 : 0; radius: 14; color: Tema.escuro ? Qt.rgba(1, 1, 1, .06) : "#F1F5FE"
            Texto { id: ti; x: 16; anchors.verticalCenter: parent.verticalCenter; width: parent.width - 32; wrapMode: Text.WordWrap; tamanho: 13.5; alturaLinha: 20; text: p.igual.jogo ? "O " + p.igual.nome + " não funciona em Linux: o sistema contra trapaças dele não deixa." : p.igual.zap ? "O WhatsApp não tem um app oficial para Linux. Estes abrem o WhatsApp Web numa janela própria, com avisos." : "O " + (p.igual.nome || "") + " não tem versão para Linux. Estes fazem o mesmo trabalho." }
        }
        Item { width: 1; height: 10 }
    }
    DuasColunas { id: g; visible: p.achados.length > 0; anchors { left: parent.left; right: parent.right; top: cab.bottom; bottom: parent.bottom } bottomMargin: 20; jan: p.jan; apps: p.achados }
    Column { visible: p.achados.length === 0; x: 28; anchors { top: cab.bottom; topMargin: 6 } width: parent.width - 56; spacing: 10; Texto { width: parent.width; wrapMode: Text.WordWrap; tamanho: 14; alturaLinha: 21; cor: Tema.tx62; text: "Tente outra palavra, ou o que o app faz: “editar foto”, “planilha”, “corrida”" } }
}
