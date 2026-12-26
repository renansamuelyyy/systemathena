import QtQuick

// Pergunta curta antes de algo que não dá para desfazer num toque
Folha {
    id: f
    largura: 420
    titulo: dados.titulo || ""
    texto: dados.texto || ""
    onConfirmou: ir()
    function ir() { const s = dados.sim; fechar(); if (s) s() }
    botoes: [
        Acao { altura: 34; texto: "Cancelar"; secundario: true; onClicado: f.fechar() },
        Acao { altura: 34; texto: f.dados.botao || "Continuar"; perigo: !!f.dados.perigo; onClicado: f.ir() }
    ]
}
