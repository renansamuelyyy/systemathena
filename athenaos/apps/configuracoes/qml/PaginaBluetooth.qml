import QtQuick
import org.kde.bluezqt as BluezQt

// Bluetooth (desenho "Bloco 4"): o nome deste computador, os aparelhos de casa (som, conectar sozinho, mandar arquivo),
// os que estão por perto e receber arquivos
Column {
    id: pag
    width: parent ? parent.width : 0
    property var info: null

    readonly property var gerente: BluezQt.Manager
    readonly property var adaptador: gerente.usableAdapter ? gerente.usableAdapter : (gerente.adapters.length ? gerente.adapters[0] : null)
    readonly property bool temBt: gerente.operational && gerente.adapters.length > 0
    readonly property bool ligado: !!adaptador && adaptador.powered && !gerente.bluetoothBlocked
    property var recados: ({})           // endereço → o que não deu certo
    property string ocupado: ""          // endereço do aparelho com pedido em andamento
    property string aberto: ""

    BluezQt.DevicesModel { id: aparelhos }

    // enquanto a página está aberta: procura aparelhos e fica visível para eles. Se o app fechar de repente, o próprio
    // Bluetooth volta a ficar invisível em 3 minutos
    onLigadoChanged: procurar()
    onVisibleChanged: procurar()
    Component.onCompleted: { procurar(); SemFio.verSom() }
    Component.onDestruction: { if (adaptador) { adaptador.discoverable = false; if (adaptador.discovering) adaptador.stopDiscovery() } }
    Timer { interval: 120000; repeat: true; running: pag.ligado && pag.visible; onTriggered: { pag.adaptador.discoverable = false; pag.adaptador.discoverable = true } }
    Timer { interval: 4000; repeat: true; running: pag.ligado && pag.visible; onTriggered: { SemFio.verSom(); pag.conferir() } }
    // a placa que acabou de voltar às vezes recusa o primeiro pedido. A busca só recomeça depois de 12 segundos parada: enquanto um aparelho
    // pareia, é o próprio Bluetooth que a interrompe, e insistir atrapalharia
    property int parada: 0
    function conferir() {
        if (!adaptador.discoverable) { adaptador.pairable = true; adaptador.discoverable = true }
        parada = adaptador.discovering || ocupado !== "" ? 0 : parada + 1
        if (parada >= 3) { parada = 0; adaptador.startDiscovery() }
    }
    function procurar() {
        if (!adaptador) return
        const sim = visible && ligado
        if (sim) { adaptador.pairable = true; adaptador.discoverable = true }
        if (sim && !adaptador.discovering) adaptador.startDiscovery()
        else if (!sim && adaptador.discovering) adaptador.stopDiscovery()
    }
    function recado(e, t) { const n = Object.assign({}, recados); if (t) n[e] = t; else delete n[e]; recados = n }
    function acompanhar(chamada, e, falhou) {
        if (!chamada) return
        recado(e, ""); ocupado = e
        chamada.finished.connect(() => { pag.ocupado = ""; if (chamada.error) pag.recado(e, falhou(String(chamada.errorText || ""))) })
    }
    function conectar(d) { acompanhar(d.connectToDevice(), d.address, (t) => /profile-unavailable|NotAvailable|protocol/i.test(t) ? "Esse aparelho não tem nada para conectar" : "Fora de alcance ou desligado") }
    Connections { target: SemFio; function onMandou(e, erro) { pag.recado(e, erro || "Arquivo mandado") } }

    function daqui(m) { return !adaptador || !m.AdapterAddress || m.AdapterAddress === adaptador.address }        // (com duas placas, a lista é a da que está em uso)

    // números do BluezQt::Device::Type: 0 telefone, 2 computador, 4 headset, 5 fone, 6 áudio, 7 teclado, 8 mouse, 9 controle
    function iconeDe(t) { return t === 0 ? "celular" : t === 2 ? "computador" : t === 7 ? "teclado" : t === 8 ? "mouse" : t === 9 ? "controle" : t === 4 || t === 5 ? "fone" : t === 6 ? "som" : "bt" }

    Item { visible: !pag.temBt; width: 1; height: 22 }
    Aviso {
        visible: !pag.temBt
        icone: "lat-bt"; cor: "#0A84FF"
        titulo: "Nenhum Bluetooth encontrado"
        texto: "Este computador não tem Bluetooth, ou ele está desligado por um botão do próprio aparelho."
    }

    Titulo { visible: pag.temBt; text: "Este computador" }
    Cartao {
        visible: pag.temBt
        Linha {
            titulo: "Bluetooth"; icone: "lat-bt"; corIcone: pag.ligado ? "#0A84FF" : "#8E8E93"; tamIcone: 34; ultima: !pag.ligado
            sub: pag.ligado ? "Visível como “" + (pag.adaptador ? pag.adaptador.name : "") + "” enquanto esta página estiver aberta" : "Desligado"
            Chave { ligada: pag.ligado
                onAlternada: (l) => { if (l && pag.gerente.bluetoothBlocked) pag.gerente.bluetoothBlocked = false; if (pag.adaptador) pag.adaptador.powered = l } }
        }
        LinhaCampo {
            id: nome
            visible: pag.ligado; ultima: true; recuo: 45; larguraCampo: 220
            titulo: "Nome para os outros aparelhos"
            text: pag.adaptador ? pag.adaptador.name : ""
            onPronto: { const n = text.trim(); if (!pag.adaptador) return; if (n && n !== pag.adaptador.name) pag.adaptador.name = n; else text = pag.adaptador.name }
            campo.entrada.maximumLength: 60
        }
    }

    // ─── aparelhos já pareados
    Titulo { visible: pag.ligado; text: "Seus aparelhos" }
    Cartao {
        visible: pag.ligado
        Linha { visible: meus.visiveis === 0; titulo: "Nenhum ainda. Pareie um dos que estão por perto"; ultima: true }
        Repeater {
            id: meus
            model: aparelhos
            property int visiveis: 0
            property int ultimo: -1
            function contar() { let n = 0, u = -1; for (let i = 0; i < count; ++i) if (itemAt(i) && itemAt(i).visible) { ++n; u = i } visiveis = n; ultimo = u }
            onItemRemoved: Qt.callLater(contar)
            delegate: Column {
                id: d
                required property var model
                required property int index
                readonly property var ap: model.Device
                readonly property string e: model.Address
                readonly property bool emAndamento: pag.ocupado === e
                readonly property bool abre: pag.aberto === e
                readonly property bool mandaArquivo: SemFio.recebe() && (model.Type === 0 || model.Type === 2)
                width: parent ? parent.width : 0
                visible: model.Paired && pag.daqui(model)
                onVisibleChanged: Qt.callLater(meus.contar)
                Component.onCompleted: Qt.callLater(meus.contar)
                Linha {
                    titulo: d.model.Name; tamIcone: 34; espaco: 10
                    icone: pag.iconeDe(d.model.Type); corIcone: d.model.Connected ? "#0A84FF" : "#8E8E93"
                    sub: SemFio.enviando[d.e] || (d.emAndamento ? (d.model.Connected ? "Desconectando" : "Conectando") : pag.recados[d.e] ? pag.recados[d.e]
                         : d.model.Connected ? "Conectado" + (d.ap.battery ? ", bateria em " + d.ap.battery.percentage + "%" : "") : "Não conectado")
                    ultima: d.index === meus.ultimo && !d.abre
                    clicavel: !d.model.Connected; onClicado: pag.aberto = d.abre ? "" : d.e
                    Acao { visible: d.model.Connected; texto: d.abre ? "Fechar" : "Ajustar"; secundario: true; anchors.verticalCenter: parent.verticalCenter; onClicado: pag.aberto = d.abre ? "" : d.e }
                    Acao { texto: d.model.Connected ? "Desconectar" : "Conectar"; secundario: true; ativo: !d.emAndamento; anchors.verticalCenter: parent.verticalCenter
                        onClicado: d.model.Connected ? pag.acompanhar(d.ap.disconnectFromDevice(), d.e, () => "Não deu para desconectar") : pag.conectar(d.ap) }
                    Simbolo { visible: !d.model.Connected; nome: "chevron"; rotation: d.abre ? 90 : 0; tamanho: 15; cor: Tema.tx3; anchors.verticalCenter: parent.verticalCenter; Behavior on rotation { NumberAnimation { duration: Tema.duracao } } }
                }
                Column {
                    visible: d.abre; width: parent.width
                    Linha { recuo: 45; titulo: "Conectar sozinho quando estiver perto"; Chave { ligada: !!d.model.Trusted; onAlternada: (l) => d.ap.trusted = l } }
                    Linha { visible: d.mandaArquivo && pag.modo === 0; recuo: 45; titulo: "Receber arquivos dele sem perguntar"; Chave { ligada: d.abre && SemFio.recebeSempre(d.e); onAlternada: (l) => SemFio.definirRecebeSempre(d.e, l) } }
                    Linha { visible: d.model.Connected && SemFio.som[d.e] !== undefined; recuo: 45; titulo: "Som"; sub: "Na chamada o microfone funciona, mas a música perde qualidade"
                        Segmentos { opcoes: ["Música", "Chamada com microfone"]; atual: SemFio.som[d.e] ? 1 : 0; onEscolhido: (i) => SemFio.definirSom(d.e, i === 1) } }
                    Linha { recuo: 45; ultima: d.index === meus.ultimo
                        esquerda: [
                            Botao { visible: d.mandaArquivo; texto: "Mandar arquivos…"; ativo: !SemFio.enviando[d.e]; onClicado: { pag.recado(d.e, ""); AbrirSalvar.abrir({ titulo: "Mandar para " + d.model.Name, botao: "Mandar", varios: true, em: "fotos" }, (l) => SemFio.mandar(d.e, l)) } },
                            Botao { texto: "Esquecer este aparelho"; perigo: true
                                onClicado: Tema.abrirFolha("FolhaConfirmar.qml", { titulo: "Esquecer “" + d.model.Name + "”?", texto: "Para usar de novo, vai precisar parear outra vez", botao: "Esquecer", perigo: true, sim: () => { pag.aberto = ""; SemFio.definirRecebeSempre(d.e, false); pag.adaptador.removeDevice(d.ap) } }) }
                        ] }
                }
            }
        }
    }

    // ─── aparelhos por perto (ainda não pareados)
    Cabeca { visible: pag.ligado; texto: "Por perto"; acima: 22
        Text { visible: !!pag.adaptador && pag.adaptador.discovering; text: "Procurando"; font { family: Tema.fonte; pixelSize: 13 } color: Tema.tx2 } }
    Cartao {
        visible: pag.ligado
        Linha { visible: perto.visiveis === 0; titulo: "Nenhum aparelho novo"; sub: "Deixe o aparelho em modo de pareamento. No fone, é segurar o botão até a luz piscar"; ultima: true }
        Repeater {
            id: perto
            model: aparelhos
            property int visiveis: 0
            property int ultimo: -1
            function contar() { let n = 0, u = -1; for (let i = 0; i < count; ++i) if (itemAt(i) && itemAt(i).visible) { ++n; u = i } visiveis = n; ultimo = u }
            onItemRemoved: Qt.callLater(contar)
            delegate: Linha {
                id: p
                required property var model
                required property int index
                readonly property string e: model.Address
                readonly property bool emAndamento: pag.ocupado === e
                // sem nome é quase sempre aparelho que não dá para usar (sensores, fones de outra pessoa…)
                visible: !model.Paired && pag.daqui(model) && model.Name !== "" && model.Name !== model.Address.replace(/:/g, "-")
                onVisibleChanged: Qt.callLater(perto.contar)
                Component.onCompleted: Qt.callLater(perto.contar)
                titulo: model.Name; tamIcone: 28; icone: pag.iconeDe(model.Type); corIcone: "#8E8E93"; ultima: index === perto.ultimo; espaco: 12
                sub: emAndamento ? "Pareando. Confirme no aparelho se ele pedir" : pag.recados[e] || ""
                Sinal { visible: p.model.Rssi !== 0 && p.model.Rssi > -127; forca: Math.max(0, Math.min(100, (p.model.Rssi + 100) * 2)); anchors.verticalCenter: parent.verticalCenter }
                Acao { texto: "Parear"; ativo: !p.emAndamento; anchors.verticalCenter: parent.verticalCenter
                    onClicado: {
                        const dev = p.model.Device, c = dev.pair()
                        pag.acompanhar(c, p.e, (t) => /Auth/i.test(t) ? "O código não foi confirmado" : "Não deu para parear. Deixe o aparelho em modo de pareamento")
                        if (c) c.finished.connect(() => { if (!c.error) { dev.trusted = true; pag.conectar(dev) } })
                    } }
            }
        }
    }

    // ─── receber arquivos
    property int modo: SemFio.modoReceber()
    property url pasta: SemFio.pasta()
    Titulo { visible: pag.ligado && SemFio.recebe(); text: "Receber arquivos" }
    Cartao {
        visible: pag.ligado && SemFio.recebe()
        Linha { titulo: "Aceitar arquivos"; ultima: pag.modo === 2
            Escolha { opcoes: ["Perguntar antes", "Dos meus aparelhos, sem perguntar", "Nunca"]; atual: pag.modo; onEscolhido: (i) => { SemFio.definirModoReceber(i); pag.modo = i } } }
        Linha { visible: pag.modo !== 2; titulo: "Guardar em"; ultima: true
            Escolha { opcoes: ["Downloads", "Outra pasta…"]; texto: decodeURIComponent(String(pag.pasta).replace(/\/$/, "").split("/").pop()) || "Downloads"; atual: texto === "Downloads" ? 0 : -1
                onEscolhido: (i) => { if (i === 0) { SemFio.definirPasta(""); pag.pasta = SemFio.pasta() } else AbrirSalvar.abrir({ titulo: "Guardar os arquivos recebidos em", pasta: true, botao: "Usar esta pasta", em: String(pag.pasta) }, (l) => { SemFio.definirPasta(l[0]); pag.pasta = SemFio.pasta() }) } } }
    }
}
