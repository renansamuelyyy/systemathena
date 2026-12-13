import QtQuick

// Folha genérica do cofre forte: título, explicação, a senha do cofre (e campos extras), um botão.
// abrir({titulo, texto, botao, acao, extras: [{dica, segredo}], semSenha, chaves, faz: function(senha, extras, chaves)})
Folha {
    id: f
    property var pedido: ({})
    property string erro: ""
    largura: 440
    function abrir(p) {
        pedido = p; erro = ""
        senha.texto = ""
        for (let i = 0; i < 3; i++) extras.itemAt(i) && (extras.itemAt(i).texto = "")
        escolha.limpar()
        aberta = true
        if (!p.semSenha) senha.focar(); else if (extras.count) extras.itemAt(0).focar()
    }
    function confirmar() {
        erro = ""
        const ex = []
        for (let i = 0; i < (pedido.extras || []).length; i++) ex.push(extras.itemAt(i).texto)
        const msg = pedido.faz(senha.texto, ex, escolha.escolhidas)
        if (msg) erro = msg
        senha.texto = ""
    }
    onFora: if (!Fortes.ocupado) aberta = false
    Connections {
        target: Fortes
        function onResultado(acao, ok, dado) {
            if (!f.aberta || acao !== f.pedido.acao) return
            if (ok) { f.aberta = false; if (f.pedido.depois) f.pedido.depois(dado) } else f.erro = dado
        }
        function onTocarChave() { if (f.aberta) f.erro = "" }
    }
    Text { text: f.pedido.titulo || ""; font { family: Tema.fonte; pixelSize: 15; weight: 600 } color: Tema.tx; width: parent.width; wrapMode: Text.Wrap }
    Texto { visible: !!f.pedido.texto; width: parent.width; wrapMode: Text.Wrap; text: f.pedido.texto || ""; tamanho: 12.5; cor: Tema.tx2 }
    Campo { id: senha; visible: !f.pedido.semSenha; width: parent.width; segredo: true; dica: "Senha do cofre"; onConfirmado: extras.count ? extras.itemAt(0).focar() : f.confirmar() }
    Repeater {
        id: extras
        model: f.pedido.extras || []
        delegate: Campo {
            required property var modelData
            required property int index
            width: parent.width
            segredo: !!modelData.segredo
            dica: modelData.dica
            onConfirmado: index + 1 < extras.count ? extras.itemAt(index + 1).focar() : f.confirmar()
        }
    }
    EscolherChaves { id: escolha; visible: !!f.pedido.chaves }
    Erro { text: f.erro }
    Texto { visible: Fortes.ocupado; text: Fortes.etapa; tamanho: 12.5; cor: Tema.tx2 }
    Botoes {
        Acao { secundario: true; texto: "Cancelar"; ativo: !Fortes.ocupado; onClicado: f.aberta = false }
        Acao { texto: f.pedido.botao || "Confirmar"; ativo: !Fortes.ocupado; color: f.pedido.perigo ? "#FF3B30" : Tema.destaque; onClicado: f.confirmar() }
    }
}
