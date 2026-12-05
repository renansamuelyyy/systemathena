import QtQuick
import QtQuick.Effects
import org.kde.kirigami as Kirigami

// Cartão dos widgets (desenho): raio 22, padding 14 × 15, sombra 0 12px 30px, contorno .5 px
Item {
    id: c
    readonly property bool esc: Kirigami.Theme.textColor.hslLightness > 0.5
    property color cor1: esc ? "#23262E" : "#FFFFFF"
    property color cor2: esc ? "#1B1D23" : "#FAFAFB"
    property bool padding: true
    default property alias conteudo: dentro.data
    readonly property color tx: esc ? "#F2F4F8" : "#1C1F26"
    readonly property color tx2: esc ? Qt.rgba(242 / 255, 244 / 255, 248 / 255, 0.6) : Qt.rgba(28 / 255, 31 / 255, 38 / 255, 0.55)
    readonly property color linha: esc ? Qt.rgba(1, 1, 1, 0.08) : Qt.rgba(28 / 255, 31 / 255, 38 / 255, 0.08)
    readonly property color acento: "#3478F6"

    Rectangle {
        anchors.fill: parent
        radius: 22
        gradient: Gradient {
            GradientStop { position: 0; color: c.cor1 }
            GradientStop { position: 1; color: c.cor2 }
        }
        border.width: 1
        border.color: c.esc ? Qt.rgba(1, 1, 1, 0.03) : Qt.rgba(0, 0, 0, 0.025)
        layer.enabled: true
        layer.effect: MultiEffect {
            shadowEnabled: true
            shadowColor: c.esc ? Qt.rgba(0, 0, 0, 0.35) : Qt.rgba(20 / 255, 25 / 255, 45 / 255, 0.12)
            shadowVerticalOffset: 12
            blurMax: 30
            shadowBlur: 1.0
        }
    }
    Item {
        id: dentro
        anchors.fill: parent
        anchors.leftMargin: c.padding ? 15 : 0
        anchors.rightMargin: c.padding ? 15 : 0
        anchors.topMargin: c.padding ? 14 : 0
        anchors.bottomMargin: c.padding ? 14 : 0
    }
}
