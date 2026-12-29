import QtQuick

// A senha da cópia de segurança: criar uma (duas vezes) ou digitar a que já existe
Folha {
    id: f
    largura: 460
    titulo: dados.titulo || ""
    texto: dados.texto || ""
    readonly property bool nova: dados.nova === true
    onDadosChanged: Qt.callLater(() => senha.campo.focar())
    onConfirmou: ir()
    function ir() {
        senha.erro = !senha.text ? "Falta a senha" : nova && senha.text.length < 6 ? "Muito curta. Use 6 letras ou mais" : ""; outra.erro = nova && !senha.erro && outra.text !== senha.text ? "Não está igual à de cima" : ""
        if (senha.erro || outra.erro) { (senha.erro ? senha : outra).campo.focar(); return }
        const p = dados.pronto, s = senha.text; fechar(); if (p) p(s)
    }
    Column { width: parent.width; spacing: 12
        CampoRotulo { id: senha; rotulo: f.nova ? "Senha da cópia" : "Senha"; segredo: true; onEditado: erro = ""; campo.entrada.Keys.onReturnPressed: f.nova ? outra.campo.focar() : f.ir() }
        CampoRotulo { id: outra; visible: f.nova; rotulo: "Outra vez"; segredo: true; onEditado: erro = ""; campo.entrada.Keys.onReturnPressed: f.ir() } }
    botoes: [ Acao { altura: 34; texto: "Cancelar"; secundario: true; onClicado: f.fechar() }, Acao { altura: 34; texto: f.dados.botao || "Continuar"; onClicado: f.ir() } ]
}
