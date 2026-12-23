import QtQuick
import QtQuick.Window

// Assistir uma lembrança: as fotos passam sozinhas, devagar, uma virando a outra
Item {
    id: a
    property Window janela
    property var m: null
    property int k: 0
    property bool pausado: false
    property bool ligado: false
    visible: opacity > 0
    opacity: ligado ? 1 : 0
    Behavior on opacity { NumberAnimation { duration: 260 } }
    function abrir(chave) { m = Fotos.lembranca(chave); if (!m || !m.fotos || !m.fotos.length) return; k = 0; pausado = false; vez = false; um.source = ""; dois.source = ""; ligado = true; forceActiveFocus(); por() }
    function fechar() { ligado = false; passa.stop(); if (janela.visibility === Window.FullScreen) janela.showNormal() }
    property bool vez: false
    function por() { vez = !vez; const i = vez ? um : dois; i.k = k; i.source = m.fotos[k]; nome.opacity = k === 0 ? 1 : 0; passa.from = 0; passa.restart() }
    function ir(n) { if (!m) return; const p = k + n; if (p < 0) { k = 0; por() } else if (p >= m.fotos.length) fechar(); else { k = p; por() } }
    Keys.onPressed: (e) => {
        if (e.key === Qt.Key_Escape) fechar()
        else if (e.key === Qt.Key_Left) ir(-1)
        else if (e.key === Qt.Key_Right) ir(1)
        else if (e.key === Qt.Key_Space) pausado = !pausado
        else if (e.key === Qt.Key_F11) janela.visibility === Window.FullScreen ? janela.showNormal() : janela.showFullScreen()
        else return
        e.accepted = true
    }
    property real tempo: 0
    NumberAnimation { id: passa; target: a; property: "tempo"; from: 0; to: 1; duration: 4800; paused: running && (a.pausado || !(a.vez ? um.pronta : dois.pronta)); onFinished: if (a.ligado) a.ir(1) }

    Recorte {
        anchors.fill: parent
        raio: a.janela && a.janela.raio !== undefined ? a.janela.raio : 0
        Rectangle { anchors.fill: parent; color: "#0E0F13" }
        component Quadro: Item {
            id: q
            property alias source: im.source
            property bool minha: false
            property int k: 0
            readonly property bool pronta: im.status === Image.Ready || im.status === Image.Error
            anchors.fill: parent
            z: minha ? 1 : 0
            opacity: minha && !pronta ? 0 : 1
            Behavior on opacity { NumberAnimation { duration: 900 } }
            property real anda: 0
            NumberAnimation on anda { id: an; from: 0; to: 1; duration: 6600; running: false }
            onPronta_Changed: if (pronta_) an.restart()
            readonly property bool pronta_: pronta
            // foto em pé: inteira, sobre ela mesma desfocada
            property bool empe: false
            Image { anchors.fill: parent; visible: q.empe; source: q.empe ? String(im.source).replace("image://foto/", "image://luz/") : ""; asynchronous: true; smooth: true }
            Image {
                id: im
                anchors.fill: parent
                sourceSize: Qt.size(Math.max(1200, a.width * Screen.devicePixelRatio * 1.1), Math.max(1200, a.height * Screen.devicePixelRatio * 1.1))
                asynchronous: true; smooth: true
                onStatusChanged: if (status === Image.Ready) q.empe = implicitWidth / implicitHeight < 1.05 && a.width / a.height > 1.2
                fillMode: q.empe ? Image.PreserveAspectFit : Image.PreserveAspectCrop
                transformOrigin: [Item.Center, Item.TopRight, Item.BottomLeft, Item.Top][q.k % 4]
                scale: q.empe ? 1 : q.k % 2 ? 1.09 - .08 * q.anda : 1.01 + .08 * q.anda
            }
        }
        Quadro { id: um; minha: a.vez }
        Quadro { id: dois; minha: !a.vez }
        Rectangle { z: 2; anchors { left: parent.left; right: parent.right; top: parent.top } height: 120; opacity: cima.opacity; gradient: Gradient { GradientStop { position: 0; color: Qt.rgba(0, 0, 0, .5) } GradientStop { position: 1; color: "transparent" } } }
        Rectangle { z: 2; anchors { left: parent.left; right: parent.right; bottom: parent.bottom } height: parent.height * .5; opacity: nome.opacity; gradient: Gradient { GradientStop { position: 0; color: "transparent" } GradientStop { position: 1; color: Qt.rgba(0, 0, 0, .72) } } }
    }
    HoverHandler { id: hv; property point onde: Qt.point(-1, -1); onPointChanged: { const p = point.position; if (Math.abs(p.x - onde.x) + Math.abs(p.y - onde.y) > 3) { onde = p; cima.mostra = true; some.restart() } } cursorShape: cima.mostra ? Qt.ArrowCursor : Qt.BlankCursor }
    Timer { id: some; interval: 2200; running: a.ligado; onTriggered: cima.mostra = false }
    MouseArea { anchors.fill: parent; onClicked: a.pausado = !a.pausado; onWheel: (w) => {} }
    Column {
        id: nome
        x: 48; anchors { bottom: parent.bottom; bottomMargin: 52 } width: parent.width - 96
        Behavior on opacity { NumberAnimation { duration: 600 } }
        Text { text: a.m ? a.m.quando : ""; font { family: Tema.fonte; pixelSize: 15; weight: 600 } color: "#FFFFFF" }
        Text { width: parent.width; elide: Text.ElideRight; text: a.m ? a.m.titulo : ""; font { family: Tema.fonte; pixelSize: 72; weight: 700; letterSpacing: -2.5 } color: "#FFFFFF" }
        Text { topPadding: 6; text: a.m ? a.m.sub : ""; font { family: Tema.fonte; pixelSize: 15; weight: 500 } color: "#FFFFFF" }
    }
    Row {
        id: tempos
        visible: !!a.m
        anchors { left: parent.left; right: parent.right; bottom: parent.bottom; leftMargin: 48; rightMargin: 48; bottomMargin: 26 }
        readonly property int n: a.m && a.m.fotos ? a.m.fotos.length : 1
        spacing: n > 24 ? 2 : 5
        Repeater {
            model: tempos.n
            delegate: Rectangle {
                required property int index
                width: (tempos.width - tempos.spacing * (tempos.n - 1)) / tempos.n; height: 3; radius: 1.5; color: Qt.rgba(1, 1, 1, .34)
                Rectangle { width: parent.width * (index < a.k ? 1 : index === a.k ? a.tempo : 0); height: 3; radius: 1.5; color: "#FFFFFF" }
            }
        }
    }
    Item {
        id: cima
        property bool mostra: true
        width: parent.width; height: 64
        opacity: mostra || a.pausado ? 1 : 0
        Behavior on opacity { NumberAnimation { duration: 220 } }
        MouseArea { anchors.fill: parent; property real px; property real py; onPressed: (e) => { px = e.x; py = e.y } onPositionChanged: (e) => { if (Math.abs(e.x - px) + Math.abs(e.y - py) > 6) Janela.mover(a.janela) } }
        Row {
            x: 16; anchors.verticalCenter: parent.verticalCenter; spacing: 8
            BotaoVidro { simbolo: "voltar"; dica: "Voltar"; onClicado: a.fechar() }
            BotaoVidro { simbolo: a.pausado ? "play" : "pausa"; dica: a.pausado ? "Continuar" : "Pausar"; onClicado: a.pausado = !a.pausado }
            BotaoVidro { simbolo: "cheia"; dica: "Tela cheia"; onClicado: a.janela.visibility === Window.FullScreen ? a.janela.showNormal() : a.janela.showFullScreen() }
        }
        BotoesJanela { janela: a.janela; anchors { right: parent.right; rightMargin: 18; verticalCenter: parent.verticalCenter } }
    }
}
