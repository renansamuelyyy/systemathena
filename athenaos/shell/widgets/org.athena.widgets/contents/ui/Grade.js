.pragma library
// Os cartões da área de trabalho e o lugar de cada um: grade de 2 colunas, cartões de 158 px, 16 px entre eles; os largos ocupam as 2.
// Usado pelo próprio widget e pela página Widgets das Configurações, para as duas mostrarem a mesma coisa.
var padrao = ["calendario", "tempo", "lembrancas", "baterias", "lembretes"]
var todos = {
    calendario: { nome: "Calendário", sub: "O mês, com o dia de hoje", arquivo: "Calendario.qml" },
    tempo: { nome: "Previsão do tempo", sub: "A cidade que quiser", arquivo: "Tempo.qml" },
    lembrancas: { nome: "Lembranças", sub: "Suas fotos, uma por dia", arquivo: "Lembrancas.qml", largo: true },
    baterias: { nome: "Baterias", sub: "Do computador e dos fones", arquivo: "Baterias.qml" },
    lembretes: { nome: "Lembretes", sub: "Sua lista do que fazer", arquivo: "Lembretes.qml" },
    relogio: { nome: "Relógio", sub: "Ponteiros, com a cidade que quiser", arquivo: "Relogio.qml" },
    computador: { nome: "Computador", sub: "Processador, memória e temperatura", arquivo: "Computador.qml" },
    avisos: { nome: "Avisos", sub: "Os três últimos", arquivo: "Avisos.qml", largo: true }
}
// a lista guardada (vazia = a de fábrica; "nenhum" = a pessoa tirou todos)
function lista(guardada) { return guardada && guardada.length ? Array.prototype.filter.call(guardada, function (n) { return !!todos[n] }) : padrao }
// linhas: quantas cabem na altura da tela; o que passar vai para um segundo bloco, ao lado
function posicoes(nomes, linhas) {
    var p = [], col = 0, lin = 0, bloco = 0, max = Math.max(2, linhas || 99)
    for (var i = 0; i < nomes.length; ++i) {
        var largo = !!todos[nomes[i]].largo
        if (largo && col === 1) { col = 0; lin++ }
        if (lin >= max) { lin = 0; col = 0; bloco++ }
        p.push({ nome: nomes[i], x: bloco * 348 + col * 174, y: lin * 174, w: largo ? 332 : 158 })
        if (largo || col === 1) { col = 0; lin++ } else col = 1
    }
    return p
}
