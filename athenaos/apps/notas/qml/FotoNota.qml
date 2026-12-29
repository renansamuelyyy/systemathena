import QtQuick
import QtQuick.Window
import QtQuick.Effects

// Foto ou desenho de uma nota, com cantos redondos, cobrindo a área (como object-fit: cover)
Item {
    id: f
    property string arquivo
    property real raio: 18
    readonly property alias pronta: im.pronta
    readonly property bool desenho: arquivo.endsWith(".desenho")
    Rectangle { anchors.fill: parent; radius: f.raio; color: f.desenho ? (Tema.escuro ? "#262831" : "#FFFFFF") : Tema.seg }
    Image {
        id: im
        readonly property bool pronta: status === Image.Ready
        anchors.fill: parent; visible: false; asynchronous: true; fillMode: f.desenho ? Image.PreserveAspectFit : Image.PreserveAspectCrop
        sourceSize: Qt.size(Math.ceil(width * Screen.devicePixelRatio), Math.ceil(height * Screen.devicePixelRatio))
        source: f.arquivo && f.width > 0 ? "image://nota/" + encodeURIComponent(f.arquivo) + (f.desenho && Tema.escuro ? "?escuro" : "") : ""
        layer.enabled: true
    }
    Item { id: molde; anchors.fill: parent; visible: false; layer.enabled: true; Rectangle { anchors.fill: parent; radius: f.raio } }
    MultiEffect { anchors.fill: parent; visible: im.pronta; source: im; maskEnabled: true; maskSource: molde; maskThresholdMin: .5; maskSpreadAtMin: 1; autoPaddingEnabled: false }
    Rectangle { visible: f.desenho; anchors.fill: parent; radius: f.raio; color: "transparent"; border { width: 1; color: Tema.escuro ? Qt.rgba(1, 1, 1, .12) : Qt.rgba(28 / 255, 31 / 255, 38 / 255, .13) } }
}
