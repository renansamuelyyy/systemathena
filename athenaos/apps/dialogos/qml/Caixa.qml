import QtQuick
import QtQuick.Window

// Janela solta do sistema (cartão dos desenhos): sem barra de título, cantos de 24 px, vidro atrás e sombra do KWin.
// Arrasta por qualquer parte vazia; Esc cancela.
Window {
    id: j
    property int raio: 24
    property int folga: 24
    property bool vidro: true
    property color fundo: vidro ? (Tema.escuro ? Qt.rgba(36 / 255, 38 / 255, 47 / 255, .94) : Qt.rgba(252 / 255, 252 / 255, 254 / 255, .95)) : Tema.conteudo
    default property alias conteudo: dentro.data
    readonly property alias corpo: dentro
    property var presa: null               // outra janela nossa a que esta pertence (senão, a do app que pediu)
    signal cancelar()
    property bool foraFecha: false          // clicar fora (no vazio ou noutra janela) desiste: só onde não há nada a perder
    property string escrito: ""             // o que já foi digitado: clicar no vazio ou Esc faz tremer, e um segundo pedido, com calma, desiste
    property double tremeu: 0
    property string tremeuCom: ""
    property bool ocupada: false            // uma janela que esta abriu (escolher um arquivo) está por cima: o que acontece fora é com ela
    property Item porDentro: null           // um menu desta janela: o Esc e o clique fora fecham primeiro ele
    property bool porFora: false            // (para quem cancela) foi um clique fora ou Alt+F4, e não o Esc
    function desistir(fora) {
        if (ocupada) return
        porFora = fora === true
        if (porDentro && porDentro.visible) { porDentro.fechar(); if (escrito || !porFora) return }
        if (!escrito) { cancelar(); return }
        const d = Date.now() - tremeu, igual = escrito === tremeuCom
        if (igual && d > 700 && d < 5000) { cancelar(); return }
        if (!igual || d >= 5000) { tremeu = Date.now(); tremeuCom = escrito; tremida.restart() }
        requestActivate()
    }
    Connections { target: Dialogo; enabled: (j.foraFecha || j.escrito !== "") && j.visible; function onNoVazio() { j.desistir(true) } }
    property bool jaAtiva: false
    // com algo escrito, o KWin devolve o teclado na hora (script athena_posicao, pelo "•" do título): as letras nunca vão parar noutro lugar.
    // Saiu e voltou em seguida: foi um clique fora
    readonly property bool guardaTeclado: escrito !== "" && !ocupada
    onGuardaTecladoChanged: Dialogo.segredo(guardaTeclado)
    Timer { id: voltou; interval: 90; onTriggered: if (j.visible && j.active && j.guardaTeclado) j.desistir(true) }
    onActiveChanged: if (active) jaAtiva = true; else if (jaAtiva && foraFecha) saiu.restart(); else if (jaAtiva && guardaTeclado) voltou.restart()
    Timer { id: saiu; interval: 200; onTriggered: if (j.visible && j.foraFecha && Qt.application.state !== Qt.ApplicationActive) j.desistir(true) }
    property real altura: 0                 // maior que zero: a janela tem o tamanho do conteúdo e não muda pelas bordas
    visible: false
    color: "transparent"
    flags: Qt.Dialog | Qt.FramelessWindowHint
    modality: Qt.WindowModal
    readonly property string marca: guardaTeclado ? " •" : ""        // (quem põe outro título leva isto no fim)
    title: "Athena" + marca

    Binding { target: Tema; property: "escuro"; value: Aparencia.escuro }
    Binding { target: Tema; property: "destaque"; value: Aparencia.destaque }
    function preparar() { Janela.preparar(j, j.raio, Tema.escuro); if (j.vidro) Dialogo.vestir(j, j.raio) }
    onVisibleChanged: if (visible) Qt.callLater(preparar)
    onWidthChanged: Qt.callLater(preparar)
    onHeightChanged: Qt.callLater(preparar)
    Connections { target: Aparencia; function onMudou() { Qt.callLater(j.preparar) } }
    transientParent: presa
    // o conteúdo é arrumado antes de a janela aparecer: assim ela já nasce do tamanho certo, no meio
    function arrumar(i) { for (let k = 0; k < i.children.length; ++k) arrumar(i.children[k]); if (i.forceLayout) i.forceLayout() }
    function medir() { if (altura <= 0) return; const a = Math.round(altura); if (a === height && a === minimumHeight) return; minimumHeight = 0; maximumHeight = 16777215; height = a; minimumHeight = a; maximumHeight = a }
    onAlturaChanged: if (visible) medir()
    Component.onCompleted: { if (!presa) Dialogo.prender(j); arrumar(dentro); arrumar(dentro); medir(); visible = true }
    onClosing: (e) => { e.accepted = false; j.desistir(true) }

    Rectangle {
        anchors.fill: parent
        radius: j.raio
        color: j.fundo
        MouseArea {
            anchors.fill: parent
            property real px: 0; property real py: 0; property bool indo: false
            onPressed: (e) => { px = e.x; py = e.y; indo = false }
            onPositionChanged: (e) => { if (!indo && Math.abs(e.x - px) + Math.abs(e.y - py) > 5) { indo = true; Janela.mover(j) } }
        }
        Item { id: dentro; anchors { fill: parent; margins: j.folga } transform: Translate { id: treme } }
        SequentialAnimation { id: tremida; loops: 2; NumberAnimation { target: treme; property: "x"; to: -7; duration: 45 } NumberAnimation { target: treme; property: "x"; to: 7; duration: 80 } NumberAnimation { target: treme; property: "x"; to: 0; duration: 45 } }
        Connections { target: Dialogo; function onInsistiram() { tremida.restart(); j.raise(); j.requestActivate() } }
        Rectangle { anchors.fill: parent; radius: j.raio; color: "transparent"; border { width: 1; color: Tema.escuro ? Qt.rgba(1, 1, 1, .14) : Qt.rgba(0, 0, 0, .13) } }
    }
    property bool escPreso: false           // uma janelinha por dentro está aberta: o Esc é dela
    Shortcut { sequences: ["Esc"]; enabled: !j.escPreso; onActivated: j.desistir(false) }
}
