import QtQuick

// Usuário e senha de uma VPN que já existe
Folha {
    id: f
    largura: 440
    titulo: "Entrar na VPN “" + (dados.nome || "") + "”"
    property string falha: ""
    onDadosChanged: { usuario.text = dados.usuario || ""; Qt.callLater(() => (usuario.text ? senha : usuario).campo.focar()) }
    onConfirmou: ir()
    function ir() { if (ocupada) return; falha = !usuario.text.trim() ? "Falta o usuário" : !senha.text ? "Falta a senha" : ""; if (falha) return; ocupada = true; Rede.mudarLogin(dados.id, usuario.text.trim(), senha.text) }
    Connections { target: Rede; function onVpnPronta(erro) { f.ocupada = false; f.falha = erro; if (!erro) f.fechar() } }
    Column { width: parent.width; spacing: 12
        CampoRotulo { id: usuario; rotulo: "Usuário"; campo.entrada.Keys.onReturnPressed: f.ir() }
        CampoRotulo { id: senha; rotulo: "Senha"; segredo: true; erro: f.falha; onEditado: f.falha = ""; campo.entrada.Keys.onReturnPressed: f.ir() } }
    botoes: [
        Acao { altura: 34; texto: "Cancelar"; secundario: true; onClicado: f.fechar() },
        Acao { altura: 34; texto: "Guardar"; ativo: !f.ocupada; onClicado: f.ir() }
    ]
}
