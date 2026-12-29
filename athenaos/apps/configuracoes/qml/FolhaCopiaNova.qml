import QtQuick

// Começar a copiar para um disco: com senha ou sem
Folha {
    id: f
    largura: 480
    titulo: "Copiar para “" + (dados.disco ? dados.disco.nome : "") + "”"
    texto: "A cópia fica numa pasta própria. O que já está no disco continua lá."
    property bool trancar: true
    onDadosChanged: Qt.callLater(() => senha.campo.focar())
    onConfirmou: ir()
    function ir() {
        senha.erro = trancar ? (!senha.text ? "Falta a senha" : senha.text.length < 6 ? "Muito curta. Use 6 letras ou mais" : "") : ""; outra.erro = trancar && !senha.erro && outra.text !== senha.text ? "Não está igual à de cima" : ""
        if (senha.erro || outra.erro) { (senha.erro ? senha : outra).campo.focar(); return }
        const p = dados.pronto, t = trancar, s = t ? senha.text : ""; fechar(); if (p) p(t, s)
    }
    Column { width: parent.width; spacing: 14
        Rectangle { width: parent.width; height: 58; radius: 12; color: Tema.escuro ? Qt.rgba(1, 1, 1, .05) : "#F5F5F7"
            Text { x: 14; y: 11; text: "Trancar com senha"; font { family: Tema.fonte; pixelSize: 13; weight: 500 } color: Tema.tx }
            Texto { x: 14; y: 31; text: "Quem achar o disco não abre a cópia"; tamanho: 12; cor: Tema.tx2 }
            Chave { anchors { right: parent.right; rightMargin: 14; verticalCenter: parent.verticalCenter } ligada: f.trancar; onAlternada: (l) => f.trancar = l } }
        CampoRotulo { id: senha; visible: f.trancar; rotulo: "Senha da cópia"; segredo: true; onEditado: erro = ""; campo.entrada.Keys.onReturnPressed: outra.campo.focar() }
        CampoRotulo { id: outra; visible: f.trancar; rotulo: "Outra vez"; segredo: true; onEditado: erro = ""; campo.entrada.Keys.onReturnPressed: f.ir() }
        Texto { visible: f.trancar; width: parent.width; wrapMode: Text.Wrap; tamanho: 12.5; cor: Tema.tx2; text: "Este computador guarda a senha para copiar sozinho. Para trazer os arquivos em outro computador, você vai precisar dela: anote num lugar seguro." } }
    botoes: [ Acao { altura: 34; texto: "Cancelar"; secundario: true; onClicado: f.fechar() }, Acao { altura: 34; texto: "Copiar agora"; onClicado: f.ir() } ]
}
