import QtQuick
import QtQuick.Window

// Uma foto aberta: a janela toma as cores dela. Setas passam, roda do mouse aproxima, tira de fotos embaixo.
Item {
    id: v
    property Window janela
    property int foto: -1
    property int versao: Fotos.versao
    readonly property var d: { versao; return foto >= 0 ? Fotos.dados(foto) : ({}) }
    readonly property int indice: { Grade.total; versao; return Grade.indiceDe(foto) }
    property bool info: false
    readonly property bool cheia: !!janela && janela.visibility === Window.FullScreen
    property bool aberto: false
    property rect de: Qt.rect(0, 0, 0, 0)
    property var lugar: null                    // função que diz onde a foto está no mosaico (para fechar voltando para lá)
    signal fechou()
    signal editar(int id)
    signal compartilhar(Item de, int id)
    signal aviso(string texto)
    visible: false

    property double abriuEm: 0
    function abrir(id, r) {
        foto = id; zoom = 1; mx = my = 0; abriuEm = Date.now()
        de = r && r.width > 0 ? r : Qt.rect(width / 2 - 60, height / 2 - 40, 120, 80)
        visible = true
        if (r && r.width > 0) { entrada.voltar = false; entrada.restart() } else { entrada.stop(); vai = 1 }
        aberto = true
        forceActiveFocus()
    }
    function fechar() {
        if (!aberto) return
        aberto = false; zoom = 1; mx = my = 0; tocador.active = false
        if (cheia) janela.showNormal()
        const r = lugar ? lugar(foto) : null
        if (r && r.width > 0) { de = r; entrada.voltar = true; entrada.restart() } else { sair.restart() }
        fechou()
    }
    function passar(n) {
        const k = indice + n
        if (k < 0 || k >= Grade.total) return
        trocar(Grade.idEm(k))
    }
    function trocar(id) {
        if (id === foto || id < 0) return
        antes.mostrar(quadro.x, quadro.y, quadro.width, quadro.height, zoom > 1 ? "" : v.d.mini)
        zoom = 1; mx = my = 0; tocador.active = false
        foto = id
    }
    function apagarEsta() {
        const id = foto, k = indice
        const prox = k + 1 < Grade.total ? Grade.idEm(k + 1) : k > 0 ? Grade.idEm(k - 1) : -1
        if (v.d.apagada) return
        if (prox >= 0) trocar(prox)
        Fotos.apagar([id])
        if (prox < 0) fechar()
    }
    function tecla(e) {
        const c = e.modifiers & Qt.ControlModifier
        if (e.key === Qt.Key_Escape) { cheia ? janela.showNormal() : fechar() }
        else if (e.key === Qt.Key_Backspace) fechar()
        else if (e.key === Qt.Key_Left) { if (tocador.active && e.modifiers & Qt.ShiftModifier) tocador.item.andar(-5000); else passar(-1) }
        else if (e.key === Qt.Key_Right) { if (tocador.active && e.modifiers & Qt.ShiftModifier) tocador.item.andar(5000); else passar(1) }
        else if (e.key === Qt.Key_Home) trocar(Grade.idEm(0))
        else if (e.key === Qt.Key_End) trocar(Grade.idEm(Grade.total - 1))
        else if (e.key === Qt.Key_Space) { if (v.d.video) { tocador.active ? tocador.item.alternar() : tocador.active = true } else passar(1) }
        else if (e.key === Qt.Key_Delete) { if (!Uso.repetida) apagarEsta() }
        else if (c && e.key === Qt.Key_Z) Fotos.desfazerApagar()
        else if (e.key === Qt.Key_F11) cheia ? janela.showNormal() : janela.showFullScreen()
        else if (e.key === Qt.Key_F) { if (!v.d.apagada) Fotos.favoritar([foto], !v.d.favorita) }
        else if (e.key === Qt.Key_I) info = !info
        else if (e.key === Qt.Key_E) { if (podeEditar) editar(foto) }
        else if (e.key === Qt.Key_C && c) Fotos.copiar([foto])
        else if (e.key === Qt.Key_Plus || e.key === Qt.Key_Equal) aproximar(1.4, palco.width / 2, palco.height / 2)
        else if (e.key === Qt.Key_Minus) aproximar(1 / 1.4, palco.width / 2, palco.height / 2)
        else if (e.key === Qt.Key_0) { zoom = 1; mx = my = 0 }
        else return false
        return true
    }
    Keys.onPressed: (e) => { if (tecla(e)) e.accepted = true }
    readonly property bool podeEditar: foto >= 0 && d.id !== undefined && !d.video && !d.apagada && !d.animada && d.w > 0

    // ── entrada e saída: a foto cresce do lugar dela no mosaico (e volta para lá)
    property real vai: 0
    SequentialAnimation {
        id: entrada
        property bool voltar: false
        NumberAnimation { target: v; property: "vai"; from: entrada.voltar ? 1 : 0; to: entrada.voltar ? 0 : 1; duration: entrada.voltar ? 210 : 270; easing.type: Easing.OutCubic }
        ScriptAction { script: if (entrada.voltar) { v.visible = false; v.foto = -1 } }
    }
    SequentialAnimation { id: sair; NumberAnimation { target: v; property: "vai"; to: 0; duration: 150 } ScriptAction { script: { v.visible = false; v.foto = -1 } } }

    // ── zoom
    property real zoom: 1
    property real mx: 0
    property real my: 0
    readonly property real folgaX: Math.max(0, (quadro.width * zoom - palco.width) / 2)
    readonly property real folgaY: Math.max(0, (quadro.height * zoom - palco.height) / 2)
    function prender() { mx = Math.max(-folgaX, Math.min(folgaX, mx)); my = Math.max(-folgaY, Math.min(folgaY, my)) }
    function aproximar(f, px, py) {
        if (v.d.video) return
        const n = Math.max(1, Math.min(maximo, zoom * f)), k = n / zoom
        const cx = px - palco.width / 2 - desvio.x, cy = py - palco.height / 2 - desvio.y
        mx = cx - (cx - mx) * k; my = cy - (cy - my) * k
        zoom = n
        if (zoom === 1) mx = my = 0
        prender()
    }
    readonly property real cem: d.w > 0 && quadro.width > 0 ? Math.max(1, d.w / Screen.devicePixelRatio / quadro.width) : 2     // tamanho real
    readonly property real maximo: Math.max(8, cem * 3)
    readonly property point desvio: Qt.point(quadro.x + quadro.width / 2 - palco.width / 2, quadro.y + quadro.height / 2 - palco.height / 2)

    // some com os botões quando o mouse para, em tela cheia
    property bool quieto: false
    readonly property bool limpo: (cheia && quieto) || (tocador.active && tocador.item && tocador.item.tocando && quieto)
    HoverHandler {
        id: hv
        // o Qt avisa também quando só a imagem muda embaixo do mouse: vale o mouse que andou de verdade
        property point onde: Qt.point(-1, -1)
        onPointChanged: { const p = point.position; if (Math.abs(p.x - onde.x) + Math.abs(p.y - onde.y) > 3) { onde = p; v.quieto = false; calma.restart() } }
    }
    Timer { id: calma; interval: 2500; running: v.visible; onTriggered: v.quieto = true }
    HoverHandler { cursorShape: v.cheia && v.quieto ? Qt.BlankCursor : Qt.ArrowCursor }

    Recorte {
        id: palco
        anchors.fill: parent
        raio: v.janela && v.janela.raio !== undefined ? v.janela.raio : 0
        // a luz da foto
        Item {
            anchors.fill: parent
            opacity: Math.min(1, v.vai * 1.5)
            Rectangle { anchors.fill: parent; color: "#2A2422" }
            Image { id: luzA; anchors.fill: parent; fillMode: Image.Stretch; smooth: true; asynchronous: true }
            Image {
                id: luzB
                anchors.fill: parent; fillMode: Image.Stretch; smooth: true; asynchronous: true
                source: v.d.mini ? v.d.mini.replace("image://mini/", "image://luz/") : ""
                onStatusChanged: if (status === Image.Ready) troca.restart(); else if (status === Image.Error) luzA.source = ""
                opacity: 0
                NumberAnimation { id: troca; target: luzB; property: "opacity"; from: 0; to: 1; duration: 320; onFinished: luzA.source = luzB.source }
            }
            Rectangle { anchors.fill: parent; color: Qt.rgba(14 / 255, 11 / 255, 12 / 255, v.cheia ? .62 : .38) }
        }
        // foto anterior, sumindo
        Image {
            id: antes
            function mostrar(x_, y_, w_, h_, s) { if (!s) { opacity = 0; return } x = x_; y = y_; width = w_; height = h_; source = s; apaga.restart() }
            fillMode: Image.PreserveAspectCrop
            opacity: 0
            NumberAnimation { id: apaga; target: antes; property: "opacity"; from: 1; to: 0; duration: 170; onFinished: antes.source = "" }
        }
        Item {
            id: quadro
            readonly property real topo: v.cheia ? 0 : 64
            readonly property real base: v.cheia ? 0 : 92
            readonly property real dir: v.info && !v.cheia ? 296 + 18 + 18 : 0
            readonly property real lados: v.cheia ? 0 : v.info ? 28 : v.width > 900 ? 88 : 64
            readonly property real aw: palco.width - lados * 2 - dir + (v.info && !v.cheia ? 14 : 0)
            readonly property real ah: palco.height - topo - base - (v.cheia ? 0 : 12)
            readonly property real prop: inteira.status === Image.Ready && inteira.implicitHeight > 0 ? inteira.implicitWidth / inteira.implicitHeight : grande.status === Image.Ready && grande.implicitHeight > 0 ? grande.implicitWidth / grande.implicitHeight : v.d.proporcao || 1.5
            // foto pequena não é esticada além do dobro
            readonly property real teto: v.d.w > 0 && !v.d.video ? Math.max(v.d.w * 2, 240) : 1e9
            readonly property real fw: Math.min(aw, ah * prop, teto)
            readonly property real fh: fw / prop
            readonly property real fx: lados + (aw - fw) / 2
            readonly property real fy: topo + (v.cheia ? 0 : 6) + (ah - fh) / 2
            width: v.de.width + (fw - v.de.width) * v.vai
            height: v.de.height + (fh - v.de.height) * v.vai
            x: v.de.x + (fx - v.de.x) * v.vai
            y: v.de.y + (fy - v.de.y) * v.vai
            transform: [Scale { origin { x: quadro.width / 2; y: quadro.height / 2 } xScale: v.zoom; yScale: v.zoom }, Translate { x: v.mx; y: v.my }]
            Rectangle { visible: !v.cheia && v.zoom === 1 && grande.status === Image.Ready && !v.transparente; anchors.fill: parent; anchors.margins: -1; anchors.topMargin: 5; anchors.bottomMargin: -9; radius: 18; color: Qt.rgba(0, 0, 0, .16) }
            Recorte {
                anchors.fill: parent
                raio: v.zoom > 1 || v.cheia ? 0 : 14
                Image { anchors.fill: parent; source: v.d.mini || ""; asynchronous: false; fillMode: Image.PreserveAspectCrop; visible: grande.status !== Image.Ready && !anim.visible; smooth: true }
                Image {
                    id: grande
                    anchors.fill: parent
                    source: v.d.animada || !v.d.grande ? "" : v.d.grande
                    sourceSize: Qt.size(Math.max(400, Math.ceil(palco.width * Screen.devicePixelRatio / 100) * 100), Math.max(300, Math.ceil(palco.height * Screen.devicePixelRatio / 100) * 100))
                    asynchronous: true; smooth: true; mipmap: true
                    fillMode: Image.PreserveAspectFit
                    visible: !tocador.item || !tocador.item.comecou
                }
                // de perto, a foto inteira
                Image {
                    id: inteira
                    anchors.fill: parent
                    source: v.zoom > 1.15 && v.cem > 1.05 && !v.d.animada && !v.d.video && v.d.w > grande.implicitWidth * 1.05 ? v.d.grande : ""
                    asynchronous: true; smooth: v.zoom < v.cem * 2.5; mipmap: true; cache: false
                    fillMode: Image.PreserveAspectFit
                }
                AnimatedImage { id: anim; anchors.fill: parent; visible: !!v.d.animada; source: v.d.animada ? v.d.url : ""; playing: v.visible; cache: false; fillMode: Image.PreserveAspectFit }
            }
            Loader { id: tocador; anchors.fill: parent; active: false; source: active ? "TocarVideo.qml" : ""; onLoaded: { item.endereco = v.d.url } Connections { target: tocador.item; ignoreUnknownSignals: true; function onQuebrou() { tocador.active = false; v.aviso("Não consegui tocar este vídeo aqui; abrindo no Vídeos"); Fotos.abrirVideo(v.foto) } } }
            Rectangle {
                visible: !!v.d.video && !tocador.active
                anchors.centerIn: parent; width: 76; height: 76; radius: 38
                color: mp.containsMouse ? Qt.rgba(0, 0, 0, .68) : Qt.rgba(0, 0, 0, .52)
                Simbolo { anchors.centerIn: parent; nome: "play"; tamanho: 34; cor: "#FFFFFF" }
                Toque { id: mp; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: tocador.active = true }
            }
            Column {
                visible: grande.status === Image.Error && !v.d.animada && !v.d.video
                anchors.centerIn: parent; spacing: 10
                Simbolo { anchors.horizontalCenter: parent.horizontalCenter; nome: "quebrada"; tamanho: 44; cor: Qt.rgba(1, 1, 1, .7) }
                Text { text: "Este arquivo está com defeito ou não é uma imagem"; font { family: Tema.fonte; pixelSize: 13 } color: Qt.rgba(1, 1, 1, .85) }
            }
        }
    }
    property bool transparente: /\.(png|svg|svgz|gif|webp|ico)$/i.test(d.arquivo || "")

    MouseArea {
        id: mao
        anchors.fill: parent
        z: -0
        acceptedButtons: Qt.LeftButton
        enabled: !tocador.active
        cursorShape: v.d.video ? Qt.PointingHandCursor : v.zoom > 1 ? (pressed ? Qt.ClosedHandCursor : Qt.OpenHandCursor) : Qt.ArrowCursor
        property real ax: 0; property real ay: 0; property bool mexeu: false; property bool doAlto: false
        onPressed: (e) => { ax = e.x; ay = e.y; mexeu = false; doAlto = e.y < 64; v.forceActiveFocus() }
        // com o dedo, deslizar para o lado passa para a outra foto
        onReleased: (e) => { if (Uso.dedo && mexeu && v.zoom === 1 && !doAlto && Math.abs(e.x - ax) > 60 && Math.abs(e.x - ax) > Math.abs(e.y - ay)) v.passar(e.x < ax ? 1 : -1) }
        onPositionChanged: (e) => {
            if (!pressed) return
            if (!mexeu && Math.abs(e.x - ax) + Math.abs(e.y - ay) < 6) return
            mexeu = true
            if (v.zoom > 1) { v.mx += e.x - ax; v.my += e.y - ay; ax = e.x; ay = e.y; v.prender() }
            else if (doAlto && !v.cheia) { Janela.mover(v.janela) }
        }
        onClicked: if (!mexeu && v.d.video) tocador.active = true
        onDoubleClicked: (e) => {
            if (Date.now() - v.abriuEm < 700) return           // o segundo clique de quem abriu a foto com dois cliques
            if (e.y < 64 && v.zoom === 1) { v.cheia ? v.janela.showNormal() : v.janela.maximizada ? v.janela.showNormal() : v.janela.showMaximized(); return }
            if (v.zoom > 1.01) { v.zoom = 1; v.mx = v.my = 0 } else v.aproximar(Math.max(2, Math.min(v.cem, 6)), e.x, e.y)
        }
        onWheel: (w) => {
            const d = w.angleDelta.y || w.pixelDelta.y * 2
            if (d) v.aproximar(Math.pow(1.0016, d), w.x, w.y)
        }
    }
    PinchHandler { target: null; onScaleChanged: (delta) => v.aproximar(delta, centroid.position.x, centroid.position.y) }

    // ── barra de cima
    Item {
        id: cab
        width: parent.width; height: 64
        opacity: v.limpo ? 0 : v.vai
        visible: opacity > 0
        Behavior on opacity { enabled: v.vai === 1; NumberAnimation { duration: 180 } }
        Rectangle { visible: v.zoom > 1 || v.cheia; anchors.fill: parent; anchors.bottomMargin: -30; topLeftRadius: palco.raio; topRightRadius: palco.raio; gradient: Gradient { GradientStop { position: 0; color: Qt.rgba(0, 0, 0, .6) } GradientStop { position: 1; color: "transparent" } } }
        Row {
            x: 16; anchors.verticalCenter: parent.verticalCenter; spacing: 12
            BotaoVidro { simbolo: "voltar"; dica: "Voltar"; onClicado: v.fechar() }
            Text { anchors.verticalCenter: parent.verticalCenter; text: v.width <= 1040 ? (v.d.dia || "").replace(/^[^,]*, /, "") + ", " + (v.d.hora || "") : (v.indice + 1) + " de " + Formato.milhar(Grade.total) + (v.zoom > 1.01 ? ", " + Math.round(v.zoom / v.cem * 100) + "%" : ""); font { family: Tema.fonte; pixelSize: 13; weight: 500 } color: Qt.rgba(1, 1, 1, .88) }
        }
        Column {
            anchors.centerIn: parent; spacing: 2
            visible: v.width > 1040
            Text { anchors.horizontalCenter: parent.horizontalCenter; text: v.d.dia || ""; font { family: Tema.fonte; pixelSize: 14; weight: 600 } color: "#FFFFFF" }
            Text { anchors.horizontalCenter: parent.horizontalCenter; text: v.d.hora || ""; font { family: Tema.fonte; pixelSize: 12 } color: Qt.rgba(1, 1, 1, .82) }
        }
        Row {
            anchors { right: bj.left; rightMargin: 16; verticalCenter: parent.verticalCenter } spacing: 8
            BotaoVidro { visible: !v.d.apagada; simbolo: v.d.favorita ? "coracaocheio" : "coracao"; ligado: !!v.d.favorita; dica: v.d.favorita ? "Tirar das favoritas" : "Favorita"; onClicado: Fotos.favoritar([v.foto], !v.d.favorita) }
            BotaoVidro { simbolo: "info"; ligado: v.info; dica: "Informações"; onClicado: v.info = !v.info }
            BotaoVidro { id: be; visible: !v.d.apagada; simbolo: "enviar"; dica: "Compartilhar"; onClicado: v.compartilhar(be, v.foto) }
            BotaoVidro { visible: !v.d.apagada; simbolo: "apagadas"; dica: "Apagar"; umaVez: true; onClicado: v.apagarEsta() }
            BotaoVidro { simbolo: "cheia"; ligado: v.cheia; dica: v.cheia ? "Sair da tela cheia" : "Tela cheia"; onClicado: v.cheia ? v.janela.showNormal() : v.janela.showFullScreen() }
            BotaoVidro { visible: v.podeEditar; claro: true; texto: "Editar"; onClicado: v.editar(v.foto) }
            BotaoVidro { visible: !!v.d.apagada; claro: true; texto: "Restaurar"; onClicado: { const id = v.foto; v.fechar(); Fotos.restaurar([id]) } }
        }
        BotoesJanela { id: bj; janela: v.janela; anchors { right: parent.right; rightMargin: 18; verticalCenter: parent.verticalCenter } }
    }

    // ── setas
    component Seta: Rectangle {
        property int lado: -1
        readonly property bool tem: lado < 0 ? v.indice > 0 : v.indice >= 0 && v.indice + 1 < Grade.total
        width: 44; height: 44; radius: 22
        y: quadro.topo + (palco.height - quadro.topo - quadro.base - height) / 2
        color: ms.containsMouse ? Qt.rgba(20 / 255, 16 / 255, 14 / 255, .66) : Qt.rgba(20 / 255, 16 / 255, 14 / 255, .42)
        opacity: tem && !v.limpo && (!v.info || v.cheia) ? v.vai : 0
        visible: opacity > 0
        Accessible.role: Accessible.Button; Accessible.name: lado < 0 ? "Foto anterior" : "Próxima foto"
        Simbolo { anchors.centerIn: parent; nome: parent.lado < 0 ? "voltar" : "avancar"; tamanho: 20; cor: "#FFFFFF" }
        MouseArea { id: ms; anchors.fill: parent; hoverEnabled: true; onClicked: v.passar(parent.lado) }
    }
    Seta { lado: -1; x: 20 }
    Seta { lado: 1; x: v.width - 64 }

    // ── tira de fotos
    ListView {
        id: tira
        visible: !v.cheia && Grade.total > 1
        opacity: v.zoom > 1.01 ? 0 : v.vai
        Behavior on opacity { enabled: v.vai === 1; NumberAnimation { duration: 160 } }
        anchors { bottom: parent.bottom; bottomMargin: 14; horizontalCenter: parent.horizontalCenter }
        width: Math.min(v.width - 120, Math.max(100, Grade.total * 52 + 46)); height: 66
        orientation: ListView.Horizontal
        spacing: 6
        clip: true
        model: v.visible ? Grade.total : 0
        // o ListView troca o currentIndex sozinho quando a lista muda; aqui quem manda é a foto aberta
        function certo() { currentIndex = v.indice }
        onCountChanged: Qt.callLater(() => { certo(); positionViewAtIndex(currentIndex, ListView.Center) })
        Connections { target: v; function onIndiceChanged() { tira.certo() } }
        highlightRangeMode: contentWidth > width ? ListView.ApplyRange : ListView.NoHighlightRange
        preferredHighlightBegin: width / 2 - 46; preferredHighlightEnd: width / 2 + 46
        highlightMoveDuration: 180
        boundsBehavior: Flickable.StopAtBounds
        cacheBuffer: 200
        delegate: Item {
            id: q
            required property int index
            readonly property int fid: { v.versao; return Grade.idEm(index) }
            readonly property bool este: ListView.isCurrentItem
            width: este ? 92 : 46; height: 66
            Behavior on width { NumberAnimation { duration: 140; easing.type: Easing.OutCubic } }
            Image {
                anchors.centerIn: parent
                width: parent.width - (q.este ? 6 : 0); height: q.este ? 54 : 46
                source: { v.versao; if (!v.visible || q.fid < 0) return ""; const m = Fotos.dados(q.fid).mini || ""; return m.replace(/^image:\/\/mini\/(.)/, "image://mini/$1" + (q.este ? "l" : "q")) }
                asynchronous: true; fillMode: Image.PreserveAspectCrop; smooth: true
                opacity: q.este ? 1 : ma.containsMouse ? .95 : .72
            }
            Rectangle { visible: q.este; anchors.centerIn: parent; width: parent.width; height: 60; radius: 9; color: "transparent"; border { width: 3; color: "#FFFFFF" } }
            MouseArea { id: ma; anchors.fill: parent; hoverEnabled: true; onClicked: v.trocar(q.fid) }
        }
        WheelHandler { onWheel: (e) => { tira.contentX = Math.max(0, Math.min(tira.contentWidth - tira.width, tira.contentX - (e.angleDelta.y || e.angleDelta.x))) } }
    }

    PainelInfo {
        id: pi
        foto: v.info && v.visible ? v.foto : -1
        visible: v.info && !v.cheia && v.vai > .9
        color: Qt.rgba(26 / 255, 17 / 255, 13 / 255, v.zoom > 1 ? .88 : .62)
        anchors { right: parent.right; rightMargin: 18 }
        y: Math.max(72, 64 + (v.height - 156 - height) / 2)
        onAviso: (t) => v.aviso(t)
    }
}
