import QtQuick
import QtQuick.Effects
import QtCore
import Qt.labs.folderlistmodel
import org.kde.plasma.plasmoid
import org.athena.vidro

// Lembranças (desenho): uma lembrança por dia, escolhida pelo app Fotos (passeios, álbuns, "neste dia" em outros anos);
// clicar abre a lembrança no app. Enquanto o Fotos ainda não montou nenhuma, uma foto da pasta Imagens por dia.
Item {
    id: raiz

    // o app Fotos deixa aqui as capas, com nome "ordem~chave~título.jpg"
    FolderListModel {
        id: prontas
        readonly property string onde: StandardPaths.writableLocation(StandardPaths.GenericDataLocation) + "/athena/fotos/lembrancas"
        folder: onde
        nameFilters: ["*~*~*.jpg"]
        showDirs: false
        sortField: FolderListModel.Name
    }
    // a pasta só nasce quando o Fotos monta as primeiras lembranças: até lá, olha de novo de vez em quando
    Timer { interval: 40000; repeat: true; running: raiz.nProntas < 1; onTriggered: { prontas.folder = "file:///usr/share"; prontas.folder = prontas.onde } }
    // sem a pasta, o FolderListModel mostra a pasta do programa: só vale o que tem o nome certo
    readonly property int nProntas: prontas.status === FolderListModel.Ready && String(prontas.folder).endsWith("/lembrancas") ? prontas.count : 0
    readonly property int qual: {
        if (nProntas < 1) return -1
        // "neste dia, em outro ano" vem primeiro; sem ela, uma diferente a cada dia
        const p = String(prontas.get(0, "fileName")).split("~")
        return p.length > 2 && p[1].startsWith("dia-") ? 0 : Math.floor(hoje.getTime() / 86400000) % nProntas
    }
    readonly property var pronta: qual >= 0 ? String(prontas.get(qual, "fileName")).split("~") : []
    readonly property string chave: pronta.length > 2 ? decodeURIComponent(pronta[1]) : ""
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
    readonly property url foto: chave !== "" ? prontas.get(qual, "fileUrl") : escolha >= 0 ? fotos.get(escolha, "fileUrl") : ""
    // uma foto que ainda está sendo copiada aparecia pela metade, e ficava: só mostra depois que o arquivo para de mudar,
    // e mostra de novo quando ele muda
    property string marca: ""
    property url mostrada: ""
    function olhar() {
        if (foto.toString() === "") { marca = ""; mostrada = ""; return }
        const m = Formatos.pronto(foto), j = foto + "|" + m
        if (m === "") { calma.interval = 1500; return }
        if (j !== marca) { marca = j; mostrada = ""; mostrada = foto }
        calma.interval = 30000
    }
    onFotoChanged: { mostrada = ""; marca = ""; olhar() }
    Timer { id: calma; interval: 1500; repeat: true; running: raiz.foto.toString() !== ""; onTriggered: raiz.olhar() }
    readonly property string titulo: {
        if (chave !== "") return pronta.slice(2).join("~").replace(/\.jpg$/, "")
        if (escolha < 0) return "Suas fotos aparecem aqui"
        let n = String(fotos.get(escolha, "fileBaseName") || "")
        n = n.replace(/[_-]+/g, " ").trim()
        if (!/[a-zà-ú]{3}/i.test(n.replace(/\b(img|dsc[nf]?|pxl|vid|mvimg|whatsapp|image|jpeg)\b/gi, ""))) return "Uma foto sua"       // 2880x1800, 20261224 101500: nome de câmera ou de tamanho não é título
        return n.charAt(0).toUpperCase() + n.slice(1)
    }

    Cartao {
        anchors.fill: parent
        id: c
        padding: false
        cor1: "#1B2235"; cor2: "#1B2235"

        Item {
            anchors.fill: parent
            layer.enabled: true
            layer.effect: MultiEffect { maskEnabled: true; maskSource: mascara }
            Image {
                anchors.fill: parent
                source: raiz.mostrada.toString() !== "" ? raiz.mostrada : raiz.foto.toString() !== "" ? "" : "file:///usr/share/wallpapers/AthenaLamina/contents/images_dark/2880x1800.jpg"; cache: false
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
            onClicked: raiz.chave !== "" ? Qt.openUrlExternally("athena-fotos:lembranca/" + encodeURIComponent(raiz.chave)) : Qt.openUrlExternally(raiz.foto.toString() !== "" ? raiz.foto : "file://" + StandardPaths.writableLocation(StandardPaths.PicturesLocation).toString().replace("file://", ""))
        }
    }
}
