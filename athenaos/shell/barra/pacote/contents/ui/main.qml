import QtQuick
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

    P5Support.DataSource { id: energia; engine: "powermanagement"; connectedSources: ["Battery"] }
    readonly property bool temBateria: energia.data["Battery"] ? energia.data["Battery"]["Has Battery"] === true : false
    readonly property int pct: energia.data["Battery"] ? (energia.data["Battery"]["Percent"] || 0) : 0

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
            onLoaded: {
                item.transientParent = cheio.Window.window
                item.esc = Qt.binding(() => raiz.esc)
                item.acento = Qt.binding(() => raiz.acento)
                item.abrir(cheio.larguraJanela)
            }
            onStatusChanged: if (status === Loader.Error) console.log("athena-barra: Central não carregou")
        }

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
            if (p.visible && p.tipo === qual) { p.close(); return }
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
                        onClicked: rodar.connectSource("busctl --user call org.kde.plasmashell /PlasmaShell org.kde.PlasmaShell activateLauncherMenu")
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
                spacing: 17
                // posição de cada item no registro (o teste clica neles)
                function anotar() {
                    const c = (it) => it.visible ? Math.round(it.mapToItem(null, it.width / 2, 0).x) : -1
                    console.warn("athena-barra: itens temp=" + c(itemTemp) + " ejetar=" + c(itemEjetar) + " teclado=" + c(itemTeclado) + " gravar=" + c(pontoGravar)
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
                            if (p.visible) p.close(); else if (Date.now() - p.fechadaEm > 300) p.abrir(pontoGravar.mapToItem(null, pontoGravar.width / 2, 0).x)
                        }
                    }
                }
                // ícones do desenho (viewBox 24, encaixados como o SVG faz: escala uniforme e centralizado)
                Item {
                    visible: raiz.temBateria
                    width: 22; height: 15
                    anchors.verticalCenter: parent.verticalCenter
                    Accessible.name: "Bateria " + raiz.pct + "%"
                    Shape {
                        x: 3.5; width: 24; height: 24
                        preferredRendererType: Shape.CurveRenderer
                        transform: Scale { xScale: 0.625; yScale: 0.625 }
                        ShapePath { strokeColor: Qt.alpha(raiz.tx, 0.55); strokeWidth: 1.3; fillColor: "transparent"
                            PathRectangle { x: 1.5; y: 6; width: 19; height: 12; radius: 3.5 } }
                        ShapePath { strokeColor: "transparent"; fillColor: raiz.tx
                            PathRectangle { x: 3.3; y: 7.8; width: Math.max(1.5, 15.1 * raiz.pct / 100); height: 8.4; radius: 2 } }
                        ShapePath { strokeColor: Qt.alpha(raiz.tx, 0.55); strokeWidth: 1.5; capStyle: ShapePath.RoundCap; fillColor: "transparent"
                            startX: 22.2; startY: 10.2; PathLine { x: 22.2; y: 13.8 } }
                    }
                }
                // temperatura: processador em cima, placa de vídeo embaixo (some se a máquina não tem sensor)
                Item {
                    id: itemTemp
                    readonly property int cpu: raiz.temp ? raiz.temp.cpu : -1
                    readonly property int gpu: raiz.temp ? raiz.temp.gpu : -1
                    readonly property bool dois: cpu >= 0 && gpu >= 0
                    function cor(g) { return g >= 95 ? "#FF453A" : g >= 85 ? "#FF9F0A" : raiz.tx }
                    visible: cpu >= 0 || gpu >= 0
                    width: termo.width + 2 + numeros.width; height: 30
                    Accessible.name: "Temperatura: processador " + cpu + " graus" + (gpu >= 0 ? ", placa de vídeo " + gpu + " graus" : "")
                    Destaque { escuro: raiz.esc; ligado: cheio.painelAberto === "temp" }
                    Shape {
                        id: termo
                        width: 15; height: 15
                        anchors.verticalCenter: parent.verticalCenter
                        preferredRendererType: Shape.CurveRenderer
                        transform: Scale { xScale: 15 / 24; yScale: 15 / 24 }
                        ShapePath { strokeColor: raiz.tx; strokeWidth: 1.5; fillColor: "transparent"
                            PathSvg { path: "M10.3 4.8a1.7 1.7 0 0 1 3.4 0v9.4a3.6 3.6 0 1 1-3.4 0z" } }
                        ShapePath { strokeColor: "transparent"; fillColor: raiz.tx
                            PathAngleArc { centerX: 12; centerY: 17.2; radiusX: 1.9; radiusY: 1.9; startAngle: 0; sweepAngle: 360 } }
                        ShapePath { strokeColor: raiz.tx; strokeWidth: 1.5; capStyle: ShapePath.RoundCap; fillColor: "transparent"
                            startX: 12; startY: 9.5; PathLine { x: 12; y: 16.5 } }
                    }
                    Column {
                        id: numeros
                        x: termo.width + 2 - 4      // o desenho junta os números ao termômetro (margin-left -2 com gap 4)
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
                            if (p.visible) p.close(); else if (Date.now() - p.fechadaEm > 300) p.abrir(pontosUso.mapToItem(null, pontosUso.width / 2, 0).x)
                        }
                    }
                }
                Item {
                    width: 15; height: 15
                    anchors.verticalCenter: parent.verticalCenter
                    Accessible.name: "Wi-Fi"
                    Shape {
                        width: 24; height: 24
                        preferredRendererType: Shape.CurveRenderer
                        transform: Scale { xScale: 15 / 24; yScale: 15 / 24 }
                        ShapePath { strokeColor: "transparent"; fillColor: raiz.tx
                            PathSvg { path: "M12 19.5l3-3.6a4.4 4.4 0 0 0-6 0zM4.5 10.6a11 11 0 0 1 15 0l-2.1 2.5a7.8 7.8 0 0 0-10.8 0zM1.5 7a15.6 15.6 0 0 1 21 0l-2 2.4a12.5 12.5 0 0 0-17 0z" } }
                    }
                }
                Item {
                    width: 14; height: 14
                    anchors.verticalCenter: parent.verticalCenter
                    Accessible.name: "Buscar"
                    Shape {
                        width: 24; height: 24
                        preferredRendererType: Shape.CurveRenderer
                        transform: Scale { xScale: 14 / 24; yScale: 14 / 24 }
                        ShapePath { strokeColor: raiz.tx; strokeWidth: 1.8; fillColor: "transparent"
                            PathAngleArc { centerX: 10.5; centerY: 10.5; radiusX: 6.3; radiusY: 6.3; startAngle: 0; sweepAngle: 360 } }
                        ShapePath { strokeColor: raiz.tx; strokeWidth: 2; capStyle: ShapePath.RoundCap; fillColor: "transparent"
                            startX: 15.3; startY: 15.3; PathLine { x: 20; y: 20 } }
                    }
                    MouseArea {
                        anchors.fill: parent; anchors.margins: -7
                        onClicked: carregaBusca.abrir("")
                    }
                }
                // ejetar: só com pendrive, HD ou cartão conectado
                Item {
                    id: itemEjetar
                    visible: !!raiz.remov && raiz.remov.lista.length > 0
                    width: 14; height: 30
                    Accessible.name: "Ejetar"
                    Destaque { escuro: raiz.esc; ligado: cheio.painelAberto === "ejetar" }
                    Shape {
                        width: 24; height: 24
                        y: 8
                        preferredRendererType: Shape.CurveRenderer
                        transform: Scale { xScale: 14 / 24; yScale: 14 / 24 }
                        ShapePath { strokeColor: "transparent"; fillColor: raiz.tx
                            PathSvg { path: "M12 5.5l6.5 7.5h-13z" } }
                        ShapePath { strokeColor: "transparent"; fillColor: raiz.tx
                            PathRectangle { x: 5.5; y: 15.8; width: 13; height: 2.2; radius: 1 } }
                    }
                    MouseArea { anchors.fill: parent; anchors.margins: -6; onClicked: cheio.alternarPainel("ejetar", itemEjetar) }
                }
                // layout do teclado (BR, US…): some quando há um só
                Item {
                    id: itemTeclado
                    visible: !!raiz.tecl && raiz.tecl.lista.length > 1
                    width: 19; height: 30
                    Accessible.name: "Teclado: " + (raiz.tecl ? raiz.tecl.sigla : "")
                    Destaque { escuro: raiz.esc; ligado: cheio.painelAberto === "teclado" }
                    Rectangle {
                        width: 19; height: 14; radius: 3
                        anchors.verticalCenter: parent.verticalCenter
                        color: raiz.tx
                        Text {
                            anchors.centerIn: parent
                            text: raiz.tecl ? raiz.tecl.sigla : ""
                            color: raiz.claroNaBarra ? "#2A2C35" : "#E9E8EE"
                            font { family: "Inter"; pointSize: 7.5 * raiz.kPt; weight: 750; letterSpacing: 0.1 }
                            renderType: Text.QtRendering
                        }
                    }
                    MouseArea { anchors.fill: parent; anchors.margins: -6; onClicked: cheio.alternarPainel("teclado", itemTeclado) }
                }
                Item {
                    width: 15; height: 15
                    anchors.verticalCenter: parent.verticalCenter
                    Accessible.name: "Central"
                    MouseArea {
                        anchors.fill: parent; anchors.margins: -7
                        onClicked: {
                            if (!carregaCentral.active) { carregaCentral.active = true; return }   // ao carregar, já abre
                            const c = carregaCentral.item
                            if (!c) return
                            if (c.visible) c.close(); else if (Date.now() - c.fechadaEm > 300) c.abrir(cheio.larguraJanela)
                        }
                    }
                    Shape {
                        width: 24; height: 24
                        preferredRendererType: Shape.CurveRenderer
                        transform: Scale { xScale: 15 / 24; yScale: 15 / 24 }
                        ShapePath { strokeColor: raiz.tx; strokeWidth: 1.6; fillColor: "transparent"
                            PathRectangle { x: 2; y: 4; width: 20; height: 7; radius: 3.5 } }
                        ShapePath { strokeColor: "transparent"; fillColor: raiz.tx
                            PathAngleArc { centerX: 6; centerY: 7.5; radiusX: 2; radiusY: 2; startAngle: 0; sweepAngle: 360 } }
                        // a pílula de baixo com o furo de verdade (o papel de parede aparece pelo furo)
                        ShapePath { strokeColor: "transparent"; fillColor: raiz.tx; fillRule: ShapePath.OddEvenFill
                            PathSvg { path: "M5.5 13h13a3.5 3.5 0 0 1 0 7h-13a3.5 3.5 0 0 1 0-7zM18 14.5a2 2 0 1 0 0 4a2 2 0 1 0 0-4z" } }
                    }
                }
                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    text: raiz.dias[raiz.agora.getDay()] + " " + raiz.agora.getDate() + " de " + raiz.meses[raiz.agora.getMonth()]
                          + " " + Qt.formatTime(raiz.agora, "hh:mm")
                    color: raiz.tx
                    font.family: "Inter"; font.pixelSize: 13; font.weight: 500
                    font.features: { "tnum": 1, "cv11": 1 }
                    renderType: Text.QtRendering
                }
            }
        }
    }
}
