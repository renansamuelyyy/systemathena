import QtQuick

// mostra um código de recuperação novo (uma vez só) até a pessoa confirmar que anotou
Folha {
    id: f
    property string codigo: ""
    property string nomeCofre: ""
    largura: 560
    function mostrar(c, n) { codigo = c; nomeCofre = n; cod.limpar(); aberta = true }
    CodigoRecuperacao { id: cod; codigo: f.codigo; nomeCofre: f.nomeCofre }
    Botoes {
        Acao { texto: "Pronto"; ativo: cod.confirmado; onClicado: { f.aberta = false; f.codigo = "" } }
    }
}
