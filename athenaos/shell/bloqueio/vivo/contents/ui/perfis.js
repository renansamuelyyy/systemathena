.pragma library

// Curvas de movimento do papel animado. Cada curva diz a velocidade do vídeo (1 = normal) em função do tempo
// (ms) desde o começo dela; "andado" é quanto o vídeo andou (ms de vídeo) — a integral da velocidade.
// As duas telas (bloqueio e área de trabalho) usam as mesmas contas, então ficam no mesmo quadro.

function suave(s) { s = Math.max(0, Math.min(1, s)); return s * s * (3 - 2 * s) }

// saídas ao desbloquear (escolha em Configurações › Papel de parede)
//  • "suave"   — como a Apple: continua em velocidade normal por 2 s e para devagar em 1,8 s
//  • "impulso" — como o GPT: arranca até 3,4× em 0,5 s e freia até parar (2,5 s no total)
//  • "misto"   — continua 1,2 s, dá um impulso menor (2,5×) e freia longo (4,2 s no total)
const saidas = {
    "suave":   { fim: 3800, taxa: t => t < 2000 ? 1 : 1 - suave((t - 2000) / 1800) },
    "impulso": { fim: 2500, taxa: t => t < 500 ? 1 + 2.4 * (1 - Math.pow(1 - t / 500, 3))
                                               : 3.4 * Math.pow(1 - Math.min(1, (t - 500) / 2000), 2) },
    "misto":   { fim: 4200, taxa: t => t < 1200 ? 1
                                     : t < 1700 ? 1 + 1.5 * suave((t - 1200) / 500)
                                     : 2.5 * Math.pow(1 - Math.min(1, (t - 1700) / 2500), 2) }
}

// entrada: sai do quadro parado e acelera de 0 a 1× (sem tranco)
const PARTIDA = 1200
function taxaEntrada(t) { return t <= 0 ? 0 : suave(t / PARTIDA) }
function andadoEntrada(t) {
    if (t <= 0) return 0
    if (t >= PARTIDA) return PARTIDA / 2 + (t - PARTIDA)
    const s = t / PARTIDA
    return PARTIDA * (s * s * s - s * s * s * s / 2)
}

// ao entrar na sessão (ligar o PC / fazer login): acelera como na entrada e depois sai como no desbloqueio
const LOGIN = 700
function curva(nome) {
    const login = nome.indexOf("login-") === 0
    const s = saidas[login ? nome.slice(6) : nome] || saidas["impulso"]
    if (!login) return s
    return { fim: LOGIN + s.fim, taxa: t => t < LOGIN ? suave(t / LOGIN) : s.taxa(t - LOGIN) }
}

// tabela da integral (passo de 4 ms), feita uma vez por curva
const tabelas = {}
const PASSO = 4
function tabela(nome) {
    if (tabelas[nome]) return tabelas[nome]
    const c = curva(nome), soma = [0]
    let total = 0
    for (let t = 0; t < c.fim; t += PASSO) {
        total += (c.taxa(t) + c.taxa(Math.min(c.fim, t + PASSO))) / 2 * PASSO
        soma.push(total)
    }
    return (tabelas[nome] = { fim: c.fim, soma: soma, taxa: c.taxa })
}
function taxa(nome, t) { const c = tabela(nome); return t < 0 ? 0 : (t >= c.fim ? 0 : Math.max(0, c.taxa(t))) }
function andado(nome, t) {
    const c = tabela(nome)
    if (t <= 0) return 0
    if (t >= c.fim) return c.soma[c.soma.length - 1]
    const i = Math.floor(t / PASSO), f = t / PASSO - i
    return c.soma[i] + (c.soma[Math.min(i + 1, c.soma.length - 1)] - c.soma[i]) * f
}
function duracao(nome) { return tabela(nome).fim }
