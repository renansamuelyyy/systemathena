import QtQuick
import QtQuick.Layouts
import QtQuick.Effects
import QtCore
import Qt.labs.folderlistmodel
import org.kde.plasma.plasmoid
import org.kde.plasma.core as PlasmaCore

// Lembranças (desenho): uma foto da pasta Imagens por dia, com o nome dela; clicar abre a foto.
PlasmoidItem {
    id: raiz
    Plasmoid.backgroundHints: PlasmaCore.Types.NoBackground
    preferredRepresentation: fullRepresentation

    FolderListModel {
        id: fotos
        folder: StandardPaths.writableLocation(StandardPaths.PicturesLocation)
        nameFilters: ["*.jpg", "*.jpeg", "*.png", "*.webp", "*.JPG", "*.JPEG", "*.PNG", "*.heic", "*.avif"]
        showDirs: false
        sortField: FolderListModel.Name
    }
    property date hoje: new Date()
    Timer { interval: 3600000; running: true; repeat: true; onTriggered: raiz.hoje = new Date() }
    // a mesma foto o dia todo; muda no dia seguinte
    readonly property int escolha: fotos.count > 0 ? (Math.floor(hoje.getTime() / 86400000) % fotos.count) : -1
    readonly property url foto: escolha >= 0 ? fotos.get(escolha, "fileUrl") : ""
    readonly property string titulo: {
        if (escolha < 0) return "Suas fotos aparecem aqui"
        let n = String(fotos.get(escolha, "fileBaseName") || "")
        n = n.replace(/[_-]+/g, " ").trim()
        return n.charAt(0).toUpperCase() + n.slice(1)
    }

    fullRepresentation: Cartao {
        id: c
        padding: false
        cor1: "#1B2235"; cor2: "#1B2235"
        Layout.preferredWidth: 332; Layout.preferredHeight: 158
        Layout.minimumWidth: 158; Layout.minimumHeight: 120

        Item {
            anchors.fill: parent
            layer.enabled: true
            layer.effect: MultiEffect { maskEnabled: true; maskSource: mascara }
            Image {
                anchors.fill: parent
                source: raiz.foto.toString() !== "" ? raiz.foto : "file:///usr/share/wallpapers/AthenaLamina/contents/images_dark/2880x1800.jpg"
                fillMode: Image.PreserveAspectCrop
                horizontalAlignment: Image.AlignLeft
                sourceSize: Qt.size(664, 664)
                asynchronous: true
            }
            Rectangle {
                anchors.fill: parent
                gradient: Gradient {
                    GradientStop { position: 0.45; color: Qt.rgba(0, 0, 0, 0) }
                    GradientStop { position: 1.0; color: Qt.rgba(0, 0, 0, 0.55) }
                }
            }
        }
        Rectangle { id: mascara; anchors.fill: parent; radius: 22; visible: false; layer.enabled: true }

        Column {
            x: 15; anchors.bottom: parent.bottom; anchors.bottomMargin: 13
            Text { text: "LEMBRANÇAS"; color: "white"; opacity: 0.8; font.family: "Inter"; font.pixelSize: 11; font.weight: 600; font.letterSpacing: 0.44 }
            Text { text: raiz.titulo; color: "white"; font.family: "Inter"; font.pixelSize: 15; font.weight: 650 }
        }
        MouseArea {
            anchors.fill: parent
            onClicked: Qt.openUrlExternally(raiz.foto.toString() !== "" ? raiz.foto : "file://" + StandardPaths.writableLocation(StandardPaths.PicturesLocation).toString().replace("file://", ""))
        }
    }
}
