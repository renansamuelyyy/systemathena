import QtQuick
import QtQuick.Window

// Capa de um álbum (cantos já redondos na imagem)
Item {
    id: c
    property string capa
    property int raio: 14
    property bool redonda: false
    readonly property alias pronta: im.pronta
    Rectangle { anchors.fill: parent; radius: c.redonda ? width / 2 : c.raio; color: Tema.seg; visible: !im.pronta }
    Image {
        id: im
        readonly property bool pronta: status === Image.Ready
        anchors.fill: parent; asynchronous: true; cache: true
        sourceSize: Qt.size(Math.ceil(c.width * Screen.devicePixelRatio), Math.ceil(c.height * Screen.devicePixelRatio))
        source: c.capa && c.width > 0 ? "image://capa/" + c.capa + "?r=" + (c.redonda ? c.width / 2 : c.raio) + "&l=" + c.width : ""
    }
}
