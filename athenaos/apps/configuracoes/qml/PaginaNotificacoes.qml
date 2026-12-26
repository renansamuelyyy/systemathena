import QtQuick

// Notificações: não perturbe, quanto tempo o aviso fica na tela e quais apps podem avisar.
// Tudo no plasmanotifyrc (o mesmo arquivo das notificações do KDE), que vale na hora.
Column {
    id: pag
    width: parent ? parent.width : 0
    property var info: null

    readonly property string arq: "plasmanotifyrc"
    readonly property int v: Geral.versao

    // "Até" do não perturbe, no formato do KDE (ano,mês,dia,hora,min,seg)
    function ate() { return v >= 0 ? String(Geral.ler(arq, ["DoNotDisturb"], "Until", "")) : "" }
    function emData(t) {
        const p = t.split(",").map(Number)
        return p.length >= 6 ? new Date(p[0], p[1] - 1, p[2], p[3], p[4], p[5]) : null
    }
    readonly property date limite: { const d = emData(ate()); return d ? d : new Date(0) }
    property date agora: new Date()
    Timer { interval: 30000; repeat: true; running: pag.visible; onTriggered: pag.agora = new Date() }
    readonly property bool silencio: limite > agora
    function silenciar(ms) {
        const d = new Date(Date.now() + ms)
        Geral.gravar(arq, ["DoNotDisturb"], "Until", [d.getFullYear(), d.getMonth() + 1, d.getDate(), d.getHours(), d.getMinutes(), d.getSeconds()].join(","))
        agora = new Date()
    }
    function ateAmanha() {
        const d = new Date(); d.setDate(d.getDate() + 1); d.setHours(8, 0, 0, 0)
        return d.getTime() - Date.now()
    }
    readonly property string textoAte: {
        if (!silencio) return "Os avisos aparecem normalmente"
        if (limite.getFullYear() > 2090) return "Ligado até você desligar"
        return "Ligado até " + limite.toLocaleString(Qt.locale("pt_BR"), limite.toDateString() === agora.toDateString() ? Formatos.hora : "dddd, " + Formatos.hora)
    }

    Item { width: 1; height: 22 }
    Cartao {
        Linha {
            titulo: "Não perturbe"
            icone: "lat-sino"; corIcone: "#5E5CE6"
            sub: pag.textoAte
            Escolha {
                visible: !pag.silencio
                opcoes: ["Por 1 hora", "Até amanhã", "Até eu desligar"]
                texto: "Ligar…"
                onEscolhido: (i) => pag.silenciar(i === 0 ? 3600000 : i === 1 ? pag.ateAmanha() : 70 * 365 * 86400000)
            }
            Chave {
                visible: pag.silencio
                ligada: true
                onAlternada: (l) => { if (!l) { Geral.gravar(pag.arq, ["DoNotDisturb"], "Until", ""); pag.agora = new Date() } }
            }
        }
        Linha {
            titulo: "Avisos importantes no Não perturbe"
            sub: "Bateria acabando, alarmes e erros aparecem mesmo assim"
            Chave { ligada: pag.v >= 0 && Geral.ler(pag.arq, ["Notifications"], "CriticalInDndMode", true); onAlternada: (l) => Geral.gravar(pag.arq, ["Notifications"], "CriticalInDndMode", l) }
        }
        Linha {
            titulo: "Sem som no Não perturbe"
            ultima: true
            Chave { ligada: pag.v >= 0 && Geral.ler(pag.arq, ["DoNotDisturb"], "NotificationSoundsMuted", false); onAlternada: (l) => Geral.gravar(pag.arq, ["DoNotDisturb"], "NotificationSoundsMuted", l) }
        }
    }

    Titulo { text: "Avisos" }
    Cartao {
        Linha {
            titulo: "Tempo na tela"
            readonly property var tempos: [3000, 5000, 10000, 20000]
            Escolha {
                opcoes: ["3 segundos", "5 segundos", "10 segundos", "20 segundos"]
                atual: pag.v >= 0 ? Math.max(0, parent.parent.tempos.indexOf(Number(Geral.ler(pag.arq, ["Notifications"], "PopupTimeout", 5000)))) : 1
                onEscolhido: (i) => Geral.gravar(pag.arq, ["Notifications"], "PopupTimeout", [3000, 5000, 10000, 20000][i])
            }
        }
        Linha {
            titulo: "Mostrar avisos sem importância"
            sub: "Como “download concluído” e mudanças de rede"
            ultima: true
            Chave { ligada: pag.v >= 0 && Geral.ler(pag.arq, ["Notifications"], "LowPriorityPopups", true); onAlternada: (l) => Geral.gravar(pag.arq, ["Notifications"], "LowPriorityPopups", l) }
        }
    }

    Titulo { text: "Avisos de cada app" }
    Cartao {
        id: apps
        readonly property var lista: pag.v >= 0 ? Geral.appsComAvisos() : []
        Linha { visible: apps.lista.length === 0; titulo: "Nenhum app mandou avisos ainda"; ultima: true }
        Repeater {
            model: apps.lista
            delegate: Linha {
                required property var modelData
                required property int index
                titulo: modelData.nome
                iconeApp: modelData.icone || "application-x-executable"
                ultima: index === apps.lista.length - 1
                Chave {
                    ligada: pag.v >= 0 && Geral.ler(pag.arq, ["Applications", modelData.id], "ShowPopups", true)
                    onAlternada: (l) => Geral.gravar(pag.arq, ["Applications", modelData.id], "ShowPopups", l)
                }
            }
        }
    }
    Item { width: 1; height: 22 }
}
