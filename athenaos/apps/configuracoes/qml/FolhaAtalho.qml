import QtQuick

// A combinação já é de outro (desenho "Bloco 4", janelinhas): mostra de quem para quem ela passaria
Folha {
    id: f
    readonly property var p: dados.pedido || ({})
    readonly property string bonito: String(dados.teclas || "").replace(/\+(?=.)/g, " + ")
    largura: 500
    titulo: p.donoApp ? bonito + " já abre o app " + p.dono : bonito + " já é de “" + p.dono + "”"
    texto: "Se usar em “" + p.nome + "”, “" + p.dono + "” fica sem atalho"
    onFechou: if (dados.fim) dados.fim()
    onConfirmou: usar()
    function usar() { Atalhos.tomar(dados.id, dados.teclas); fechar() }
    Rectangle {
        width: parent.width; height: 76; radius: 14; color: Tema.escuro ? Qt.rgba(1, 1, 1, .05) : Qt.rgba(0, 0, 0, .035)
        Row {
            anchors.centerIn: parent; spacing: 20
            component Lado: Row { property string icone; property string nome; spacing: 0; anchors.verticalCenter: parent ? parent.verticalCenter : undefined
                Image { visible: icone !== ""; width: 44; height: 44; sourceSize: Qt.size(88, 88); source: icone ? "image://icone/" + icone : "" }
                Text { visible: icone === ""; width: Math.min(implicitWidth, 130); wrapMode: Text.Wrap; horizontalAlignment: Text.AlignHCenter; text: nome; font { family: Tema.fonte; pixelSize: 13; weight: 600 } color: Tema.tx } }
            Lado { icone: f.p.donoIcone || ""; nome: f.p.dono || "" }
            Simbolo { nome: "seta"; tamanho: 24; cor: Tema.tx2; anchors.verticalCenter: parent.verticalCenter }
            Lado { icone: f.p.icone || ""; nome: f.p.nome || "" }
            Item { width: 4; height: 1 }
            Teclas { atalho: f.dados.teclas || ""; anchors.verticalCenter: parent.verticalCenter }
        }
    }
    botoes: [
        Acao { altura: 34; texto: "Escolher outro"; secundario: true; onClicado: { const o = f.dados.outro; f.dados = Object.assign({}, f.dados, { fim: null }); f.fechar(); if (o) o() } },
        Acao { altura: 34; texto: f.p.app ? "Usar no " + f.p.nome : "Usar aqui"; onClicado: f.usar() }
    ]
}
