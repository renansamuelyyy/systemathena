import QtQuick

// Mudar a senha (desenho "Bloco 4", janelinhas)
Folha {
    id: f
    largura: 500
    readonly property bool tinha: Conta.temSenha()
    titulo: tinha ? "Mudar a senha" : "Criar uma senha"
    texto: "É a que abre a tela de bloqueio e deixa instalar coisas" + (Conta.discoTrancado() ? ". A que destranca o disco ao ligar continua a mesma" : "")
    readonly property int nivel: Conta.forca(nova.text)
    onDadosChanged: Qt.callLater(() => (tinha ? agora : nova).campo.focar())
    onConfirmou: ir()
    function ir() {
        if (ocupada) return
        agora.erro = tinha && !agora.text ? "Falta a senha de agora" : ""; nova.erro = !nova.text ? "Falta a senha nova" : nova.text.length < 6 ? "Muito curta. Use 6 letras ou mais" : tinha && nova.text === agora.text ? "É igual à senha de agora" : ""; outra.erro = !nova.erro && outra.text !== nova.text ? "Não está igual à de cima" : ""
        if (agora.erro || nova.erro || outra.erro) { (agora.erro ? agora : nova.erro ? nova : outra).campo.focar(); return }
        ocupada = true; Conta.mudar(agora.text, nova.text)
    }
    Connections { target: Conta
        function onMudou(onde, erro) { f.ocupada = false; if (!erro) { const p = f.dados.pronto; f.fechar(); if (p) p(); return } const c = onde === "agora" ? agora : nova; c.erro = erro; c.campo.focar() } }
    Column { width: parent.width; spacing: 12
        CampoRotulo { id: agora; visible: f.tinha; rotulo: "Senha de agora"; segredo: true; onEditado: erro = ""; campo.entrada.Keys.onReturnPressed: nova.campo.focar() }
        CampoRotulo { id: nova; rotulo: "Senha nova"; segredo: true; onEditado: erro = ""; campo.entrada.Keys.onReturnPressed: outra.campo.focar() }
        Item { visible: nova.text !== ""; width: parent.width; height: 14
            Row { id: barras; anchors { left: parent.left; right: rot.left; rightMargin: 10; verticalCenter: parent.verticalCenter } spacing: 4
                Repeater { model: 5; delegate: Rectangle { required property int index; width: (barras.width - 16) / 5; height: 5; radius: 3; color: index < f.nivel ? (f.nivel < 2 ? "#E5372B" : f.nivel < 3 ? "#F08C00" : f.nivel < 4 ? "#D9A400" : "#25A244") : (Tema.escuro ? Qt.rgba(1, 1, 1, .14) : Qt.rgba(0, 0, 0, .1)) } } }
            Text { id: rot; anchors { right: parent.right; verticalCenter: parent.verticalCenter } text: ["", "Fraca", "Razoável", "Boa", "Forte", "Muito forte"][f.nivel]; font { family: Tema.fonte; pointSize: 9.375; weight: 500 } color: Tema.escuro ? Tema.tx : ["", "#B81E15", "#9A5B00", "#7A5C00", "#1B7A33", "#1B7A33"][f.nivel] }
            Accessible.role: Accessible.StaticText; Accessible.name: "Força da senha: " + rot.text }
        CampoRotulo { id: outra; rotulo: "Senha nova outra vez"; segredo: true; onEditado: erro = ""; campo.entrada.Keys.onReturnPressed: f.ir() }
    }
    botoes: [
        Acao { altura: 34; texto: "Cancelar"; secundario: true; onClicado: f.fechar() },
        Acao { altura: 34; texto: f.ocupada ? "Mudando" : f.tinha ? "Mudar" : "Criar"; ativo: !f.ocupada; onClicado: f.ir() }
    ]
}
