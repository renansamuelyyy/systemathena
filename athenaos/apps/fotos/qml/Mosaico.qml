import QtQuick

// O mosaico de fotos: só existem na memória as peças que estão na tela (o Grade, em C++, diz quais são)
Item {
    id: m
    property alias contentY: fl.contentY
    property bool trilho: true
    property int foco: -1
    property bool porTecla: false      // o contorno só aparece andando com as setas
    readonly property int escolhidas: Grade.escolhidas.length
    signal abrir(int id, rect de)
    signal menu(int id, real x, real y)

    function lugarNaTela(id) {
        const r = Grade.lugarDe(id)
        if (r.width <= 0 || r.y + r.height < fl.contentY || r.y > fl.contentY + fl.height) return Qt.rect(0, 0, 0, 0)
        const p = mapToItem(null, r.x + fl.x + camada.x, r.y - fl.contentY + fl.y + camada.y)
        return Qt.rect(p.x, p.y, r.width, r.height)
    }
    function irPara(y, jaja) { rolar.stop(); const alvo = Math.max(0, Math.min(y, fl.contentHeight - fl.height)); if (jaja) fl.contentY = alvo; else { rolar.to = alvo; rolar.start() } }
    function mostrar(id) {
        const r = Grade.lugarDe(id)
        if (r.width <= 0) return
        if (r.y < fl.contentY + 8) irPara(r.y - 60)
        else if (r.y + r.height > fl.contentY + fl.height - 90) irPara(r.y + r.height - fl.height + 100)
    }
    function tecla(e) {
        const d = { [Qt.Key_Left]: [-1, 0], [Qt.Key_Right]: [1, 0], [Qt.Key_Up]: [0, -1], [Qt.Key_Down]: [0, 1] }[e.key]
        if (d) {
            porTecla = true
            const ini = foco >= 0 && Grade.indiceDe(foco) >= 0 ? foco : -1
            foco = ini < 0 ? Grade.topoEm(fl.contentY + 4) : Grade.vizinha(foco, d[0], d[1])
            if (e.modifiers & Qt.ShiftModifier) { if (ini >= 0) Grade.escolher(ini, true); Grade.escolher(foco, true) }
            mostrar(foco); return true
        }
        if (foco >= 0 && (e.key === Qt.Key_Return || e.key === Qt.Key_Enter)) { m.abrir(foco, lugarNaTela(foco)); return true }
        if (foco >= 0 && e.key === Qt.Key_Space) { Grade.escolher(foco, !Grade.escolhida(foco)); return true }
        if (e.key === Qt.Key_Home) { irPara(0); return true }
        if (e.key === Qt.Key_End) { irPara(1e9); return true }
        if (e.key === Qt.Key_PageDown) { irPara(fl.contentY + fl.height * .85); return true }
        if (e.key === Qt.Key_PageUp) { irPara(fl.contentY - fl.height * .85); return true }
        return false
    }
    onWidthChanged: larg.restart()
    Component.onCompleted: Grade.largura = camada.width
    Timer { id: larg; interval: 30; onTriggered: { m.ancorar(); Grade.largura = camada.width } }

    // quando a lista ou a largura mudam, a primeira foto da tela continua na tela
    property int ancora: -1
    property real folga: 0
    function ancorar() { if (fl.contentY < 5) { ancora = -1; return } ancora = Grade.topoEm(fl.contentY); folga = ancora >= 0 ? Grade.lugarDe(ancora).y - fl.contentY : 0 }
    Connections {
        target: Grade
        function onVistaMudou() { m.foco = -1; m.ancora = -1; rolar.stop(); fl.contentY = 0 }
        function onModelAboutToBeReset() { if (m.ancora < 0) m.ancorar() }
        function onRefeita() { if (m.ancora >= 0) { const r = Grade.lugarDe(m.ancora); if (r.width > 0) fl.contentY = Math.max(0, Math.min(r.y - m.folga, Math.max(0, fl.contentHeight - fl.height))) } m.ancora = -1; fl.ver() }
    }
    NumberAnimation { id: rolar; target: fl; property: "contentY"; duration: 320; easing.type: Easing.OutCubic }

    Flickable {
        id: fl
        anchors.fill: parent
        contentWidth: width
        contentHeight: Math.max(height, Grade.altura + 100)
        boundsBehavior: Flickable.StopAtBounds
        clip: true
        function ver() { Grade.verEntre(contentY - 260, contentY + height + 260) }
        onContentYChanged: ver()
        onHeightChanged: ver()
        onMovementStarted: rolar.stop()
        WheelHandler {
            acceptedModifiers: Qt.ControlModifier; acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
            property real soma: 0
            onWheel: (e) => { soma += e.angleDelta.y; while (Math.abs(soma) >= 120) { m.zoom(soma > 0 ? 1 : -1); soma -= soma > 0 ? 120 : -120 } }
        }
        PinchHandler { target: null; property real ultima: 1; onActiveChanged: ultima = 1; onActiveScaleChanged: { if (activeScale / ultima > 1.22) { m.zoom(1); ultima = activeScale } else if (activeScale / ultima < .82) { m.zoom(-1); ultima = activeScale } } }

        // arrastar no vazio escolhe as fotos dentro do retângulo
        MouseArea {
            id: fundo
            width: fl.contentWidth; height: fl.contentHeight
            preventStealing: !Uso.dedo
            acceptedButtons: Qt.LeftButton
            property real ax: 0; property real ay: 0; property var base: []; property bool indo: false; property real my: 0
            onPressed: (e) => { m.foco = -1; m.forceActiveFocus(); ax = e.x; ay = e.y; indo = false; base = e.modifiers & (Qt.ControlModifier | Qt.ShiftModifier) ? Grade.escolhidas : [] }
            onPositionChanged: (e) => {
                if (Uso.dedo || !indo && Math.abs(e.x - ax) + Math.abs(e.y - ay) < 8) return
                indo = true; my = e.y - fl.contentY
                caixa.x = Math.min(ax, e.x); caixa.y = Math.min(ay, e.y); caixa.width = Math.abs(e.x - ax); caixa.height = Math.abs(e.y - ay)
                Grade.escolherDentro(caixa.x - camada.x, caixa.y - camada.y, caixa.width, caixa.height, base)
            }
            onReleased: { if (!indo && !base.length) Grade.largar(); indo = false; caixa.width = 0 }
            Timer { running: fundo.indo && (fundo.my < 30 || fundo.my > fl.height - 30); repeat: true; interval: 16; onTriggered: fl.contentY = Math.max(0, Math.min(fl.contentHeight - fl.height, fl.contentY + (fundo.my < 30 ? -12 : 12))) }
        }
        Item {
            id: camada
            x: 24; y: 4
            width: fl.width - 24 - (m.trilho ? 62 : 24)
            height: Grade.altura
            onWidthChanged: larg.restart()
            Repeater {
                model: Grade
                delegate: Peca {
                    escolhendo: m.escolhidas > 0
                    focada: m.porTecla && m.foco === fid && m.activeFocus
                    raio: Grade.modo === "tudo" ? 3 : 8
                    onAbrir: (id) => { m.foco = id; m.porTecla = false; m.abrir(id, m.lugarNaTela(id)) }
                    onEscolher: (id, t) => { m.foco = id; m.porTecla = false; if (t & Qt.ShiftModifier) Grade.escolherAte(id); else Grade.escolher(id, !Grade.escolhida(id)) }
                    onMenu: (id, x, y) => { m.foco = id; m.porTecla = false; if (!Grade.escolhida(id)) Grade.largar(); const p = mapToItem(null, x, y); m.menu(id, p.x, p.y) }
                    onArrastar: (id) => { leva.ids = Grade.escolhida(id) ? Grade.escolhidas : [id]; leva.mini = mini; Qt.callLater(leva.ir) }
                }
            }
        }
        Rectangle { id: caixa; visible: width > 0; color: Qt.rgba(Tema.destaque.r, Tema.destaque.g, Tema.destaque.b, .16); border { width: 1; color: Tema.destaque } radius: 4 }
    }

    // zoom: Ctrl + rodinha ou dois dedos no touchpad (as teclas e os botões estão no Main)
    signal zoom(int passo)

    // levar fotos arrastando: para um álbum da lateral, para o Arquivos, para uma conversa…
    Item {
        id: leva
        objectName: "leva"
        property var ids: []
        property string mini
        width: 1; height: 1
        Drag.dragType: Drag.Automatic
        Drag.supportedActions: Qt.CopyAction
        Drag.mimeData: ({ "text/uri-list": Fotos.enderecos(ids).join("\r\n") + "\r\n" })
        Drag.imageSource: mini
        Drag.imageSourceSize: Qt.size(120, 90)
        Drag.hotSpot: Qt.point(40, 30)
        function ir() { m.idsNoAr = ids; Drag.active = true; Drag.active = false }
    }
    property var idsNoAr: []

    // trilho do tempo
    Trilho { id: tr; visible: m.trilho && Grade.marcas.length > 2; anchors { right: parent.right; rightMargin: 8; top: parent.top; topMargin: 16; bottom: parent.bottom; bottomMargin: 86 } onda: fl.contentY; onIr: (y, j) => m.irPara(y, j) }
}
