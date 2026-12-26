import QtQuick

// Privacidade e segurança: bloqueio de tela, apagar de verdade, rede, pendrives, câmera e microfone, apps,
// atualizações, registros, histórico, lixeira e senha. Os ajustes do sistema passam pelo serviço org.athena.Seguranca
// (pede a senha de administrador uma vez); os da pessoa ficam no athenarc.
Column {
    id: pag
    width: parent ? parent.width : 0
    property var info: null
    readonly property int v: Geral.versao
    readonly property string dados: Geral.pastaDados()
    property string feito: ""
    property var seg: ({})
    property bool verLiberados: false
    property var uso: ({})

    function lerEstado() {
        const r = Geral.chamarDbus(true, "org.athena.Seguranca", "/org/athena/Seguranca", "org.athena.Seguranca1", "Estado", [], 8000)
        try { pag.seg = JSON.parse(String(r)) } catch (e) { pag.seg = ({}) }
        try { pag.uso = JSON.parse(Geral.lerArquivo(pag.dados + "/athena/uso-camera-microfone.json") || "{}") } catch (e) { pag.uso = ({}) }
    }
    function ajustar(chave, valor) {
        const r = String(Geral.chamarDbus(true, "org.athena.Seguranca", "/org/athena/Seguranca", "org.athena.Seguranca1", "Ajustar", [chave, String(valor)], 180000))
        lerEstado()
        return r === "" || r === "true"
    }
    function lerSeg(chave, padrao) { return pag.v >= 0 ? Geral.ler("athenarc", ["Seguranca"], chave, padrao) : padrao }
    function quando(iso) {
        if (!iso) return "ainda nenhuma"
        const d = new Date(iso), h = new Date()
        const hora = Qt.formatTime(d, Formatos.hora)
        if (d.toDateString() === h.toDateString()) return "hoje, " + hora
        const o = new Date(h); o.setDate(h.getDate() - 1)
        if (d.toDateString() === o.toDateString()) return "ontem, " + hora
        return Qt.formatDate(d, "dd/MM") + ", " + hora
    }
    function lista(l) { return l && l.length ? (l.length > 2 ? l.slice(0, 2).join(", ") + " e mais " + (l.length - 2) : l.join(l.length === 2 ? " e " : ", ")) : "" }
    Component.onCompleted: lerEstado()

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

    Titulo { text: "Apagar de verdade" }
    Cartao {
        Linha {
            titulo: "Apagar arquivos de verdade"
            sub: "Ao esvaziar a lixeira ou apagar direto, o arquivo é coberto com dados aleatórios antes de sumir"
            icone: "seg-lixo"; corIcone: "#FF3B30"
            Chave { ligada: !!pag.lerSeg("ApagarDeVerdade", true); onAlternada: (l) => Geral.gravar("athenarc", ["Seguranca"], "ApagarDeVerdade", l) }
        }
        Linha {
            titulo: "Limpar ao desligar"
            sub: "Apaga a memória, a área de troca e os arquivos temporários sempre que a Athena desliga"
            icone: "seg-desligar"; corIcone: "#5E5CE6"
            Chave { ligada: !!pag.seg.limparDesligar; onAlternada: (l) => pag.ajustar("limparDesligar", l ? "sim" : "nao") }
        }
        Linha {
            titulo: "Esvaziar a área de transferência"
            sub: "O que foi copiado some sozinho; senhas copiadas somem em 30 segundos"
            icone: "seg-copiar"; corIcone: "#8E8E93"
            Escolha {
                readonly property var minutos: [1, 2, 5, 15, 0]
                opcoes: ["Depois de 1 minuto", "Depois de 2 minutos", "Depois de 5 minutos", "Depois de 15 minutos", "Nunca"]
                atual: Math.max(0, minutos.indexOf(Number(pag.lerSeg("EsvaziarAreaMinutos", 2))))
                onEscolhido: (i) => Geral.gravar("athenarc", ["Seguranca"], "EsvaziarAreaMinutos", minutos[i])
            }
        }
        Linha {
            titulo: "Apagamento seguro de discos…"
            sub: "Apaga um disco inteiro no padrão NIST SP 800-88 Rev. 2 · abre no Unidades"
            icone: "seg-disco"; corIcone: "#636366"
            ultima: true
            clicavel: true
            onClicado: Geral.abrirPrograma("athena-unidades", [])
            Simbolo { nome: "chevron"; tamanho: 13; cor: Tema.tx3; anchors.verticalCenter: parent.verticalCenter }
        }
    }

    Titulo { text: "Rede" }
    Cartao {
        Linha {
            titulo: "Firewall"
            sub: "Bloqueia conexões que chegam sem você pedir"
            icone: "seg-escudo"; corIcone: "#34C759"
            Chave { ligada: !!pag.seg.firewall; onAlternada: (l) => pag.ajustar("firewall", l ? "sim" : "nao") }
        }
        Linha {
            titulo: "Endereço Wi-Fi privado"
            sub: "Cada rede vê um endereço diferente do seu computador"
            icone: "lat-wifi"; corIcone: "#0A84FF"
            Chave { ligada: !!pag.seg.wifiPrivado; onAlternada: (l) => pag.ajustar("wifiPrivado", l ? "sim" : "nao") }
        }
        Linha {
            titulo: "DNS protegido"
            sub: "Os nomes dos sites que você visita viajam embaralhados"
            icone: "seg-globo"; corIcone: "#30B0C7"
            ultima: true
            Escolha {
                readonly property var valores: ["quad9", "cloudflare", "desligado"]
                opcoes: ["Quad9", "Cloudflare", "Desligado"]
                atual: Math.max(0, valores.indexOf(pag.seg.dns || "quad9"))
                onEscolhido: (i) => pag.ajustar("dns", valores[i])
            }
        }
    }

    Titulo { text: "Pendrives e aparelhos USB" }
    Cartao {
        Linha {
            titulo: "Pedir permissão para aparelhos novos"
            sub: "Teclado e mouse sempre funcionam; o resto só depois de você deixar, na primeira vez"
            icone: "seg-usb"; corIcone: "#FF9500"
            ultima: !pag.seg.usb
            Chave { ligada: !!pag.seg.usb; onAlternada: (l) => pag.ajustar("usb", l ? "sim" : "nao") }
        }
        Linha {
            visible: !!pag.seg.usb
            readonly property var nomes: (pag.seg.usbLiberados || []).map(d => d.nome)
            titulo: "Aparelhos liberados"
            sub: nomes.length ? pag.lista(nomes) : "Nenhum ainda"
            icone: "seg-lista"; corIcone: "#8E8E93"
            ultima: !pag.verLiberados
            clicavel: nomes.length > 0
            onClicado: pag.verLiberados = !pag.verLiberados
            Simbolo { nome: pag.verLiberados ? "baixo" : "chevron"; tamanho: 13; cor: Tema.tx3; anchors.verticalCenter: parent.verticalCenter }
        }
        Repeater {
            model: pag.verLiberados && pag.seg.usb ? (pag.seg.usbLiberados || []) : []
            delegate: Linha {
                required property var modelData
                required property int index
                titulo: modelData.nome
                ultima: index === (pag.seg.usbLiberados || []).length - 1
                Acao { texto: "Bloquear"; secundario: true; onClicado: pag.ajustar("usbBloquear", modelData.id) }
            }
        }
    }

    Titulo { text: "Câmera e microfone" }
    Cartao {
        Linha {
            titulo: "Mostrar na barra quando estão em uso"
            sub: "Um ponto verde (câmera) ou laranja (microfone) aparece ao lado do Wi-Fi"
            icone: "olho"; corIcone: "#8E8E93"
            Chave { ligada: !!pag.lerSeg("IndicadorCameraMic", true); onAlternada: (l) => Geral.gravar("athenarc", ["Seguranca"], "IndicadorCameraMic", l) }
        }
        Linha {
            titulo: "Câmera"
            sub: pag.lista(pag.uso.camera) || "Nenhum app usou ainda"
            icone: "seg-camera"; corIcone: "#34C759"
            clicavel: true
            onClicado: Tema.irPara("permissoes")
            Simbolo { nome: "chevron"; tamanho: 13; cor: Tema.tx3; anchors.verticalCenter: parent.verticalCenter }
        }
        Linha {
            titulo: "Microfone"
            sub: pag.lista(pag.uso.microfone) || "Nenhum app usou ainda"
            icone: "mic"; corIcone: "#FF9500"
            ultima: true
            clicavel: true
            onClicado: Tema.irPara("permissoes")
            Simbolo { nome: "chevron"; tamanho: 13; cor: Tema.tx3; anchors.verticalCenter: parent.verticalCenter }
        }
    }

    Titulo { text: "Apps" }
    Cartao {
        Linha {
            titulo: "Programas do Windows isolados"
            sub: "Os .exe só enxergam a pasta Windows: nunca a pasta pessoal, os cofres ou as senhas"
            icone: "seg-janela"; corIcone: "#0A84FF"
            Chave { ligada: !!pag.lerSeg("WindowsIsolado", true); onAlternada: (l) => Geral.gravar("athenarc", ["Seguranca"], "WindowsIsolado", l) }
        }
        Linha {
            titulo: "Permissões dos apps"
            sub: "O que cada app pode usar: pastas, câmera, microfone, rede"
            icone: "seg-caixa"; corIcone: "#5E5CE6"
            ultima: true
            clicavel: true
            onClicado: Tema.irPara("permissoes")
            Simbolo { nome: "chevron"; tamanho: 13; cor: Tema.tx3; anchors.verticalCenter: parent.verticalCenter }
        }
    }

    // câmera, localização, ver a tela…: o que cada app perguntou e o que você respondeu
    Titulo { visible: respondidas.l.length > 0; height: visible ? implicitHeight : 0; text: "O que os apps já perguntaram" }
    Cartao {
        id: respondidas
        property var l: Permissoes.respostas()
        visible: l.length > 0
        Connections { target: Permissoes; function onMudou() { respondidas.l = Permissoes.respostas() } }
        Repeater {
            model: respondidas.l.length
            delegate: Linha {
                required property int index
                readonly property var m: respondidas.l[index] || ({})
                titulo: m.nome || ""; sub: (m.texto || "") + (m.sim ? "" : ": você não deixou")
                iconeApp: m.icone || ""; tamIcone: 28
                ultima: index === respondidas.l.length - 1
                Acao { texto: "Perguntar de novo"; secundario: true; onClicado: Permissoes.perguntarDeNovo(m.app, m.o) }
            }
        }
    }

    Titulo { text: "Atualizações" }
    Cartao {
        Linha {
            titulo: "Instalar correções de segurança sozinho"
            sub: "Só correções de segurança, sem mudar nada da aparência · última: " + pag.quando(pag.seg.ultimaAtualizacao)
            icone: "seg-setas"; corIcone: "#34C759"
            ultima: true
            Chave { ligada: !!pag.seg.atualizacoes; onAlternada: (l) => pag.ajustar("atualizacoes", l ? "sim" : "nao") }
        }
    }

    Titulo { text: "Registros" }
    Cartao {
        Linha {
            titulo: "Guardar os registros do sistema por"
            Escolha {
                readonly property var dias: [1, 7, 30]
                opcoes: ["1 dia", "7 dias", "30 dias"]
                atual: Math.max(0, dias.indexOf(Number(pag.seg.registrosDias || 7)))
                onEscolhido: (i) => pag.ajustar("registrosDias", dias[i])
            }
        }
        Linha {
            titulo: "Nada sai do computador"
            sub: "A Athena não envia uso, erros nem estatísticas para ninguém"
            icone: "seg-doc"; corIcone: "#8E8E93"
            ultima: true
        }
    }

    Titulo { text: "Histórico" }
    Cartao {
        Linha {
            titulo: "Lembrar arquivos usados"
            sub: "Os arquivos abertos aparecem em Recentes no Arquivos e nos apps · os cofres nunca entram"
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
            id: linhaSenha
            property bool tem: Conta.temSenha()
            property bool feita: false
            titulo: tem ? "Mudar a senha…" : "Criar uma senha…"
            sub: feita ? "Senha mudada" : "A senha de entrar, desbloquear e instalar apps"
            icone: "cadeado"; corIcone: "#8E8E93"
            ultima: true
            clicavel: true
            onClicado: { feita = false; Tema.abrirFolha("FolhaSenha.qml", { pronto: () => { linhaSenha.feita = true; linhaSenha.tem = true } }) }
            Simbolo { nome: "chevron"; tamanho: 13; cor: Tema.tx3; anchors.verticalCenter: parent.verticalCenter }
        }
    }
    Item { width: 1; height: 22 }
}
