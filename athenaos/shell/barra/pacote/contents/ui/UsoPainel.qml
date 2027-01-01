import QtQuick
import QtQuick.Window
import org.kde.plasma.plasmoid
import org.kde.plasma.plasma5support as P5Support

// Painel "Em uso agora" (desenho "Athena OS · Segurança", prancha 9): quem está com a câmera e o microfone.
Window {
    id: painel
    visible: false
    color: "transparent"
    flags: Qt.Popup | Qt.FramelessWindowHint
    property bool esc: false
    property real fechadaEm: 0
    readonly property rect miolo: Qt.rect(caixa.x, caixa.y, caixa.width, caixa.height)       // clique fora daqui fecha (barra: fora.h)
    // tamanhos fracionados do desenho (px): o Qt só aceita pixel inteiro, então vão em pontos, medindo a fonte de verdade
    FontMetrics { id: _fmPx; font.family: "Inter"; font.pixelSize: 100 }
    FontMetrics { id: _fmPt; font.family: "Inter"; font.pointSize: 75 }
    readonly property real kPt: _fmPt.height > 0 ? 0.75 * _fmPx.height / _fmPt.height : 0.75
    readonly property int mE: 40
    readonly property int mT: 6
    readonly property int mB: 60
    width: mE + 320 + mE
    height: mT + caixa.height + mB
    readonly property color tx: esc ? "#F2F4F8" : "#1C1F26"
    readonly property color tx2: esc ? Qt.rgba(242 / 255, 244 / 255, 248 / 255, .78) : Qt.rgba(28 / 255, 31 / 255, 38 / 255, .8)
    readonly property color tx3: esc ? Qt.rgba(242 / 255, 244 / 255, 248 / 255, .62) : Qt.rgba(28 / 255, 31 / 255, 38 / 255, .68)
    readonly property var uso: Plasmoid.uso

    function abrir(centroX) {
        x = Math.round(centroX - width / 2)
        y = transientParent ? transientParent.height : 30
        visible = true
        requestActivate()
    }
    property double abertaEm: 0    // (barra: fora.h e os ícones: um clique duplo conta como um)
    onVisibleChanged: if (visible) abertaEm = Date.now(); else fechadaEm = Date.now()
    onActiveChanged: if (!active) close()
    Shortcut { sequences: [StandardKey.Cancel]; onActivated: painel.close() }
    P5Support.DataSource { id: rodar; engine: "executable"; onNewData: (fonte) => disconnectSource(fonte) }

    Rectangle {
        id: caixa
        x: painel.mE; y: painel.mT
        width: 320; height: col.implicitHeight + 20
        radius: 14
        color: painel.esc ? Qt.rgba(44 / 255, 46 / 255, 56 / 255, 0.96) : Qt.rgba(252 / 255, 252 / 255, 254 / 255, 0.96)
        border { width: 1; color: painel.esc ? Qt.rgba(1, 1, 1, 0.08) : Qt.rgba(0, 0, 0, 0.08) }
        Column {
            id: col
            x: 10; y: 10; width: parent.width - 20; spacing: 2
            Text { leftPadding: 10; topPadding: 4; bottomPadding: 6; text: "Em uso agora"; color: painel.tx3; font { family: "Inter"; pixelSize: 12; weight: 600 } }
            Repeater {
                model: painel.uso ? painel.uso.usando : []
                delegate: Item {
                    required property var modelData
                    width: col.width; height: 46
                    Rectangle {
                        x: 10; anchors.verticalCenter: parent.verticalCenter
                        width: 28; height: 28; radius: 7
                        color: modelData.tipo === "camera" ? "#34C759" : "#FF9500"
                        Image {
                            anchors.centerIn: parent; width: 16; height: 16; sourceSize: Qt.size(32, 32)
                            source: "data:image/svg+xml;utf8," + (modelData.tipo === "camera"
                                ? "<svg xmlns='http://www.w3.org/2000/svg' viewBox='0 0 20 20'><rect x='3' y='6.5' width='10' height='7.5' rx='1.6' fill='white'/><path d='M13.5 9.2l3.5-2v6l-3.5-2z' fill='white'/></svg>"
                                : "<svg xmlns='http://www.w3.org/2000/svg' viewBox='0 0 20 20'><rect x='7.5' y='3.5' width='5' height='8.5' rx='2.5' fill='white'/><path d='M5.5 10a4.5 4.5 0 0 0 9 0M10 14.5v2' stroke='white' stroke-width='1.4' fill='none' stroke-linecap='round'/></svg>")
                        }
                    }
                    Column {
                        x: 48; anchors.verticalCenter: parent.verticalCenter; spacing: 1
                        Text { text: modelData.app; color: painel.tx; font { family: "Inter"; pixelSize: 13; weight: 600 } }
                        Text { text: (modelData.tipo === "camera" ? "Câmera" : "Microfone") + " · desde " + modelData.desde; color: painel.tx2; font { family: "Inter"; pointSize: 11.5 * painel.kPt } }
                    }
                    Rectangle {
                        anchors { right: parent.right; rightMargin: 10; verticalCenter: parent.verticalCenter }
                        width: pt.implicitWidth + 28; height: 28; radius: 7
                        color: painel.esc ? Qt.rgba(1, 1, 1, 0.08) : Qt.rgba(0, 0, 0, 0.05)
                        Text { id: pt; anchors.centerIn: parent; text: "Parar"; color: painel.tx; font { family: "Inter"; pixelSize: 13; weight: 500 } }
                        MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: painel.uso.parar(modelData.tipo, modelData.id) }
                    }
                }
            }
            Rectangle { width: col.width - 8; x: 4; height: 1; color: painel.esc ? Qt.rgba(1, 1, 1, 0.06) : Qt.rgba(28 / 255, 31 / 255, 38 / 255, 0.06) }
            Item {
                width: col.width; height: 32
                Text { x: 10; anchors.verticalCenter: parent.verticalCenter; text: "Privacidade e segurança…"; color: "#3478F6"; font { family: "Inter"; pixelSize: 13; weight: 500 } }
                MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: { painel.close(); rodar.connectSource("athena-configuracoes --pagina privacidade") } }
            }
        }
    }
}
