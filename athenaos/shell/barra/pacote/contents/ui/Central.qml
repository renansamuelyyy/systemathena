import QtQuick
import QtQuick.Effects
import QtQuick.Shapes
import org.kde.plasma.plasmoid
import org.kde.plasma.plasma5support as P5Support
import org.kde.plasma.networkmanagement as PlasmaNM
import org.kde.plasma.private.volume as Vol
import org.kde.plasma.private.mpris as Mpris
import org.kde.plasma.private.keyboardindicator as Teclas
import org.kde.plasma.private.brightnesscontrolplugin as Brilho
import org.kde.notificationmanager as NotificationManager
import org.kde.bluezqt as BluezQt
import org.kde.kirigami as Kirigami

// Central (desenho "Central"): 348 px de largura, a 12 px da direita e 38 px do topo, raio 26, padding 12,
// grade de 4 colunas com 10 px entre os módulos; vidro com blur(34px) saturate(1.9).
Window {
    id: central
    // tamanhos fracionados do desenho (11,5 e 12,5 px): o Qt só aceita pixel inteiro, então convertemos para pontos
    // medindo a fonte de verdade (o DPI de fonte do sistema pode não ser 96)
    FontMetrics { id: _fmPx; font.family: "Inter"; font.pixelSize: 100 }
    FontMetrics { id: _fmPt; font.family: "Inter"; font.pointSize: 75 }
    readonly property real kPt: _fmPt.height > 0 ? 0.75 * _fmPx.height / _fmPt.height : 0.75

    visible: false
    color: "transparent"
    flags: Qt.Popup | Qt.FramelessWindowHint

    property bool esc: false
    property color acento: "#3478F6"

    // margens para a sombra (0 24px 60px): à direita a Central encosta 12 px da borda da tela
    readonly property int mE: 70
    // o KWin mantém pop-ups dentro da área útil da tela (abaixo da barra de 30 px): a janela começa em y = 30,
    // então 8 px de margem deixam a caixa a 38 px do topo, como no desenho
    readonly property int mT: 8
    readonly property int mB: 100
    readonly property int mD: 12
    width: mE + 348 + mD
    height: mT + caixa.height + mB

    // cores do desenho
    readonly property color tx: esc ? "#F2F4F8" : "#1C1F26"
    readonly property color tx2: esc ? Qt.rgba(242 / 255, 244 / 255, 248 / 255, .78) : Qt.rgba(28 / 255, 31 / 255, 38 / 255, .94)
    readonly property color cc: esc ? Qt.rgba(30 / 255, 32 / 255, 42 / 255, 0.5) : Qt.rgba(250 / 255, 250 / 255, 252 / 255, 0.5)
    readonly property color mod: esc ? Qt.rgba(1, 1, 1, 0.08) : Qt.rgba(1, 1, 1, 0.62)
    readonly property color modBorda: esc ? Qt.rgba(1, 1, 1, 0.05) : Qt.rgba(1, 1, 1, 0.425)   // .5 px → 1 px com metade
    readonly property color desl: esc ? Qt.rgba(1, 1, 1, 0.14) : Qt.rgba(0, 0, 0, 0.08)
    readonly property color trilho: esc ? Qt.rgba(1, 1, 1, 0.14) : Qt.rgba(0, 0, 0, 0.08)
    readonly property color enche: esc ? "#F2F4F8" : "#FFFFFF"
    readonly property color iconeDesl: esc ? "#1C1F26" : "#6E7280"

    function abrir(posX, pag) {
        x = posX - width
        y = transientParent ? transientParent.height : 30
        pagina = pag || ""
        diretoNaLista = pagina !== ""
        atualizarVpn()
        pessoa = Plasmoid.pessoa()
        forma()
        visible = true
        requestActivate()
    }
    function forma() { Plasmoid.forma(central, Qt.rect(caixa.x, caixa.y, caixa.width, caixa.height), 26, 1.9) }
    onHeightChanged: forma()

    property var pessoa: ({})
    P5Support.DataSource { id: rodar; engine: "executable"; onNewData: (fonte) => disconnectSource(fonte) }
    function executar(cmd) { rodar.connectSource(cmd) }

    // ── dados de verdade ──
    PlasmaNM.EnabledConnections { id: conexoes }
    PlasmaNM.WirelessStatus { id: wifiStatus }
    PlasmaNM.Handler { id: nm }
    PlasmaNM.AvailableDevices { id: dispositivos }
    PlasmaNM.NetworkModel { id: redesTodas }
    PlasmaNM.AppletProxyModel { id: redes; sourceModel: redesTodas }
    // primeira VPN configurada (a ativa primeiro)
    property var vpn: null
    function atualizarVpn() {
        let melhor = null
        for (let i = 0; i < redesTodas.rowCount(); i++) {
            const ix = redesTodas.index(i, 0)
            if (!redesTodas.data(ix, Qt.UserRole + 26)) continue                    // VpnType: só VPNs
            const v = { nome: redesTodas.data(ix, Qt.UserRole + 13), caminho: redesTodas.data(ix, Qt.UserRole + 3),
                        estado: redesTodas.data(ix, Qt.UserRole + 4), disp: redesTodas.data(ix, Qt.UserRole + 6) }
            if (!melhor || v.estado === 2) melhor = v
        }
        vpn = melhor
    }
    Connections {
        target: redesTodas
        function onDataChanged() { central.atualizarVpn() }
        function onRowsInserted() { central.atualizarVpn() }
        function onRowsRemoved() { central.atualizarVpn() }
        function onModelReset() { central.atualizarVpn() }
    }

    readonly property var bt: BluezQt.Manager
    readonly property bool btLigado: bt.operational && bt.bluetoothOperational && !bt.bluetoothBlocked
    readonly property string btConectado: {
        const l = bt.connectedDevices
        return l && l.length > 0 ? l[0].name : ""
    }
    function alternarBluetooth() {
        const ligar = !btLigado
        bt.bluetoothBlocked = !ligar
        for (let i = 0; i < bt.adapters.length; i++) bt.adapters[i].powered = ligar
    }

    NotificationManager.Settings { id: avisos; live: true }
    readonly property bool naoPerturbe: {
        const ate = avisos.notificationsInhibitedUntil
        return (ate && !isNaN(ate.getTime()) && Date.now() < ate.getTime()) || avisos.notificationsInhibitedByApplication
    }
    function alternarNaoPerturbe() {
        if (naoPerturbe) {
            avisos.notificationsInhibitedUntil = undefined
            avisos.revokeApplicationInhibitions()
        } else {
            const d = new Date(); d.setFullYear(d.getFullYear() + 1)          // "até desligar"
            avisos.notificationsInhibitedUntil = d
        }
        avisos.save()
    }

    Brilho.ScreenBrightnessControl { id: brilho; isSilent: false }
    Brilho.NightLightControl { id: luzNoturna }
    readonly property var tela: brilho.displays && brilho.displays.rowCount() > 0 ? brilho.displays.index(0, 0) : null

    Mpris.Mpris2Model { id: mpris }
    readonly property var player: mpris.currentPlayer

    P5Support.DataSource { id: energia; engine: "powermanagement"; connectedSources: ["Battery", "AC Adapter"] }
    readonly property bool temBateria: energia.data["Battery"] ? energia.data["Battery"]["Has Battery"] === true : false
    readonly property int pct: energia.data["Battery"] ? (energia.data["Battery"]["Percent"] || 0) : 0

    readonly property var rede: Plasmoid.rede
    property bool diretoNaLista: false     // aberta pelo símbolo da rede: Esc fecha, em vez de ir para a grade
    property string pagina: ""     // "" = grade; "wifi" = lista de redes
    property double abertaEm: 0    // (barra: fora.h e os ícones: um clique duplo conta como um)
    property double fechadaEm: 0   // clicar no ícone logo depois de fechar por clique fora não reabre
    readonly property rect miolo: Qt.rect(caixa.x, caixa.y, caixa.width, caixa.height)       // clique fora daqui fecha (barra: fora.h)
    onVisibleChanged: {
        if (visible) abertaEm = Date.now(); else fechadaEm = Date.now()
        console.log("athena-barra: Central", visible ? "aberta" : "fechada", x, y, width, height, "caixa", caixa.x, caixa.y, caixa.height)
    }

    // ── desenho ──
    Item {
        id: fonteSombra
        anchors.fill: parent; visible: false
        Rectangle { x: caixa.x; y: caixa.y; width: caixa.width; height: caixa.height; radius: 26; color: "black" }
    }
    Item {
        id: furo
        anchors.fill: parent; visible: false; layer.enabled: true
        Rectangle { x: caixa.x; y: caixa.y; width: caixa.width; height: caixa.height; radius: 26; color: "black" }
    }
    MultiEffect {
        anchors.fill: parent
        source: fonteSombra
        shadowEnabled: true
        shadowColor: central.esc ? Qt.rgba(0, 0, 0, 0.45) : Qt.rgba(6 / 255, 8 / 255, 18 / 255, 0.3)
        shadowVerticalOffset: 24
        blurMax: 60
        shadowBlur: 1.0
        maskEnabled: true; maskSource: furo; maskInverted: true
        autoPaddingEnabled: false
    }

    Rectangle {
        id: caixa
        x: central.mE
        y: central.mT
        width: 348
        height: central.pagina === "" ? grade.height + 24 : listaWifi.height + 24
        radius: 26
        color: central.cc
        // contorno .5 px do desenho (branco .7 claro / .14 escuro) → 1 px com metade
        Rectangle {
            anchors.fill: parent; anchors.margins: -1; radius: 27; color: "transparent"; border.width: 1
            border.color: central.esc ? Qt.rgba(1, 1, 1, 0.07) : Qt.rgba(1, 1, 1, 0.35)
        }

        focus: true
        Keys.onEscapePressed: central.pagina && !central.diretoNaLista ? central.pagina = "" : central.close()

        // ── grade principal ──
        Item {
            id: grade
            x: 12; y: 12
            width: 324
            visible: central.pagina === ""
            height: 70 + 162 + 10 + moduloTela.height + 10 + moduloSom.height + 10 + moduloMidia.height + 10 + 76
            readonly property real col: (width - 30) / 4

            // a pessoa, há quanto tempo está ligado, bloquear e desligar
            Modulo {
                id: moduloPessoa
                width: parent.width; height: 60
                Item {
                    id: fotoPessoa
                    x: 12; anchors.verticalCenter: parent.verticalCenter; width: 36; height: 36
                    Rectangle { anchors.fill: parent; radius: 18; color: central.esc ? "#3A3D48" : "#FFFFFF"; visible: !imgPessoa.visible
                        Icone { anchors.centerIn: parent; width: 21; height: 21; espessura: 1.9; cor: central.esc ? "#C9CDD8" : "#8A8F9C"; traco: "M12 4.500a3.700 3.700 0 1 0 0 7.400a3.700 3.700 0 1 0 0-7.400zM5 20c.6-3.600 3.500-5.600 7-5.600s6.400 2 7 5.600" } }
                    Image { id: imgPessoa; anchors.fill: parent; visible: status === Image.Ready; source: central.pessoa.foto || ""; sourceSize: Qt.size(108, 108); fillMode: Image.PreserveAspectCrop; layer.enabled: visible; layer.effect: MultiEffect { maskEnabled: true; maskSource: moldePessoa; maskThresholdMin: .5; maskSpreadAtMin: 1 } }
                    Item { id: moldePessoa; anchors.fill: parent; visible: false; layer.enabled: true; Rectangle { anchors.fill: parent; radius: 18; color: "black" } }
                }
                Text { x: 59; y: 13; width: parent.width - 59 - 104; elide: Text.ElideRight; textFormat: Text.PlainText; text: central.pessoa.nome || ""; color: central.tx; font.family: "Inter"; font.pixelSize: 13; font.weight: 650 }
                Text { x: 59; y: 30; width: parent.width - 59 - 104; elide: Text.ElideRight; text: central.pessoa.ligado || ""; color: central.tx2; font.family: "Inter"; font.pixelSize: 12 }
                BotaoRedondo { x: parent.width - 12 - 34 - 11 - 34; nome: "Bloquear"; traco: "M7 10.500h10a2 2 0 0 1 2 2v6a2 2 0 0 1-2 2H7a2 2 0 0 1-2-2v-6a2 2 0 0 1 2-2zM8 10.500V8a4 4 0 0 1 8 0v2.500"; onClicado: { central.close(); Plasmoid.sessao("bloquear") } }
                BotaoRedondo { x: parent.width - 12 - 34; nome: "Desligar"; forte: true; traco: "M12 3.500v8M7.200 6.600a7.500 7.500 0 1 0 9.600 0"; onClicado: { central.close(); Plasmoid.sessao("tudo") } }
            }

            Item {
            id: resto
            y: 70; width: parent.width; height: parent.height - 70
            // Rede / Bluetooth / VPN (2 × 2)
            Modulo {
                x: 0; y: 0; width: grade.col * 2 + 10; height: 162
                Column {
                    x: 12; y: 14; width: parent.width - 24; height: parent.height - 28
                    spacing: (height - 3 * 32) / 2
                    Conexao {
                        ligado: dispositivos.wirelessDeviceAvailable ? conexoes.wirelessEnabled : central.rede.estado === "cabo"
                        titulo: dispositivos.wirelessDeviceAvailable || central.rede.temWifi ? "Wi-Fi" : "Rede"
                        subtitulo: dispositivos.wirelessDeviceAvailable
                                   ? (central.rede.estado === "aviao" ? "Modo avião" : !conexoes.wirelessEnabled ? "Desligado" : (wifiStatus.wifiSSID || "Não conectado"))
                                   : (central.rede.estado === "cabo" ? "Cabo conectado" : central.rede.estado === "aviao" ? "Modo avião" : "Sem conexão")
                        simbolo: central.rede.estado === "aviao" ? ["aviao"] : dispositivos.wirelessDeviceAvailable ? ["wifi1", "wifi2", "wifi3"] : ["cabo"]
                        onAlternar: if (dispositivos.wirelessDeviceAvailable) nm.enableWireless(!conexoes.wirelessEnabled); else detalhes()
                        onDetalhes: if (dispositivos.wirelessDeviceAvailable) { central.pagina = "wifi" } else { central.executar("athena-configuracoes --pagina wifi"); central.close() }
                    }
                    Conexao {
                        ligado: central.btLigado
                        disponivel: central.bt.operational && central.bt.adapters.length > 0
                        titulo: "Bluetooth"
                        subtitulo: !disponivel ? "Indisponível" : (!central.btLigado ? "Desligado" : (central.btConectado || "Ligado"))
                        traco: "M7 7.5l10 9-5 4.5V3l5 4.5-10 9"
                        onAlternar: if (disponivel) central.alternarBluetooth()
                        onDetalhes: { central.executar("athena-configuracoes --pagina bluetooth"); central.close() }
                    }
                    Conexao {
                        ligado: central.vpn !== null && central.vpn.estado === 2
                        titulo: "VPN"
                        subtitulo: central.vpn === null ? "Nenhuma" : (ligado ? central.vpn.nome : "Desligada")
                        icone: "M12 3l7.5 3v5.2c0 4.6-3.1 8.2-7.5 9.8-4.4-1.6-7.5-5.2-7.5-9.8V6z"
                        onAlternar: {
                            if (central.vpn === null) { central.executar("athena-configuracoes --pagina rede"); central.close() }
                            else if (ligado) nm.deactivateConnection(central.vpn.caminho, central.vpn.disp || "")
                            else nm.activateConnection(central.vpn.caminho, "", "")
                        }
                        onDetalhes: { central.executar("athena-configuracoes --pagina rede"); central.close() }
                    }
                }
            }
            Modulo {
                x: grade.col * 2 + 20; y: 0; width: grade.col * 2 + 10; height: 76
                Conexao {
                    x: 12; anchors.verticalCenter: parent.verticalCenter; width: parent.width - 24
                    ligado: central.naoPerturbe
                    titulo: "Não perturbe"
                    subtitulo: ligado ? "Ligado" : "Desligado"
                    icone: "M19.5 14.6A8 8 0 0 1 9.4 4.5a8 8 0 1 0 10.1 10.1z"
                    onAlternar: central.alternarNaoPerturbe()
                    onDetalhes: central.alternarNaoPerturbe()
                }
            }
            Modulo {
                x: grade.col * 2 + 20; y: 86; width: grade.col * 2 + 10; height: 76
                Conexao {
                    x: 12; anchors.verticalCenter: parent.verticalCenter; width: parent.width - 24
                    readonly property int telas: Qt.application.screens.length
                    ligado: false
                    titulo: "Espelhar tela"
                    subtitulo: telas > 1 ? (telas + " telas") : "Nenhuma tela"
                    icone: "M8.5 21l3.5-4 3.5 4z"
                    traco: "M5 5h14a2 2 0 0 1 2 2v8a2 2 0 0 1-2 2H5a2 2 0 0 1-2-2V7a2 2 0 0 1 2-2z"
                    onAlternar: { central.executar("athena-configuracoes --pagina telas"); central.close() }
                    onDetalhes: { central.executar("athena-configuracoes --pagina telas"); central.close() }
                }
            }

            // Tela (brilho)
            Modulo {
                id: moduloTela
                x: 0; y: 172; width: parent.width; height: 12 + 16 + 9 + 28 + 14
                readonly property bool ok: brilho.isBrightnessAvailable && central.tela !== null
                opacity: ok ? 1 : 0.8
                Text { x: 14; y: 12; text: "Tela"; color: central.tx; font.family: "Inter"; font.pixelSize: 13; font.weight: 600 }
                Text { anchors.right: parent.right; anchors.rightMargin: 14; y: 13; visible: !moduloTela.ok
                       text: "Sem controle de brilho"; color: central.tx2; font.family: "Inter"; font.pixelSize: 12; font.weight: 500 }
                Deslizador {
                    x: 14; y: 37; width: parent.width - 28
                    ativo: moduloTela.ok
                    valor: moduloTela.ok ? brilho.displays.data(central.tela, Qt.UserRole + 2) / Math.max(1, brilho.displays.data(central.tela, Qt.UserRole + 3)) : 0
                    traco: "M12 2.5v2.2M12 19.3v2.2M2.5 12h2.2M19.3 12h2.2M5.3 5.3l1.6 1.6M17.1 17.1l1.6 1.6M5.3 18.7l1.6-1.6M17.1 6.9l1.6-1.6"
                    circulo: 4
                    onMudou: (v) => {
                        const max = brilho.displays.data(central.tela, Qt.UserRole + 3)
                        brilho.setBrightness(brilho.displays.data(central.tela, Qt.UserRole), Math.max(1, Math.round(v * max)))
                    }
                }
            }
            // Som
            Modulo {
                id: moduloSom
                x: 0; y: moduloTela.y + moduloTela.height + 10; width: parent.width; height: 12 + 16 + 9 + 28 + 14
                readonly property var saida: Vol.PreferredDevice.sink
                Text { x: 14; y: 12; text: "Som"; color: central.tx; font.family: "Inter"; font.pixelSize: 13; font.weight: 600 }
                Text {
                    anchors.right: parent.right; anchors.rightMargin: 14; y: 13
                    width: parent.width / 2; horizontalAlignment: Text.AlignRight; elide: Text.ElideRight
                    text: !moduloSom.saida || moduloSom.saida.name === "auto_null" ? "Sem saída de som" : (moduloSom.saida.description || moduloSom.saida.name)
                    color: central.tx2; font.family: "Inter"; font.pixelSize: 12; font.weight: 500
                }
                Deslizador {
                    x: 14; y: 37; width: parent.width - 28
                    ativo: !!moduloSom.saida && moduloSom.saida.name !== "auto_null"
                    valor: moduloSom.saida && !moduloSom.saida.muted ? Math.min(1, moduloSom.saida.volume / Vol.PulseAudio.NormalVolume) : 0
                    icone: "M4 9.5h3.5L12 5.5v13l-4.5-4H4z"
                    traco: "M15.5 9a4 4 0 0 1 0 6M18 6.5a7.5 7.5 0 0 1 0 11"
                    onMudou: (v) => {
                        if (!moduloSom.saida) return
                        moduloSom.saida.muted = v <= 0.001
                        moduloSom.saida.volume = Math.round(v * Vol.PulseAudio.NormalVolume)
                    }
                }
            }
            // Mídia tocando agora (MPRIS)
            Modulo {
                id: moduloMidia
                x: 0; y: moduloSom.y + moduloSom.height + 10; width: parent.width; height: 76
                readonly property var p: central.player
                Rectangle {
                    id: capa
                    x: 12; y: 12; width: 52; height: 52; radius: 12
                    color: central.desl
                    clip: true
                    Image {
                        anchors.fill: parent
                        source: moduloMidia.p ? moduloMidia.p.artUrl : ""
                        fillMode: Image.PreserveAspectCrop
                        sourceSize: Qt.size(104, 104)
                        layer.enabled: true
                        layer.effect: MultiEffect { maskEnabled: true; maskSource: mascaraCapa }
                    }
                    Rectangle { id: mascaraCapa; anchors.fill: parent; radius: 12; visible: false; layer.enabled: true }
                }
                Column {
                    x: 76; anchors.verticalCenter: parent.verticalCenter
                    width: parent.width - 76 - 92
                    spacing: 1
                    Text { width: parent.width; elide: Text.ElideRight; color: central.tx; font.family: "Inter"; font.pixelSize: 13; font.weight: 600
                           text: moduloMidia.p ? (moduloMidia.p.track || moduloMidia.p.identity) : "Nada tocando" }
                    Text { width: parent.width; elide: Text.ElideRight; color: central.tx2; font.family: "Inter"; font.pixelSize: 12
                           text: moduloMidia.p ? (moduloMidia.p.artist || moduloMidia.p.identity) : "Músicas e vídeos" }
                    Item { width: 1; height: 7 }
                    Rectangle {
                        width: parent.width; height: 3; radius: 2; color: central.trilho
                        Rectangle {
                            height: 3; radius: 2; color: central.tx
                            width: moduloMidia.p && moduloMidia.p.length > 0 ? parent.width * Math.min(1, moduloMidia.p.position / moduloMidia.p.length) : 0
                        }
                    }
                }
                Row {
                    anchors.right: parent.right; anchors.rightMargin: 14; anchors.verticalCenter: parent.verticalCenter
                    spacing: 6
                    opacity: moduloMidia.p ? 1 : 0.6
                    Botao { lado: 18; caminho: "M11 12l8-6v12zM4 12l7-6v12z"; onClicado: if (moduloMidia.p) moduloMidia.p.Previous() }
                    Botao {
                        lado: 22
                        caminho: moduloMidia.p && moduloMidia.p.playbackStatus === Mpris.PlaybackStatus.Playing
                                 ? "M6.5 5h4v14h-4zM13.5 5h4v14h-4z" : "M7 4.5l13 7.5-13 7.5z"
                        onClicado: if (moduloMidia.p) moduloMidia.p.PlayPause()
                    }
                    Botao { lado: 18; caminho: "M13 12l-8-6v12zM20 12l-7-6v12z"; onClicado: if (moduloMidia.p) moduloMidia.p.Next() }
                }
                Timer { running: central.visible && !!moduloMidia.p; interval: 1000; repeat: true; onTriggered: moduloMidia.p.updatePosition() }
            }
            // Atalhos: tema escuro, luz noturna, captura, bateria
            Row {
                y: moduloMidia.y + moduloMidia.height + 10
                spacing: 10
                Atalho {
                    ligado: central.esc
                    rotulo: "Tema escuro"
                    traco: "M12 3.5a8.5 8.5 0 1 0 0 17a8.5 8.5 0 1 0 0-17z"
                    icone: "M12 3.5a8.5 8.5 0 0 1 0 17z"
                    onClicado: Plasmoid.alternarTema()
                }
                Atalho {
                    ligado: luzNoturna.enabled
                    disponivel: luzNoturna.available
                    rotulo: "Luz noturna"
                    traco: "M12 8a4 4 0 1 0 0 8a4 4 0 1 0 0-8zM12 3v2M12 19v2M3 12h2M19 12h2M5.6 5.6l1.4 1.4M17 17l1.4 1.4M5.6 18.4L7 17M17 7l1.4-1.4"
                    onClicado: Plasmoid.luzNoturna(!luzNoturna.enabled)
                }
                Atalho {
                    rotulo: "Captura"
                    traco: "M4 8V5.5A1.5 1.5 0 0 1 5.5 4H8M16 4h2.5A1.5 1.5 0 0 1 20 5.5V8M20 16v2.5a1.5 1.5 0 0 1-1.5 1.5H16M8 20H5.5A1.5 1.5 0 0 1 4 18.5V16"
                    icone: "M12 9a3 3 0 1 0 0 6a3 3 0 1 0 0-6z"
                    onClicado: { central.close(); central.executar("athena-captura") }
                }
                Atalho {
                    rotulo: central.temBateria ? central.pct + "%" : "Na tomada"
                    traco: central.temBateria ? "M5.5 7h11a3 3 0 0 1 3 3v4a3 3 0 0 1-3 3h-11a3 3 0 0 1-3-3v-4a3 3 0 0 1 3-3zM21.3 10.5v3" : "M9 3v5M15 3v5M7 8h10v3a5 5 0 0 1-10 0zM12 16v5"
                    icone: central.temBateria ? "M6 9h" + (11 * central.pct / 100).toFixed(1) + "a1.5 1.5 0 0 1 1.5 1.5v3a1.5 1.5 0 0 1-1.5 1.5H6a1.5 1.5 0 0 1-1.5-1.5v-3A1.5 1.5 0 0 1 6 9z" : ""
                    onClicado: { central.executar("athena-configuracoes --pagina energia"); central.close() }
                }
            }
            }
        }

        // ── lista de redes Wi-Fi ──
        // com a lista na tela, procura de novo a cada 10 s (antes procurava uma vez só: rede que demorava a responder não aparecia)
        Binding { target: Plasmoid.senhaRede; property: "lista"; value: central.visible && central.pagina === "wifi" }
        Timer {
            id: procura
            property bool agora: true          // a primeira busca leva alguns segundos: até lá não diz que não achou nada
            property int vezes: 0
            interval: 10000; repeat: true; triggeredOnStart: true
            running: central.visible && central.pagina === "wifi" && conexoes.wirelessEnabled
            onRunningChanged: { vezes = 0; agora = true }
            onTriggered: { agora = ++vezes < 3; nm.requestScan() }
        }
        // clicar no vazio do cartão recolhe a senha que estava aberta (o que já foi escrito espera ali, escondido)
        signal recolher()
        MouseArea { anchors.fill: parent; enabled: central.pagina === "wifi"; onClicked: caixa.recolher() }
        Column {
            id: listaWifi
            x: 12; y: 12; width: 324
            visible: central.pagina === "wifi"
            spacing: 4
            Item {
                width: parent.width; height: 32
                Botao { x: 2; anchors.verticalCenter: parent.verticalCenter; lado: 18; traco: "M15 5l-7 7 7 7"; onClicado: central.pagina = "" }
                Text { x: 28; anchors.verticalCenter: parent.verticalCenter; text: "Wi-Fi"; color: central.tx; font.family: "Inter"; font.pixelSize: 15; font.weight: 650 }
                Interruptor { anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter; ligado: conexoes.wirelessEnabled; onAlternar: nm.enableWireless(!conexoes.wirelessEnabled) }
            }
            // muitas redes por perto: a lista rola depois da oitava (antes passava do fim da tela)
            Flickable {
                id: rolagem
                width: parent.width; height: Math.min(colunaRedes.height, 8 * 38 + 7 * 4 + 19)
                visible: listaRedes.visiveis > 0
                contentHeight: colunaRedes.height
                clip: true
                boundsBehavior: Flickable.StopAtBounds
                Column {
                    id: colunaRedes
                    width: parent.width; spacing: 4
                    Repeater {
                        id: listaRedes
                        property int visiveis: 0       // o modelo traz também o cabo e as VPNs: aqui só o Wi-Fi
                        function contar() { let n = 0; for (let i = 0; i < count; ++i) if (itemAt(i) && itemAt(i).model.Type === PlasmaNM.Enums.Wireless) ++n; visiveis = n }
                        onItemAdded: Qt.callLater(contar)
                        onItemRemoved: Qt.callLater(contar)
                        onCountChanged: Qt.callLater(contar)
                        model: conexoes.wirelessEnabled ? redes : null
                        delegate: Rede {}
                    }
                }
                Rectangle {
                    visible: rolagem.contentHeight > rolagem.height + 1
                    x: rolagem.width - 3; width: 3; radius: 1.5
                    y: rolagem.contentY + rolagem.visibleArea.yPosition * rolagem.height; height: rolagem.visibleArea.heightRatio * rolagem.height
                    color: central.tx2; opacity: rolagem.moving ? 0.9 : 0.45
                }
            }
            Text {
                visible: listaRedes.visiveis === 0
                width: parent.width; height: 40; horizontalAlignment: Text.AlignHCenter; verticalAlignment: Text.AlignVCenter
                text: !conexoes.wirelessEnabled ? "Wi-Fi desligado" : nm.scanning || procura.agora ? "Procurando redes…" : "Nenhuma rede encontrada"; color: central.tx2; font.family: "Inter"; font.pixelSize: 12
            }
            Item {
                width: parent.width; height: 34
                Text {
                    x: 8; anchors.verticalCenter: parent.verticalCenter; text: "Configurações de rede…"; color: central.tx; font.family: "Inter"; font.pixelSize: 13
                    MouseArea { anchors.fill: parent; anchors.margins: -6; onClicked: { central.executar("athena-configuracoes --pagina wifi"); central.close() } }
                }
            }
        }
    }

    // ── peças ──
    component BotaoRedondo: Rectangle {
        id: br
        property string nome
        property string traco
        property bool forte: false
        signal clicado()
        readonly property color vermelho: central.esc ? "#FF6B5E" : "#D92D20"
        anchors.verticalCenter: parent.verticalCenter
        width: 34; height: 34; radius: 17
        color: forte ? Qt.rgba(217 / 255, 45 / 255, 32 / 255, maR.pressed ? .34 : maR.containsMouse ? .26 : .17) : maR.containsMouse ? Qt.darker(central.desl, 1.5) : central.desl
        Icone { anchors.centerIn: parent; width: 17; height: 17; traco: br.traco; espessura: 2; cor: br.forte ? br.vermelho : central.tx }
        Accessible.role: Accessible.Button; Accessible.name: nome
        MouseArea { id: maR; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: br.clicado() }
    }
    component Modulo: Rectangle {
        radius: 20
        color: central.mod
        border.width: 1
        border.color: central.modBorda
    }
    component Icone: Item {
        id: ic
        property string icone: ""      // preenchido
        property string traco: ""      // contorno
        property color cor: central.tx
        property real espessura: 1.8
        width: 16; height: 16
        Shape {
            width: 24; height: 24
            preferredRendererType: Shape.CurveRenderer
            transform: Scale { xScale: ic.width / 24; yScale: ic.height / 24 }
            ShapePath { fillColor: ic.icone ? ic.cor : "transparent"; strokeColor: "transparent"; PathSvg { path: ic.icone || "M0 0" } }
            ShapePath { fillColor: "transparent"; strokeColor: ic.traco ? ic.cor : "transparent"; strokeWidth: ic.espessura
                        capStyle: ShapePath.RoundCap; joinStyle: ShapePath.RoundJoin; PathSvg { path: ic.traco || "M0 0" } }
        }
    }
    component Conexao: Item {
        id: cx
        property bool ligado: false
        property bool disponivel: true
        property string titulo
        property string subtitulo
        property string icone: ""
        property string traco: ""
        property var simbolo: []       // ou um símbolo da barra (nomes das partes)
        signal alternar()
        signal detalhes()
        width: parent ? parent.width : 140
        height: 32
        opacity: disponivel ? 1 : 0.8
        Rectangle {
            id: bola
            width: 32; height: 32; radius: 16
            color: cx.ligado ? central.acento : central.desl
            Icone { anchors.centerIn: parent; visible: cx.simbolo.length === 0; icone: cx.icone; traco: cx.traco; espessura: 2; cor: cx.ligado ? "white" : central.tx }
            Simbolo { visible: cx.simbolo.length > 0; x: 7.5; y: 10; width: 17; height: 12; cor: cx.ligado ? "white" : central.tx; partes: cx.simbolo.map(n => [n, 1]) }
            MouseArea { anchors.fill: parent; onClicked: cx.alternar() }
        }
        Column {
            x: 42; anchors.verticalCenter: parent.verticalCenter
            width: cx.width - 42
            Text { width: parent.width; elide: Text.ElideRight; text: cx.titulo; color: central.tx; font.family: "Inter"; font.pixelSize: 13; font.weight: 600 }
            Text { width: parent.width; elide: Text.ElideRight; text: cx.subtitulo; color: central.tx2; font.family: "Inter"; font.pointSize: 11.5 * central.kPt; font.hintingPreference: Font.PreferNoHinting }
        }
        MouseArea { x: 42; width: cx.width - 42; height: cx.height; onClicked: cx.detalhes() }
    }
    component Atalho: Modulo {
        id: at
        property bool ligado: false
        property bool disponivel: true
        property string rotulo
        property string icone: ""
        property string traco: ""
        signal clicado()
        width: grade.col; height: 76
        opacity: disponivel ? 1 : 0.8
        Column {
            anchors.centerIn: parent
            spacing: 6
            Rectangle {
                anchors.horizontalCenter: parent.horizontalCenter
                width: 30; height: 30; radius: 15
                color: at.ligado ? central.acento : central.desl
                Icone { anchors.centerIn: parent; icone: at.icone; traco: at.traco; espessura: 1.7; cor: at.ligado ? "white" : central.tx }
            }
            Text { anchors.horizontalCenter: parent.horizontalCenter; text: at.rotulo; color: central.tx; font.family: "Inter"; font.pointSize: 10.2 * central.kPt; font.hintingPreference: Font.PreferNoHinting; font.weight: 500; font.letterSpacing: -.25 }
        }
        MouseArea { anchors.fill: parent; enabled: at.disponivel; onClicked: at.clicado() }
    }
    component Deslizador: Item {
        id: dz
        property real valor: 0
        property bool ativo: true
        property string icone: ""
        property string traco: ""
        property int circulo: 0
        signal mudou(real v)
        height: 28
        Rectangle {
            anchors.fill: parent; radius: 14; color: central.trilho; clip: true
            Rectangle {
                height: parent.height; radius: 14
                width: Math.max(28, parent.width * dz.valor)
                visible: dz.ativo
                color: central.enche
                layer.enabled: true
                layer.effect: MultiEffect { shadowEnabled: true; shadowColor: Qt.rgba(0, 0, 0, 0.12); shadowVerticalOffset: 1; blurMax: 6; shadowBlur: 1 }
            }
        }
        Icone {
            x: 8; y: 6
            icone: dz.icone || (dz.circulo ? "M12 8a4 4 0 1 0 0 8a4 4 0 1 0 0-8z" : "")
            traco: dz.traco
            cor: central.iconeDesl
        }
        MouseArea {
            anchors.fill: parent
            enabled: dz.ativo
            preventStealing: true
            function v(m) { return Math.max(0, Math.min(1, m.x / width)) }
            onPressed: (m) => dz.mudou(v(m))
            onPositionChanged: (m) => { if (pressed) dz.mudou(v(m)) }
            onWheel: (w) => dz.mudou(Math.max(0, Math.min(1, dz.valor + (w.angleDelta.y > 0 ? 0.05 : -0.05))))
        }
    }
    component Botao: Item {
        id: bt
        property int lado: 18
        property string caminho: ""
        property string traco: ""
        signal clicado()
        width: lado; height: lado
        Icone { anchors.fill: parent; icone: bt.caminho; traco: bt.traco; espessura: 2 }
        MouseArea { anchors.fill: parent; anchors.margins: -4; onClicked: bt.clicado() }
    }
    component Interruptor: Rectangle {
        id: it
        property bool ligado: false
        signal alternar()
        width: 38; height: 22; radius: 11
        color: ligado ? central.acento : central.desl
        Rectangle { x: it.ligado ? 18 : 2; y: 2; width: 18; height: 18; radius: 9; color: "white"
                    Behavior on x { NumberAnimation { duration: 150 } } }
        MouseArea { anchors.fill: parent; onClicked: it.alternar() }
    }
    component BotaoSenha: Rectangle { id: bt; property string texto; property bool azul: false; signal clicado(); width: Math.ceil(btT.implicitWidth) + 28; height: 28; radius: 7
        color: azul ? (btM.pressed ? "#1F57C8" : btM.containsMouse ? "#3B79F2" : "#2A6AE8") : central.esc ? Qt.rgba(1, 1, 1, btM.containsMouse ? 0.17 : 0.11) : Qt.rgba(1, 1, 1, btM.containsMouse ? 0.62 : 0.46)
        Accessible.role: Accessible.Button; Accessible.name: texto
        Text { id: btT; anchors.centerIn: parent; text: bt.texto; color: bt.azul ? "white" : central.tx; font.family: "Inter"; font.pixelSize: 13; font.weight: 500 }
        MouseArea { id: btM; anchors.fill: parent; hoverEnabled: true; onClicked: bt.clicado() } }
    component Rede: Item {
        id: rd
        required property var model
        required property int index
        readonly property bool conectada: model.ConnectionState === 2
        readonly property bool salva: !!model.Uuid
        readonly property bool protegida: model.SecurityType > 0
        // escola e trabalho (cada um com o seu usuário): uma janela à parte pergunta
        readonly property bool empresarial: protegida && ![PlasmaNM.Enums.StaticWep, PlasmaNM.Enums.WpaPsk, PlasmaNM.Enums.Wpa2Psk, PlasmaNM.Enums.SAE].includes(model.SecurityType)
        property bool pedindoSenha: false
        // o roteador recusou a senha (ou ela falta): o sistema pergunta aqui mesmo, na rede
        readonly property bool recusada: visible && !!Plasmoid.senhaRede && Plasmoid.senhaRede.nome !== "" && Plasmoid.senhaRede.nome === (model.Ssid || model.Name)
        readonly property bool aberta: pedindoSenha || recusada
        Connections { target: caixa; function onRecolher() { if (rd.pedindoSenha) { rd.pedindoSenha = false; senha.ver = false; caixa.forceActiveFocus() } else if (rd.recusada && !senha.text) senha.fechar() } }
        onRecusadaChanged: if (recusada) { pedindoSenha = false; senha.text = ""; senha.forceActiveFocus(); Qt.callLater(() => rolagem.contentY = Math.max(0, Math.min(rd.y, rolagem.contentHeight - rolagem.height))) }
        visible: model.Type === PlasmaNM.Enums.Wireless
        width: 324
        height: aberta ? form.y + form.height + 12 : 38
        Rectangle { anchors.fill: parent; radius: rd.aberta ? 12 : 10; color: rd.aberta ? (central.esc ? Qt.rgba(1, 1, 1, 0.08) : Qt.rgba(0, 0, 0, 0.07)) : rd.conectada && !central.esc ? Qt.rgba(1, 1, 1, area.containsMouse ? .5 : .38) : area.containsMouse ? central.desl : "transparent" }       // (clarear em vez de escurecer: "Conectada" precisa se ler)
        Simbolo {
            readonly property int barras: (rd.model.Signal || 0) <= 25 ? 1 : (rd.model.Signal || 0) <= 60 ? 2 : 3
            x: 10; y: 13; width: 17; height: 12
            cor: central.tx
            partes: [1, 2, 3].map(i => ["wifi" + i, i <= barras ? 1 : 0.3])
        }
        Text {
            x: 36; y: 10; width: 210; elide: Text.ElideRight
            text: rd.model.Name || rd.model.Ssid || ""
            color: central.tx; font.family: "Inter"; font.pixelSize: 13; font.weight: rd.conectada || rd.aberta ? 600 : 500
        }
        Text {
            anchors.right: parent.right; anchors.rightMargin: 10; y: 11
            text: rd.conectada ? "Conectada" : (rd.model.ConnectionState === 1 && !rd.recusada ? "Conectando…" : "")
            color: central.tx2; font.family: "Inter"; font.pointSize: 11.5 * central.kPt; font.hintingPreference: Font.PreferNoHinting
        }
        Traco { visible: rd.protegida && !rd.conectada && (rd.model.ConnectionState !== 1 || rd.recusada); x: parent.width - 26; y: 11; nome: "cadeado"; tamanho: 16; cor: central.tx2 }
        MouseArea {
            id: area
            width: parent.width; height: 38; hoverEnabled: true
            onClicked: {
                if (rd.recusada) senha.forceActiveFocus()
                else if (rd.conectada) nm.deactivateConnection(rd.model.ConnectionPath, rd.model.DevicePath)
                else if (rd.salva) nm.activateConnection(rd.model.ConnectionPath, rd.model.DevicePath, rd.model.SpecificPath)
                else if (rd.empresarial) { Plasmoid.senhaRede.trabalho(rd.model.DevicePath, rd.model.SpecificPath, rd.model.Ssid || rd.model.Name); central.close() }
                else if (rd.protegida) { rd.pedindoSenha = true; senha.forceActiveFocus() }
                else nm.addAndActivateConnection(rd.model.DevicePath, rd.model.SpecificPath)
            }
        }
        // a senha: recado em vermelho quando o roteador não aceitou, campo com o olho, Cancelar e Conectar
        Column {
            id: form
            readonly property color vermelho: central.esc ? "#FF7A6E" : "#B81E15"
            readonly property string recado: senha.curta ? "São pelo menos " + form.minimo + " letras ou números." : rd.recusada ? (Plasmoid.senhaRede.errada ? "Senha errada. Confira e tente de novo." : "Falta a senha desta rede.") : ""
            readonly property int minimo: rd.model.SecurityType === PlasmaNM.Enums.StaticWep ? 5 : 8
            visible: rd.aberta
            x: 37; y: 36; width: parent.width - 49; spacing: 9
            Teclas.KeyState { id: capsLock; key: Qt.Key_CapsLock }
            Text { visible: capsLock.locked && !senha.ver && form.recado === ""; width: parent.width; text: "O Caps Lock está ligado"; color: central.tx2; font.family: "Inter"; font.pointSize: 12.5 * central.kPt; font.weight: 500 }
            // sobre o vidro com um papel de parede escuro o vermelho sumia (2,2 para 1): a frase vai na cor do texto, com o sinal vermelho do lado
            Row { visible: form.recado !== ""; width: parent.width; spacing: 7
                Rectangle { y: 1; width: 16; height: 16; radius: 8; color: central.esc ? "#E5483B" : "#C2281D"; Text { anchors.centerIn: parent; text: "!"; color: "white"; font.family: "Inter"; font.pixelSize: 11; font.weight: 800 } }
                Text { width: parent.width - 23; wrapMode: Text.WordWrap; text: form.recado; color: central.tx; font.family: "Inter"; font.pointSize: 12.5 * central.kPt; font.weight: 600; Accessible.role: Accessible.AlertMessage; Accessible.name: text } }
            Rectangle {
                width: parent.width; height: 30; radius: 8
                color: central.esc ? Qt.rgba(0, 0, 0, 0.28) : "#FFFFFF"
                Rectangle { anchors { fill: parent; margins: -2 } radius: 10; color: "transparent"; border { width: 2; color: form.recado !== "" ? form.vermelho : central.acento } }
                TextInput { activeFocusOnTab: true
                    id: senha
                    property bool curta: false
                    property bool ver: false
                    anchors { left: parent.left; leftMargin: 11; right: olho.left; rightMargin: 8; verticalCenter: parent.verticalCenter }
                    clip: true
                    echoMode: ver ? TextInput.Normal : TextInput.Password; passwordCharacter: "•"
                    inputMethodHints: Qt.ImhHiddenText | Qt.ImhSensitiveData | Qt.ImhNoPredictiveText | Qt.ImhNoAutoUppercase
                    color: central.tx; font.family: "Inter"; font.pixelSize: 13; selectionColor: central.acento; selectedTextColor: "white"
                    Accessible.name: "Senha de " + (rd.model.Name || "")
                    Text { visible: !senha.text; text: rd.recusada && Plasmoid.senhaRede.errada ? "Digite a senha de novo" : "Senha"; color: central.tx2; font: senha.font }
                    function fechar() { const r = rd.recusada; text = ""; curta = false; ver = false; rd.pedindoSenha = false; caixa.forceActiveFocus(); if (r) Plasmoid.senhaRede.cancelar() }    // (sem devolver o foco, o Esc seguinte não fechava a Central)
                    function conectar() {
                        if (text.length < form.minimo) { curta = true; return }
                        const t = text, r = rd.recusada; text = ""; curta = false; ver = false; rd.pedindoSenha = false; caixa.forceActiveFocus()
                        if (r) Plasmoid.senhaRede.responder(t); else Plasmoid.senhaRede.entrar(rd.model.DevicePath, rd.model.SpecificPath, rd.model.Ssid || rd.model.Name, t, rd.model.SecurityType === PlasmaNM.Enums.StaticWep)
                    }
                    onTextEdited: curta = false
                    Keys.onReturnPressed: conectar()
                    Keys.onEnterPressed: conectar()
                    Keys.onEscapePressed: fechar()
                }
                Traco { id: olho; anchors { right: parent.right; rightMargin: 9; verticalCenter: parent.verticalCenter } nome: senha.ver ? "olhonao" : "olho"; tamanho: 18; cor: central.tx2
                        MouseArea { anchors { fill: parent; margins: -5 } onClicked: { senha.ver = !senha.ver; senha.forceActiveFocus() } } }
            }
            Row {
                anchors.right: parent.right; spacing: 8; topPadding: 1
                BotaoSenha { texto: "Cancelar"; onClicado: senha.fechar() }
                BotaoSenha { texto: "Conectar"; azul: true; onClicado: senha.conectar() }
            }
        }
    }
}
