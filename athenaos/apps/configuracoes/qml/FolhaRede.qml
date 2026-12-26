import QtQuick

// Entrar numa rede Wi-Fi escondida: o nome dela não aparece na lista, a pessoa digita
Folha {
    id: f
    largura: 440
    titulo: "Entrar em outra rede"
    texto: "Escreva o nome igualzinho ao do roteador"
    property int tipo: 0                   // 0 com senha, 1 aberta, 2 de escola ou trabalho (outra janela pede o usuário)
    readonly property bool aberta: tipo !== 0
    property string falha: ""
    onDadosChanged: Qt.callLater(() => nome.campo.focar())
    onConfirmou: ir()
    function ir() {
        if (ocupada) return
        if (!nome.text) { nome.erro = "Falta o nome da rede"; return }
        if (!aberta && senha.text.length < 8) { senha.erro = "A senha do Wi-Fi tem 8 letras ou mais"; return }
        falha = ""; ocupada = true; Rede.entrarEscondida(nome.text, aberta ? "" : senha.text)
    }
    Connections { target: Rede; function onEntrou(erro) { f.ocupada = false; f.falha = erro; if (!erro) f.fechar() } }
    Column { width: parent.width; spacing: 12
        CampoRotulo { id: nome; rotulo: "Nome da rede"; onEditado: erro = ""; campo.entrada.Keys.onReturnPressed: f.ir() }
        Segmentos { opcoes: ["Com senha", "Aberta", "Escola ou trabalho"]; atual: f.tipo; onEscolhido: (i) => { f.tipo = i; f.falha = "" } }
        CampoRotulo { id: senha; visible: !f.aberta; rotulo: "Senha"; segredo: true; onEditado: erro = ""; campo.entrada.Keys.onReturnPressed: f.ir() }
        Text { visible: f.falha !== ""; width: parent.width; wrapMode: Text.Wrap; text: f.falha; font { family: Tema.fonte; pixelSize: 13 } color: Tema.escuro ? "#FF6B5E" : "#C4271B"; Accessible.role: Accessible.AlertMessage; Accessible.name: text } }
    botoes: [
        Acao { altura: 34; texto: "Cancelar"; secundario: true; onClicado: f.fechar() },
        Acao { altura: 34; texto: f.ocupada ? "Conectando" : "Conectar"; ativo: !f.ocupada; onClicado: f.ir() }
    ]
}
