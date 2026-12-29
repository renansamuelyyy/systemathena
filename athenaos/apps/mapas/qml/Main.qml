import QtQuick
import Qt.labs.platform as Plataforma
import QtWebEngine
import QtQuick.Window

Moldura {
    id: jan
    title: "Mapas"
    comLateral: false

    // ── barra de cima
    Plataforma.MenuBar {
        Plataforma.Menu { title: "Mapa"
            Plataforma.MenuItem { text: "Atualizar"; shortcut: "Ctrl+R"; onTriggered: web.reload() }
            Plataforma.MenuItem { text: "Abrir no navegador"; onTriggered: Qt.openUrlExternally(web.url) }
        }
        Plataforma.Menu { title: "Ir"
            Plataforma.MenuItem { text: "Voltar"; shortcut: "Alt+Left"; enabled: web.canGoBack; onTriggered: web.goBack() }
            Plataforma.MenuItem { text: "Avançar"; shortcut: "Alt+Right"; enabled: web.canGoForward; onTriggered: web.goForward() }
        }
        MenuJanela { janela: jan }
    }
    // em tela pequena (ou com escala alta) a janela nasce menor, para caber entre a barra (30) e a doca (131)
    width: Math.min(1060, Math.max(minimumWidth, (Screen.width || 4000) - 40))
    height: Math.min(700, Math.max(minimumHeight, (Screen.height || 4000) - 172))

    WebEngineProfile {
        id: perfil
        storageName: "athena-mapas"
        offTheRecord: false
        httpAcceptLanguage: "pt-BR,pt;q=0.9,en;q=0.5"
        persistentCookiesPolicy: WebEngineProfile.AllowPersistentCookies
        // cache no disco (não na memória), com limite; sem corretor ortográfico
        httpCacheType: WebEngineProfile.DiskHttpCache
        httpCacheMaximumSize: 150 * 1024 * 1024
        spellCheckEnabled: false
    }

    // minimizado: o site para de trabalhar na hora; depois de 3 min minimizado, solta a memória do site
    // (volta a carregar quando a janela reabre, no mesmo lugar do mapa)
    readonly property bool escondido: visibility === Window.Minimized || visibility === Window.Hidden
    onEscondidoChanged: {
        if (escondido) { web.lifecycleState = WebEngineView.LifecycleState.Frozen; soltar.restart() }
        else { soltar.stop(); web.lifecycleState = WebEngineView.LifecycleState.Active }
    }
    Timer { id: soltar; interval: 3 * 60 * 1000; onTriggered: if (jan.escondido) web.lifecycleState = WebEngineView.LifecycleState.Discarded }

    cabecalho: [
        Row {
            anchors.verticalCenter: parent.verticalCenter
            spacing: 6
            Repeater {
                model: [{ s: "chevron", r: 180, ok: () => web.canGoBack, f: () => web.goBack(), d: "Voltar" },
                        { s: "chevron", r: 0, ok: () => web.canGoForward, f: () => web.goForward(), d: "Avançar" }]
                delegate: Rectangle {
                    required property var modelData
                    readonly property bool ativo: modelData.ok()
                    width: 28; height: 26; radius: 7
                    color: maN.containsMouse && ativo ? Tema.seg : "transparent"
                    opacity: ativo ? 1 : .35
                    Simbolo { anchors.centerIn: parent; nome: modelData.s; tamanho: 14; cor: Tema.tx; rotation: modelData.r }
                    MouseArea { id: maN; anchors.fill: parent; hoverEnabled: true; enabled: parent.ativo; onClicked: modelData.f() }
                }
            }
            Item { width: 6; height: 1 }
            Text {
                anchors.verticalCenter: parent.verticalCenter
                text: "Mapas"
                font { family: Tema.fonte; pixelSize: 15; weight: 600 }
                color: Tema.tx
            }
            Texto { anchors.verticalCenter: parent.verticalCenter; text: web.loading ? "carregando…" : "Google Maps"; tamanho: 12.5; cor: Tema.tx2 }
        },
        Row {
            anchors { right: parent.right; verticalCenter: parent.verticalCenter }
            spacing: 8
            Acao { secundario: true; texto: "Abrir no navegador"; onClicado: Qt.openUrlExternally(web.url) }
        }
    ]

    WebEngineView {
        id: web
        anchors { left: parent.left; right: parent.right; top: parent.top; bottom: rodape.top }
        profile: perfil
        url: enderecoInicial
        // links para fora do Google Maps abrem no navegador
        onNewWindowRequested: (pedido) => Qt.openUrlExternally(pedido.requestedUrl)
        onNavigationRequested: (pedido) => {
            const u = String(pedido.url)
            if (pedido.isMainFrame && !/^https:\/\/([a-z0-9-]+\.)*(google\.[a-z.]+|gstatic\.com|googleusercontent\.com)\//.test(u) && !u.startsWith("about:")) {
                pedido.reject()
                Qt.openUrlExternally(u)
            }
        }
        // localização: pergunta antes (o site pede; a pessoa decide)
        onPermissionRequested: (permissao) => {
            if (permissao.permissionType === WebEnginePermission.PermissionType.Geolocation) faixa.pedir(permissao)
            else permissao.deny()
        }
        // barra de rolagem e menus do site no tema da Athena
        settings.scrollAnimatorEnabled: true
        settings.pluginsEnabled: false
        settings.pdfViewerEnabled: false
        backgroundColor: Tema.conteudo2
    }

    // rodapé: os cantos arredondados de baixo da janela ficam no desenho da Athena (o site é retangular)
    Rectangle {
        id: rodape
        anchors { left: parent.left; right: parent.right; bottom: parent.bottom }
        height: 26
        color: Tema.conteudo2
        Rectangle { anchors { left: parent.left; right: parent.right; top: parent.top } height: 1; color: Tema.linha6 }
        Texto { anchors.centerIn: parent; text: "O mapa, as rotas e a sua conta são do Google"; tamanho: 11.5; cor: Tema.tx3 }
    }

    // "O Google Maps quer usar a sua localização"
    Rectangle {
        id: faixa
        property var permissao: null
        function pedir(p) { permissao = p; visible = true }
        visible: false
        anchors { horizontalCenter: parent.horizontalCenter; top: parent.top; topMargin: 12 }
        width: linha.implicitWidth + 28; height: 46; radius: 12
        color: Tema.card
        border { width: 1; color: Tema.contorno }
        Row {
            id: linha
            anchors.centerIn: parent
            spacing: 12
            Text { anchors.verticalCenter: parent.verticalCenter; text: "O Google Maps quer usar a sua localização"; font { family: Tema.fonte; pixelSize: 13; weight: 500 } color: Tema.tx }
            Acao { anchors.verticalCenter: parent.verticalCenter; secundario: true; texto: "Agora não"; onClicado: { faixa.permissao.deny(); faixa.visible = false } }
            Acao { anchors.verticalCenter: parent.verticalCenter; texto: "Permitir"; onClicado: { faixa.permissao.grant(); faixa.visible = false } }
        }
    }
}
