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
        "org.kde.dolphin": "arquivos", "athena-arquivos": "arquivos", "org.kde.konsole": "terminal", "systemsettings": "configuracoes", "athena-configuracoes": "configuracoes",
        "athena-downloads": "downloads", "athena-lixeira": "lixeira", "org.kde.elisa": "musica", "org.kde.gwenview": "fotos",
        "org.kde.haruna": "videos", "org.kde.merkuro.calendar": "calendario", "org.kde.knotes": "notas", "org.kde.marknote": "notas", "org.kde.kcalc": "calculadora",
        "org.kde.discover": "loja", "org.kde.plasma-systemmonitor": "monitor", "org.kde.falkon": "navegador"
    })
    readonly property var escuros: ["fotos", "navegador", "calendario", "notas", "configuracoes", "lixeira"]
    property bool animacoes: true
    readonly property real fatorAnim: Kirigami.Units.longDuration / 200     // velocidade das animações do sistema
    // motions em andamento. O motion não fica dentro do ícone da doca: o Plasma refaz o ícone quando o app abre
    // (o lançador vira a janela aberta), e um app aberto pelo menu pode ainda nem ter ícone. Então cada motion
    // toca numa peça própria por cima da doca, seguindo a posição do ícone do app.
    property var emMotion: ({})      // app → quando começou
    property int versaoArte: 0       // muda quando a arte de algum ícone foi trocada (Configurações)
    property int versaoIcones: 0     // muda quando um ícone da doca é criado ou refeito
    Connections {
        target: Plasmoid
        function onPedidoMotion(app) { raiz.pedirMotion(app) }      // pedido pelo D-Bus (org.athena.Doca)
        function onPedidoIconesAnimados(sim) { Plasmoid.configuration.iconesAnimados = sim; console.warn("athena-doca: ícones animados", sim) }
        function onPedidoRecarregar() { raiz.versaoIcones++; raiz.versaoArte++; console.warn("athena-doca: ícones relidos") }
        function onLixeiraMudou() { raiz.versaoIcones++; raiz.versaoArte++ }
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
        if (!motionDe(id) || emMotion[id] !== undefined) return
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
        for (let i = 0; i < repetidor.count; ++i) {
            const it = repetidor.itemAt(i)
            if (it && semDesktop(it.appId) === id) return it
        }
        return null
    }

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
        sourceComponent: Component { Apps { doca: janela; esc: raiz.esc; onAbriu: (id) => raiz.pedirMotion(id) } }
        onLoaded: item.alternar()
    }

    TaskManager.TasksModel {
        id: tarefas
        groupMode: TaskManager.TasksModel.GroupApplications
        sortMode: TaskManager.TasksModel.SortManual
        separateLaunchers: false
        launchInPlace: true
        filterByVirtualDesktop: false
        filterByScreen: false
        filterByActivity: false
        filterHidden: true
        launcherList: Plasmoid.configuration.lancadores.length > 0 ? Plasmoid.configuration.lancadores : Plasmoid.padrao
        // fixar, tirar ou reordenar fica salvo
        onLauncherListChanged: if (launcherList.join() !== Plasmoid.padrao.join() || Plasmoid.configuration.lancadores.length > 0)
                                   Plasmoid.configuration.lancadores = launcherList
    }

    Window {
        id: janela
        visible: false
        transientParent: null
        color: "transparent"
        flags: Qt.FramelessWindowHint | Qt.WindowDoesNotAcceptFocus

        // zoom da doca (pedido do Renan): tudo dela 15% maior, junto — ícones, espaços, cantos, sombra, pontinho e nome.
        // As medidas abaixo são as do desenho × zoom, arredondadas para pixels inteiros (nítido a 100%).
        readonly property real zoom: 1.15
        readonly property int ic: Math.round(54 * zoom)          // ícone: 54 → 62
        readonly property int raio: Math.round(22 * zoom)        // cantos da caixa: 22 → 25
        readonly property int lado: Math.round(56 * zoom)        // espaço da sombra nos lados
        readonly property int topo: Math.round(40 * zoom)        // em cima (sombra e nome do app ao passar o mouse)
        readonly property int folga: Math.round(10 * zoom)       // da borda de baixo da tela

        width: caixa.width + 2 * lado
        height: topo + caixa.height + folga

        function reforma() { Plasmoid.forma(janela, Qt.rect(caixa.x, caixa.y, caixa.width, caixa.height), janela.raio) }
        onWidthChanged: reforma()
        onHeightChanged: reforma()
        Component.onCompleted: {
            Plasmoid.preparar(janela, caixa.height + folga)
            reforma()
            visible = true
        }

        // sombra do desenho (0 14px 34px rgba(15,20,45,.22)), só por fora da caixa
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
            shadowColor: Qt.rgba(15 / 255, 20 / 255, 45 / 255, 0.22)
            shadowVerticalOffset: Math.round(14 * janela.zoom)
            blurMax: Math.round(34 * janela.zoom)
            shadowBlur: 1.0
            maskEnabled: true
            maskSource: furo
            maskInverted: true
            autoPaddingEnabled: false
        }

        Rectangle {
            id: caixa
            x: janela.lado
            y: janela.topo
            width: fila.width + 2 * fila.x
            height: Math.round(69 * janela.zoom)          // 69 → 79
            radius: janela.raio
            color: raiz.esc ? Qt.rgba(30 / 255, 32 / 255, 42 / 255, 0.42) : Qt.rgba(1, 1, 1, 0.36)
            // contornos de 0,5 px do desenho: a 100% cobrem meio pixel → 1 px com metade da opacidade
            Rectangle {
                anchors.fill: parent; anchors.margins: -1; radius: janela.raio + 1
                color: "transparent"; border.width: 1; border.color: Qt.rgba(0, 0, 0, 0.05)
            }
            Rectangle {
                anchors.fill: parent; radius: janela.raio
                color: "transparent"; border.width: 1
                border.color: raiz.esc ? Qt.rgba(1, 1, 1, 0.07) : Qt.rgba(1, 1, 1, 0.35)
            }

            Row {
                id: fila
                x: Math.round(6 * janela.zoom); y: Math.round(5 * janela.zoom)      // 7 e 6
                spacing: Math.round(4 * janela.zoom)                              // 5
                move: Transition { NumberAnimation { properties: "x"; duration: 180; easing.type: Easing.OutCubic } }
                Repeater {
                    id: repetidor
                    model: tarefas
                    onItemAdded: raiz.versaoIcones++
                    onItemRemoved: raiz.versaoIcones++
                    delegate: Item {
                        id: item
                        required property int index
                        required property var model
                        width: janela.ic; height: Math.round(61 * janela.zoom)
                        readonly property bool aberto: model.IsWindow === true || model.IsStartup === true
                        readonly property bool fixo: model.IsLauncher === true || model.HasLauncher === true
                        readonly property string appId: model.AppId || ""
                        readonly property url lancador: model.LauncherUrlWithoutIcon || ""
                        // modo Clássico: só os apps com ícone clássico ficam fixados à vista; os outros aparecem só abertos
                        // (a lixeira fica sempre: é um lugar, não um app)
                        visible: !Plasmoid.classico || aberto || raiz.semDesktop(appId) === "athena-lixeira"
                                 || (raiz.versaoIcones >= 0 && Plasmoid.temClassico(raiz.semDesktop(appId)))

                        // posição do ícone na tela: o KWin anima o minimizar até aqui
                        function publicar() {
                            if (typeof tarefas === "undefined" || !tarefas || index < 0) return   // o ícone já saiu da doca
                            const p = icone.mapToItem(null, 0, 0)
                            tarefas.requestPublishDelegateGeometry(tarefas.makeModelIndex(index),
                                Qt.rect(Screen.virtualX + (Screen.width - janela.width) / 2 + p.x, Screen.virtualY + Screen.height - janela.height + p.y, janela.ic, janela.ic), item)
                        }
                        onXChanged: if (aberto) Qt.callLater(publicar)
                        onAbertoChanged: if (aberto) Qt.callLater(publicar)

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
                                function onTocarZoom(id) { if (id === raiz.semDesktop(item.appId) && !icone.afundado && !volta.running) icone.pular() }
                            }
                            readonly property bool doTema: Plasmoid.conhecido(item.appId)
                            // a sombra fica numa camada por dentro: o zoom (ScaleAnimator) age no item de fora, sem camada
                            Item {
                                anchors.fill: parent
                                Image {
                                    anchors.fill: parent
                                    visible: icone.doTema
                                    source: icone.doTema ? "image://athena-app/" + item.appId + "#" + raiz.versaoArte : ""
                                    sourceSize: Qt.size(janela.ic * Screen.devicePixelRatio, janela.ic * Screen.devicePixelRatio)
                                    asynchronous: true      // ícone refeito (app abrindo) não segura a linha principal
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
                                layer.enabled: !icone.doTema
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
                            // pontinho de app aberto: 4 → 5 px, centrado embaixo do ícone
                            width: Math.round(4 * janela.zoom); height: width; radius: width / 2
                            x: (janela.ic - width) / 2; y: Math.round(57 * janela.zoom)
                            color: raiz.esc ? Qt.rgba(1, 1, 1, 0.8) : Qt.rgba(30 / 255, 34 / 255, 44 / 255, 0.55)
                            visible: item.aberto
                        }

                        // nome do app em cima do ícone ao parar o mouse
                        Rectangle {
                            id: nome
                            visible: area.containsMouse && !area.arrastando && dica.ativo && !menu.aberto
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
                            property real x0: 0
                            onContainsMouseChanged: { dica.ativo = false; if (containsMouse) dica.restart(); else dica.stop() }
                            onPressed: (m) => { x0 = m.x; arrastando = false }
                            onPositionChanged: (m) => {
                                if (!pressed || !(pressedButtons & Qt.LeftButton)) return
                                if (!arrastando && Math.abs(m.x - x0) > 6) arrastando = true
                                if (!arrastando) return
                                // arrastar para os lados reordena a doca
                                const px = item.mapToItem(fila, m.x, 0).x
                                const alvo = Math.max(0, Math.min(repetidor.count - 1, Math.floor(px / (janela.ic + fila.spacing))))
                                if (alvo !== item.index) tarefas.move(item.index, alvo)
                            }
                            onReleased: { if (arrastando) { arrastando = false; tarefas.syncLaunchers() } }
                            onClicked: (m) => {
                                if (arrastando) return
                                const i = tarefas.makeModelIndex(item.index)
                                if (m.button === Qt.MiddleButton) tarefas.requestNewInstance(i)
                                else if (m.button === Qt.RightButton) menu.abrir(item)
                                else {
                                    tarefas.requestActivate(i)          // o app abre na hora...
                                    if (!item.aberto) raiz.pedirMotion(item.appId)   // ...e o motion toca junto
                                    if (carregaApps.item && carregaApps.item.aberto) carregaApps.item.fechar()
                                }
                            }
                        }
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
                    x: alvo ? fila.x + alvo.x : -200
                    y: fila.y
                    visible: alvo !== null
                    icone: raiz.motionDe(anim.app)
                    animacoes: raiz.animacoes
                    onTerminou: { console.warn("athena-motion: travadas", anim.app, anim.travadas); Qt.callLater(raiz.fimMotion, anim.app) }
                    Component.onCompleted: tocar()
                }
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
                fixar.visible = it.lancador.toString() !== ""
                fechar.visible = it.aberto
                visualParent = it
                openRelative()
            }
            placement: PlasmaExtras.Menu.TopPosedLeftAlignedPopup
            PlasmaExtras.MenuItem {
                id: abrirApp; text: "Abrir"
                onClicked: tarefas.requestActivate(tarefas.makeModelIndex(menu.alvo.index))
            }
            PlasmaExtras.MenuItem {
                id: novaJanela; text: "Nova janela"
                onClicked: tarefas.requestNewInstance(tarefas.makeModelIndex(menu.alvo.index))
            }
            PlasmaExtras.MenuItem {
                id: fixar
                onClicked: {
                    if (menu.alvo.fixo) tarefas.requestRemoveLauncher(menu.alvo.lancador)
                    else tarefas.requestAddLauncher(menu.alvo.lancador)
                }
            }
            PlasmaExtras.MenuItem { separator: true; visible: fechar.visible }
            PlasmaExtras.MenuItem {
                id: fechar; text: "Fechar"
                onClicked: tarefas.requestClose(tarefas.makeModelIndex(menu.alvo.index))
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
