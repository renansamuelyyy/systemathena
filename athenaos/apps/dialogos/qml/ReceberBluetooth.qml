import QtQuick

// "O Galaxy do Renan quer mandar uma foto" (desenho 18). Quem pergunta é o Bluetooth, pela barra (shell/barra/receber.h)
SobreTudo {
    id: j
    readonly property var p: Dialogo.pedido
    readonly property bool cabe: p.cabe !== false
    larguraCartao: 380; alturaCartao: col.implicitHeight + 48
    escuro: .2
    title: t.text
    onCancelar: Dialogo.responder({ ok: false })
    Column {
        id: col
        width: parent.width
        Aparelho { tipo: j.p.tipo || "bt" }
        Item { width: 1; height: 16 }
        Text { id: t; width: parent.width; textFormat: Text.PlainText; wrapMode: Text.Wrap; maximumLineCount: 3; elide: Text.ElideRight; font { family: Tema.fonte; pointSize: 12.375; weight: 650 } lineHeight: 21; lineHeightMode: Text.FixedHeight; color: Tema.tx
            text: (j.p.nome ? Dialogo.artigo(j.p.nome, true) : "Um aparelho") + " quer mandar " + (j.p.oque || "um arquivo") }
        Item { width: 1; height: 6 }
        Texto { width: parent.width; wrapMode: Text.Wrap; tamanho: 13.5; alturaLinha: 20; cor: Tema.tx62; text: j.p.arquivo + (j.p.tamanho ? ", " + j.p.tamanho : "") + ". Vai para " + (j.p.pasta || "Downloads") }
        Texto { visible: !j.cabe; topPadding: 8; width: parent.width; wrapMode: Text.Wrap; tamanho: 13.5; alturaLinha: 20; cor: Tema.escuro ? "#FF8A80" : "#B42318"; text: "Não cabe: só há " + (j.p.livre || "pouco espaço") + " livres. Libere espaço e peça de novo" }
        Item { visible: marca.visible; width: 1; height: 20 }
        Marca { id: marca; visible: !!j.p.conhecido && j.cabe; texto: "Receber sempre deste aparelho"; onClicado: marcada = !marcada }
        Item { width: 1; height: 22 }
        Row { spacing: 10; width: parent.width
            Botao { id: nao; width: j.cabe ? (parent.width - 10) / 2 : parent.width; height: 36; texto: j.cabe ? "Recusar" : "Fechar"; onClicado: if (j.pronta) j.cancelar() }
            Botao { visible: j.cabe; width: (parent.width - 10) / 2; height: 36; texto: "Receber"; tipo: "azul"; onClicado: if (j.pronta) Dialogo.responder({ ok: true, sempre: marca.visible && marca.marcada }) } }
    }
    Component.onCompleted: { mostrar(); nao.forceActiveFocus() }
}
