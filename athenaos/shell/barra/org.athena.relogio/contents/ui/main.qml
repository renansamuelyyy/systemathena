import QtQuick
import QtQuick.Layouts
import org.kde.plasma.plasmoid
import org.kde.plasma.core as PlasmaCore
import org.kde.kirigami as Kirigami

// "Dom 29 de nov  14:22" — números tabulares, 13 px, peso 500, 16 px da borda direita
PlasmoidItem {
    id: raiz
    Plasmoid.backgroundHints: PlasmaCore.Types.NoBackground
    preferredRepresentation: fullRepresentation
    property date agora: new Date()
    Timer { interval: 1000; running: true; repeat: true; triggeredOnStart: true; onTriggered: raiz.agora = new Date() }
    readonly property var dias: ["Dom", "Seg", "Ter", "Qua", "Qui", "Sex", "Sáb"]
    readonly property var meses: ["jan", "fev", "mar", "abr", "mai", "jun", "jul", "ago", "set", "out", "nov", "dez"]

    fullRepresentation: RowLayout {
        spacing: 0
        Layout.minimumWidth: implicitWidth
        Layout.preferredWidth: implicitWidth
        Text {
            text: raiz.dias[raiz.agora.getDay()] + " " + raiz.agora.getDate() + " de " + raiz.meses[raiz.agora.getMonth()]
                  + "  " + Qt.formatTime(raiz.agora, "hh:mm")
            color: Kirigami.Theme.textColor
            font.family: "Inter"; font.pixelSize: 13; font.weight: 500
            font.letterSpacing: -0.26
            font.features: { "tnum": 1, "cv11": 1 }
            Layout.alignment: Qt.AlignVCenter
        }
        Item { Layout.preferredWidth: 16 }
    }
}
