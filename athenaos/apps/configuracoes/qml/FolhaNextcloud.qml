import QtQuick

// Entrar num Nextcloud: o endereço aqui, o usuário e a senha na página do próprio servidor (no navegador)
Folha {
    id: f
    largura: 460
    titulo: "Entrar no Nextcloud"
    texto: Contas.esperando ? "A página do seu servidor abriu no navegador. Entre por lá e aperte “Permitir acesso”. Esta janela continua sozinha" : "Escreva o endereço do seu servidor. O usuário e a senha você digita na página dele"
    property string falha: ""
    onDadosChanged: Qt.callLater(() => campo.campo.focar())
    onFechou: Contas.desistir()
    onConfirmou: ir()
    function ir() { if (ocupada || Contas.esperando) return; campo.erro = ""; if (campo.text.trim().length < 3) { campo.erro = "Falta o endereço"; return } ocupada = true; Contas.entrar(campo.text) }
    Connections { target: Contas
        function onAbriu() { f.ocupada = false }
        function onEntrou(erro) { f.ocupada = false; if (erro) { campo.erro = erro; campo.campo.focar() } else f.fechar() } }
    CampoRotulo { id: campo; visible: !Contas.esperando; rotulo: "Endereço"; dica: "nuvem.exemplo.com"; onEditado: erro = ""; campo.entrada.Keys.onReturnPressed: f.ir() }
    Row { visible: Contas.esperando; spacing: 10
        Rectangle { width: 10; height: 10; radius: 5; color: Tema.destaque; anchors.verticalCenter: parent.verticalCenter; SequentialAnimation on opacity { running: Contas.esperando; loops: Animation.Infinite; NumberAnimation { to: .25; duration: 700 } NumberAnimation { to: 1; duration: 700 } } }
        Text { text: "Esperando você permitir"; font { family: Tema.fonte; pixelSize: 13 } color: Tema.tx } }
    botoes: [
        Acao { altura: 34; texto: "Cancelar"; secundario: true; onClicado: f.fechar() },
        Acao { visible: !Contas.esperando; altura: 34; texto: f.ocupada ? "Conectando" : "Continuar"; ativo: !f.ocupada; onClicado: f.ir() }
    ]
}
