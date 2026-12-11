import QtQuick
import QtMultimedia

// O tocador do papel animado, à parte: o Qt Multimedia (e o FFmpeg) só são carregados quando o vídeo vai andar,
// e depois do primeiro quadro da tela. Assim a tela de bloqueio aparece na hora com a imagem parada (que é
// o mesmo quadro onde o vídeo está) e o vídeo assume por cima quando chega — ninguém vê a troca.
Item {
    id: v
    property url fonte
    readonly property alias player: mp
    readonly property alias saida: out
    readonly property bool pronto: mp.mediaStatus === MediaPlayer.LoadedMedia || mp.mediaStatus === MediaPlayer.BufferedMedia
                                   || mp.mediaStatus === MediaPlayer.EndOfMedia
    signal carregou()
    signal quadro()
    signal invalido()

    VideoOutput { id: out; anchors.fill: parent; fillMode: VideoOutput.PreserveAspectCrop }
    Connections {
        target: out.videoSink
        function onVideoFrameChanged() { v.quadro() }
    }
    MediaPlayer {
        id: mp
        source: v.fonte
        videoOutput: out
        loops: MediaPlayer.Infinite
        onMediaStatusChanged: {
            if (mediaStatus === MediaPlayer.LoadedMedia) v.carregou()
            if (mediaStatus === MediaPlayer.InvalidMedia) v.invalido()
        }
        onErrorOccurred: (erro, texto) => console.warn("athena-vivo:", texto)
    }
}
