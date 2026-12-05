import QtQuick
import org.kde.kirigami as Kirigami

// Cartão dos widgets (desenho): raio 22, padding 14 × 15, contorno .5 px e sombra 0 12px 30px + 0 1px 2px.
// A sombra é uma imagem de 9 partes feita uma vez na instalação: nada é desfocado enquanto a tela roda.
Item {
    id: c
    // na área de trabalho o Plasma usa texto claro por cima do papel de parede; o tema certo vem das cores de janela
    Kirigami.Theme.colorSet: Kirigami.Theme.Window
    Kirigami.Theme.inherit: false
    readonly property bool esc: Kirigami.Theme.backgroundColor.hslLightness < 0.5
    property color cor1: esc ? "#23262E" : "#FFFFFF"
    property color cor2: esc ? "#1B1D23" : "#FAFAFB"
    property bool padding: true
    default property alias conteudo: dentro.data
    readonly property color tx: esc ? "#F2F4F8" : "#1C1F26"
    readonly property color tx2: esc ? Qt.rgba(242 / 255, 244 / 255, 248 / 255, 0.6) : Qt.rgba(28 / 255, 31 / 255, 38 / 255, 0.55)
    readonly property color linha: esc ? Qt.rgba(1, 1, 1, 0.08) : Qt.rgba(28 / 255, 31 / 255, 38 / 255, 0.08)
    readonly property color acento: "#3478F6"

    // sombra: imagem com margem M = 48 px; a parte de baixo tem +12 px (deslocamento da sombra)
    BorderImage {
        x: -48; y: -48
        width: parent.width + 96; height: parent.height + 96 + 12
        source: Qt.resolvedUrl(c.esc ? "sombra-escuro.png" : "sombra-claro.png")
        border { left: 70; right: 70; top: 70; bottom: 82 }
        smooth: true
    }
    Rectangle {
        anchors.fill: parent
        radius: 22
        gradient: Gradient {
            GradientStop { position: 0; color: c.cor1 }
            GradientStop { position: 1; color: c.cor2 }
        }
        border.width: 1
        border.color: c.esc ? Qt.rgba(1, 1, 1, 0.03) : Qt.rgba(0, 0, 0, 0.025)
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
