import QtQuick
import org.kde.bluezqt as BluezQt

// Bluetooth: ligar/desligar, meus aparelhos (conectar, desconectar, esquecer) e aparelhos por perto
// (procura enquanto a página está aberta; parear pede o código na janela do KDE quando o aparelho exige).
Column {
    id: pag
    width: parent ? parent.width : 0
    property var info: null

    readonly property var gerente: BluezQt.Manager
    readonly property var adaptador: gerente.usableAdapter ? gerente.usableAdapter : (gerente.adapters.length ? gerente.adapters[0] : null)
    readonly property bool temBt: gerente.operational && gerente.adapters.length > 0
    readonly property bool ligado: !!adaptador && adaptador.powered && !gerente.bluetoothBlocked
    property string erro: ""
    property string ocupado: ""          // endereço do aparelho com pedido em andamento

    BluezQt.DevicesModel { id: aparelhos }

    // procura aparelhos novos enquanto a página está aberta e o Bluetooth ligado
    onLigadoChanged: procurar()
    onVisibleChanged: procurar()
    Component.onDestruction: if (adaptador && adaptador.discovering) adaptador.stopDiscovery()
    function procurar() {
        if (!adaptador) return
        if (visible && ligado && !adaptador.discovering) adaptador.startDiscovery()
        else if ((!visible || !ligado) && adaptador.discovering) adaptador.stopDiscovery()
    }

    function acompanhar(chamada, endereco, falhou) {
        if (!chamada) return
        pag.ocupado = endereco
        chamada.finished.connect(() => {
            pag.ocupado = ""
            if (chamada.error) pag.erro = falhou + (chamada.errorText ? " (" + chamada.errorText + ")" : "")
        })
    }

    function iconeDe(tipo) {
        // BluezQt::Device::Type
        // números do BluezQt::Device::Type: 0 telefone, 2 computador, 4 headset, 5 fone, 6 áudio, 7 teclado, 8 mouse
        switch (tipo) {
        case 0: return "celular"
        case 2: return "computador"
        case 7: return "teclado"
        case 8: return "mouse"
        case 4: case 5: case 6: return "fone"
        default: return "bt"
        }
    }

    Item { width: 1; height: 22 }

    Aviso {
        visible: !pag.temBt
        icone: "lat-bt"; cor: "#0A84FF"
        titulo: "Nenhum Bluetooth encontrado"
        texto: "Este computador não tem Bluetooth, ou ele está desligado por um botão do próprio aparelho."
    }

    Cartao {
        visible: pag.temBt
        Linha {
            titulo: "Bluetooth"
            icone: "lat-bt"; corIcone: "#0A84FF"
            sub: pag.ligado ? "Visível como “" + (pag.adaptador ? pag.adaptador.name : "") + "” enquanto esta página estiver aberta" : "Desligado"
            ultima: true
            Chave {
                ligada: pag.ligado
                onAlternada: (l) => {
                    pag.erro = ""
                    if (l && pag.gerente.bluetoothBlocked) pag.gerente.bluetoothBlocked = false
                    if (pag.adaptador) pag.adaptador.powered = l
                }
            }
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

    // ─── aparelhos já pareados
    Titulo { visible: pag.ligado; text: "Meus aparelhos" }
    Cartao {
        visible: pag.ligado
        Linha { visible: meus.visiveis === 0; titulo: "Nenhum aparelho pareado ainda"; ultima: true }
        Repeater {
            id: meus
            model: aparelhos
            property int visiveis: 0
            function contar() { let n = 0; for (let i = 0; i < count; ++i) if (itemAt(i) && itemAt(i).visible) ++n; visiveis = n }
            delegate: Linha {
                id: d
                required property var model
                required property int index
                visible: model.Paired
                onVisibleChanged: Qt.callLater(meus.contar)
                Component.onCompleted: Qt.callLater(meus.contar)
                readonly property bool emAndamento: pag.ocupado === model.Address
                titulo: model.Name
                sub: emAndamento ? "Aguarde…" : (model.Connected ? "Conectado" + (model.Device.battery ? " · bateria " + model.Device.battery.percentage + "%" : "") : "Não conectado")
                icone: pag.iconeDe(model.Type); corIcone: model.Connected ? "#0A84FF" : "#8E8E93"
                Botao { texto: "Esquecer"; onClicado: { pag.erro = ""; d.model.Adapter.removeDevice(d.model.Device) } }
                Acao {
                    texto: d.model.Connected ? "Desconectar" : "Conectar"
                    secundario: d.model.Connected
                    ativo: !d.emAndamento
                    onClicado: {
                        pag.erro = ""
                        if (d.model.Connected) pag.acompanhar(d.model.Device.disconnectFromDevice(), d.model.Address, "Não foi possível desconectar.")
                        else pag.acompanhar(d.model.Device.connectToDevice(), d.model.Address, "Não foi possível conectar. Veja se o aparelho está ligado e por perto.")
                    }
                }
            }
        }
    }

    // ─── aparelhos por perto (ainda não pareados)
    Titulo {
        visible: pag.ligado
        text: pag.adaptador && pag.adaptador.discovering ? "Aparelhos por perto · procurando…" : "Aparelhos por perto"
    }
    Cartao {
        visible: pag.ligado
        Linha { visible: perto.visiveis === 0; titulo: "Procurando… deixe o aparelho em modo de pareamento"; ultima: true }
        Repeater {
            id: perto
            model: aparelhos
            property int visiveis: 0
            function contar() { let n = 0; for (let i = 0; i < count; ++i) if (itemAt(i) && itemAt(i).visible) ++n; visiveis = n }
            delegate: Linha {
                id: p
                required property var model
                required property int index
                // sem nome é quase sempre aparelho que não dá para usar (sensores, fones de outra pessoa…)
                visible: !model.Paired && model.Name !== "" && model.Name !== model.Address.replace(/:/g, "-")
                onVisibleChanged: Qt.callLater(perto.contar)
                Component.onCompleted: Qt.callLater(perto.contar)
                readonly property bool emAndamento: pag.ocupado === model.Address
                titulo: model.Name
                sub: emAndamento ? "Pareando… confirme no aparelho se pedir" : ""
                icone: pag.iconeDe(model.Type); corIcone: "#8E8E93"
                Sinal { visible: p.model.Rssi !== 0 && p.model.Rssi > -127; forca: Math.max(0, Math.min(100, (p.model.Rssi + 100) * 2)); anchors.verticalCenter: parent.verticalCenter }
                Item { width: 4; height: 1 }
                Acao {
                    texto: "Parear"
                    ativo: !p.emAndamento
                    onClicado: {
                        pag.erro = ""
                        const dev = p.model.Device
                        const c = dev.pair()
                        pag.acompanhar(c, p.model.Address, "Não foi possível parear.")
                        if (c) c.finished.connect(() => { if (!c.error) { dev.trusted = true; dev.connectToDevice() } })
                    }
                }
            }
        }
    }

    Item { width: 1; height: 14 }
    Botao { texto: "Configurações avançadas de Bluetooth…"; onClicado: Ajustes.abrirKcm("kcm_bluetooth") }
    Item { width: 1; height: 22 }
}
