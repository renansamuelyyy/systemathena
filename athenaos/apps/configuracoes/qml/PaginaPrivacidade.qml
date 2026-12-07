import QtQuick

// Privacidade e segurança: bloqueio de tela, histórico de arquivos usados, lixeira que se esvazia e senha.
Column {
    id: pag
    width: parent ? parent.width : 0
    property var info: null
    readonly property int v: Geral.versao
    readonly property string dados: Geral.pastaDados()
    property string feito: ""

    Titulo { text: "Bloqueio de tela" }
    Cartao {
        Linha {
            titulo: "Bloquear sozinho"
            sub: "Pede a senha depois de um tempo sem uso"
            icone: "cadeado"; corIcone: "#0A84FF"
            ultima: !(pag.v >= 0 && Geral.ler("kscreenlockerrc", ["Daemon"], "Autolock", true))
            Chave { ligada: pag.v >= 0 && !!Geral.ler("kscreenlockerrc", ["Daemon"], "Autolock", true); onAlternada: (l) => Geral.gravar("kscreenlockerrc", ["Daemon"], "Autolock", l) }
        }
        Linha {
            visible: pag.v >= 0 && !!Geral.ler("kscreenlockerrc", ["Daemon"], "Autolock", true)
            titulo: "Depois de"
            Escolha {
                readonly property var minutos: [1, 2, 5, 10, 15, 30]
                opcoes: ["1 minuto", "2 minutos", "5 minutos", "10 minutos", "15 minutos", "30 minutos"]
                atual: pag.v >= 0 ? Math.max(0, minutos.indexOf(Number(Geral.ler("kscreenlockerrc", ["Daemon"], "Timeout", 5)))) : 2
                onEscolhido: (i) => Geral.gravar("kscreenlockerrc", ["Daemon"], "Timeout", minutos[i])
            }
        }
        Linha {
            visible: pag.v >= 0 && !!Geral.ler("kscreenlockerrc", ["Daemon"], "Autolock", true)
            titulo: "Bloquear ao acordar da suspensão"
            ultima: true
            Chave { ligada: pag.v >= 0 && !!Geral.ler("kscreenlockerrc", ["Daemon"], "LockOnResume", true); onAlternada: (l) => Geral.gravar("kscreenlockerrc", ["Daemon"], "LockOnResume", l) }
        }
    }

    Titulo { text: "Histórico" }
    Cartao {
        Linha {
            titulo: "Lembrar arquivos usados"
            sub: "Os arquivos abertos aparecem em Recentes no Arquivos e nos apps"
            Chave { ligada: pag.v >= 0 && !!Geral.ler("kdeglobals", ["RecentDocuments"], "UseRecent", true); onAlternada: (l) => Geral.gravar("kdeglobals", ["RecentDocuments"], "UseRecent", l) }
        }
        Linha {
            titulo: "Limpar a lista de recentes"
            sub: pag.feito === "recentes" ? "Lista limpa" : "Os arquivos continuam onde estão; só a lista é apagada"
            ultima: true
            Acao {
                texto: "Limpar"
                secundario: true
                onClicado: { Geral.apagarArquivo(pag.dados + "/recently-used.xbel"); pag.feito = "recentes" }
            }
        }
    }

    Titulo { text: "Lixeira" }
    Cartao {
        // o KDE guarda isso no ktrashrc, num grupo com o caminho da lixeira
        readonly property var grupo: [pag.dados + "/Trash"]
        id: lixo
        Linha {
            titulo: "Apagar o que está na lixeira há mais de 30 dias"
            ultima: true
            Chave {
                ligada: pag.v >= 0 && !!Geral.ler("ktrashrc", lixo.grupo, "UseTimeLimit", false)
                onAlternada: (l) => { Geral.gravar("ktrashrc", lixo.grupo, "Days", 30); Geral.gravar("ktrashrc", lixo.grupo, "UseTimeLimit", l) }
            }
        }
    }

    Titulo { text: "Conta" }
    Cartao {
        Linha {
            titulo: "Mudar minha senha…"
            sub: "A senha de entrar, desbloquear e instalar apps"
            icone: "cadeado"; corIcone: "#8E8E93"
            ultima: true
            clicavel: true
            onClicado: Ajustes.abrirKcm("kcm_users")
            Simbolo { nome: "chevron"; tamanho: 13; cor: Tema.tx3; anchors.verticalCenter: parent.verticalCenter }
        }
    }
    Item { width: 1; height: 22 }
}
