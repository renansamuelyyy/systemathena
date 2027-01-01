import QtQuick
import org.athena.vidro
import QtQuick.Layouts
import QtQuick.Shapes
import org.kde.plasma.plasmoid
import org.kde.plasma.core as PlasmaCore
import org.kde.plasma.plasma5support as P5Support
import org.kde.plasma.private.appmenu as AppMenuPrivate
import org.kde.taskmanager as TaskManager
import org.kde.kirigami as Kirigami

// Barra do topo (desenho "Athena OS · Barra e doca": 30 px, vidro fino sobre o papel de parede, 17 px entre os itens
// da direita, Inter 13 px peso 500). O texto acompanha o papel de parede: branco sobre fundo escuro, como no macOS.
PlasmoidItem {
    id: raiz
    Plasmoid.backgroundHints: PlasmaCore.Types.NoBackground
    Plasmoid.constraintHints: Plasmoid.CanFillArea
    preferredRepresentation: fullRepresentation

    readonly property bool esc: Kirigami.Theme.textColor.hslLightness > 0.5
    // tamanhos fracionados do desenho (px): o Qt só aceita pixel inteiro, então vão em pontos, medindo a fonte de verdade
    FontMetrics { id: _fmPx; font.family: "Inter"; font.pixelSize: 100 }
    FontMetrics { id: _fmPt; font.family: "Inter"; font.pointSize: 75 }
    readonly property real kPt: _fmPt.height > 0 ? 0.75 * _fmPx.height / _fmPt.height : 0.75
    // no tema claro, papel de parede escuro atrás da barra: texto e ícones brancos
    readonly property bool claroNaBarra: esc || Plasmoid.topoEscuro
    readonly property color tx: esc ? "#F2F4F8" : (Plasmoid.topoEscuro ? "#FFFFFF" : "#1C1F26")

    TaskManager.TasksModel {
        id: tarefas
        filterByVirtualDesktop: true
        filterByActivity: true
        filterByScreen: false
        groupMode: TaskManager.TasksModel.GroupDisabled
    }
    // com uma janela do sistema aberta (abrir, salvar, senha), a barra continua com o nome do app que a pediu
    property string nomeAntes: "Athena"
    onNomeAppChanged: if (!Plasmoid.dialogoAberto) nomeAntes = nomeApp
    readonly property string nomeApp: {
        const i = tarefas.activeTask
        const n = i && i.valid ? tarefas.data(i, TaskManager.AbstractTasksModel.AppName) : ""
        if (!n && Plasmoid.dialogoAberto) return nomeAntes
        return n ? n : "Athena"
    }

    // documentos sem salvar, para a tela de desligar
    Loader { id: janelasAbertas; active: Plasmoid.vigiarJanelas; source: "Janelas.qml"; onLoaded: item.achadas.connect((l) => Plasmoid.semSalvar(JSON.stringify(l))) }
    Connections { target: Plasmoid; function onAtivarJanela(chave) { if (janelasAbertas.item) janelasAbertas.item.ativar(chave) } }

    AppMenuPrivate.AppMenuModel {
        id: menuApp
        containmentStatus: Plasmoid.containment.status
        screenGeometry: raiz.screenGeometry
        onRequestActivateIndex: (i) => Plasmoid.requestActivateIndex(i)
        Component.onCompleted: Plasmoid.model = menuApp
    }

    P5Support.DataSource { id: energia; engine: "powermanagement"; connectedSources: ["Battery", "AC Adapter"] }
    readonly property bool temBateria: energia.data["Battery"] ? energia.data["Battery"]["Has Battery"] === true : false
    readonly property int pct: energia.data["Battery"] ? (energia.data["Battery"]["Percent"] || 0) : 0

    readonly property bool naTomada: energia.data["AC Adapter"] ? energia.data["AC Adapter"]["Plugged in"] === true : false

    P5Support.DataSource { id: rodar; engine: "executable"; onNewData: (fonte) => disconnectSource(fonte) }

    property date agora: new Date()
    Timer {
        // acorda na virada exata do minuto (nada rodando à toa a cada segundo)
        id: relogio
        running: true; repeat: false; triggeredOnStart: true
        interval: 60000 - (new Date().getSeconds() * 1000 + new Date().getMilliseconds()) + 20
        onTriggered: { raiz.agora = new Date(); interval = 60000 - (raiz.agora.getSeconds() * 1000 + raiz.agora.getMilliseconds()) + 20; start() }
    }
    // "Seg. 14 de dez. 00:38"
    readonly property var dias: ["Dom.", "Seg.", "Ter.", "Qua.", "Qui.", "Sex.", "Sáb."]
    readonly property var meses: ["jan.", "fev.", "mar.", "abr.", "mai.", "jun.", "jul.", "ago.", "set.", "out.", "nov.", "dez."]
    readonly property var temp: Plasmoid.temperatura
    readonly property var remov: Plasmoid.removiveis
    readonly property var tecl: Plasmoid.teclado

    function semItem(q) { return Plasmoid.esconder.indexOf(q) >= 0 }      // escondido em Configurações › Doca e área de trabalho
    readonly property color acento: Plasmoid.acento   // cor de destaque (Configurações › Aparência)

    fullRepresentation: Item {
        id: cheio
        Layout.fillWidth: true
        Layout.fillHeight: true
        Layout.minimumWidth: 200

        // a faixa ocupa a janela inteira da barra, sem depender das margens do painel
        property point origem: Qt.point(0, 0)
        function medir() {
            origem = cheio.mapToItem(null, 0, 0)
            console.log("athena-barra: origem", origem.x, origem.y, "janela", larguraJanela, "nome", nome.implicitWidth, "direita", direita.x, direita.width)
        }
        onWidthChanged: Qt.callLater(medir)
        onHeightChanged: Qt.callLater(medir)
        Component.onCompleted: Qt.callLater(medir)
        Timer { interval: 400; running: true; onTriggered: cheio.medir() }
        readonly property real larguraJanela: cheio.Window.window ? cheio.Window.window.width : width

        // avisos (notificações do sistema): sempre ativos
        Loader {
            source: "Avisos.qml"
            onLoaded: item.esc = Qt.binding(() => raiz.esc)
            onStatusChanged: if (status === Loader.Error) console.log("athena-barra: Avisos não carregou")
        }

        // aviso das teclas (som, brilho, touchpad, câmera, print) e F8 / Meta+P (escolher tela): montados só na
        // primeira vez que são pedidos (antes ficavam na memória o tempo todo, escondidos); o primeiro pedido é repassado
        Loader {
            id: carregaIndicador
            active: false
            source: "Indicador.qml"
            property var primeiro: null
            onLoaded: { item.esc = Qt.binding(() => raiz.esc); if (primeiro) { primeiro(); primeiro = null } }
            onStatusChanged: if (status === Loader.Error) console.log("athena-barra: Indicador não carregou")
        }
        Loader {
            id: carregaTelas
            active: false
            source: "EscolherTela.qml"
            onLoaded: { item.esc = Qt.binding(() => raiz.esc); item.abrir() }
            onStatusChanged: if (status === Loader.Error) console.log("athena-barra: EscolherTela não carregou")
        }
        Connections {
            target: Plasmoid
            enabled: !carregaIndicador.active || !carregaTelas.active
            function onIndicadorNivel(icone, valor, maximo, texto) {
                if (carregaIndicador.active) return
                carregaIndicador.primeiro = () => carregaIndicador.item.nivel(icone, valor, maximo, texto)
                carregaIndicador.active = true
            }
            function onIndicadorTexto(icone, texto) {
                if (carregaIndicador.active) return
                carregaIndicador.primeiro = () => carregaIndicador.item.textoAviso(icone, texto)
                carregaIndicador.active = true
            }
            function onPedirTelas() { if (!carregaTelas.active) carregaTelas.active = true }
        }

        // Busca (Alt+Espaço, a lupa e digitar na área de trabalho): fica montada (sem janela) logo depois do login, para
        // abrir na hora e não perder as primeiras letras de quem já sai digitando
        Loader {
            id: carregaBusca
            asynchronous: true
            active: false
            property var pendente: null
            function montar() { if (!active) { setSource("Busca.qml", { motor: Plasmoid.motorDaBusca() }); active = true } }
            function abrir(t) {
                if (item) { if (!item.visible) item.abrir(t || ""); else if (t) item.juntar(t); return }
                pendente = t || ""
                asynchronous = false
                montar()
            }
            onLoaded: { item.esc = Qt.binding(() => raiz.esc); item.acento = Qt.binding(() => raiz.acento); if (pendente !== null) { item.abrir(pendente); pendente = null } }
            onStatusChanged: if (status === Loader.Error) console.log("athena-barra: Busca não carregou")
        }
        Timer { interval: 7000; running: true; onTriggered: carregaBusca.montar() }
        Connections {
            target: Plasmoid
            function onPedirBusca(texto) { carregaBusca.abrir(texto) }
            function onAlternarBusca() { if (carregaBusca.item && carregaBusca.item.visible) carregaBusca.item.fechar(); else carregaBusca.abrir("") }
        }

        // painel da câmera e do microfone em uso (carregado na primeira vez)
        // menu do ponto vermelho da gravação da tela (só carrega no primeiro clique)
        Loader {
            id: carregaGravar
            active: false
            source: "GravarMenu.qml"
            onLoaded: {
                item.transientParent = cheio.Window.window
                item.abrir(pontoGravar.mapToItem(null, pontoGravar.width / 2, 0).x)
            }
        }
        Loader {
            id: carregaPartilha
            active: false
            source: "PartilhaPainel.qml"
            onLoaded: {
                item.transientParent = cheio.Window.window
                item.esc = Qt.binding(() => raiz.esc)
                item.abrir()
            }
        }
        Loader {
            id: carregaUso
            active: false
            source: "UsoPainel.qml"
            onLoaded: {
                item.transientParent = cheio.Window.window
                item.esc = Qt.binding(() => raiz.esc)
                item.abrir(pontosUso.mapToItem(null, pontosUso.width / 2, 0).x)
            }
        }

        // Central: carregada só na primeira vez que abre (e fica pronta para as próximas)
        Loader {
            id: carregaCentral
            active: false
            source: "Central.qml"
            property string pagina: ""        // "" ou "wifi" (a lista de redes)
            function alternar(pag) {
                if (!active) { pagina = pag; active = true; return }       // ao carregar, já abre
                if (!item) return
                const outra = item.pagina !== pag && !(pag === "wifi" && item.pagina !== "")        // o Wi-Fi e a Central são a mesma janela: o outro ícone troca
                if (item.visible) { if (Date.now() - item.abertaEm > 400) item.close() } else if (outra || Date.now() - item.fechadaEm > 300) item.abrir(cheio.larguraJanela, pag)
            }
            onLoaded: {
                item.transientParent = cheio.Window.window
                item.esc = Qt.binding(() => raiz.esc)
                item.acento = Qt.binding(() => raiz.acento)
                item.abrir(cheio.larguraJanela, pagina)
            }
            onStatusChanged: if (status === Loader.Error) console.log("athena-barra: Central não carregou")
        }

        // o painel da data e da hora: o mês, os compromissos de hoje e os últimos avisos
        Loader {
            id: carregaRelogio
            active: false
            source: "Relogio.qml"
            function alternar() {
                if (!active) { active = true; return }
                if (!item) return
                if (item.visible) { if (Date.now() - item.abertaEm > 400) item.close() } else if (Date.now() - item.fechadaEm > 300) item.abrir(cheio.larguraJanela)
            }
            onLoaded: {
                item.transientParent = cheio.Window.window
                item.esc = Qt.binding(() => raiz.esc)
                item.acento = Qt.binding(() => raiz.acento)
                item.abrir(cheio.larguraJanela)
            }
            onStatusChanged: if (status === Loader.Error) console.log("athena-barra: Relogio não carregou")
        }

        // painel fechado há um minuto: sai da memória (cada um segura de 50 a 150 MB); abrir de novo monta outra vez
        component Descanso: Timer { required property Loader de; interval: 60000; running: de.status === Loader.Ready && !!de.item && !de.item.visible; onTriggered: { de.active = false; Plasmoid.aliviar() } }
        Descanso { de: carregaCentral } Descanso { de: carregaRelogio } Descanso { de: carregaPainel } Descanso { de: carregaTelas }

        // Temperatura, Conectados e Teclado: uma janela só, carregada na primeira vez
        Loader {
            id: carregaPainel
            active: false
            source: "PainelBarra.qml"
            property string pedido: ""
            property real centro: 0
            onLoaded: {
                item.transientParent = cheio.Window.window
                item.esc = Qt.binding(() => raiz.esc)
                item.abrir(pedido, centro)
            }
        }
        function alternarPainel(qual, alvo) {
            const centro = alvo.mapToItem(null, alvo.width / 2, 0).x
            if (!carregaPainel.active) { carregaPainel.pedido = qual; carregaPainel.centro = centro; carregaPainel.active = true; return }
            const p = carregaPainel.item
            if (!p) return
            if (p.visible && p.tipo === qual) { if (Date.now() - p.abertaEm > 400) p.close(); return }
            if (!p.visible && p.tipo === qual && Date.now() - p.fechadaEm < 300) return   // o clique que fechou
            p.abrir(qual, centro)
        }
        readonly property string painelAberto: carregaPainel.item && carregaPainel.item.visible ? carregaPainel.item.tipo : ""

        Item {
            id: faixa
            x: -cheio.origem.x
            y: -cheio.origem.y
            width: cheio.larguraJanela
            height: 30

            // vidro fino: o papel de parede aparece quase inteiro, desfocado (o KWin desfoca atrás do painel)
            Rectangle {
                anchors.fill: parent
                color: raiz.esc ? Qt.rgba(16 / 255, 18 / 255, 24 / 255, 0.42) : Qt.rgba(1, 1, 1, 0.08)
            }

            // botão direito: na marca, desligar e companhia; no resto da barra, o que mostrar nela
            MenuCurto {
                id: menuBarra
                onEscolhido: (id) => {
                    if (id === "mostrar") rodar.connectSource("athena-configuracoes --pagina 'doca#O que mostrar na barra'")
                    else if (id === "doca" || id === "sistema") rodar.connectSource("athena-configuracoes --pagina " + id)
                    else Plasmoid.sessao(id)
                }
            }
            MouseArea {
                anchors.fill: parent; acceptedButtons: Qt.RightButton
                onClicked: (m) => menuBarra.abrirEm(faixa, Math.min(m.x, faixa.width - 240), 34, [{ id: "mostrar", texto: "O que mostrar na barra…", desenho: "ajustes" }, { id: "doca", texto: "Doca e área de trabalho…", desenho: "cartoes" }])
            }

            // ── esquerda: marca, app, menus ──
            Row {
                id: esquerda
                x: 16
                height: 30
                spacing: 20

                Item {
                    width: 18; height: 18
                    anchors.verticalCenter: parent.verticalCenter
                    Accessible.name: "Apps"
                    // a esfera abre o menu de apps (o mesmo da tecla Meta)
                    MouseArea {
                        anchors.fill: parent; anchors.margins: -6
                        acceptedButtons: Qt.LeftButton | Qt.RightButton
                        property double ultima: 0
                        onClicked: (m) => {
                            if (m.button === Qt.LeftButton) { if (Date.now() - ultima < 500) return; ultima = Date.now(); rodar.connectSource("busctl --user call org.kde.plasmashell /PlasmaShell org.kde.PlasmaShell activateLauncherMenu"); return }
                            menuBarra.abrirEm(faixa, 14, 34, [{ id: "bloquear", texto: "Bloquear", desenho: "cadeado" }, { id: "suspender", texto: "Suspender", desenho: "lua" }, { id: "reiniciar", texto: "Reiniciar…", desenho: "reinicia" }, { id: "desligar", texto: "Desligar…", desenho: "forca" },
                                                              { id: "sair", texto: "Sair da conta…", desenho: "sair" }, "-", { id: "sistema", texto: "Sobre este computador", desenho: "info" }])
                        }
                    }
                    Repeater {
                        model: [[93.9,573.2,44.8],[903.3,372.9,44.8],[191.0,746.6,52.9],[892.0,573.2,59.1],[349.1,172.5,62.5],[370.6,846.7,67.1],[611.3,172.5,70.0],[775.3,746.6,70.4],[584.5,846.7,73.1],[206.1,385.1,75.9],[730.4,385.1,89.7],[325.2,597.6,95.0],[456.5,350.9,98.0],[587.4,597.6,101.4]]
                        Rectangle {
                            required property var modelData
                            readonly property real k: 18 / 1024
                            x: (modelData[0] - modelData[2]) * k; y: (modelData[1] - modelData[2]) * k
                            width: 2 * modelData[2] * k; height: width; radius: width / 2
                            color: raiz.tx
                            antialiasing: true
                        }
                    }
                }
                Text {
                    id: nome
                    width: Math.round(implicitWidth)
                    anchors.verticalCenter: parent.verticalCenter
                    text: raiz.nomeApp
                    color: raiz.tx
                    font.family: "Inter"; font.pixelSize: 13; font.weight: 650
                    renderType: Text.QtRendering
                }
                Item {
                    // cada título tem 10 px clicáveis de cada lado: o espaço visível entre eles fica 20
                    width: Math.max(0, menus.width - 20)
                    height: 30
                    Row {
                        id: menus
                        x: -10
                        height: 30
                        Component.onCompleted: Plasmoid.buttonGrid = menus
                        onWidthChanged: {
                            let t = []
                            for (let i = 0; i < repetidor.count; i++) { const b = repetidor.itemAt(i); if (b && b.visible) t.push(Math.round(b.mapToItem(null, 0, 0).x + 10) + ":" + b.rotulo) }
                            console.log("athena-barra: menus", t.join(" "))
                        }
                        Connections {
                            target: Plasmoid
                            function onRequestActivateIndex(i) {
                                const b = repetidor.itemAt(i)
                                if (b && b.visible) Plasmoid.trigger(b, i)
                            }
                        }
                        Repeater {
                            id: repetidor
                            model: menuApp.visible ? menuApp : null
                            delegate: Item {
                                id: titulo
                                required property int index
                                required property var model
                                readonly property int buttonIndex: index
                                readonly property string rotulo: texto.text
                                // a busca nos menus do KDE não está no desenho: fica de fora da barra
                                visible: texto.text !== "" && model.activeActions && model.activeActions.visible
                                         && model.activeActions.objectName !== "appmenu"
                                width: visible ? Math.round(texto.implicitWidth) + 20 : 0
                                height: 30
                                Rectangle {
                                    x: 3; width: parent.width - 6
                                    height: 22; anchors.verticalCenter: parent.verticalCenter
                                    radius: 6
                                    color: Qt.alpha(raiz.tx, 0.12)
                                    visible: Plasmoid.currentIndex === titulo.index
                                }
                                Text {
                                    id: texto
                                    x: 10
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: (titulo.model.activeMenu || "").replace(/&&/g, "\u0001").replace(/&/g, "").replace(/\u0001/g, "&")
                                    color: raiz.tx
                                    font.family: "Inter"; font.pixelSize: 13; font.weight: 500
                                    renderType: Text.QtRendering
                                }
                                MouseArea {
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    onPressed: Plasmoid.trigger(titulo, titulo.index)
                                    onContainsMouseChanged: if (containsMouse && Plasmoid.currentIndex !== -1) Plasmoid.trigger(titulo, titulo.index)
                                }
                            }
                        }
                    }
                }
            }

            // ── direita: bateria, temperatura, câmera/microfone, Wi-Fi, busca, ejetar, teclado, central, data e hora ──
            Row {
                id: direita
                x: Math.round(parent.width - 16 - width)
                height: 30
                spacing: 18
                // posição de cada item no registro (o teste clica neles)
                function anotar() {
                    const c = (it) => it.visible ? Math.round(it.mapToItem(null, it.width / 2, 0).x) : -1
                    console.warn("athena-barra: itens temp=" + c(itemTemp) + " ejetar=" + c(itemEjetar) + " teclado=" + c(itemTeclado) + " gravar=" + c(pontoGravar) + " partilha=" + c(pilulaPartilha)
                                + " rede=" + c(itemRede) + " busca=" + c(itemBusca) + " central=" + c(itemCentral) + " hora=" + c(itemHora) + " bateria=" + c(itemBateria)
                                + " topoEscuro=" + Plasmoid.topoEscuro)
                }
                onWidthChanged: Qt.callLater(anotar)
                onXChanged: Qt.callLater(anotar)

                // gravando a tela (Meta+Shift+R): ponto vermelho com o tempo; pausado fica cinza; clique abre o menu
                Rectangle {
                    id: pontoGravar
                    readonly property var g: Plasmoid.gravacao
                    readonly property bool pausado: !!g && g.estado === "pausado"
                    readonly property bool salvando: !!g && (g.estado === "salvando" || g.estado === "cancelando")
                    function tempo(s) { const m = Math.floor(s / 60), h = Math.floor(m / 60); return (h > 0 ? h + ":" + String(m % 60).padStart(2, "0") : m) + ":" + String(s % 60).padStart(2, "0") }
                    visible: !!g && g.ativa
                    width: linhaGravar.implicitWidth + 18; height: 24; radius: 12
                    anchors.verticalCenter: parent.verticalCenter
                    color: pausado || salvando ? "#8E8E93" : "#FF3B30"
                    Accessible.name: salvando ? "Salvando a gravação da tela" : "Gravando a tela: " + tempo(g ? g.segundos : 0)
                    Row {
                        id: linhaGravar
                        x: 8; anchors.verticalCenter: parent.verticalCenter
                        spacing: 7
                        Item {
                            width: 12; height: 12; anchors.verticalCenter: parent.verticalCenter
                            Rectangle { visible: !pontoGravar.pausado && !pontoGravar.salvando; anchors.fill: parent; radius: 3; color: "white" }
                            Row { visible: pontoGravar.pausado; anchors.centerIn: parent; spacing: 3
                                Rectangle { width: 3.5; height: 11; radius: 1; color: "white" }
                                Rectangle { width: 3.5; height: 11; radius: 1; color: "white" } }
                            Rectangle { visible: pontoGravar.salvando; anchors.centerIn: parent; width: 10; height: 10; radius: 5; color: "transparent"
                                border { width: 2; color: "white" }
                                RotationAnimation on rotation { running: pontoGravar.salvando; from: 0; to: 360; duration: 900; loops: Animation.Infinite }
                                Rectangle { width: 4; height: 4; color: "#8E8E93"; x: 6; y: -1 } }
                        }
                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            text: pontoGravar.salvando ? (pontoGravar.g.estado === "cancelando" ? "Cancelando…" : "Salvando…") : pontoGravar.tempo(pontoGravar.g ? pontoGravar.g.segundos : 0)
                            color: "white"
                            font { family: "Inter"; pointSize: 12.5 * raiz.kPt; weight: 600; features: { "tnum": 1 } }
                            renderType: Text.QtRendering
                        }
                    }
                    MouseArea {
                        anchors.fill: parent; anchors.margins: -4
                        enabled: !pontoGravar.salvando
                        onClicked: {
                            if (!carregaGravar.active) { carregaGravar.active = true; return }
                            const p = carregaGravar.item
                            if (!p) return
                            if (p.visible) { if (Date.now() - p.abertaEm > 400) p.close() } else if (Date.now() - p.fechadaEm > 300) p.abrir(pontoGravar.mapToItem(null, pontoGravar.width / 2, 0).x)
                        }
                    }
                }
                // alguém está vendo a tela ou mexendo no computador: pílula vermelha com o que está à vista; clique abre o "Parar"
                Rectangle {
                    id: pilulaPartilha
                    readonly property var l: Plasmoid.partilha ? Plasmoid.partilha.lista : []
                    visible: l.length > 0
                    width: 32 + rotPartilha.width + 11; height: 24; radius: 12
                    anchors.verticalCenter: parent.verticalCenter
                    color: maPartilha.pressed ? "#B92318" : "#D92D20"
                    Accessible.role: Accessible.Button
                    Accessible.name: "Compartilhando: " + rotPartilha.text
                    Rectangle { x: 11; y: 6; width: 15; height: 10; radius: 2.5; color: "transparent"; border { width: 1.5; color: "white" } }
                    Rectangle { x: 15; y: 17.5; width: 7; height: 1.5; radius: 0.75; color: "white" }
                    Text {
                        id: rotPartilha
                        x: 32; anchors.verticalCenter: parent.verticalCenter
                        width: Math.min(Math.ceil(implicitWidth), 150); elide: Text.ElideRight; textFormat: Text.PlainText
                        text: pilulaPartilha.l.length ? (pilulaPartilha.l[0].curto || "Tela") + (pilulaPartilha.l.length > 1 ? " +" + (pilulaPartilha.l.length - 1) : "") : ""
                        color: "white"
                        font { family: "Inter"; pointSize: 12.5 * raiz.kPt; weight: 600 }
                        renderType: Text.QtRendering
                    }
                    MouseArea {
                        id: maPartilha
                        anchors.fill: parent; anchors.margins: -4
                        onClicked: {
                            if (!carregaPartilha.active) { carregaPartilha.active = true; return }
                            const p = carregaPartilha.item
                            if (!p) return
                            if (p.visible) { if (Date.now() - p.abertaEm > 400) p.close() } else if (Date.now() - p.fechadaEm > 300) p.abrir()
                        }
                    }
                }
                // os símbolos são desenhados no tamanho em que aparecem (Simbolos.js), sem encolher: bordas nítidas
                Item {
                    id: itemBateria
                    visible: raiz.temBateria
                    width: 26; height: 30
                    Accessible.name: "Bateria " + raiz.pct + "%" + (raiz.naTomada ? ", na tomada" : "")
                    SimboloBateria { y: 9; cor: raiz.tx; claro: raiz.claroNaBarra; pct: raiz.pct; naTomada: raiz.naTomada }
                    MouseArea { anchors.fill: parent; anchors.leftMargin: -7; anchors.rightMargin: -7; onClicked: rodar.connectSource("athena-configuracoes --pagina energia") }
                }
                // temperatura: processador em cima, placa de vídeo embaixo (some se a máquina não tem sensor)
                Item {
                    id: itemTemp
                    readonly property int cpu: raiz.temp ? raiz.temp.cpu : -1
                    readonly property int gpu: raiz.temp ? raiz.temp.gpu : -1
                    readonly property bool dois: cpu >= 0 && gpu >= 0
                    function cor(g) { return g >= 95 ? "#FF453A" : g >= 85 ? "#FF9F0A" : raiz.tx }
                    visible: (cpu >= 0 || gpu >= 0) && !raiz.semItem("temperatura")
                    width: termo.width + 3 + Math.ceil(numeros.width); height: 30
                    Accessible.name: "Temperatura: processador " + cpu + " graus" + (gpu >= 0 ? ", placa de vídeo " + gpu + " graus" : "")
                    Destaque { escuro: raiz.esc; ligado: cheio.painelAberto === "temp" }
                    Simbolo { id: termo; y: 7; width: 8; height: 15; cor: raiz.tx; partes: [["termometro", 1]] }
                    Column {
                        id: numeros
                        x: termo.width + 3
                        anchors.verticalCenter: parent.verticalCenter
                        Text {
                            visible: itemTemp.cpu >= 0
                            height: itemTemp.dois ? 8.5 : implicitHeight
                            text: itemTemp.cpu + "°"
                            color: itemTemp.cor(itemTemp.cpu)
                            font { family: "Inter"; pointSize: (itemTemp.dois ? 8.5 : 11) * raiz.kPt; weight: 600; features: { "tnum": 1 } }
                            verticalAlignment: Text.AlignVCenter
                            renderType: Text.QtRendering
                        }
                        Text {
                            visible: itemTemp.gpu >= 0
                            height: itemTemp.dois ? 8.5 : implicitHeight
                            text: itemTemp.gpu + "°"
                            color: itemTemp.cor(itemTemp.gpu)
                            opacity: itemTemp.dois && itemTemp.gpu < 85 ? 0.75 : 1
                            font { family: "Inter"; pointSize: (itemTemp.dois ? 8.5 : 11) * raiz.kPt; weight: 600; features: { "tnum": 1 } }
                            verticalAlignment: Text.AlignVCenter
                            renderType: Text.QtRendering
                        }
                    }
                    MouseArea { anchors.fill: parent; anchors.margins: -6; onClicked: cheio.alternarPainel("temp", itemTemp) }
                }
                // câmera (verde) e microfone (laranja) em uso
                Rectangle {
                    id: pontosUso
                    readonly property var uso: Plasmoid.uso
                    visible: !!uso && uso.ligado && (uso.camera || uso.microfone)
                    width: pontosLinha.implicitWidth + 16; height: 22; radius: 6
                    anchors.verticalCenter: parent.verticalCenter
                    color: Qt.rgba(1, 1, 1, raiz.claroNaBarra ? 0.12 : 0.22)
                    Accessible.name: "Câmera ou microfone em uso"
                    Row {
                        id: pontosLinha
                        anchors.centerIn: parent
                        spacing: 6
                        Rectangle { visible: !!pontosUso.uso && pontosUso.uso.camera; width: 8; height: 8; radius: 4; color: "#34C759"; border { width: 1.5; color: Qt.rgba(1, 1, 1, 0.7) } }
                        Rectangle { visible: !!pontosUso.uso && pontosUso.uso.microfone; width: 8; height: 8; radius: 4; color: "#FF9500"; border { width: 1.5; color: Qt.rgba(1, 1, 1, 0.7) } }
                    }
                    MouseArea {
                        anchors.fill: parent; anchors.margins: -6
                        onClicked: {
                            if (!carregaUso.active) { carregaUso.active = true; return }
                            const p = carregaUso.item
                            if (!p) return
                            if (p.visible) { if (Date.now() - p.abertaEm > 400) p.close() } else if (Date.now() - p.fechadaEm > 300) p.abrir(pontosUso.mapToItem(null, pontosUso.width / 2, 0).x)
                        }
                    }
                }
                // a rede como ela está; clicar abre a lista de redes (ou a Central, em computador sem Wi-Fi)
                Item {
                    id: itemRede
                    width: 17; height: 30
                    Accessible.name: simboloRede.descricao
                    SimboloRede { id: simboloRede; y: 9; cor: raiz.tx }
                    MouseArea { anchors.fill: parent; anchors.leftMargin: -7; anchors.rightMargin: -7
                                onClicked: {
                                    // no modo avião a lista não existe: abre a página onde ele se desliga
                                    if (simboloRede.estado === "aviao") rodar.connectSource("athena-configuracoes --pagina wifi")
                                    else carregaCentral.alternar(Plasmoid.rede && Plasmoid.rede.temWifi ? "wifi" : "")
                                } }
                }
                Item {
                    id: itemBusca
                    visible: !raiz.semItem("busca")
                    width: 13; height: 30
                    Accessible.name: "Buscar"
                    Simbolo { y: 9; width: 13; height: 13; cor: raiz.tx; partes: [["lupa", 1]] }
                    MouseArea { anchors.fill: parent; anchors.leftMargin: -8; anchors.rightMargin: -8; onClicked: carregaBusca.abrir("") }
                }
                // ejetar: só com pendrive, HD ou cartão conectado
                Item {
                    id: itemEjetar
                    visible: !!raiz.remov && raiz.remov.lista.length > 0 && !raiz.semItem("ejetar")
                    width: 13; height: 30
                    Accessible.name: "Ejetar"
                    Destaque { escuro: raiz.esc; ligado: cheio.painelAberto === "ejetar" }
                    Simbolo { y: 9; width: 13; height: 12; cor: raiz.tx; partes: [["ejetar", 1]] }
                    MouseArea { anchors.fill: parent; anchors.margins: -6; onClicked: cheio.alternarPainel("ejetar", itemEjetar) }
                }
                // layout do teclado (BR, US…): some quando há um só
                Item {
                    id: itemTeclado
                    visible: !!raiz.tecl && raiz.tecl.lista.length > 1 && !raiz.semItem("teclado")
                    width: 21; height: 30
                    Accessible.name: "Teclado: " + (raiz.tecl ? raiz.tecl.sigla : "")
                    Destaque { escuro: raiz.esc; ligado: cheio.painelAberto === "teclado" }
                    Rectangle {
                        width: 21; height: 14; radius: 3.5
                        anchors.verticalCenter: parent.verticalCenter
                        color: raiz.tx
                        Text {
                            anchors.centerIn: parent
                            text: raiz.tecl ? raiz.tecl.sigla : ""
                            color: raiz.claroNaBarra ? "#2A2C35" : "#E9E8EE"
                            font { family: "Inter"; pointSize: 8.5 * raiz.kPt; weight: 700; letterSpacing: 0.1 }
                            renderType: Text.QtRendering
                        }
                    }
                    MouseArea { anchors.fill: parent; anchors.margins: -6; onClicked: cheio.alternarPainel("teclado", itemTeclado) }
                }
                Item {
                    id: itemCentral
                    width: 15; height: 30
                    Accessible.name: "Central"
                    Simbolo { y: 9; width: 15; height: 13; cor: raiz.tx; partes: [["central", 1]] }
                    MouseArea { anchors.fill: parent; anchors.leftMargin: -8; anchors.rightMargin: -8; onClicked: carregaCentral.alternar("") }
                }
                Item {
                    id: itemHora
                    width: Math.ceil(textoHora.implicitWidth); height: 30
                    Accessible.role: Accessible.Button; Accessible.name: textoHora.text
                    Destaque { escuro: raiz.esc; ligado: !!carregaRelogio.item && carregaRelogio.item.visible }
                    Text {
                        id: textoHora
                        anchors.verticalCenter: parent.verticalCenter
                        text: (raiz.semItem("data") ? "" : raiz.dias[raiz.agora.getDay()] + " " + raiz.agora.getDate() + " de " + raiz.meses[raiz.agora.getMonth()] + "\u2002")
                              + (Formatos.vinteQuatro, Formatos.hora(raiz.agora))
                        color: raiz.tx
                        font.family: "Inter"; font.pixelSize: 13; font.weight: 500
                        font.features: { "tnum": 1, "cv11": 1 }
                        renderType: Text.QtRendering
                    }
                    // até o canto da tela: dá para clicar sem mirar
                    MouseArea { anchors.fill: parent; anchors.leftMargin: -8; anchors.rightMargin: -16; onClicked: carregaRelogio.alternar() }
                }
            }
        }
    }
}
