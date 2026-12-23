import QtQuick
import QtMultimedia

// Vídeo tocando dentro do app (o Qt Multimedia só entra na memória quando esta peça é usada)
Item {
    id: t
    property url endereco
    property alias tocando: mp.playing
    property bool comecou: false        // já tem imagem na tela (antes disso continua a miniatura)
    signal quebrou()
    function alternar() { mp.playing ? mp.pause() : mp.play() }
    function andar(ms) { mp.position = Math.max(0, Math.min(mp.duration, mp.position + ms)) }
    MediaPlayer {
        id: mp
        source: t.endereco
        videoOutput: vo
        audioOutput: AudioOutput { id: som; volume: 1 }
        onSourceChanged: if (String(source) !== "") play()
        onErrorOccurred: t.quebrou()
        onPositionChanged: if (position > 0) t.comecou = true
        onMediaStatusChanged: if (mediaStatus === MediaPlayer.EndOfMedia) { position = 0; pause() }
    }
    VideoOutput { id: vo; anchors.fill: parent; fillMode: VideoOutput.PreserveAspectFit }
    HoverHandler { id: hv }
    MouseArea { anchors.fill: parent; onClicked: t.alternar() }
    Rectangle {
        anchors { left: parent.left; right: parent.right; bottom: parent.bottom; margins: 14 }
        height: 46; radius: 14
        color: Qt.rgba(18 / 255, 19 / 255, 25 / 255, .74)
        opacity: hv.hovered || !mp.playing ? 1 : 0
        Behavior on opacity { NumberAnimation { duration: 180 } }
        MouseArea { anchors.fill: parent }
        Simbolo { id: tp; x: 13; anchors.verticalCenter: parent.verticalCenter; nome: mp.playing ? "pausa" : "play"; tamanho: 20; cor: "#FFFFFF"; MouseArea { anchors.fill: parent; anchors.margins: -10; onClicked: t.alternar() } }
        Text { id: a; anchors { left: tp.right; leftMargin: 12; verticalCenter: parent.verticalCenter } text: Formato.duracao(mp.position); font { family: Tema.fonte; pixelSize: 12; weight: 500; features: { "tnum": 1 } } color: "#FFFFFF" }
        Item {
            anchors { left: a.right; leftMargin: 12; right: f.left; rightMargin: 12; verticalCenter: parent.verticalCenter }
            height: 26
            Rectangle { anchors.verticalCenter: parent.verticalCenter; width: parent.width; height: 4; radius: 2; color: Qt.rgba(1, 1, 1, .28) }
            Rectangle { id: feito; anchors.verticalCenter: parent.verticalCenter; width: mp.duration > 0 ? parent.width * mp.position / mp.duration : 0; height: 4; radius: 2; color: "#FFFFFF" }
            Rectangle { x: feito.width - 6; anchors.verticalCenter: parent.verticalCenter; width: 12; height: 12; radius: 6; color: "#FFFFFF" }
            MouseArea { anchors.fill: parent; preventStealing: true; function ir(e) { if (mp.seekable) mp.position = Math.max(0, Math.min(1, e.x / width)) * mp.duration } onPressed: (e) => ir(e); onPositionChanged: (e) => ir(e) }
        }
        Text { id: f; anchors { right: vol.left; rightMargin: 14; verticalCenter: parent.verticalCenter } text: Formato.duracao(mp.duration); font { family: Tema.fonte; pixelSize: 12; weight: 500 } color: Qt.rgba(1, 1, 1, .8) }
        Simbolo { id: vol; anchors { right: parent.right; rightMargin: 14; verticalCenter: parent.verticalCenter } nome: som.muted ? "mudo" : "som"; tamanho: 19; cor: "#FFFFFF"; MouseArea { anchors.fill: parent; anchors.margins: -9; onClicked: som.muted = !som.muted } }
    }
}
