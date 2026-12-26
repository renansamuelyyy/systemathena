import QtQuick

// Energia (desenho "Bloco 4", prancha 12): a bateria, o modo de energia, quando a tela apaga e o PC dorme (na bateria e na tomada),
// o aviso de carga baixa e o limite de carga.
Column {
    id: pag
    width: parent ? parent.width : 0
    property var info: null
    readonly property int v: Energia.versao
    readonly property bool bat: Energia.temBateria
    property int qual: 0                                            // 0 na bateria, 1 na tomada
    readonly property string perfil: bat && qual === 0 ? "Battery" : "AC"

    readonly property var minutos: ({ 0: "Nunca", 30: "30 segundos", 60: "1 minuto", 120: "2 minutos", 180: "3 minutos", 300: "5 minutos", 600: "10 minutos", 900: "15 minutos", 1200: "20 minutos", 1800: "30 minutos", 2700: "45 minutos", 3600: "1 hora", 7200: "2 horas" })
    function nomeTempo(s) { return minutos[s] || (s % 60 ? s + " segundos" : s / 60 + " minutos") }
    readonly property var nomesModo: ({ "power-saver": "Economia", "balanced": "Equilibrado", "performance": "Desempenho" })
    readonly property var ditoModo: ({ "power-saver": "A bateria dura mais e tudo fica um pouco mais lento", "balanced": "Forte quando precisa, quieto quando não", "performance": "O máximo do processador. Gasta mais e esquenta mais" })

    // escolha de tempo: a lista mais o valor de agora, se for outro
    component Tempo: Escolha {
        id: tm
        property var tempos: []
        property int segundos: 0
        readonly property var lista: tempos.indexOf(segundos) >= 0 ? tempos : tempos.concat([segundos]).sort((a, b) => (a || 1e9) - (b || 1e9))
        signal mudou(int s)
        opcoes: lista.map(pag.nomeTempo)
        atual: lista.indexOf(segundos)
        onEscolhido: (i) => mudou(lista[i])
    }
    component Acoes: Escolha {
        id: ac
        property var valores: []
        property int valor: 0
        signal mudou(int v)
        atual: Math.max(0, valores.indexOf(valor))
        onEscolhido: (i) => mudou(valores[i])
    }

    Item { width: 1; height: 20 }

    // ─── bateria
    Cartao {
        visible: pag.bat
        Item {
            width: parent.width; height: 82
            Text { id: pc; x: 22; anchors.verticalCenter: parent.verticalCenter; text: Energia.porcentagem + "%"; font { family: Tema.fonte; pixelSize: 40; weight: 650; letterSpacing: -1.2; features: { "tnum": 1 } } color: Tema.tx }
            Column {
                anchors { left: pc.right; leftMargin: 22; right: parent.right; rightMargin: 22; verticalCenter: parent.verticalCenter }
                spacing: 9
                Rectangle {
                    width: parent.width; height: 14; radius: 7
                    color: Tema.escuro ? Qt.rgba(1, 1, 1, .1) : Qt.rgba(0, 0, 0, .08)
                    Accessible.role: Accessible.ProgressBar; Accessible.name: "Bateria em " + Energia.porcentagem + "%"
                    Rectangle {
                        width: Math.max(14, parent.width * Energia.porcentagem / 100); height: 14; radius: 7
                        topRightRadius: Energia.porcentagem >= 97 ? 7 : 0; bottomRightRadius: topRightRadius
                        color: Energia.carregando ? "#25A244" : Energia.porcentagem <= 10 ? "#E5372B" : Energia.porcentagem <= 20 ? "#F08C00" : "#25A244"
                    }
                }
                Row {
                    spacing: 5
                    Simbolo { visible: Energia.carregando; nome: "raio"; tamanho: 13; cor: "#25A244"; anchors.verticalCenter: parent.verticalCenter }
                    Text { text: Energia.situacao + (Energia.saude > 0 ? ". A bateria ainda guarda " + Energia.saude + "% de quando era nova" : ""); font { family: Tema.fonte; pixelSize: 13 } color: Tema.tx2 }
                }
            }
        }
    }

    // ─── modo de energia
    Titulo { text: "Modo de energia"; acima: pag.bat ? 20 : 0 }
    Cartao {
        Linha {
            visible: Energia.modos.length > 1
            titulo: pag.nomesModo[Energia.modo] || "Equilibrado"
            sub: pag.ditoModo[Energia.modo] || pag.ditoModo["balanced"]
            ultima: !eco.visible
            Segmentos { opcoes: Energia.modos.map(m => pag.nomesModo[m] || m); atual: Math.max(0, Energia.modos.indexOf(Energia.modo)); onEscolhido: (i) => Energia.definirModo(Energia.modos[i]) }
        }
        Linha { visible: Energia.modos.length <= 1; titulo: "Equilibrado"; sub: "Este processador não tem outros modos de energia"; ultima: !eco.visible }
        Linha {
            id: eco
            // quem liga e desliga é a barra, que já acompanha a bateria
            visible: pag.bat && Energia.modos.indexOf("power-saver") >= 0
            titulo: "Ligar a economia sozinho"
            ultima: true
            Acoes { valores: [10, 15, 20, 30, 50, 0]; opcoes: ["abaixo de 10%", "abaixo de 15%", "abaixo de 20%", "abaixo de 30%", "abaixo de 50%", "Nunca"]
                    valor: Geral.versao >= 0 ? Number(Geral.ler("athenarc", ["Energia"], "EconomiaAbaixo", 20)) : 20; onMudou: (x) => Geral.gravar("athenarc", ["Energia"], "EconomiaAbaixo", x) }
        }
    }

    // ─── tela e repouso
    Cabeca { texto: "Tela e repouso"; Segmentos { visible: pag.bat; opcoes: ["Na bateria", "Na tomada"]; atual: pag.qual; onEscolhido: (i) => pag.qual = i } }
    Cartao {
        Linha {
            titulo: "Escurecer a tela depois de"
            Tempo {
                tempos: [60, 120, 300, 600, 0]
                segundos: pag.v >= 0 && Energia.ler([pag.perfil, "Display"], "DimDisplayWhenIdle", true) ? Energia.ler([pag.perfil, "Display"], "DimDisplayIdleTimeoutSec", pag.perfil === "Battery" ? 120 : 300) : 0
                onMudou: (s) => { if (s) Energia.gravar([pag.perfil, "Display"], "DimDisplayIdleTimeoutSec", s); Energia.gravar([pag.perfil, "Display"], "DimDisplayWhenIdle", s > 0) }
            }
        }
        Linha {
            titulo: "Apagar a tela depois de"
            Tempo { tempos: [60, 120, 300, 600, 900, 1800, 0]; segundos: pag.v >= 0 ? Energia.desligarTela(pag.perfil) : 0; onMudou: (s) => Energia.definirDesligarTela(pag.perfil, s) }
        }
        Linha {
            visible: Energia.podeSuspender
            titulo: "Suspender depois de"
            sub: "O computador dorme e acorda onde parou"
            Tempo { tempos: [300, 600, 900, 1800, 3600, 0]; segundos: pag.v >= 0 ? Energia.suspender(pag.perfil) : 0; onMudou: (s) => Energia.definirSuspender(pag.perfil, s) }
        }
        Linha {
            visible: pag.bat
            titulo: "Ao fechar a tampa"
            Acoes { valores: [1, 64, 32, 8, 0]; opcoes: ["Suspender", "Apagar a tela", "Bloquear", "Desligar", "Não fazer nada"]; valor: pag.v >= 0 ? Energia.tampa(pag.perfil) : 1; onMudou: (x) => Energia.definirTampa(pag.perfil, x) }
        }
        Linha {
            titulo: "Botão de ligar"
            ultima: !brilho.visible
            Acoes { valores: [16, 1, 8, 64, 0]; opcoes: ["Perguntar o que fazer", "Suspender", "Desligar", "Apagar a tela", "Não fazer nada"]
                    valor: pag.v >= 0 ? Energia.ler([pag.perfil, "SuspendAndShutdown"], "PowerButtonAction", 16) : 16; onMudou: (x) => Energia.gravar([pag.perfil, "SuspendAndShutdown"], "PowerButtonAction", x) }
        }
        Linha {
            id: brilho
            visible: pag.bat
            titulo: pag.perfil === "Battery" ? "Diminuir o brilho" : "Brilho no máximo"
            sub: pag.perfil === "Battery" ? "Ao tirar da tomada, a tela fica em 40%" : "Ao ligar na tomada, a tela fica em 100%"
            ultima: true
            Chave {
                ligada: pag.v >= 0 && !!Energia.ler([pag.perfil, "Display"], "UseProfileSpecificDisplayBrightness", false)
                onAlternada: (l) => { if (l) Energia.gravar([pag.perfil, "Display"], "DisplayBrightness", pag.perfil === "Battery" ? 40 : 100); Energia.gravar([pag.perfil, "Display"], "UseProfileSpecificDisplayBrightness", l) }
            }
        }
    }

    // ─── bateria acabando e limite de carga
    Titulo { visible: pag.bat; text: "Bateria" }
    Cartao {
        visible: pag.bat
        readonly property int critico: pag.v >= 0 ? Energia.ler(["BatteryManagement"], "BatteryCriticalLevel", 5) : 5
        id: fim
        Linha {
            titulo: "Avisar que está acabando"
            Acoes { valores: [10, 15, 20, 25, 30]; opcoes: valores.map((x) => "em " + x + "%"); valor: pag.v >= 0 ? Energia.ler(["BatteryManagement"], "BatteryLowLevel", 10) : 10; onMudou: (x) => Energia.gravar(["BatteryManagement"], "BatteryLowLevel", x) }
        }
        Linha {
            titulo: "Quando chegar a " + fim.critico + "%"
            sub: "Para não perder o que está aberto"
            ultima: !Energia.podeLimitar
            Acoes {
                valores: Energia.podeHibernar ? [1, 2, 8, 0] : [1, 8, 0]
                opcoes: valores.map((x) => ({ 1: "Suspender", 2: "Hibernar", 8: "Desligar", 0: "Não fazer nada" })[x])
                valor: pag.v >= 0 ? Energia.ler(["BatteryManagement"], "BatteryCriticalAction", Energia.podeHibernar ? 2 : 8) : 1
                onMudou: (x) => Energia.gravar(["BatteryManagement"], "BatteryCriticalAction", x)
            }
        }
        Linha {
            visible: Energia.podeLimitar
            titulo: "Carregar só até " + Energia.limite + "%"
            sub: "A bateria envelhece mais devagar. Bom para quem deixa sempre na tomada"
            ultima: true
            Chave { ligada: Energia.limitada; onAlternada: (l) => Energia.limitar(l) }
        }
    }
    Item { width: 1; height: 22 }
}
