import QtQuick
import QtQuick.Effects
import org.kde.kwin as KWin

// Uma janela na visão geral: anda do lugar dela até o da fileira, com o ícone e o nome embaixo
Item {
    id: m
    required property var window
    required property int index
    property var visao
    signal mudou()
    readonly property bool vale: !window.skipSwitcher && !window.hidden && window.width > 1 && !window.deleted
    readonly property real k: visao.k
    readonly property real p: visao.p
    // onde ela está de verdade nesta tela
    readonly property real nx: window.x - visao.tela.geometry.x
    readonly property real ny: window.y - visao.tela.geometry.y
    readonly property real nw: window.width
    readonly property real nh: window.height
    onNwChanged: mudou()
    onNhChanged: mudou()
    onValeChanged: mudou()
    // o lugar na visão geral
    property real ax: nx + nw * .07
    property real ay: ny + nh * .07
    property real aw: nw * .86
    property real ah: nh * .86
    property int fila: 0
    property bool posta: false
    function colocar(x, y, w, h, f) { ax = x; ay = y; aw = w; ah = h; fila = f; posta = true }
    Behavior on ax { enabled: m.posta; NumberAnimation { duration: m.visao.efeito.tempo; easing.type: Easing.OutCubic } }
    Behavior on ay { enabled: m.posta; NumberAnimation { duration: m.visao.efeito.tempo; easing.type: Easing.OutCubic } }
    Behavior on aw { enabled: m.posta; NumberAnimation { duration: m.visao.efeito.tempo; easing.type: Easing.OutCubic } }
    Behavior on ah { enabled: m.posta; NumberAnimation { duration: m.visao.efeito.tempo; easing.type: Easing.OutCubic } }

    readonly property real esc: aw / Math.max(1, nw)
    readonly property bool acesa: vale && p > .6 && !puxa.active && (visao.escolhida ? visao.escolhida === m : passa.hovered)
    visible: vale && (!window.minimized || p > 0)
    opacity: window.minimized ? p : 1
    z: puxa.active || volta.running || largando ? 1000 : window.stackingOrder / 1000
    x: nx + (ax - nx) * p + (puxa.active || volta.running || largando ? dx : 0)
    y: ny + (ay - ny) * p + (puxa.active || volta.running || largando ? dy : 0)
    width: nw + (aw - nw) * p
    height: nh + (ah - nh) * p

    // sombra 0 20px 50px rgba(0,0,0,.42) do desenho, já pronta numa imagem de nove pedaços
    BorderImage { anchors { fill: parent; leftMargin: -60; rightMargin: -60; topMargin: -40; bottomMargin: -80 } border { left: 90; right: 90; top: 70; bottom: 110 } source: "sombra.png"; opacity: m.p * corpo.escala }
    Item {
        id: corpo
        anchors.fill: parent
        // em cima de uma área, encolhe em volta do ponteiro para mostrar que cabe ali
        property real escala: puxa.active && m.visao.alvo ? Math.min(1, 84 * m.k / Math.max(1, m.height)) : 1
        Behavior on escala { NumberAnimation { duration: 130; easing.type: Easing.OutCubic } }
        transform: Scale { origin.x: puxa.centroid.pressPosition.x; origin.y: puxa.centroid.pressPosition.y; xScale: corpo.escala; yScale: corpo.escala }
        readonly property real raio: Math.max(8, 22 * m.esc * m.p + 22 * (1 - m.p))
        Rectangle { visible: m.acesa; anchors { fill: parent; margins: -4 } radius: corpo.raio + 4; color: m.visao.azul }
        // numa camada do tamanho da janela: a sombra que vem junto com ela fica de fora do recorte
        Item { id: foto; anchors.fill: parent; visible: false; layer.enabled: true; layer.smooth: true; KWin.WindowThumbnail { anchors.fill: parent; wId: m.window.internalId } }
        Item { id: molde; anchors.fill: parent; visible: false; layer.enabled: true; Rectangle { anchors.fill: parent; radius: corpo.raio } }
        MultiEffect { anchors.fill: parent; source: foto; maskEnabled: true; maskSource: molde; maskThresholdMin: .5; maskSpreadAtMin: 1; autoPaddingEnabled: false }
    }
    // ícone de 26 e nome 600 14 px
    Row {
        anchors { horizontalCenter: parent.horizontalCenter; top: parent.bottom; topMargin: 10 * m.k }
        spacing: 7 * m.k; opacity: puxa.active ? 0 : Math.max(0, m.p * 2 - 1)
        IconeJanela { width: 30 * m.k; height: width; janela: m.window }
        Text { id: rot; anchors.verticalCenter: parent.verticalCenter; width: Math.min(implicitWidth, Math.max(60, m.width - 35 * m.k)); elide: Text.ElideRight; textFormat: Text.PlainText; text: m.nome; font { family: "Inter"; pixelSize: Math.round(14 * m.k); weight: 600 } color: "#FFFFFF"; style: Text.Raised; styleColor: Qt.rgba(0, 0, 0, .35) }
    }
    // "Documento — App": uma janela só mostra o nome do app; com mais de uma, o que muda entre elas
    readonly property var nomes: ({ "Falkon": "Navegador", "Haruna": "Vídeos", "LibreOffice Writer": "Documentos", "LibreOffice Calc": "Planilhas", "LibreOffice Impress": "Apresentações" })      // os nomes do menu de apps (athena-nomes)
    readonly property string nome: {
        const c = String(window.caption || ""), i = Math.max(c.lastIndexOf(" — "), c.lastIndexOf(" – ")), j = i > 0 ? i : c.lastIndexOf(" - ")
        if (j <= 0) return nomes[c] || c || String(window.resourceClass || "")
        const irmas = visao.lista().filter((o) => o.window.resourceClass === window.resourceClass).length
        const a = c.slice(j + 3); return irmas > 1 ? c.slice(0, j) : (nomes[a] || a)
    }

    HoverHandler { id: passa; onHoveredChanged: if (hovered) m.visao.escolhida = null }
    TapHandler { gesturePolicy: TapHandler.ReleaseWithinBounds; acceptedButtons: Qt.LeftButton; onTapped: m.visao.ativar(m) }
    TapHandler { gesturePolicy: TapHandler.ReleaseWithinBounds; acceptedButtons: Qt.MiddleButton; onTapped: m.window.closeWindow() }
    // soltar mexe na lista de janelas e pode apagar esta miniatura: só depois que o arrasto terminou de verdade
    property bool largando: false
    property point onde
    function largar() { if (!m.visao.soltar(m.window, onde)) volta.start(); largando = false }
    property real dx: 0
    property real dy: 0
    DragHandler {
        id: puxa
        target: null
        enabled: m.p === 1
        onActiveChanged: if (active) volta.stop(); else if (!m.largando) { m.largando = true; m.onde = m.visao.mapFromItem(null, centroid.scenePosition.x, centroid.scenePosition.y); Qt.callLater(m.largar) }
        onActiveTranslationChanged: { m.dx = activeTranslation.x; m.dy = activeTranslation.y; m.visao.alvo = m.visao.sobre(m.visao.mapFromItem(null, centroid.scenePosition.x, centroid.scenePosition.y)) }
    }
    ParallelAnimation { id: volta; NumberAnimation { target: m; property: "dx"; to: 0; duration: 200; easing.type: Easing.OutCubic } NumberAnimation { target: m; property: "dy"; to: 0; duration: 200; easing.type: Easing.OutCubic } }

    // fechar: bolinha branca de 30 px no canto
    Rectangle {
        visible: m.acesa && m.window.closeable
        x: -11 * m.k; y: -11 * m.k; width: 30 * m.k; height: width; radius: width / 2
        color: fx.hovered ? "#D92D20" : "#FFFFFF"; border { width: 1; color: Qt.rgba(0, 0, 0, .12) }
        Rectangle { anchors.centerIn: parent; width: 13 * m.k; height: 2 * m.k; radius: height; rotation: 45; color: fx.hovered ? "#FFFFFF" : "#1C1F26" }
        Rectangle { anchors.centerIn: parent; width: 13 * m.k; height: 2 * m.k; radius: height; rotation: -45; color: fx.hovered ? "#FFFFFF" : "#1C1F26" }
        HoverHandler { id: fx; margin: 4; cursorShape: Qt.PointingHandCursor }
        TapHandler { gesturePolicy: TapHandler.ReleaseWithinBounds; onTapped: m.window.closeWindow() }
    }
}
