import QtQuick
import QtQuick.Effects
import QtMultimedia

// Prévia andando de um papel animado, por cima da miniatura: aparece suave quando o primeiro quadro chega e
// some suave quando o mouse sai. Fica num arquivo à parte para o Qt Multimedia só carregar quando precisa.
Item {
    id: p
    property url video
    property bool tocando: false
    property Item mascara
    Item {
        id: filme
        anchors.fill: parent
        visible: false
        layer.enabled: true
        VideoOutput { id: tela; anchors.fill: parent; fillMode: VideoOutput.PreserveAspectCrop }
    }
    MultiEffect {
        anchors.fill: parent; source: filme; maskEnabled: true; maskSource: p.mascara; maskThresholdMin: .5; maskSpreadAtMin: 1
        visible: opacity > 0
        opacity: p.tocando && previa.temQuadro ? 1 : 0
        Behavior on opacity { NumberAnimation { duration: 260; easing.type: Easing.InOutQuad } }
    }
    MediaPlayer {
        id: previa
        property bool temQuadro: false
        source: p.tocando || temQuadro ? p.video : ""
        videoOutput: tela
        loops: MediaPlayer.Infinite
        onSourceChanged: temQuadro = false
        onMediaStatusChanged: if (mediaStatus === MediaPlayer.LoadedMedia && p.tocando) play()
    }
    Connections { target: tela.videoSink; function onVideoFrameChanged() { if (p.tocando) previa.temQuadro = true } }
    Timer { interval: 300; running: !p.tocando && previa.temQuadro; onTriggered: { previa.stop(); previa.temQuadro = false } }
    onTocandoChanged: if (tocando && previa.mediaStatus === MediaPlayer.LoadedMedia) previa.play()
}
