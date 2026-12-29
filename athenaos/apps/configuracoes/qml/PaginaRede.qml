import QtQuick

// Rede (desenho "Bloco 4"): cabo com IP, DNS e internet limitada; VPN por arquivo ou digitando; proxy
Column {
    id: pag
    width: parent ? parent.width : 0
    property var info: null
    property var cabos: []
    property var vpns: []
    property string aberta: ""        // "cabo:<id>" ou "vpn:<id>"
    property var avisos: ({})
    function ler() { cabos = Rede.cabos(); vpns = Rede.vpns(); if (!aberta && cabos.length === 1 && cabos[0].ligado) aberta = "" }
    function abrir(q) { aberta = aberta === q ? "" : q }
    Component.onCompleted: { Rede.comecar(); ler() }
    Connections { target: Rede
        function onMudou() { pag.ler() }
        function onAviso(onde, texto) { const n = Object.assign({}, pag.avisos); n[onde] = texto; pag.avisos = n } }

    Item { visible: !Rede.ligada; width: 1; height: 22 }
    Cartao { visible: !Rede.ligada
        Linha { titulo: "A rede está desligada"; sub: "Cabo, Wi-Fi e VPN ficam parados"; ultima: true; Acao { texto: "Ligar"; onClicado: Rede.ligarTudo(true) } } }

    Titulo { text: "Cabo" }
    Cartao {
        Linha { visible: pag.cabos.length === 0; titulo: "Sem entrada de cabo"; sub: "Este computador não tem, ou ela não foi reconhecida"; icone: "lat-rede"; corIcone: "#8E8E93"; tamIcone: 34; ultima: true }
        Repeater {
            model: pag.cabos.length
            delegate: Column {
                id: c
                required property int index
                readonly property var modelData: pag.cabos[index] || ({ id: "", conexao: "" })
                readonly property string chave: "cabo:" + modelData.id
                readonly property bool aberto: pag.aberta === chave && modelData.conexao !== ""
                width: parent.width
                Linha {
                    titulo: c.modelData.nome; sub: pag.avisos[c.chave] || c.modelData.texto; icone: "lat-rede"; tamIcone: 34; corIcone: c.modelData.ligado ? "#0A84FF" : "#8E8E93"; espaco: 10
                    ultima: !c.aberto && c.index === pag.cabos.length - 1
                    Acao { visible: c.modelData.conexao !== ""; texto: c.aberto ? "Fechar" : "Ajustar"; secundario: true; anchors.verticalCenter: parent.verticalCenter; onClicado: pag.abrir(c.chave) }
                    Chave { ligada: c.modelData.ligado; ativa: c.modelData.pode; nome: c.modelData.nome; anchors.verticalCenter: parent.verticalCenter
                        onAlternada: (l) => { const n = Object.assign({}, pag.avisos); delete n[c.chave]; pag.avisos = n; Rede.ligarCabo(c.modelData.id, l) } }
                }
                Loader { width: parent.width; active: c.aberto; visible: active; height: active && item ? item.implicitHeight : 0
                    sourceComponent: AjustesIp { conexao: c.modelData.conexao; ultima: c.index === pag.cabos.length - 1 } }
            }
        }
    }

    Titulo { text: "VPN" }
    Cartao {
        Repeater {
            model: pag.vpns.length
            delegate: Column {
                id: v
                required property int index
                readonly property var modelData: pag.vpns[index] || ({ id: "" })
                readonly property string chave: "vpn:" + modelData.id
                readonly property bool aberto: pag.aberta === chave
                width: parent.width
                Linha {
                    titulo: v.modelData.nome; sub: v.modelData.texto; corSub: v.modelData.falhou ? (Tema.escuro ? "#FF6B5E" : "#C4271B") : Tema.tx2; icone: "vpn"; tamIcone: 34; corIcone: v.modelData.ligada ? "#5E5CE6" : "#8E8E93"; espaco: 12
                    clicavel: true; onClicado: pag.abrir(v.chave)
                    Chave { ligada: v.modelData.ligada; nome: "VPN " + v.modelData.nome; anchors.verticalCenter: parent.verticalCenter; onAlternada: (l) => Rede.ligarVpn(v.modelData.id, l) }
                    Simbolo { nome: "chevron"; rotation: v.aberto ? 90 : 0; tamanho: 15; cor: Tema.tx3; anchors.verticalCenter: parent.verticalCenter; Behavior on rotation { NumberAnimation { duration: Tema.duracao } } }
                }
                Column { visible: v.aberto; width: parent.width
                    Linha { visible: !!v.modelData.servidor; recuo: 45; titulo: "Servidor"; Text { text: v.modelData.servidor; font { family: Tema.fonte; pixelSize: 13 } color: Tema.tx2 } }
                    Linha { visible: v.modelData.login; recuo: 45; titulo: "Usuário"; espaco: 14; Text { anchors.verticalCenter: parent.verticalCenter; text: v.modelData.usuario; font { family: Tema.fonte; pixelSize: 13 } color: Tema.tx2 }
                        Botao { texto: "Mudar usuário e senha"; anchors.verticalCenter: parent.verticalCenter; onClicado: Tema.abrirFolha("FolhaLogin.qml", { id: v.modelData.id, nome: v.modelData.nome, usuario: v.modelData.usuario }) } }
                    Linha { recuo: 45; titulo: "Ligar sozinha"; sub: "Sempre que houver internet"; Chave { ligada: v.modelData.sozinha; onAlternada: (l) => Rede.vpnSozinha(v.modelData.id, l) } }
                    Linha { recuo: 45; esquerda: Botao { texto: "Tirar esta VPN"; perigo: true; onClicado: Tema.abrirFolha("FolhaConfirmar.qml", { titulo: "Tirar a VPN “" + v.modelData.nome + "”?", texto: "Para usar de novo, você vai precisar do arquivo ou dos dados dela", botao: "Tirar", perigo: true, sim: () => Rede.tirarVpn(v.modelData.id) }) } }
                }
            }
        }
        Linha { titulo: "Adicionar VPN…"; sub: "Com o arquivo .conf ou .ovpn que o serviço dá, ou digitando os dados"; icone: "mais"; corIcone: "#0A84FF"; tamIcone: 34; ultima: true; clicavel: true; onClicado: Tema.abrirFolha("FolhaVpn.qml", {})
            Simbolo { nome: "chevron"; tamanho: 15; cor: Tema.tx3; anchors.verticalCenter: parent.verticalCenter } }
    }

    // ── proxy
    property var px: Rede.proxy()
    property var pxAntes: Rede.proxy()
    property var pxErros: ({})
    readonly property bool pxMexeu: ["modo", "script", "servidor", "porta", "socks", "fora"].some((k) => String(px[k]) !== String(pxAntes[k]))
    function por(k, v) { const n = Object.assign({}, px); n[k] = v; px = n; pxErros = ({}) }
    function aplicarProxy() {
        const er = {}
        if (px.modo === 2) { if (!String(px.servidor).trim() || /\s/.test(String(px.servidor).trim())) er.servidor = "Falta o servidor, como proxy.escola.br"; const n = Number(px.porta); if (!(n >= 1 && n <= 65535)) er.porta = "Um número de 1 a 65535, como 8080" }
        if (px.modo === 1 && px.script && !/^(https?|file):\/\/.+/.test(px.script)) er.script = "Começa com http://, como http://proxy.escola.br/proxy.pac"
        pxErros = er; if (Object.keys(er).length) return
        Rede.definirProxy(px); pxAntes = Rede.proxy(); px = Object.assign({}, pxAntes)
    }
    Titulo { text: "Proxy" }
    Cartao {
        Linha { titulo: "Usar um proxy"; sub: "Só se a escola ou o trabalho pedir"; ultima: pag.px.modo === 0
            Segmentos { opcoes: ["Não", "Automático", "Manual"]; atual: pag.px.modo; onEscolhido: (i) => { pag.por("modo", i); if (i === 0) pag.aplicarProxy() } } }
        LinhaCampo { visible: pag.px.modo === 1; titulo: "Endereço da configuração"; ajuda: "Vazio, o computador procura sozinho na rede"; dica: "http://proxy.escola.br/proxy.pac"; larguraCampo: 280; text: pag.px.script; erro: pag.pxErros.script || ""; onEditado: pag.por("script", text); campo.entrada.Keys.onReturnPressed: pag.aplicarProxy() }
        Linha { visible: pag.px.modo === 2; titulo: "Tipo"; Segmentos { opcoes: ["HTTP", "SOCKS"]; atual: pag.px.socks ? 1 : 0; onEscolhido: (i) => pag.por("socks", i === 1) } }
        LinhaCampo { visible: pag.px.modo === 2; titulo: "Servidor"; dica: "proxy.escola.br"; text: pag.px.servidor; erro: pag.pxErros.servidor || ""; onEditado: pag.por("servidor", text); campo.entrada.Keys.onReturnPressed: pag.aplicarProxy() }
        LinhaCampo { visible: pag.px.modo === 2; titulo: "Porta"; dica: "8080"; larguraCampo: 90; text: pag.px.porta; erro: pag.pxErros.porta || ""; onEditado: pag.por("porta", text); campo.entrada.Keys.onReturnPressed: pag.aplicarProxy() }
        LinhaCampo { visible: pag.px.modo === 2; titulo: "Sem proxy para"; ajuda: "Separe com vírgula"; text: pag.px.fora; onEditado: pag.por("fora", text); campo.entrada.Keys.onReturnPressed: pag.aplicarProxy() }
        Linha { visible: pag.px.modo > 0; ultima: true; titulo: pag.pxMexeu ? "Falta aplicar" : "Valendo"; sub: pag.pxMexeu ? "" : pag.px.modo === 2 ? "Os apps já usam. O Terminal passa a usar quando você entrar de novo" : "Os apps já usam"
            Acao { visible: pag.pxMexeu; texto: "Desfazer"; secundario: true; onClicado: { pag.pxErros = ({}); pag.px = Object.assign({}, pag.pxAntes) } }
            Acao { visible: pag.pxMexeu; texto: "Aplicar"; onClicado: pag.aplicarProxy() } }
    }
}
