import QtQuick

// 6. Já existe: o que está na pasta e o que está chegando, lado a lado
Caixa {
    id: j
    width: 560; altura: col.implicitHeight + 48
    minimumWidth: width; maximumWidth: width
    title: "Já existe"
    readonly property var p: Dialogo.pedido
    readonly property var la: Escolher.sobre(p.destino)
    readonly property var vem: { const s = p.origem ? Escolher.sobre(p.origem) : {}; return s.texto ? s : { texto: p.origemTexto || "", icone: p.icone || "unknown", foto: false } }
    readonly property bool pasta: !!p.pasta
    readonly property string nome: p.destino.split("/").pop()
    property bool todos: false
    onCancelar: Dialogo.responder({ ok: false, fazer: "cancelar" })
    function fazer(q) { Dialogo.responder({ ok: true, fazer: q, todos: todos, nome: q === "dois" ? Escolher.nomeLivre(p.destino) : "" }) }

    component Lado: Column {
        property var s
        property string caminho
        property string titulo
        width: 249; spacing: 0
        Rectangle {
            width: 249; height: 132; radius: 12; color: ff.status === Image.Ready ? "transparent" : Tema.escuro ? Qt.rgba(1, 1, 1, .06) : Qt.rgba(0, 0, 0, .04)
            Image { visible: ff.status !== Image.Ready; anchors.centerIn: parent; width: 84; height: 84; sourceSize: Qt.size(168, 168); source: "image://icone/" + (s.icone || "unknown") }
            FotoRedonda { id: ff; anchors.fill: parent; raio: 12; caminho: s.foto ? parent.parent.caminho : "" }
        }
        Item { width: 1; height: 9 }
        Text { text: titulo; font { family: Tema.fonte; pixelSize: 13; weight: 600 } color: Tema.tx }
        Item { width: 1; height: 2 }
        Texto { width: parent.width; elide: Text.ElideRight; text: s.texto || ""; tamanho: 12.5; cor: Tema.tx62 }
    }
    Column {
        id: col
        width: parent.width
        Text { width: parent.width; wrapMode: Text.Wrap; maximumLineCount: 2; elide: Text.ElideRight; text: (j.pasta ? "Já existe a pasta “" : "Já existe “") + j.nome + "” em " + Escolher.nomeDaPasta(j.p.destino.substring(0, j.p.destino.lastIndexOf("/")) || "/"); font { family: Tema.fonte; pixelSize: 17; weight: 700; letterSpacing: -.17 } color: Tema.tx }
        Item { width: 1; height: 16 }
        Row { spacing: 14; Lado { s: j.la; caminho: j.p.destino; titulo: "Na pasta" } Lado { s: j.vem; caminho: j.p.origem || ""; titulo: "Chegando" } }
        Item { width: 1; height: j.p.varios ? 16 : 0 }
        Marca { visible: !!j.p.varios; width: parent.width; texto: "Fazer igual com os outros que já existem"; marcada: j.todos; onClicado: j.todos = !j.todos }
        Item { width: 1; height: 20 }
        Row {
            id: pe
            readonly property bool tres: !j.p.mesmo
            readonly property real u: tres ? (col.width - 20) / 3.4 : (col.width - 10) / 2
            spacing: 10
            Botao { width: pe.u; height: 40; texto: j.p.varios ? "Pular" : "Cancelar"; onClicado: j.p.varios ? j.fazer("pular") : j.cancelar() }
            Botao { visible: pe.tres; width: pe.u; height: 40; texto: j.pasta ? "Juntar" : "Trocar"; onClicado: j.fazer("trocar") }
            Botao { id: dois; width: pe.tres ? pe.u * 1.4 : pe.u; height: 40; tipo: "azul"; texto: "Guardar " + (j.pasta || j.vem.foto ? "as duas" : "os dois"); onClicado: j.fazer("dois") }
        }
    }
    Component.onCompleted: dois.forceActiveFocus()
}
