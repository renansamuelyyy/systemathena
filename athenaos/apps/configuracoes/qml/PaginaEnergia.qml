import QtQuick

// Energia: bateria, modo de energia e quando apagar a tela e suspender (na tomada e, se houver, na bateria).
Column {
    id: pag
    width: parent ? parent.width : 0
    property var info: null

    readonly property var temposTela: [60, 120, 300, 600, 900, 1800, 0]
    readonly property var nomesTela: ["1 minuto", "2 minutos", "5 minutos", "10 minutos", "15 minutos", "30 minutos", "Nunca"]
    readonly property var temposSuspender: [300, 600, 900, 1800, 3600, 0]
    readonly property var nomesSuspender: ["5 minutos", "10 minutos", "15 minutos", "30 minutos", "1 hora", "Nunca"]
    readonly property var acoesTampa: [1, 64, 0]
    readonly property var nomesTampa: ["Suspender", "Apagar a tela", "Não fazer nada"]
    readonly property var nomesModo: ({ "power-saver": "Economia", "balanced": "Equilibrado", "performance": "Desempenho" })

    function indice(lista, valor) {
        let melhor = 0
        for (let i = 0; i < lista.length; ++i) if (lista[i] === valor) return i
        // valor feito em outro lugar (ex.: 7 min): mostra o mais perto
        for (let i = 0; i < lista.length; ++i) if (lista[i] && Math.abs(lista[i] - valor) < Math.abs(lista[melhor] - valor)) melhor = i
        return valor === 0 ? lista.indexOf(0) : melhor
    }

    component Perfil: Cartao {
        id: cp
        property string perfil
        readonly property int v: Energia.versao      // relê depois de cada mudança
        Linha {
            titulo: "Apagar a tela depois de"
            Escolha {
                opcoes: pag.nomesTela
                atual: cp.v >= 0 ? pag.indice(pag.temposTela, Energia.desligarTela(cp.perfil)) : 0
                onEscolhido: (i) => Energia.definirDesligarTela(cp.perfil, pag.temposTela[i])
            }
        }
        Linha {
            visible: Energia.podeSuspender
            titulo: "Suspender depois de"
            sub: "O computador dorme e acorda onde parou"
            ultima: !Energia.temBateria
            Escolha {
                opcoes: pag.nomesSuspender
                atual: cp.v >= 0 ? pag.indice(pag.temposSuspender, Energia.suspender(cp.perfil)) : 0
                onEscolhido: (i) => Energia.definirSuspender(cp.perfil, pag.temposSuspender[i])
            }
        }
        Linha {
            visible: Energia.temBateria
            titulo: "Ao fechar a tampa"
            ultima: true
            Escolha {
                opcoes: pag.nomesTampa
                atual: cp.v >= 0 ? Math.max(0, pag.acoesTampa.indexOf(Energia.tampa(cp.perfil))) : 0
                onEscolhido: (i) => Energia.definirTampa(cp.perfil, pag.acoesTampa[i])
            }
        }
    }

    Item { width: 1; height: 22 }

    // ─── bateria
    Cartao {
        visible: Energia.temBateria
        preenchimento: 16
        Item {
            width: parent.width
            height: 48
            Text {
                id: pc
                anchors.verticalCenter: parent.verticalCenter
                text: Energia.porcentagem + "%"
                font { family: Tema.fonte; pixelSize: 28; weight: 650 }
                color: Tema.tx
            }
            Column {
                anchors { left: pc.right; leftMargin: 16; right: parent.right; verticalCenter: parent.verticalCenter }
                spacing: 7
                Rectangle {
                    width: parent.width; height: 8; radius: 4
                    color: Tema.seg
                    Rectangle {
                        width: Math.max(8, parent.width * Energia.porcentagem / 100); height: parent.height; radius: 4
                        color: Energia.carregando ? "#30D158" : (Energia.porcentagem <= 15 ? "#FF3B30" : (Energia.porcentagem <= 30 ? "#FF9F0A" : "#30D158"))
                    }
                }
                Row {
                    spacing: 5
                    Simbolo { visible: Energia.carregando; nome: "raio"; tamanho: 12; cor: "#30D158"; anchors.verticalCenter: parent.verticalCenter }
                    Texto { text: Energia.situacao; tamanho: 12.5; cor: Tema.tx2 }
                }
            }
        }
    }

    // ─── modo de energia
    Titulo { text: "Modo de energia"; acima: Energia.temBateria ? 22 : 0 }
    Cartao {
        Linha {
            visible: Energia.modos.length > 1
            titulo: Energia.modo === "power-saver" ? "Economia: bateria dura mais, tudo um pouco mais lento"
                  : Energia.modo === "performance" ? "Desempenho: o máximo do processador, gasta mais"
                  : "Equilibrado: o melhor para o dia a dia"
            ultima: true
            altura: 56
            Segmentos {
                opcoes: Energia.modos.map(m => pag.nomesModo[m] || m)
                atual: Math.max(0, Energia.modos.indexOf(Energia.modo))
                onEscolhido: (i) => Energia.definirModo(Energia.modos[i])
            }
        }
        Linha {
            visible: Energia.modos.length <= 1
            titulo: "Este computador usa sempre o modo equilibrado"
            sub: "O processador não oferece outros modos de energia"
            ultima: true
        }
    }

    Titulo { text: Energia.temBateria ? "Na tomada" : "Tela e repouso" }
    Perfil { perfil: "AC" }

    Titulo { visible: Energia.temBateria; text: "Na bateria" }
    Perfil { visible: Energia.temBateria; perfil: "Battery" }

    Item { width: 1; height: 14 }
    Botao { texto: "Configurações avançadas de energia…"; onClicado: Ajustes.abrirKcm("kcm_powerdevilprofilesconfig") }
    Item { width: 1; height: 22 }
}
