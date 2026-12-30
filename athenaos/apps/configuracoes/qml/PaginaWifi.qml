import QtQuick
import org.kde.plasma.networkmanagement as PlasmaNM
import org.kde.bluezqt as BluezQt

// Wi-Fi: ligar/desligar, rede conectada (com detalhes), outras redes (senha na própria linha), esquecer rede.
// Tudo pelo NetworkManager, com as mesmas peças do ícone de rede do KDE. A senha vai direto para o
// NetworkManager (guardada no chaveiro do sistema); não fica em nenhum arquivo nem registro da Athena.
Column {
    id: pag
    width: parent ? parent.width : 0
    property var info: null
    Component.onCompleted: Rede.comecar()

    PlasmaNM.Handler {
        id: nm
        onConnectionActivationFailed: (caminho, mensagem) => { pag.erro = mensagem || "Não foi possível conectar." }
    }
    PlasmaNM.EnabledConnections { id: ligadas }
    PlasmaNM.AvailableDevices { id: aparelhos }
    PlasmaNM.NetworkModel { id: redesBrutas }
    PlasmaNM.AppletProxyModel { id: redes; sourceModel: redesBrutas }

    property string erro: ""
    property string abertaSenha: ""      // rede com o campo de senha aberto
    property string abertaDetalhes: ""

    readonly property var placasBt: BluezQt.Manager.adapters          // (lido desde o começo: a lista leva um instante para chegar)
    readonly property bool temWifi: aparelhos.wirelessDeviceAvailable
    readonly property bool ligado: ligadas.wirelessEnabled && ligadas.wirelessHwEnabled
    // o modo avião fica no athenarc: a barra mostra o avião e desmarca sozinha se o Wi-Fi for ligado por outro lugar
    readonly property bool aviao: !!Geral && Geral.versao >= 0 && !ligado && Geral.ler("athenarc", ["Rede"], "Aviao", false)

    // procura redes a cada 10 s enquanto a página está aberta
    Timer { interval: 10000; repeat: true; triggeredOnStart: true; running: pag.visible && pag.ligado; onTriggered: nm.requestScan() }

    function senhaSimples(seg) {
        return seg === PlasmaNM.Enums.StaticWep || seg === PlasmaNM.Enums.WpaPsk || seg === PlasmaNM.Enums.Wpa2Psk || seg === PlasmaNM.Enums.SAE
    }
    function conectar(r) {
        pag.erro = ""
        if (r.Uuid) nm.activateConnection(r.ConnectionPath, r.DevicePath, r.SpecificPath)
        else if (senhaSimples(r.SecurityType)) pag.abertaSenha = r.ItemUniqueName
        else if (r.SecurityType > 0) Rede.entrarTrabalho(r.DevicePath, r.SpecificPath, r.Ssid || r.Name)       // escola ou trabalho: usuário e senha
        else nm.addAndActivateConnection(r.DevicePath, r.SpecificPath)
    }

    Item { width: 1; height: 22 }

    Aviso {
        visible: !pag.temWifi
        icone: "lat-wifi"; cor: "#0A84FF"
        titulo: "Nenhum Wi-Fi encontrado"
        texto: "Este computador não tem placa de Wi-Fi, ou ela está desligada por um botão do próprio aparelho. Pelo cabo, a internet continua em Rede."
    }

    Cartao {
        visible: pag.temWifi
        Linha {
            titulo: "Wi-Fi"
            icone: "lat-wifi"; corIcone: "#0A84FF"
            sub: !ligadas.wirelessHwEnabled ? "Desligado pelo botão do computador"
                 : !pag.ligado ? "Desligado" : (estado.wifiSSID ? "Conectado a " + estado.wifiSSID : "Ligado")
            Chave { ligada: pag.ligado; onAlternada: (l) => nm.enableWireless(l) }
        }
        Linha {
            titulo: "Modo avião"
            sub: "Desliga o Wi-Fi e o Bluetooth de uma vez"
            ultima: true
            Chave {
                ligada: pag.aviao
                onAlternada: (l) => {
                    if (l) Geral.gravar("athenarc", ["Rede"], "AviaoBluetooth", pag.placasBt.some((a) => a.powered))
                    nm.enableAirplaneMode(l)
                    if (l) for (const a of pag.placasBt) a.powered = false
                    // (o KDE só religa o Wi-Fi e o Bluetooth se eles tiverem sido desligados nesta mesma janela)
                    if (!l) {
                        nm.enableWireless(true)
                        if (Geral.ler("athenarc", ["Rede"], "AviaoBluetooth", false)) for (const a of pag.placasBt) a.powered = true
                    }
                    PlasmaNM.Configuration.airplaneModeEnabled = l
                    Geral.gravar("athenarc", ["Rede"], "Aviao", l)
                }
            }
        }
    }
    PlasmaNM.WirelessStatus { id: estado }

    Texto {
        visible: pag.erro !== ""
        width: parent.width; leftPadding: 2; topPadding: 10
        wrapMode: Text.Wrap
        text: pag.erro
        tamanho: 12.5
        cor: "#FF3B30"
    }

    // ─── a rede conectada
    Titulo { text: "Conectado"; visible: pag.temWifi && pag.ligado && estado.wifiSSID !== "" }
    Cartao {
        visible: pag.temWifi && pag.ligado && estado.wifiSSID !== ""
        Repeater {
            id: conectadas
            model: redes
            delegate: Column {
                id: c
                required property var model
                required property int index
                width: parent ? parent.width : 0
                visible: model.Type === PlasmaNM.Enums.Wireless && model.ConnectionState !== PlasmaNM.Enums.Deactivated
                readonly property bool ativa: model.ConnectionState === PlasmaNM.Enums.Activated
                Linha {
                    titulo: c.model.Name
                    sub: c.ativa ? "Conectado" + (c.model.SecurityType > 0 ? " · protegida" : " · aberta") : "Conectando…"
                    ultima: pag.abertaDetalhes !== c.model.ItemUniqueName
                    Simbolo { visible: c.model.SecurityType > 0; nome: "cadeado"; tamanho: 12; cor: Tema.tx3; anchors.verticalCenter: parent.verticalCenter }
                    Sinal { forca: c.model.Signal; anchors.verticalCenter: parent.verticalCenter }
                    Item { width: 6; height: 1 }
                    Botao { texto: pag.abertaDetalhes === c.model.ItemUniqueName ? "Ocultar" : "Detalhes"; onClicado: pag.abertaDetalhes = pag.abertaDetalhes === c.model.ItemUniqueName ? "" : c.model.ItemUniqueName }
                    Acao { texto: "Desconectar"; secundario: true; onClicado: nm.deactivateConnection(c.model.ConnectionPath, c.model.DevicePath) }
                }
                // detalhes (IP, roteador, DNS, velocidade, segurança…)
                Repeater {
                    model: pag.abertaDetalhes === c.model.ItemUniqueName && c.model.ConnectionDetails ? Math.floor(c.model.ConnectionDetails.length / 2) : 0
                    delegate: Linha {
                        required property int index
                        titulo: c.model.ConnectionDetails[index * 2]
                        altura: 34
                        ultima: false
                        Texto { text: c.model.ConnectionDetails[index * 2 + 1]; tamanho: 12.5; cor: Tema.tx2 }
                    }
                }
                Loader { width: parent.width; active: pag.abertaDetalhes === c.model.ItemUniqueName && !!c.model.Uuid; visible: active; height: active && item ? item.implicitHeight : 0
                    sourceComponent: AjustesIp { conexao: c.model.Uuid; recuo: 0; ultima: false; mostrarIp: false } }
                Linha {
                    visible: pag.abertaDetalhes === c.model.ItemUniqueName
                    titulo: "Esquecer esta rede"
                    sub: "Apaga a senha guardada; para voltar, será preciso digitar de novo"
                    ultima: true
                    Acao { texto: "Esquecer"; secundario: true; onClicado: { pag.abertaDetalhes = ""; nm.removeConnection(c.model.ConnectionPath) } }
                }
            }
        }
    }

    // ─── outras redes
    Titulo {
        visible: pag.temWifi && pag.ligado
        text: nm.scanning ? "Redes por perto · procurando…" : "Redes por perto"
    }
    Cartao {
        visible: pag.temWifi && pag.ligado
        Linha {
            visible: outras.visiveis === 0
            titulo: nm.scanning ? "Procurando redes…" : "Nenhuma rede encontrada"
            ultima: true
        }
        Repeater {
            id: outras
            model: redes
            property int visiveis: 0
            function contar() { let n = 0; for (let i = 0; i < count; ++i) if (itemAt(i) && itemAt(i).visible) ++n; visiveis = n }
            onItemAdded: Qt.callLater(contar)
            onItemRemoved: Qt.callLater(contar)
            delegate: Column {
                id: o
                required property var model
                required property int index
                width: parent ? parent.width : 0
                visible: model.Type === PlasmaNM.Enums.Wireless && model.ConnectionState === PlasmaNM.Enums.Deactivated
                onVisibleChanged: Qt.callLater(outras.contar)
                readonly property bool comSenha: pag.abertaSenha === model.ItemUniqueName
                Linha {
                    titulo: o.model.Name
                    sub: o.model.Uuid ? "Conhecida" : ""
                    clicavel: !o.comSenha
                    onClicado: pag.conectar(o.model)
                    ultima: o.index === outras.count - 1 && !o.comSenha
                    Simbolo { visible: o.model.SecurityType > 0; nome: "cadeado"; tamanho: 12; cor: Tema.tx3; anchors.verticalCenter: parent.verticalCenter }
                    Sinal { forca: o.model.Signal; anchors.verticalCenter: parent.verticalCenter }
                    Item { width: 4; height: 1 }
                    Botao { visible: !!o.model.Uuid; texto: "Esquecer"; onClicado: nm.removeConnection(o.model.ConnectionPath) }
                    Acao { visible: !o.comSenha; texto: "Conectar"; onClicado: pag.conectar(o.model) }
                }
                // senha na própria linha (Enter conecta, Esc desiste)
                Item {
                    visible: o.comSenha
                    width: parent.width
                    height: 52
                    Rectangle {
                        id: campo
                        property bool mostrar: false
                        x: 16; anchors.verticalCenter: parent.verticalCenter
                        width: parent.width - 32 - botoesSenha.width - 10
                        height: 30; radius: 8
                        color: Tema.seg
                        border { width: senha.activeFocus ? 1.5 : 0; color: Tema.destaque }
                        TextInput { activeFocusOnTab: true
                            id: senha
                            anchors { left: parent.left; leftMargin: 10; right: caps.visible ? caps.left : olho.left; rightMargin: 6; verticalCenter: parent.verticalCenter }
                            echoMode: campo.mostrar ? TextInput.Normal : TextInput.Password
                            passwordCharacter: "•"
                            font { family: Tema.fonte; pixelSize: 13 }
                            color: Tema.tx
                            selectionColor: Tema.destaque
                            clip: true
                            inputMethodHints: Qt.ImhSensitiveData | Qt.ImhNoPredictiveText
                            onVisibleChanged: if (visible) { text = ""; forceActiveFocus() }
                            Keys.onReturnPressed: entrar.clicado()
                            Keys.onEnterPressed: entrar.clicado()
                            Keys.onEscapePressed: pag.abertaSenha = ""
                            Text {
                                anchors.fill: parent; verticalAlignment: Text.AlignVCenter
                                visible: !senha.text
                                text: "Senha de " + o.model.Name
                                font: senha.font; color: Tema.tx3
                                elide: Text.ElideRight
                            }
                        }
                        AvisoCaps { id: caps; campo: senha; anchors { right: olho.left; rightMargin: 8; verticalCenter: parent.verticalCenter } }
                        Simbolo {
                            id: olho
                            anchors { right: parent.right; rightMargin: 9; verticalCenter: parent.verticalCenter }
                            nome: campo.mostrar ? "olho-fechado" : "olho"; tamanho: 15; cor: Tema.tx2
                            Toque { activeFocusOnTab: false; anchors.fill: parent; anchors.margins: -6; onClicked: campo.mostrar = !campo.mostrar }
                        }
                    }
                    Row {
                        id: botoesSenha
                        anchors { right: parent.right; rightMargin: 16; verticalCenter: parent.verticalCenter }
                        spacing: 6
                        Acao { texto: "Cancelar"; secundario: true; onClicado: pag.abertaSenha = "" }
                        Acao {
                            id: entrar
                            texto: "Conectar"
                            ativo: senha.text.length >= (o.model.SecurityType === PlasmaNM.Enums.StaticWep ? 5 : 8)
                            onClicado: {
                                if (!ativo) return
                                pag.erro = ""
                                Rede.entrarWifi(o.model.DevicePath, o.model.SpecificPath, o.model.Ssid || o.model.Name, senha.text, o.model.SecurityType === PlasmaNM.Enums.StaticWep)
                                senha.text = ""
                                pag.abertaSenha = ""
                            }
                        }
                    }
                    Rectangle { visible: o.index !== outras.count - 1; anchors.bottom: parent.bottom; width: parent.width; height: 1; color: Tema.linha }
                }
            }
        }
    }

    Item { visible: pag.temWifi && pag.ligado; width: 1; height: 10 }
    Cartao { visible: pag.temWifi && pag.ligado
        Linha { titulo: "Outra rede…"; sub: "Para uma rede escondida, que não aparece na lista"; icone: "mais"; corIcone: "#0A84FF"; tamIcone: 34; ultima: true; clicavel: true; onClicado: Tema.abrirFolha("FolhaRede.qml", {})
            Simbolo { nome: "chevron"; tamanho: 15; cor: Tema.tx3; anchors.verticalCenter: parent.verticalCenter } } }
}
