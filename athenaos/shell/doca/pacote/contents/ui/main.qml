import QtQuick
import QtQuick.Effects
import QtQuick.Layouts
import org.kde.plasma.plasmoid
import org.kde.plasma.core as PlasmaCore
import org.kde.plasma.extras as PlasmaExtras
import org.kde.kirigami as Kirigami
import org.kde.taskmanager as TaskManager
import org.athena.motions as Motions

// Doca da Athena: a janela é criada aqui e presa embaixo da tela; o widget em si não ocupa espaço na barra.
// Desenho "Athena OS · Barra e doca": vidro bem transparente (como o do macOS), apps | divisória | miniaturas das
// janelas abertas | Downloads | Lixeira. Medidas do desenho × o zoom de 15% que o Renan pediu.
PlasmoidItem {
    id: raiz
    Plasmoid.backgroundHints: PlasmaCore.Types.NoBackground
    preferredRepresentation: fullRepresentation
    fullRepresentation: Item {
        Layout.minimumWidth: 0; Layout.preferredWidth: 0; Layout.maximumWidth: 0
        Layout.minimumHeight: 0; Layout.preferredHeight: 0
    }

    readonly property bool esc: Kirigami.Theme.textColor.hslLightness > 0.5

    // motions dos ícones (peças animadas ao vivo): app → motion
    readonly property var motions: ({
        "org.kde.dolphin": "arquivos", "athena-arquivos": "arquivos", "athena-terminal": "terminal", "systemsettings": "configuracoes", "athena-configuracoes": "configuracoes",
        "athena-downloads": "downloads", "athena-musica": "musica", "athena-fotos": "fotos",
        "org.kde.haruna": "videos", "athena-calendario": "calendario", "athena-notas": "notas", "athena-calculadora": "calculadora",
        "athena-loja": "loja", "athena-monitor": "monitor", "org.kde.falkon": "navegador"
    })
    readonly property var escuros: ["fotos", "navegador", "calendario", "notas", "configuracoes"]
    property bool animacoes: true
    readonly property real fatorAnim: Kirigami.Units.longDuration / 200     // velocidade das animações do sistema
    // motions em andamento. O motion não fica dentro do ícone da doca: o Plasma refaz o ícone quando o app abre
    // (o lançador vira a janela aberta), e um app aberto pelo menu pode ainda nem ter ícone. Então cada motion
    // toca numa peça própria por cima da doca, seguindo a posição do ícone do app.
    property var emMotion: ({})      // app → quando começou
    // os desenhos dos ícones só podem ser pedidos depois que a janela da doca registrou quem os entrega. Com os apps fixos já
    // guardados, a fila nascia antes disso e a doca ficava vazia
    property bool comImagens: false
    property int versaoArte: 0       // muda quando a arte de algum ícone foi trocada (Configurações)
    property int versaoIcones: 0     // muda quando um ícone da doca é criado ou refeito
    Connections {
        target: Plasmoid
        function onPedidoMotion(app) { raiz.pedirMotion(app) }      // pedido pelo D-Bus (org.athena.Doca)
        function onPedidoIconesAnimados(sim) { Plasmoid.configuration.iconesAnimados = sim; console.warn("athena-doca: ícones animados", sim) }
        function onPedidoRecarregar() { raiz.versaoIcones++; raiz.versaoArte++; console.warn("athena-doca: ícones relidos") }
        function onLixeiraMudou() { raiz.versaoIcones++; raiz.versaoArte++ }
        function onDiaMudou() { raiz.versaoArte++; console.warn("athena-doca: o Calendário virou o dia") }
    }

    // SOMENTE MEDIÇÃO: pausas da linha principal enquanto um motion toca (o motion em si roda na linha de desenho)
    property int _quadrosGui: 0
    property int _pausasGui: 0
    property real _maiorPausaGui: 0
    FrameAnimation {
        running: ativos.count > 0
        onTriggered: {
            raiz._quadrosGui++
            if (frameTime > 0.034) raiz._pausasGui++
            raiz._maiorPausaGui = Math.max(raiz._maiorPausaGui, frameTime)
        }
    }
    ListModel { id: ativos }
    // o mesmo app aparece como "org.kde.dolphin.desktop" (lançador) ou "org.kde.dolphin" (janela aberta)
    function semDesktop(appId) { return (appId || "").replace(/\.desktop$/, "") }
    function motionDe(appId) { return motions[semDesktop(appId)] || "" }
    // ícones animados (motion) ou simples (toque de zoom): escolha do usuário no menu do botão direito
    readonly property bool iconesAnimados: Plasmoid.configuration.iconesAnimados
    onIconesAnimadosChanged: Plasmoid.anotarAnimados(iconesAnimados)
    Component.onCompleted: Plasmoid.anotarAnimados(iconesAnimados)
    signal tocarZoom(string appId)
    function pedirMotion(appId) {
        const id = semDesktop(appId)
        // os motions são do desenho Vidro: no Clássico, o toque de zoom
        if (!iconesAnimados || Plasmoid.classico || Plasmoid.iconeProprio(id)) { tocarZoom(id); return }
        // no tema de ícones escuro, os ícones de fundo grafite não têm motion (os quadros são de fundo claro): toque de zoom
        if (Plasmoid.iconesEscuros() && escuros.indexOf(motionDe(id)) >= 0) { tocarZoom(id); return }
        // sem motion (ex.: a Lixeira, que tem um desenho só, o mesmo em todos os estilos): o toque de zoom
        if (!motionDe(id)) { tocarZoom(id); return }
        if (emMotion[id] !== undefined) return
        emMotion[id] = Date.now()
        console.warn("athena-motion: pedido", id, motionDe(id))
        ativos.append({ app: id })
    }
    function fimMotion(id) {
        console.warn("athena-motion: fim", id, "| linha principal:", _quadrosGui, "quadros,", _pausasGui, "pausas > 34 ms, maior",
                     Math.round(_maiorPausaGui * 1000), "ms")
        _quadrosGui = 0; _pausasGui = 0; _maiorPausaGui = 0
        delete emMotion[id]
        for (let i = 0; i < ativos.count; ++i) if (ativos.get(i).app === id) { ativos.remove(i); break }
    }
    function iconeDe(id) {
        for (const r of [repetidor, repetidorFim]) {
            for (let i = 0; i < r.count; ++i) {
                const it = r.itemAt(i)
                if (it && it.visible && semDesktop(it.appId) === id) return it
            }
        }
        return null
    }
    // Downloads e Lixeira ficam no fim, depois das janelas (são lugares, não apps)
    function ehDoFim(appId) { const a = semDesktop(appId); return a === "athena-downloads" || a === "athena-lixeira" }
    property bool comDedo: false        // quem está na doca é o dedo: ele não sai de cima, e a etiqueta e a prévia grande ficavam na tela
    property point ondeDedo
    // (depois do dedo, o Qt ainda avisa um "mouse" parado no mesmo ponto: só vale o que andou)
    function quemE(m, a) { const p = a.mapToItem(null, m.x, m.y); if (m.source !== Qt.MouseEventNotSynthesized) { comDedo = true; ondeDedo = p } else if (comDedo && Math.abs(p.x - ondeDedo.x) + Math.abs(p.y - ondeDedo.y) > 4) comDedo = false }
    property bool sobreDoca: false      // mouse em cima da doca: as miniaturas ficam ao vivo

    // menu de apps: tecla Meta (o Plasma chama o widget que "provê" o menu de apps), gesto ou a esfera da barra.
    // Só é carregado na primeira vez que abre; depois fica pronto para abrir na hora.
    Connections {
        target: Plasmoid
        function onActivated() {
            if (!carregaApps.active) carregaApps.active = true      // ao carregar, ele já abre
            else if (carregaApps.item) carregaApps.item.alternar()
        }
    }
    Loader {
        id: carregaApps
        active: false
        sourceComponent: Component { Apps { doca: janela; esc: raiz.esc; onAbriu: (id) => raiz.pedirMotion(id); fixados: tarefas.launcherList
            onFixar: (id, sim) => sim ? raiz.fixarEm(id, -1) : tarefas.requestRemoveLauncher("applications:" + id + ".desktop") } }
        onLoaded: item.alternar()
    }
    // fechado há um minuto: o menu (com os ícones grandes e o papel desfocado) sai da memória e é montado de novo quando pedido
    Timer { interval: 60000; running: carregaApps.status === Loader.Ready && !!carregaApps.item && !carregaApps.item.visible; onTriggered: { carregaApps.active = false; Plasmoid.aliviar() } }

    // clique no ícone de um app:
    //   fechado → abre;  minimizado ou atrás das outras → vem para a frente;  já na frente → minimiza;
    //   com várias janelas → a última usada e, a cada clique, a próxima.
    // (Para o KDE, um app com várias janelas é um "grupo", e ativar um grupo não faz nada: é preciso escolher uma.)
    // "~ : bash — Konsole" → "~ : bash"; "KCalc" → o nome do app na Athena (o mesmo que a barra de título faz)
    readonly property var nomeAntigo: /^(?:(.+?) [—–-] )?(Konsole|KWrite|Kate|KCalc|Elisa|Haruna|Marknote|KNotes|Merkuro Calendar|Falkon|Okular|Discover|Spectacle|Monitor do sistema|Dolphin|Cliente do KIO|Portal|KDialog)$/
    function semNomeAntigo(t, app) { const m = nomeAntigo.exec(t); return m ? (m[1] || app || t) : t }
    // Dois cliques seguidos valem um: abriam duas janelas, ou traziam a janela e a minimizavam em seguida.
    property string ultimoApp: ""
    property double ultimoClique: 0
    // Abriu o app, a doca cresceu (a miniatura) e o ícone do lado veio parar debaixo do mouse: outro clique, sem mexer o mouse, é no mesmo app.
    property point ondeClicou: Qt.point(-99, -99)
    property var abrindo: ({})              // app → quando foi mandado abrir (a janela demora alguns segundos num PC lento)
    function clicarNoApp(item, i, p) {
        const m = item.model, agora = Date.now(), parado = Math.abs(p.x - ondeClicou.x) + Math.abs(p.y - ondeClicou.y) < 14
        const repetido = agora - ultimoClique < (item.appId === ultimoApp ? 400 : 4000) && (item.appId === ultimoApp || parado)
        if (item.appId === ultimoApp || !repetido) { ultimoApp = item.appId; ultimoClique = agora; ondeClicou = p }
        if (repetido) return
        if (m.IsWindow !== true) {
            if (m.IsStartup === true || agora - (abrindo[item.appId] || 0) < 1800) return      // já está abrindo
            abrindo[item.appId] = agora
            tarefas.requestActivate(i)                          // o app abre na hora...
            if (!item.aberto) raiz.pedirMotion(item.appId)      // ...e o motion toca junto
            return
        }
        if (m.IsGroupParent !== true) {
            if (m.IsActive === true && m.IsMinimized !== true) tarefas.requestToggleMinimized(i)
            else tarefas.requestActivate(i)
            return
        }
        const n = m.ChildCount || 0, P = TaskManager.AbstractTasksModel
        let ativa = -1, ultima = 0, quando = -1
        for (let k = 0; k < n; ++k) {
            const j = tarefas.makeModelIndex(item.index, k)
            if (tarefas.data(j, P.IsActive) === true && tarefas.data(j, P.IsMinimized) !== true) ativa = k
            const t = Number(tarefas.data(j, P.LastActivated)) || 0
            if (t > quando) { quando = t; ultima = k }
        }
        tarefas.requestActivate(tarefas.makeModelIndex(item.index, ativa >= 0 ? (ativa + 1) % n : ultima))
    }

    // fixa um app na doca, no lugar em que foi solto (-1 = no fim)
    function fixarEm(id, posicao) {
        const u = "applications:" + id + ".desktop"
        if (tarefas.launcherPosition(u) < 0) tarefas.requestAddLauncher(u)
        console.warn("athena-doca: fixado", id, posicao)
        // Downloads volta para antes da Lixeira, que fica sempre no fim
        const antesDaLixeira = posicao < 0 && id === "athena-downloads"
        if (posicao < 0 && !antesDaLixeira) return
        Qt.callLater(() => {
            if (antesDaLixeira) for (let i = 0; i < repetidor.count; ++i) { const o = repetidor.itemAt(i); if (o && semDesktop(o.appId) === "athena-lixeira") posicao = i }
            if (posicao < 0) return
            for (let i = 0; i < repetidor.count; ++i) {
                const o = repetidor.itemAt(i)
                if (!o || semDesktop(o.appId) !== id) continue
                const alvo = Math.max(0, Math.min(repetidor.count - 1, i < posicao ? posicao - 1 : posicao))
                if (alvo !== i) { tarefas.move(i, alvo); tarefas.syncLaunchers() }
                return
            }
        })
    }
    Connections { target: Plasmoid; function onFixarPedido(id, posicao) { raiz.fixarEm(id, posicao) } function onTirarPedido(id) { tarefas.requestRemoveLauncher("applications:" + id + ".desktop") } }
    Binding { target: Plasmoid; property: "fixados"; value: tarefas.launcherList }

    TaskManager.TasksModel {
        id: tarefas
        groupMode: TaskManager.TasksModel.GroupApplications
        sortMode: TaskManager.TasksModel.SortManual
        separateLaunchers: false
        launchInPlace: true
        filterByVirtualDesktop: false
        filterByScreen: false
        filterByActivity: false
        filterHidden: false     // (no Wayland, "escondida" = minimizada: ela continua na doca)
        launcherList: Plasmoid.configuration.lancadores.length > 0 ? Plasmoid.atualizar(Plasmoid.configuration.lancadores) : Plasmoid.padrao
        // fixar, tirar ou reordenar fica salvo
        onLauncherListChanged: if (launcherList.join() !== Plasmoid.padrao.join() || Plasmoid.configuration.lancadores.length > 0)
                                   Plasmoid.configuration.lancadores = launcherList
    }

    // janelas abertas (uma por janela, sem agrupar): as miniaturas depois da divisória
    TaskManager.TasksModel {
        id: janelasModel
        groupMode: TaskManager.TasksModel.GroupDisabled
        sortMode: TaskManager.TasksModel.SortManual
        separateLaunchers: true
        filterByVirtualDesktop: false
        filterByScreen: false
        filterByActivity: false
        filterHidden: false     // (no Wayland, "escondida" = minimizada: ela continua na doca)
    }

    Window {
        id: janela
        visible: false
        transientParent: null
        color: "transparent"
        flags: Qt.FramelessWindowHint | Qt.WindowDoesNotAcceptFocus

        // zoom da doca: as medidas do desenho aprovado ("Barra e doca") × zoom, arredondadas para pixels inteiros.
        // No desenho anterior o Renan pediu 15% a mais; o desenho novo já foi aprovado no tamanho dele (zoom 1).
        readonly property real zoom: 1.0
        readonly property int ic: Math.round(52 * zoom)          // ícone: 52 → 60
        readonly property int vao: Math.round(15 * zoom)         // entre os itens: 15 → 17
        readonly property int padV: Math.round(12 * zoom)        // em cima e embaixo dos ícones: 12 → 14
        readonly property int padH: Math.round(14 * zoom)        // nos lados: 14 → 16
        readonly property int raio: Math.round(22 * zoom)        // cantos da caixa: 22 → 25
        readonly property int lado: Math.round(40 * zoom)        // espaço da sombra nos lados
        readonly property int topo: Math.round(44 * zoom)        // em cima (sombra, nome do app e título da janela)
        readonly property int folga: Math.round(12 * zoom)       // da borda de baixo da tela
        // miniaturas das janelas: 68 × 45 (86 × 57 com o mouse em cima), cantos de 6, ícone do app de 20 no canto
        readonly property int miniL: Math.round(68 * zoom)
        readonly property int miniA: Math.round(45 * zoom)
        readonly property int miniL2: Math.round(86 * zoom)
        readonly property int miniA2: Math.round(57 * zoom)
        readonly property int selo: Math.round(20 * zoom)

        // a janela tem a largura da tela (a caixa cresce e encolhe dentro dela sem refazer a janela);
        // só a caixa recebe clique, desfoque e saturação
        width: Screen.width > 0 ? Screen.width : caixa.width + 2 * lado
        height: topo + caixa.height + folga

        // diz ao KWin onde está a miniatura de cada janela: na hora e de novo quando as animações da doca assentam
        function avisarKWin() { if (!avisoJa.running) avisoJa.start(); avisoFim.restart() }
        function publicarTodas() { for (let i = 0; i < janelasRep.count; ++i) { const it = janelasRep.itemAt(i); if (it) it.publicar() } }
        Timer { id: avisoJa; interval: 30; onTriggered: janela.publicarTodas() }
        Timer { id: avisoFim; interval: 350; onTriggered: janela.publicarTodas() }

        function reforma() { Plasmoid.forma(janela, Qt.rect(caixa.x, caixa.y, caixa.width, caixa.height), janela.raio) }
        onWidthChanged: { reforma(); conferir.restart() }
        onHeightChanged: reforma()
        // ao trocar o tamanho dos textos ou a resolução, o KWin às vezes devolve a largura antiga e a doca ficava fora do meio
        readonly property int telaL: Screen.width
        onTelaLChanged: conferir.restart()
        Timer {
            id: conferir; interval: 250
            onTriggered: if (Screen.width > 0 && janela.width !== Screen.width) { janela.width = Qt.binding(() => Screen.width > 0 ? Screen.width : caixa.width + 2 * janela.lado); if (++janela.acertos < 8) restart() } else janela.acertos = 0
        }
        property int acertos: 0
        Component.onCompleted: {
            Plasmoid.preparar(janela, caixa.height + folga)
            raiz.comImagens = true
            reforma()
            visible = true
        }
        // a doca é uma janela para o KWin: se algo mandar fechar "todas as janelas", ela volta sozinha
        onVisibleChanged: if (!visible) voltar.restart()
        Timer { id: voltar; interval: 400; onTriggered: if (!janela.visible) { Plasmoid.preparar(janela, caixa.height + folga); janela.visible = true; janela.reforma() } }

        // sombra do desenho (0 0 0 1px rgba(0,0,0,.10), 0 8px 30px rgba(0,0,0,.12)), só por fora da caixa
        Item {
            id: fonteSombra
            anchors.fill: parent; visible: false
            Rectangle { x: caixa.x; y: caixa.y; width: caixa.width; height: caixa.height; radius: janela.raio; color: "black" }
        }
        Item {
            id: furo
            anchors.fill: parent; visible: false
            layer.enabled: true
            Rectangle { x: caixa.x; y: caixa.y; width: caixa.width; height: caixa.height; radius: janela.raio; color: "black" }
        }
        MultiEffect {
            anchors.fill: parent
            source: fonteSombra
            shadowEnabled: true
            shadowColor: Qt.rgba(0, 0, 0, 0.12)
            shadowVerticalOffset: Math.round(8 * janela.zoom)
            blurMax: Math.round(30 * janela.zoom)
            shadowBlur: 1.0
            maskEnabled: true
            maskSource: furo
            maskInverted: true
            autoPaddingEnabled: false
        }

        Rectangle {
            id: caixa
            x: Math.round((janela.width - width) / 2)
            y: janela.topo
            onXChanged: { Qt.callLater(janela.reforma); janela.avisarKWin() }
            onWidthChanged: { Qt.callLater(janela.reforma); janela.avisarKWin() }
            width: linha.width + 2 * janela.padH
            height: janela.ic + 2 * janela.padV
            radius: janela.raio
            // vidro bem transparente: o papel de parede passa com as cores (o KWin desfoca e satura atrás)
            color: raiz.esc ? Qt.rgba(28 / 255, 28 / 255, 34 / 255, 0.34) : Qt.rgba(1, 1, 1, 0.16)
            Behavior on width { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }
            Rectangle {
                // contorno de fora (rgba(0,0,0,.10))
                anchors.fill: parent; anchors.margins: -1; radius: janela.raio + 1
                color: "transparent"; border.width: 1; border.color: Qt.rgba(0, 0, 0, 0.10)
            }
            Rectangle {
                // brilho da borda de dentro
                anchors.fill: parent; radius: janela.raio
                color: "transparent"; border.width: 1
                border.color: raiz.esc ? Qt.rgba(1, 1, 1, 0.14) : Qt.rgba(1, 1, 1, 0.34)
            }
            HoverHandler { id: sobre; onHoveredChanged: raiz.sobreDoca = hovered }

            // ── soltar na doca ──
            // um programa (do menu de apps, da área de trabalho ou do Arquivos) fica fixado onde a barrinha mostra;
            // arquivos: em cima de um app abrem com ele, na Lixeira vão para a lixeira, em Downloads vão para lá
            DropArea {
                id: soltar
                anchors.fill: parent
                z: 5
                keys: ["text/uri-list"]
                property bool programas: false
                property int posicao: -1        // onde o programa vai entrar
                property real xBarra: 0
                property Item alvo: null        // app, Lixeira ou Downloads debaixo dos arquivos
                function limpar() { posicao = -1; alvo = null; programas = false }
                function olhar(x) {
                    alvo = null; posicao = -1
                    for (const r of [repetidorFim, repetidor]) for (let i = 0; i < r.count; ++i) {
                        const o = r.itemAt(i)
                        if (!o || !o.visible) continue
                        const p = o.mapToItem(caixa, 0, 0).x
                        if (!programas && x >= p - janela.vao / 2 && x <= p + o.width + janela.vao / 2) { alvo = o; return }
                    }
                    if (!programas) return
                    let ultimo = null
                    for (let i = 0; i < repetidor.count; ++i) {
                        const o = repetidor.itemAt(i)
                        if (!o || !o.visible) continue
                        const p = o.mapToItem(caixa, 0, 0).x
                        if (x < p + o.width / 2) { posicao = i; xBarra = p - janela.vao / 2; return }
                        ultimo = o
                    }
                    posicao = repetidor.count; xBarra = ultimo ? ultimo.mapToItem(caixa, 0, 0).x + ultimo.width + janela.vao / 2 : janela.padH
                }
                onEntered: (d) => { programas = Plasmoid.saoProgramas(d.urls); olhar(d.x) }
                onPositionChanged: (d) => olhar(d.x)
                onExited: limpar()
                onDropped: (d) => {
                    olhar(d.x)
                    const urls = d.urls
                    if (programas) Plasmoid.fixarSoltos(urls, posicao)
                    else if (alvo) {
                        const id = raiz.semDesktop(alvo.appId)
                        if (id === "athena-lixeira") Plasmoid.levarPara(urls, "lixeira")
                        else if (id === "athena-downloads") Plasmoid.levarPara(urls, "downloads")
                        else tarefas.requestOpenUrls(tarefas.makeModelIndex(alvo.index), urls)
                    }
                    d.accept(Qt.CopyAction)     // quem trouxe não apaga nada: mover, aqui, é a doca que faz
                    limpar()
                }
            }
            Rectangle {
                // onde o programa vai entrar
                visible: soltar.containsDrag && soltar.posicao >= 0
                x: Math.round(soltar.xBarra - width / 2); y: janela.padV
                width: 3; height: janela.ic; radius: 1.5
                color: raiz.esc ? Qt.rgba(1, 1, 1, 0.85) : Qt.rgba(1, 1, 1, 0.95)
                border.width: 1; border.color: Qt.rgba(0, 0, 0, 0.12)
                Behavior on x { NumberAnimation { duration: 90 * raiz.fatorAnim; easing.type: Easing.OutCubic } }
            }
            Rectangle {
                // o app (ou lugar) que vai receber os arquivos
                visible: soltar.containsDrag && soltar.alvo !== null
                readonly property real xa: soltar.alvo ? soltar.alvo.mapToItem(caixa, 0, 0).x : 0
                x: xa - 6; y: janela.padV - 6; width: janela.ic + 12; height: width; radius: Math.round(17 * janela.zoom)
                color: Qt.rgba(1, 1, 1, raiz.esc ? 0.18 : 0.38)
            }

            Row {
                id: linha
                x: janela.padH; y: janela.padV
                height: janela.ic
                spacing: janela.vao
                Row {
                    id: fila
                    readonly property bool fim: false
                    spacing: janela.vao
                    move: Transition { NumberAnimation { properties: "x"; duration: 180; easing.type: Easing.OutCubic } }
                    Repeater {
                        id: repetidor
                        model: tarefas
                        onItemAdded: raiz.versaoIcones++
                        onItemRemoved: raiz.versaoIcones++
                        delegate: iconeApp
                    }
                }
                Rectangle {
                    // divisória (só quando há janela aberta)
                    visible: janelasRep.visiveis > 0
                    width: 1; height: Math.round(48 * janela.zoom)
                    y: Math.round((janela.ic - height) / 2)
                    color: raiz.esc ? Qt.rgba(1, 1, 1, 0.18) : Qt.rgba(28 / 255, 31 / 255, 38 / 255, 0.16)
                }
                Row {
                    id: miniaturas
                    visible: janelasRep.visiveis > 0
                    height: janela.ic
                    spacing: janela.vao
                    Repeater {
                        id: janelasRep
                        property int visiveis: 0
                        function contar() {
                            let n = 0
                            for (let i = 0; i < count; ++i) { const it = itemAt(i); if (it && it.ehJanela) ++n }
                            visiveis = n
                            anotador.restart()
                            janela.avisarKWin()
                        }
                        // posição de cada miniatura no registro (o teste passa o mouse nelas), depois que a fila assenta
                        property Timer anotador: Timer {
                            interval: 600
                            onTriggered: {
                                let xs = []
                                for (let i = 0; i < janelasRep.count; ++i) {
                                    const it = janelasRep.itemAt(i)
                                    if (it && it.ehJanela) xs.push(Math.round(it.mapToItem(null, it.width / 2, 0).x) + ":" + it.model.AppId)
                                }
                                console.warn("athena-doca: miniaturas " + xs.join(" ") + " topo=" + Math.round(Screen.height - janela.height + caixa.y))
                            }
                        }
                        model: janelasModel
                        onItemAdded: Qt.callLater(contar)
                        onItemRemoved: Qt.callLater(contar)
                        delegate: miniatura
                    }
                }
                Row {
                    id: filaFim
                    readonly property bool fim: true
                    spacing: janela.vao
                    Repeater {
                        id: repetidorFim
                        model: tarefas
                        onItemAdded: raiz.versaoIcones++
                        onItemRemoved: raiz.versaoIcones++
                        delegate: iconeApp
                    }
                }
            }

            // motions tocando, por cima do ícone de cada app (ver emMotion). O ícone parado continua por baixo
            // (com a sombra dele); o motion entra e sai suave sobre ele.
            Repeater {
                model: ativos
                delegate: Motions.IconeMotion {
                    id: anim
                    required property string app
                    width: janela.ic; height: janela.ic
                    // segue o ícone do app (ele pode ser refeito ou mudar de lugar no meio do motion)
                    readonly property Item alvo: { raiz.versaoIcones; return raiz.iconeDe(anim.app) }
                    x: { linha.width; fila.width; return alvo ? alvo.mapToItem(caixa, 0, 0).x : -200 }
                    y: linha.y
                    visible: alvo !== null
                    icone: raiz.motionDe(anim.app)
                    animacoes: raiz.animacoes
                    onTerminou: { console.warn("athena-motion: travadas", anim.app, anim.travadas); Qt.callLater(raiz.fimMotion, anim.app) }
                    Component.onCompleted: tocar()
                }
            }
        }

        // ── ícone de app (o mesmo para os apps e para Downloads/Lixeira no fim) ──
        Component {
            id: iconeApp
            Item {
                id: item
                required property int index
                required property var model
                width: janela.ic; height: janela.ic
                readonly property bool aberto: model.IsWindow === true || model.IsStartup === true
                readonly property bool fixo: model.IsLauncher === true || model.HasLauncher === true
                readonly property string appId: model.AppId || ""
                readonly property url lancador: model.LauncherUrlWithoutIcon || ""
                readonly property bool noFim: parent ? parent.fim === true : false
                // cada app aparece numa fila só: Downloads e Lixeira na do fim, o resto na principal.
                // Modo Clássico: só os apps com ícone clássico ficam fixados à vista; os outros aparecem só abertos
                // (a lixeira fica sempre: é um lugar, não um app)
                visible: raiz.ehDoFim(appId) === noFim
                         && (!Plasmoid.classico || aberto || raiz.semDesktop(appId) === "athena-lixeira"
                             || (raiz.versaoIcones >= 0 && Plasmoid.temClassico(raiz.semDesktop(appId))))

                Item {
                    id: icone
                    width: janela.ic; height: janela.ic
                    // ícones simples: afunda um pouco ao apertar e volta com um leve quique ao soltar
                    // (ScaleAnimator roda na linha de desenho: fluido mesmo com o app abrindo)
                    readonly property bool afundado: !raiz.iconesAnimados && area.pressed && (area.pressedButtons & Qt.LeftButton) && !area.arrastando
                    onAfundadoChanged: {
                        if (afundado) { volta.stop(); quique.stop(); desce.restart() }
                        else if (!quique.running) { desce.stop(); volta.restart() }
                    }
                    function pular() { desce.stop(); volta.stop(); quique.restart() }
                    ScaleAnimator { id: desce; target: icone; to: 0.86; duration: 110 * raiz.fatorAnim; easing.type: Easing.OutQuad }
                    ScaleAnimator { id: volta; target: icone; to: 1.0; duration: 340 * raiz.fatorAnim; easing.type: Easing.OutBack; easing.overshoot: 2.2 }
                    SequentialAnimation {
                        id: quique        // aberto por outro caminho (menu de apps): o mesmo toque, sem o dedo
                        ScaleAnimator { target: icone; from: 1.0; to: 0.86; duration: 110 * raiz.fatorAnim; easing.type: Easing.OutQuad }
                        ScaleAnimator { target: icone; to: 1.0; duration: 340 * raiz.fatorAnim; easing.type: Easing.OutBack; easing.overshoot: 2.2 }
                    }
                    Connections {
                        target: raiz
                        function onTocarZoom(id) { if (item.visible && id === raiz.semDesktop(item.appId) && !icone.afundado && !volta.running) icone.pular() }
                    }
                    readonly property bool doTema: Plasmoid.conhecido(item.appId)
                    readonly property bool comSombra: { raiz.versaoArte; return Plasmoid.comSombra(item.appId) }
                    // a sombra fica numa camada por dentro: o zoom (ScaleAnimator) age no item de fora, sem camada
                    Item {
                        anchors.fill: parent
                        Image {
                            anchors.fill: parent
                            visible: icone.doTema
                            source: raiz.comImagens && icone.doTema && item.visible ? "image://athena-app/" + item.appId + "#" + raiz.versaoArte : ""
                            onStatusChanged: if (status === Image.Error) console.warn("athena-doca: ícone sem desenho " + item.appId)
                            sourceSize: Qt.size(janela.ic * Screen.devicePixelRatio, janela.ic * Screen.devicePixelRatio)
                            asynchronous: false     // na mesma linha do Plasma, como no menu: o leitor de ícones do KDE não aceita duas
                            smooth: true
                        }
                        Kirigami.Icon {
                            anchors.fill: parent
                            visible: !icone.doTema
                            // a lixeira troca sozinha entre vazia e cheia (o tema de ícones traz os dois desenhos)
                            source: raiz.semDesktop(item.appId) === "athena-lixeira"
                                    ? (Plasmoid.lixeiraCheia ? "user-trash-full" : "user-trash") : item.model.decoration
                            roundToIconSize: false
                        }
                        // os ícones do tema já trazem a sombra no desenho (molde); só os de fora ganham esta
                        layer.enabled: !icone.comSombra
                        layer.effect: MultiEffect {
                            shadowEnabled: true
                            shadowColor: Qt.rgba(15 / 255, 20 / 255, 40 / 255, 0.22)
                            shadowVerticalOffset: Math.round(3 * janela.zoom)
                            blurMax: Math.round(10 * janela.zoom)
                            shadowBlur: 0.5
                        }
                    }
                }
                Rectangle {
                    // pontinho de app aberto: 4 → 5 px, centrado embaixo do ícone (desenho: 9 px abaixo do ícone)
                    width: Math.round(4 * janela.zoom); height: width; radius: width / 2
                    x: (janela.ic - width) / 2; y: janela.ic + Math.round(9 * janela.zoom) - width
                    color: raiz.esc ? Qt.rgba(1, 1, 1, 0.8) : Qt.rgba(30 / 255, 34 / 255, 44 / 255, 0.55)
                    visible: item.aberto
                }

                // nome do app em cima do ícone ao parar o mouse
                Rectangle {
                    id: nome
                    visible: area.containsMouse && !raiz.comDedo && !area.arrastando && dica.ativo && !menu.aberto
                    anchors.horizontalCenter: icone.horizontalCenter
                    y: -Math.round(13 * janela.zoom) - height
                    width: rotulo.implicitWidth + Math.round(20 * janela.zoom); height: Math.round(26 * janela.zoom)
                    radius: Math.round(8 * janela.zoom)
                    color: raiz.esc ? Qt.rgba(30 / 255, 32 / 255, 42 / 255, 0.92) : Qt.rgba(1, 1, 1, 0.92)
                    border.width: 1; border.color: Qt.rgba(0, 0, 0, 0.08)
                    Text {
                        id: rotulo
                        anchors.centerIn: parent
                        text: item.model.AppName || item.model.display || ""
                        color: raiz.esc ? "#F2F4F8" : "#1C1F26"
                        font.family: "Inter"; font.pixelSize: Math.round(12 * janela.zoom); font.weight: 500
                    }
                }
                Timer { id: dica; property bool ativo: false; interval: 350; onTriggered: ativo = true }

                MouseArea {
                    id: area
                    anchors.fill: parent
                    hoverEnabled: true
                    acceptedButtons: Qt.LeftButton | Qt.MiddleButton | Qt.RightButton
                    property bool arrastando: false
                    property bool arrastou: false
                    property real x0: 0
                    property real y0: 0
                    // com o dedo, só muda de lugar o ícone que foi segurado antes (um quarto de segundo parado): o dedo que escorrega não faz nada
                    property bool dedo: false
                    property bool escorregou: false
                    property double desceu: 0
                    onContainsMouseChanged: { dica.ativo = false; if (containsMouse) dica.restart(); else dica.stop() }
                    onPressed: (m) => { x0 = m.x; y0 = m.y; arrastando = arrastou = escorregou = false; dedo = m.source !== Qt.MouseEventNotSynthesized; raiz.quemE(m, area); desceu = Date.now() }
                    onPositionChanged: (m) => {
                        raiz.quemE(m, area)
                        if (!pressed || !(pressedButtons & Qt.LeftButton)) return
                        if (dedo && !arrastando) {
                            if (Math.abs(m.x - x0) + Math.abs(m.y - y0) > 18 && Date.now() - desceu < 260) escorregou = arrastou = true
                            if (escorregou) return
                        }
                        if (item.noFim) return
                        if (!arrastando && Math.abs(m.x - x0) > 14) arrastando = arrastou = true
                        if (!arrastando) return
                        // arrastar para os lados reordena a doca: vai para o lugar do ícone visível mais perto
                        const px = item.mapToItem(fila, m.x, 0).x
                        let alvo = item.index, melhor = 1e9
                        for (let i = 0; i < repetidor.count; ++i) {
                            const o = repetidor.itemAt(i)
                            if (!o || !o.visible) continue
                            const d = Math.abs(o.x + o.width / 2 - px)
                            if (d < melhor) { melhor = d; alvo = i }
                        }
                        if (alvo !== item.index) tarefas.move(item.index, alvo)
                    }
                    onReleased: { if (arrastando) { arrastando = false; tarefas.syncLaunchers() } }
                    onClicked: (m) => {
                        if (arrastou) return
                        const i = tarefas.makeModelIndex(item.index)
                        if (m.button === Qt.MiddleButton) tarefas.requestNewInstance(i)
                        else if (m.button === Qt.RightButton) menu.abrir(item)
                        else {
                            const p = area.mapToItem(null, m.x, m.y)
                            raiz.clicarNoApp(item, i, Qt.point(p.x, p.y - janela.height))
                            if (carregaApps.item && carregaApps.item.aberto) carregaApps.item.fechar()
                        }
                    }
                }
            }
        }

        // ── miniatura de uma janela aberta ──
        // Ao vivo só quando precisa: com o mouse em cima da doca, e por um instante quando a janela abre ou deixa de
        // ser a ativa (aí a imagem é guardada). No resto do tempo fica a imagem parada: nada de vídeo rodando à toa.
        Component {
            id: miniatura
            Item {
                id: mini
                required property int index
                required property var model
                readonly property bool ehJanela: model.IsWindow === true
                visible: ehJanela
                readonly property bool grande: toque.containsMouse && !raiz.comDedo && !menuJanela.aberto
                width: mini.grande ? janela.miniL2 : janela.miniL
                height: mini.grande ? janela.miniA2 : janela.miniA
                y: janela.ic - height
                Behavior on width { NumberAnimation { duration: 140 * raiz.fatorAnim; easing.type: Easing.OutCubic } }
                Behavior on height { NumberAnimation { duration: 140 * raiz.fatorAnim; easing.type: Easing.OutCubic } }
                onEhJanelaChanged: Qt.callLater(janelasRep.contar)

                readonly property string uuid: model.WinIdList && model.WinIdList.length > 0 ? String(model.WinIdList[0]) : ""
                readonly property rect geo: model.Geometry || Qt.rect(0, 0, 16, 10)
                readonly property string titulo: {
                    const a = model.AppName || ""
                    const t = raiz.semNomeAntigo(model.display || "", a)
                    return !a || t.indexOf(a) >= 0 ? t : a + " — " + t
                }

                // a foto: quando a janela abre, quando deixa de ser a da frente e, com o mouse na doca, uma vez (na miniatura
                // que está embaixo dele, a cada segundo). Minimizada, fica a última
                property int vez: 0
                readonly property bool minimizada: model.IsMinimized === true
                function fotografar() { if (ehJanela && !minimizada && uuid !== "") Plasmoid.miniaturas.fotografar(uuid, Math.round(Math.max(janela.miniL2 * Math.max(1, geo.width / geo.height * janela.miniA2 / janela.miniL2), janela.miniA2) * 2 * Screen.devicePixelRatio)) }
                Connections { target: Plasmoid.miniaturas; function onFotografada(j) { if (j === mini.uuid) mini.vez++ } }
                Connections { target: raiz; function onSobreDocaChanged() { if (raiz.sobreDoca) mini.fotografar() } }
                Timer { id: abriu; property int n: 0; interval: 500; repeat: true; onTriggered: { mini.fotografar(); interval = 1400; if (++n > 1) stop() } }       // a abertura tem animação e muitos apps ainda estão montando a tela
                Timer { interval: 1000; repeat: true; running: mini.grande && !mini.minimizada; onTriggered: mini.fotografar() }
                Component.onCompleted: Qt.callLater(() => abriu.start())
                Component.onDestruction: if (uuid) Plasmoid.miniaturas.esquecer(uuid)
                readonly property bool ativa: model.IsActive === true
                onAtivaChanged: if (!ativa) fotografar()

                // sombra (0 2px 6px rgba(0,0,0,.18))
                Rectangle {
                    id: fonteSombraMini
                    anchors.fill: parent; radius: 6; color: "black"; visible: false
                }
                MultiEffect {
                    source: fonteSombraMini
                    anchors.fill: parent
                    shadowEnabled: true
                    shadowColor: Qt.rgba(0, 0, 0, 0.18)
                    shadowVerticalOffset: Math.round(2 * janela.zoom)
                    blurMax: Math.round(6 * janela.zoom) * 2
                    shadowBlur: 0.5
                }
                Item {
                    id: quadro
                    anchors.fill: parent
                    layer.enabled: true
                    layer.effect: MultiEffect {
                        maskEnabled: true
                        maskSource: mascara
                        maskThresholdMin: 0.5
                        maskSpreadAtMin: 1.0
                    }
                    Rectangle {
                        // enquanto não há imagem: o ícone do app num cartão
                        anchors.fill: parent
                        color: raiz.esc ? "#2C2E38" : "#F4F4F7"
                        Image {
                            anchors.centerIn: parent
                            width: Math.round(parent.height * 0.55); height: width
                            source: raiz.comImagens ? "image://athena-app/" + raiz.semDesktop(mini.model.AppId) + "#" + raiz.versaoArte : ""
                            sourceSize: Qt.size(width * 2, height * 2)
                            visible: parada.status !== Image.Ready
                        }
                    }
                    Image {
                        id: parada
                        anchors.fill: parent
                        fillMode: Image.PreserveAspectCrop
                        source: mini.vez > 0 ? "image://athena-janela/" + encodeURIComponent(mini.uuid) + "?" + mini.vez : ""
                        cache: false; asynchronous: false
                        visible: status === Image.Ready
                        smooth: true; mipmap: true
                    }
                }
                Item {
                    id: mascara
                    anchors.fill: parent; visible: false
                    layer.enabled: true
                    Rectangle { anchors.fill: parent; radius: Math.round(6 * janela.zoom); color: "black" }
                }
                Rectangle {
                    // contorno (0 0 0 1px rgba(0,0,0,.12))
                    anchors.fill: parent; anchors.margins: -1; radius: Math.round(6 * janela.zoom) + 1
                    color: "transparent"; border.width: 1; border.color: Qt.rgba(0, 0, 0, 0.12)
                }
                Image {
                    // ícone do app no canto (20 px, 5 px para fora)
                    width: janela.selo; height: janela.selo
                    x: parent.width - width + Math.round(5 * janela.zoom)
                    y: parent.height - height + Math.round(5 * janela.zoom)
                    source: raiz.comImagens ? "image://athena-app/" + raiz.semDesktop(mini.model.AppId) + "#" + raiz.versaoArte : ""
                    sourceSize: Qt.size(width * 2, height * 2)
                    smooth: true
                    layer.enabled: true
                    layer.effect: MultiEffect {
                        shadowEnabled: true
                        shadowColor: Qt.rgba(0, 0, 0, 0.3)
                        shadowVerticalOffset: 1
                        blurMax: 4
                        shadowBlur: 0.5
                    }
                }
                // título da janela em cima, com o mouse
                Rectangle {
                    visible: mini.grande && dicaJanela.ativo
                    anchors.horizontalCenter: parent.horizontalCenter
                    y: -Math.round(18 * janela.zoom) - height
                    width: Math.min(rotuloJanela.implicitWidth, Math.round(360 * janela.zoom)) + Math.round(20 * janela.zoom)
                    height: Math.round(27 * janela.zoom)
                    radius: Math.round(8 * janela.zoom)
                    color: raiz.esc ? Qt.rgba(30 / 255, 32 / 255, 42 / 255, 0.92) : Qt.rgba(1, 1, 1, 0.92)
                    border.width: 1; border.color: Qt.rgba(0, 0, 0, 0.08)
                    Text {
                        id: rotuloJanela
                        anchors.centerIn: parent
                        width: Math.min(implicitWidth, Math.round(360 * janela.zoom))
                        elide: Text.ElideRight
                        text: mini.titulo
                        color: raiz.esc ? "#F2F4F8" : "#1C1F26"
                        font.family: "Inter"; font.pixelSize: Math.round(12.5 * janela.zoom); font.weight: 500
                    }
                }
                Timer { id: dicaJanela; property bool ativo: false; interval: 250; onTriggered: ativo = true }

                // a janela minimiza para cá (o KWin anima até a miniatura). Quem chama é a doca (avisarKWin), sempre que
                // algo muda de lugar: a caixa cresce e encolhe pelo meio, e aí a miniatura anda sem o "x" dela mudar
                function publicar() {
                    if (index < 0 || !ehJanela) return
                    const p = mini.mapToItem(null, 0, 0)
                    janelasModel.requestPublishDelegateGeometry(janelasModel.makeModelIndex(index),
                        Qt.rect(Screen.virtualX + (Screen.width - janela.width) / 2 + p.x, Screen.virtualY + Screen.height - janela.height + p.y, janela.miniL, janela.miniA), mini)
                }
                onXChanged: janela.avisarKWin()
                onWidthChanged: janela.avisarKWin()
                onIndexChanged: janela.avisarKWin()

                MouseArea {
                    id: toque
                    anchors.fill: parent
                    hoverEnabled: true
                    acceptedButtons: Qt.LeftButton | Qt.MiddleButton | Qt.RightButton
                    onPressed: (m) => raiz.quemE(m, toque)
                    onPositionChanged: (m) => raiz.quemE(m, toque)
                    onContainsMouseChanged: { dicaJanela.ativo = false; if (containsMouse) dicaJanela.restart(); else dicaJanela.stop() }
                    onClicked: (m) => {
                        const i = janelasModel.makeModelIndex(mini.index)
                        if (m.button === Qt.MiddleButton) janelasModel.requestClose(i)
                        else if (m.button === Qt.RightButton) menuJanela.abrir(mini)
                        else if (mini.ativa) janelasModel.requestToggleMinimized(i)    // a da frente: some para cá
                        else janelasModel.requestActivate(i)
                        if (carregaApps.item && carregaApps.item.aberto) carregaApps.item.fechar()
                    }
                }
            }
        }

        // menu do botão direito numa miniatura
        PlasmaExtras.Menu {
            id: menuJanela
            property bool aberto: false
            property var alvo: null
            onStatusChanged: aberto = (status === PlasmaExtras.Menu.Open)
            function abrir(m) {
                alvo = m
                minimizar.text = m.model.IsMinimized === true ? "Mostrar" : "Minimizar"
                visualParent = m
                openRelative()
            }
            placement: PlasmaExtras.Menu.TopPosedLeftAlignedPopup
            PlasmaExtras.MenuItem {
                id: minimizar
                Component.onCompleted: if (action) action.objectName = "desenho:minimizar"
                onClicked: janelasModel.requestToggleMinimized(janelasModel.makeModelIndex(menuJanela.alvo.index))
            }
            PlasmaExtras.MenuItem { separator: true }
            PlasmaExtras.MenuItem {
                text: "Fechar janela"
                Component.onCompleted: if (action) action.objectName = "desenho:fechar"
                onClicked: janelasModel.requestClose(janelasModel.makeModelIndex(menuJanela.alvo.index))
            }
        }

        // menu do botão direito: abrir outra janela, fixar/tirar da doca, fechar
        PlasmaExtras.Menu {
            id: menu
            property bool aberto: false
            property var alvo: null
            onStatusChanged: aberto = (status === PlasmaExtras.Menu.Open)
            function abrir(it) {
                alvo = it
                novaJanela.visible = it.aberto && it.fixo
                abrirApp.visible = !it.aberto
                fixar.text = it.fixo ? "Remover da doca" : "Manter na doca"
                fixar.visible = it.lancador.toString() !== "" && String(it.lancador).indexOf("athena-lixeira") < 0   // (tirar a Lixeira: Configurações, Doca)
                fechar.visible = it.aberto
                esvaziar.visible = String(it.lancador).indexOf("athena-lixeira") >= 0; esvaziar.enabled = Plasmoid.lixeiraCheia
                visualParent = it
                openRelative()
            }
            placement: PlasmaExtras.Menu.TopPosedLeftAlignedPopup
            PlasmaExtras.MenuItem {
                Component.onCompleted: if (action) action.objectName = "desenho:abrir"
                id: abrirApp; text: "Abrir"
                onClicked: tarefas.requestActivate(tarefas.makeModelIndex(menu.alvo.index))
            }
            PlasmaExtras.MenuItem {
                Component.onCompleted: if (action) action.objectName = "desenho:janela"
                id: novaJanela; text: "Nova janela"
                onClicked: tarefas.requestNewInstance(tarefas.makeModelIndex(menu.alvo.index))
            }
            PlasmaExtras.MenuItem {
                Component.onCompleted: if (action) action.objectName = "desenho:pino"
                id: fixar
                onClicked: {
                    if (menu.alvo.fixo) tarefas.requestRemoveLauncher(menu.alvo.lancador)
                    else tarefas.requestAddLauncher(menu.alvo.lancador)
                }
            }
            PlasmaExtras.MenuItem { separator: true; visible: fechar.visible }
            PlasmaExtras.MenuItem {
                Component.onCompleted: if (action) action.objectName = "desenho:fechar"
                id: fechar; text: "Fechar"
                onClicked: tarefas.requestClose(tarefas.makeModelIndex(menu.alvo.index))
            }
            PlasmaExtras.MenuItem {
                Component.onCompleted: if (action) action.objectName = "desenho:lixeira"
                id: esvaziar; text: "Esvaziar Lixeira…"
                onClicked: Plasmoid.esvaziarLixeira()
            }
            PlasmaExtras.MenuItem { separator: true }
            PlasmaExtras.MenuItem {
                text: "Ícones animados"
                checkable: true
                checked: raiz.iconesAnimados
                onClicked: Plasmoid.configuration.iconesAnimados = !Plasmoid.configuration.iconesAnimados
            }
        }
    }
}
