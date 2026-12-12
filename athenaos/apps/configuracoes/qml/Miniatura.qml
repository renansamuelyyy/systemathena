import QtQuick
import QtQuick.Effects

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
    // prévia do vídeo: só carrega (com o Qt Multimedia) a primeira vez que o mouse passa por um papel animado
    property bool jaPassou: false
    onTocandoChanged: if (tocando) jaPassou = true
    Loader {
        anchors.fill: parent
        active: m.video.toString() !== "" && (m.tocando || m.jaPassou)
        sourceComponent: PreviaVideo { video: m.video; tocando: m.tocando; mascara: masc }
    }
    HoverHandler { id: sobre }
    MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: m.clicada() }
}
