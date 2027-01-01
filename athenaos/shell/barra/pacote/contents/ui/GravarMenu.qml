import QtQuick
import QtQuick.Window
import org.kde.plasma.plasmoid

// Menu do ponto vermelho da gravação da tela (desenho "O que faltava", prancha 5): vidro escuro de 230 px,
// Parar e salvar (Meta+Shift+R), Pausar (ou Continuar), Com microfone (ligado/desligado), Cancelar sem salvar.
Window {
    id: menu
    visible: false
    color: "transparent"
    flags: Qt.Popup | Qt.FramelessWindowHint
    property real fechadaEm: 0
    readonly property rect miolo: Qt.rect(caixa.x, caixa.y, caixa.width, caixa.height)       // clique fora daqui fecha (barra: fora.h)
    readonly property var g: Plasmoid.gravacao
    readonly property int mE: 40
    readonly property int mT: 4
    readonly property int mB: 60
    width: mE + 230 + mE
    height: mT + caixa.height + mB
    property int sobre: -1

    function abrir(centroX) {
        x = Math.round(centroX - width / 2)
        y = transientParent ? transientParent.height : 30
        sobre = -1
        visible = true
        requestActivate()
    }
    property double abertaEm: 0    // (barra: fora.h e os ícones: um clique duplo conta como um)
    onVisibleChanged: if (visible) abertaEm = Date.now(); else fechadaEm = Date.now()
    onActiveChanged: if (!active) close()
    Shortcut { sequences: [StandardKey.Cancel]; onActivated: menu.close() }

    readonly property var opcoes: [
        { texto: "Parar e salvar", atalho: "Windows+Shift+R", acao: () => g.parar() },
        { texto: g && g.estado === "pausado" ? "Continuar" : "Pausar", atalho: "", acao: () => g.estado === "pausado" ? g.continuar() : g.pausar() },
        { texto: "Com microfone", atalho: g && g.microfone ? "ligado" : "desligado", acao: () => g.microfoneLigado(!g.microfone) },
        { texto: "Cancelar sem salvar", atalho: "", acao: () => g.cancelar() }
    ]

    Rectangle {
        id: caixa
        x: menu.mE; y: menu.mT
        width: 230; height: col.implicitHeight + 12
        radius: 12
        color: Qt.rgba(40 / 255, 42 / 255, 50 / 255, 0.94)
        border { width: 1; color: Qt.rgba(1, 1, 1, 0.08) }
        Column {
            id: col
            y: 6; width: parent.width
            Repeater {
                model: menu.opcoes
                delegate: Item {
                    required property var modelData
                    required property int index
                    width: col.width; height: 30
                    Rectangle {
                        x: 6; width: parent.width - 12; height: 30; radius: 7
                        color: menu.sobre === index ? "#3478F6" : "transparent"
                    }
                    Text {
                        x: 16; anchors.verticalCenter: parent.verticalCenter
                        text: modelData.texto
                        color: "white"
                        font { family: "Inter"; pixelSize: 14 }
                    }
                    Text {
                        anchors { right: parent.right; rightMargin: 16; verticalCenter: parent.verticalCenter }
                        text: modelData.atalho
                        color: Qt.rgba(1, 1, 1, 0.6)
                        font { family: "Inter"; pixelSize: 12 }
                    }
                    MouseArea {
                        anchors.fill: parent
                        hoverEnabled: true
                        onEntered: menu.sobre = index
                        onExited: if (menu.sobre === index) menu.sobre = -1
                        onClicked: { const a = modelData.acao; menu.close(); a() }
                    }
                }
            }
        }
    }
}
