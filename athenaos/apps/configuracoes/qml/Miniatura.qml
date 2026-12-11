import QtQuick
import QtQuick.Effects
import QtMultimedia

// Foto com cantos arredondados; anel de 3 px na cor de destaque quando escolhida, meio pixel quando não.
// Papel animado: com "video", a prévia anda só enquanto o mouse está em cima (o vídeo nem carrega fora disso).
Item {
    id: m
    property url fonte
    property int raio: 9
    property bool escolhida: false
    property url video
    signal clicada()
    readonly property bool tocando: video.toString() !== "" && sobre.hovered

    Rectangle {
        anchors.fill: parent; anchors.margins: m.escolhida ? -3 : -1
        radius: m.escolhida ? m.raio + 3 : m.raio + 1
        color: m.escolhida ? Tema.destaque : Tema.contornoFoto
    }
    Image {
        id: foto
        anchors.fill: parent
        source: m.fonte
        fillMode: Image.PreserveAspectCrop
        sourceSize.width: Math.ceil(m.width * 2)
        asynchronous: true
        visible: false
    }
    Rectangle { id: masc; anchors.fill: parent; radius: m.raio; visible: false; layer.enabled: true }
    Rectangle { anchors.fill: parent; radius: m.raio; color: Tema.demoFundo }   // enquanto a foto carrega
    MultiEffect { anchors.fill: parent; source: foto; maskEnabled: true; maskSource: masc; maskThresholdMin: .5; maskSpreadAtMin: 1 }
    // prévia do vídeo: aparece suave por cima da foto quando o primeiro quadro chega e some suave ao sair
    Item {
        id: filme
        anchors.fill: parent
        visible: false
        layer.enabled: true
        VideoOutput { id: tela; anchors.fill: parent; fillMode: VideoOutput.PreserveAspectCrop }
    }
    MultiEffect {
        anchors.fill: parent; source: filme; maskEnabled: true; maskSource: masc; maskThresholdMin: .5; maskSpreadAtMin: 1
        visible: opacity > 0
        opacity: m.tocando && previa.temQuadro ? 1 : 0
        Behavior on opacity { NumberAnimation { duration: 260; easing.type: Easing.InOutQuad } }
    }
    MediaPlayer {
        id: previa
        property bool temQuadro: false
        source: m.tocando || temQuadro ? m.video : ""
        videoOutput: tela
        loops: MediaPlayer.Infinite
        onSourceChanged: temQuadro = false
        onMediaStatusChanged: if (mediaStatus === MediaPlayer.LoadedMedia && m.tocando) play()
    }
    Connections { target: tela.videoSink; function onVideoFrameChanged() { if (m.tocando) previa.temQuadro = true } }
    Timer { interval: 300; running: !m.tocando && previa.temQuadro; onTriggered: { previa.stop(); previa.temQuadro = false } }
    onTocandoChanged: if (tocando && previa.mediaStatus === MediaPlayer.LoadedMedia) previa.play()
    HoverHandler { id: sobre }
    MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: m.clicada() }
}
