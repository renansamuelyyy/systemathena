import QtQuick

// Aviso ou pergunta do sistema: ícone, título, texto, uma caixinha opcional e um, dois ou três botões
Caixa {
    id: j
    readonly property var p: Dialogo.pedido
    readonly property var botoes: p.botoes || [{ id: "ok", texto: "Entendi", tipo: "azul" }]
    property bool marca: !!p.marcada
    width: botoes.length > 2 ? 520 : 440; altura: col.implicitHeight + 48
    minimumWidth: width; maximumWidth: width
    title: p.titulo || "Athena"
    onCancelar: Dialogo.responder({ ok: false, fazer: "cancelar" })
    Column {
        id: col
        width: parent.width
        Row {
            width: parent.width; spacing: 16
            Image { id: fig; visible: !!j.p.icone; width: 54; height: 54; sourceSize: Qt.size(108, 108); source: j.p.icone ? "image://icone/" + j.p.icone : "" }
            Cab { width: parent.width - (fig.visible ? 70 : 0); titulo: j.p.titulo || ""; texto: j.p.texto || "" }
        }
        Column {   // os arquivos de que se fala (até 6)
            visible: (j.p.itens || []).length > 0
            topPadding: 14; width: parent.width; spacing: 4
            Repeater { model: (j.p.itens || []).slice(0, 6); delegate: Row { required property string modelData; spacing: 9; Image { width: 20; height: 20; sourceSize: Qt.size(40, 40); source: "image://icone/" + (Escolher.sobre(modelData).icone || "unknown") } Texto { width: col.width - 29; anchors.verticalCenter: parent.verticalCenter; elide: Text.ElideMiddle; text: modelData.split("/").pop(); tamanho: 13 } } }
            Texto { visible: (j.p.itens || []).length > 6; leftPadding: 29; text: "e mais " + ((j.p.itens || []).length - 6); tamanho: 13; cor: Tema.tx62 }
        }
        Item { width: 1; height: j.p.marca ? 14 : 0 }
        Marca { visible: !!j.p.marca; width: parent.width; texto: j.p.marca || ""; marcada: j.marca; onClicado: j.marca = !j.marca }
        Item { width: 1; height: 20 }
        Row {
            spacing: 10
            Repeater { id: rep; model: j.botoes; delegate: Botao { required property var modelData; required property int index; width: (col.width - 10 * (j.botoes.length - 1)) / j.botoes.length; height: 40; texto: modelData.texto; tipo: modelData.tipo || "claro"; onClicado: Dialogo.responder({ ok: modelData.id !== "cancelar", fazer: modelData.id, marca: j.marca }) } }
        }
    }
    Component.onCompleted: { const i = Math.max(0, botoes.findIndex((b) => b.foco)); (rep.itemAt(botoes.some((b) => b.foco) ? i : botoes.length - 1) || {}).focus = true }
}
