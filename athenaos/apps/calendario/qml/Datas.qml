pragma Singleton
import QtQuick

// Contas de data usadas pelas vistas
QtObject {
    readonly property var meses: ["janeiro", "fevereiro", "março", "abril", "maio", "junho", "julho", "agosto", "setembro", "outubro", "novembro", "dezembro"]
    readonly property var curtos: ["jan", "fev", "mar", "abr", "mai", "jun", "jul", "ago", "set", "out", "nov", "dez"]
    readonly property var semana: ["domingo", "segunda", "terça", "quarta", "quinta", "sexta", "sábado"]
    readonly property var cores: ["#3478F6", "#34A853", "#8B5CF6", "#D92D20", "#E0245E", "#F08C00", "#0EA5B7", "#7A8194"]
    function maiuscula(t) { return t.charAt(0).toUpperCase() + t.slice(1) }
    function dia(d) { return new Date(d.getFullYear(), d.getMonth(), d.getDate()) }
    function mais(d, n) { return new Date(d.getFullYear(), d.getMonth(), d.getDate() + n) }
    function maisMes(d, n) { const a = new Date(d.getFullYear(), d.getMonth() + n, 1), u = new Date(a.getFullYear(), a.getMonth() + 1, 0).getDate(); return new Date(a.getFullYear(), a.getMonth(), Math.min(d.getDate(), u)) }
    // a semana começa no domingo, ou na segunda (Configurações › Idioma, formatos e fuso)
    readonly property int comeco: Aparencia.semanaSegunda ? 1 : 0
    readonly property var semanaNaOrdem: semana.slice(comeco).concat(semana.slice(0, comeco))
    readonly property var letras: comeco ? ["S", "T", "Q", "Q", "S", "S", "D"] : ["D", "S", "T", "Q", "Q", "S", "S"]
    function antes(d) { return (d.getDay() - comeco + 7) % 7 }
    function domingo(d) { return mais(d, -antes(d)) }
    function igual(a, b) { return a.getFullYear() === b.getFullYear() && a.getMonth() === b.getMonth() && a.getDate() === b.getDate() }
    function iso(d) { return d.getFullYear() + "-" + String(d.getMonth() + 1).padStart(2, "0") + "-" + String(d.getDate()).padStart(2, "0") }
    function curta(d) { return semana[d.getDay()].slice(0, 3) + "., " + d.getDate() + " de " + curtos[d.getMonth()] + (d.getFullYear() !== new Date().getFullYear() ? " de " + d.getFullYear() : "") }
    function hora(d) { return d.getHours() + ":" + String(d.getMinutes()).padStart(2, "0") }
    // mesma hora, outro dia (o horário de verão não atrapalha)
    function noDia(ms, d) { const a = new Date(ms); return new Date(d.getFullYear(), d.getMonth(), d.getDate(), a.getHours(), a.getMinutes(), a.getSeconds()).getTime() }
    // "14:30", "14h30", "1430", "14", "9": minutos desde a meia-noite, ou -1
    function lerHora(t) { const m = String(t).trim().replace(/\s/g, "").match(/^(\d{1,2})(?:[:h.,]?(\d{2}))?h?$/i); if (!m) return -1; const h = Number(m[1]), n = Number(m[2] || 0); return h < 24 && n < 60 ? h * 60 + n : h === 24 && n === 0 ? 0 : -1 }
    readonly property var avisos: [["Não avisar", 1 << 30], ["Na hora", 0], ["5 minutos antes", 5], ["10 minutos antes", 10], ["15 minutos antes", 15], ["30 minutos antes", 30], ["1 hora antes", 60], ["2 horas antes", 120], ["1 dia antes", 1440], ["2 dias antes", 2880], ["1 semana antes", 10080]]
    readonly property var avisosDia: [["Não avisar", 1 << 30], ["No dia, às 9:00", -540], ["Um dia antes, às 9:00", 900], ["Dois dias antes, às 9:00", 2340], ["Uma semana antes, às 9:00", 9540]]
    function textoAviso(min, todo) {
        for (const a of (todo ? avisosDia : avisos)) if (a[1] === min) return a[0]
        if (min < 0) return "No dia, às " + Math.floor(-min / 60) + ":" + String(-min % 60).padStart(2, "0")
        return min % 1440 === 0 ? min / 1440 + " dias antes" : min % 60 === 0 ? min / 60 + " horas antes" : min + " minutos antes"
    }
    readonly property var repeticoes: ["nao", "dia", "util", "semana", "dias", "quinzena", "mes", "mesSemana", "ano"]
    function textoDias(l) { const n = l.slice().sort().map((i) => semana[i]), fem = l.some((i) => i >= 1 && i <= 5); return (fem && l.indexOf(0) < 0 ? "Toda " : "Todo ") + (n.length > 1 ? n.slice(0, -1).join(", ") + " e " + n[n.length - 1] : n[0] || "") }
    function textoRepete(t, d, dias) {
        if (t === "dias") return dias && dias.length ? textoDias(dias) : "Em alguns dias da semana"
        const pos = Math.floor((d.getDate() - 1) / 7), fem = d.getDay() >= 1 && d.getDay() <= 5, q = (fem ? ["primeira", "segunda", "terceira", "quarta", "última"] : ["primeiro", "segundo", "terceiro", "quarto", "último"])[pos]
        return ({ nao: "Não se repete", dia: "Todos os dias", util: "De segunda a sexta", semana: (fem ? "Toda " : "Todo ") + semana[d.getDay()], quinzena: "A cada duas semanas", mes: "Todo dia " + d.getDate(), mesSemana: (fem ? "Toda " : "Todo ") + q + " " + semana[d.getDay()] + " do mês", ano: "Todo ano, em " + d.getDate() + " de " + meses[d.getMonth()], outra: "Do jeito que veio" })[t] || ""
    }
}
