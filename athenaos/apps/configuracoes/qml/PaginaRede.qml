import QtQuick
import org.kde.plasma.networkmanagement as PlasmaNM

// Rede: se há internet, conexões por cabo e VPN (ligar/desligar, detalhes), rede toda ligada ou não.
// Para criar VPN ou mexer em IP fixo e proxy, o editor completo do KDE abre com um toque.
Column {
    id: pag
    width: parent ? parent.width : 0
    property var info: null

    PlasmaNM.Handler { id: nm; onConnectionActivationFailed: (c, msg) => pag.erro = msg || "Não foi possível conectar." }
    PlasmaNM.EnabledConnections { id: ligadas }
    PlasmaNM.AvailableDevices { id: aparelhos }
    PlasmaNM.NetworkStatus { id: estado }
    PlasmaNM.NetworkModel { id: conexoes }

    property string erro: ""
    property string aberta: ""

    // o NetworkManager dá nome em inglês às conexões que cria sozinho ("Wired connection 1")
    function nome(n) {
        return String(n || "").replace(/Wired connection (\d+)/g, (m, k) => k === "1" ? "Conexão por cabo" : "Conexão por cabo " + k)
    }
    // NetworkManager::Connectivity: 0 desconhecido, 1 nenhuma, 2 portal, 3 limitada, 4 completa
    readonly property var situacao: {
        const c = Number(estado.connectivity)
        if (!ligadas.networkingEnabled) return { t: "Rede desligada", s: "Nenhuma conexão é usada enquanto a rede estiver desligada", cor: "#8E8E93" }
        if (c === 4) return { t: "Conectado à internet", s: pag.nome(estado.activeConnections).replace(/\n/g, " · "), cor: "#30D158" }
        if (c === 2) return { t: "Precisa entrar na página da rede", s: "Abra o navegador para aceitar os termos ou fazer login", cor: "#FF9F0A" }
        if (c === 3) return { t: "Conectado, mas sem internet", s: pag.nome(estado.activeConnections).replace(/\n/g, " · "), cor: "#FF9F0A" }
        return { t: "Sem conexão", s: "Ligue o cabo ou escolha uma rede em Wi-Fi", cor: "#FF3B30" }
    }

    component Conexao: Column {
        id: c
        required property var model
        required property int index
        property int tipo
        width: parent ? parent.width : 0
        visible: model.Type === tipo && !model.Slave
        readonly property bool ativa: model.ConnectionState === PlasmaNM.Enums.Activated
        readonly property bool indo: model.ConnectionState === PlasmaNM.Enums.Activating
        readonly property bool semCabo: model.ItemType === 0 && tipo === PlasmaNM.Enums.Wired    // conexão indisponível
        Linha {
            titulo: pag.nome(c.model.Name)
            sub: c.ativa ? "Conectado" : c.indo ? "Conectando…" : c.semCabo ? "Cabo desligado" : "Desconectado"
            ultima: pag.aberta !== c.model.ItemUniqueName
            Botao {
                visible: c.ativa
                texto: pag.aberta === c.model.ItemUniqueName ? "Ocultar" : "Detalhes"
                onClicado: pag.aberta = pag.aberta === c.model.ItemUniqueName ? "" : c.model.ItemUniqueName
            }
            Chave {
                ligada: c.ativa || c.indo
                opacity: c.semCabo ? .45 : 1
                onAlternada: (l) => {
                    pag.erro = ""
                    if (c.semCabo) return
                    if (l) nm.activateConnection(c.model.ConnectionPath, c.model.DevicePath, c.model.SpecificPath)
                    else nm.deactivateConnection(c.model.ConnectionPath, c.model.DevicePath)
                }
            }
        }
        Repeater {
            model: pag.aberta === c.model.ItemUniqueName && c.model.ConnectionDetails ? Math.floor(c.model.ConnectionDetails.length / 2) : 0
            delegate: Linha {
                required property int index
                titulo: c.model.ConnectionDetails[index * 2]
                altura: 34
                ultima: index === Math.floor(c.model.ConnectionDetails.length / 2) - 1
                Texto { text: c.model.ConnectionDetails[index * 2 + 1]; tamanho: 12.5; cor: Tema.tx2 }
            }
        }
    }

    Item { width: 1; height: 22 }

    Cartao {
        Linha {
            titulo: pag.situacao.t
            sub: pag.situacao.s
            Rectangle { width: 10; height: 10; radius: 5; color: pag.situacao.cor; anchors.verticalCenter: parent.verticalCenter }
        }
        Linha {
            titulo: "Rede"
            sub: "Desligar corta o cabo, o Wi-Fi e a VPN"
            ultima: true
            Chave { ligada: ligadas.networkingEnabled; onAlternada: (l) => nm.enableNetworking(l) }
        }
    }

    Texto {
        visible: pag.erro !== ""
        width: parent.width; leftPadding: 2; topPadding: 10
        wrapMode: Text.Wrap
        text: pag.erro
        tamanho: 12.5
        cor: "#FF3B30"
    }

    Titulo { text: "Cabo (Ethernet)" }
    Cartao {
        Linha {
            visible: !aparelhos.wiredDeviceAvailable
            titulo: "Sem entrada de cabo"
            sub: "Este computador não tem porta de rede, ou ela não foi reconhecida"
            icone: "cabo"; corIcone: "#8E8E93"
            ultima: true
        }
        Repeater { model: aparelhos.wiredDeviceAvailable ? conexoes : null; delegate: Conexao { tipo: PlasmaNM.Enums.Wired } }
    }

    Titulo { text: "VPN" }
    Cartao {
        Repeater { id: vpns; model: conexoes; delegate: Conexao { tipo: PlasmaNM.Enums.Vpn } }
        Linha {
            titulo: "Adicionar VPN…"
            sub: "WireGuard, OpenVPN e outras, pelo editor de conexões"
            icone: "vpn"; corIcone: "#0A84FF"
            ultima: true
            clicavel: true
            onClicado: Ajustes.abrirKcm("kcm_networkmanagement")
            Simbolo { nome: "chevron"; tamanho: 13; cor: Tema.tx3; anchors.verticalCenter: parent.verticalCenter }
        }
    }

    Item { width: 1; height: 14 }
    Botao { texto: "Configurações avançadas de rede (IP fixo, DNS, proxy)…"; onClicado: Ajustes.abrirKcm("kcm_networkmanagement") }
    Item { width: 1; height: 22 }
}
