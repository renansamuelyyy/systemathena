import QtQuick

// Bem-estar: lembretes de pausa (olhos e alongar). Cada lembrete é um temporizador do próprio sistema
// (systemd do usuário): só existe enquanto estiver ligado, sem programa extra rodando o tempo todo.
Column {
    id: pag
    width: parent ? parent.width : 0
    property var info: null
    readonly property int v: Geral.versao

    readonly property string pasta: Geral.pastaConfig() + "/systemd/user/"
    readonly property var lembretes: [
        { id: "olhos", titulo: "Pausa para os olhos", sub: "Olhar para longe por 20 segundos descansa a vista",
          aviso: "Pausa para os olhos", texto: "Olhe para algo bem longe por 20 segundos.", icone: "lat-coracao",
          minutos: [20, 30, 45, 60], padrao: 20 },
        { id: "alongar", titulo: "Levantar e alongar", sub: "Um lembrete para sair da cadeira de vez em quando",
          aviso: "Hora de se mexer", texto: "Levante, alongue os braços e as costas, beba água.", icone: "lat-pessoa",
          minutos: [30, 45, 60, 90], padrao: 60 }
    ]

    function ligado(l) { return v >= 0 && Geral.ler("athenarc", ["BemEstar"], l.id, false) }
    function minutos(l) { return v >= 0 ? Number(Geral.ler("athenarc", ["BemEstar"], l.id + "Minutos", l.padrao)) : l.padrao }

    function aplicar(l, ligar, min) {
        const nome = "athena-" + l.id
        Geral.gravar("athenarc", ["BemEstar"], l.id, ligar)
        Geral.gravar("athenarc", ["BemEstar"], l.id + "Minutos", min)
        if (ligar) {
            Geral.escreverArquivo(pasta + nome + ".service",
                "[Unit]\nDescription=Athena: " + l.titulo + "\n\n[Service]\nType=oneshot\n" +
                "ExecStart=/usr/bin/notify-send --app-name=Bem-estar --icon=preferences-desktop-notification \"" + l.aviso + "\" \"" + l.texto + "\"\n")
            Geral.escreverArquivo(pasta + nome + ".timer",
                "[Unit]\nDescription=Athena: " + l.titulo + "\n\n[Timer]\nOnActiveSec=" + min + "min\nOnUnitActiveSec=" + min + "min\nAccuracySec=30s\n\n[Install]\nWantedBy=timers.target\n")
            Geral.rodar(nome, "sh", ["-c", "systemctl --user daemon-reload && systemctl --user enable " + nome + ".timer && systemctl --user restart " + nome + ".timer"])
        } else {
            Geral.rodar(nome, "sh", ["-c", "systemctl --user disable --now " + nome + ".timer; rm -f '" + pasta + nome + ".timer' '" + pasta + nome + ".service'; systemctl --user daemon-reload"])
        }
    }

    Item { width: 1; height: 22 }
    Repeater {
        model: pag.lembretes
        delegate: Column {
            id: c
            required property var modelData
            required property int index
            width: pag.width
            Titulo { visible: c.index > 0; text: " "; acima: 4; abaixo: 4 }
            Cartao {
                Linha {
                    titulo: c.modelData.titulo
                    sub: c.modelData.sub
                    icone: c.modelData.icone; corIcone: "#FF2D55"
                    ultima: !pag.ligado(c.modelData)
                    Chave { ligada: pag.ligado(c.modelData); onAlternada: (l) => pag.aplicar(c.modelData, l, pag.minutos(c.modelData)) }
                }
                Linha {
                    visible: pag.ligado(c.modelData)
                    titulo: "A cada"
                    ultima: true
                    Escolha {
                        opcoes: c.modelData.minutos.map(m => m >= 60 ? (m === 60 ? "1 hora" : (m / 60).toLocaleString(Qt.locale("pt_BR")) + " horas") : m + " minutos")
                        atual: Math.max(0, c.modelData.minutos.indexOf(pag.minutos(c.modelData)))
                        onEscolhido: (i) => pag.aplicar(c.modelData, true, c.modelData.minutos[i])
                    }
                }
            }
        }
    }
    Texto {
        width: parent.width; leftPadding: 2; topPadding: 8
        wrapMode: Text.Wrap
        text: "O aviso aparece como uma notificação; no Não perturbe ele fica guardado sem aparecer. Para a tela mais quente à noite, veja Luz noturna em Telas."
        tamanho: 11.5
        cor: Tema.tx2
    }
    Item { width: 1; height: 22 }
}
