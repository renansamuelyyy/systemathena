import QtQuick
import QtQuick.Window

// Os três botões da janela, à direita: amarelo minimiza, verde amplia, vermelho fecha
Row {
    id: bj
    property Window janela
    property bool fixa: false
    signal ampliou()
    readonly property bool cheia: !!janela && (janela.visibility === Window.Maximized || janela.visibility === Window.FullScreen)
    spacing: 8
    readonly property bool acesa: !janela || janela.active || passando.hovered
    HoverHandler { id: passando }
    Repeater {
        model: [{ cor: "#FEBC2E", acao: "min" }, { cor: "#28C840", acao: "max" }, { cor: "#FF5F57", acao: "fechar" }]
        delegate: Rectangle {
            required property var modelData
            width: 13; height: 13; radius: 6.5
            color: bj.acesa ? modelData.cor : Tema.escuro ? "#4B4E59" : "#D2D4DA"
            border { width: 1; color: Qt.rgba(0, 0, 0, .06) }
            Rectangle { anchors.fill: parent; radius: width / 2; color: "#000"; opacity: ma.containsMouse ? (ma.pressed ? .22 : .1) : 0 }
            MouseArea {
                id: ma
                anchors { fill: parent; leftMargin: -4; rightMargin: -4; topMargin: -10; bottomMargin: -10 }
                hoverEnabled: true
                onClicked: modelData.acao === "min" ? bj.janela.showMinimized()
                         : modelData.acao === "max" ? (bj.fixa ? bj.ampliou() : bj.cheia ? bj.janela.showNormal() : bj.janela.showMaximized())
                         : bj.janela.close()
            }
        }
    }
}
