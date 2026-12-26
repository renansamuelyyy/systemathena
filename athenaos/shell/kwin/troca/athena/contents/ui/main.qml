import QtQuick
import QtQuick.Effects
import QtQuick.Shapes
import org.kde.plasma.core as PlasmaCore
import org.kde.kirigami as Kirigami
import org.kde.kwin as KWin
import org.athena.vidro

// Trocar de janela (Alt+Tab): desenho "Bloco 4", prancha 1. As janelas em miniatura numa fileira de vidro; a escolhida num
// cartão claro com borda azul e um botão de fechar. Setas, Tab, mouse e Delete (fecha a escolhida).
KWin.TabBoxSwitcher {
    id: caixa
    Instantiator {
        active: caixa.visible
        delegate: PlasmaCore.Dialog {
            location: PlasmaCore.Types.Floating
            visible: true
            backgroundHints: PlasmaCore.Dialog.NoBackground
            flags: Qt.Popup | Qt.X11BypassWindowManagerHint
            x: caixa.screenGeometry.x + Math.round((caixa.screenGeometry.width - width) / 2)
            y: caixa.screenGeometry.y + Math.round((caixa.screenGeometry.height - height) * .42)

            mainItem: Item {
              id: fora
              // espaço em volta para a sombra
              width: painel.width + 120; height: painel.height + 140
              BorderImage { anchors { fill: painel; leftMargin: -60; rightMargin: -60; topMargin: -40; bottomMargin: -80 } border { left: 90; right: 90; top: 70; bottom: 110 } source: "sombra.png"; opacity: .8 }
              Desfoque { anchors.fill: painel; raio: 28 }
              Rectangle { anchors.fill: painel; radius: 28; color: painel.escuro ? Qt.rgba(34 / 255, 36 / 255, 46 / 255, .72) : Qt.rgba(238 / 255, 239 / 255, 245 / 255, .74); border { width: 1; color: painel.escuro ? Qt.rgba(1, 1, 1, .12) : Qt.rgba(1, 1, 1, .5) } }
              FocusScope {
                id: painel
                x: 60; y: 60
                focus: true
                Kirigami.Theme.inherit: false
                Kirigami.Theme.colorSet: Kirigami.Theme.Window
                readonly property bool escuro: Kirigami.Theme.backgroundColor.hslLightness < .5
                readonly property color tx: escuro ? "#F2F4F8" : "#1C1F26"
                readonly property color azul: escuro ? "#4C8DFF" : "#2F6FED"
                readonly property int n: lista.count
                readonly property real proporcao: caixa.screenGeometry.height / Math.max(1, caixa.screenGeometry.width)
                readonly property real larguraMax: caixa.screenGeometry.width * .92 - 32
                readonly property real alturaMax: caixa.screenGeometry.height * .78 - 32
                // o maior cartão (até 236 px) em que todas as janelas cabem, sem rolar
                readonly property var medida: {
                    for (let w = 236; w >= 120; w -= 4) {
                        const h = Math.round((w - 24) * proporcao) + 62, c = Math.max(1, Math.min(n, Math.floor((larguraMax + 4) / (w + 4)))), l = Math.ceil(n / c)
                        if (l * (h + 4) <= alturaMax || w === 120) {
                            // fileiras parecidas: 7 janelas em 4 + 3, não 6 + 1
                            const cc = l > 1 ? Math.ceil(n / l) : c
                            return { w: w, h: h, c: cc, l: Math.ceil(n / cc) }
                        }
                    }
                }
                width: n ? medida.c * (medida.w + 4) - 4 + 28 : 320
                height: n ? Math.min(alturaMax, medida.l * (medida.h + 4) - 4) + 28 : 96

                // "Documento — App": uma janela só mostra o nome do app; com mais de uma, o que muda entre elas
                property var titulos: []
                function lerTitulos() { const t = []; for (let i = 0; i < nomes.count; ++i) t.push(nomes.objectAt(i) ? nomes.objectAt(i).t : ""); titulos = t }
                function partir(c) { const i = Math.max(c.lastIndexOf(" — "), c.lastIndexOf(" – ")), j = i > 0 ? i : c.lastIndexOf(" - "); return j > 0 ? [c.slice(0, j), c.slice(j + 3)] : [c, ""] }
                function nome(c) { const p = partir(c); return !p[1] || titulos.filter((o) => partir(o)[1] === p[1]).length > 1 ? p[0] : p[1] }
                Instantiator {
                    id: nomes
                    model: caixa.model
                    delegate: QtObject { required property string caption; readonly property string t: caption; onTChanged: Qt.callLater(painel.lerTitulos) }
                    onObjectAdded: Qt.callLater(painel.lerTitulos)
                    onObjectRemoved: Qt.callLater(painel.lerTitulos)
                }

                GridView {
                    id: lista
                    anchors { fill: parent; margins: 14 }
                    anchors.rightMargin: 10; anchors.bottomMargin: 10
                    focus: true
                    clip: contentHeight > height + 4
                    boundsBehavior: Flickable.StopAtBounds
                    model: caixa.model
                    currentIndex: caixa.currentIndex
                    onCurrentIndexChanged: caixa.currentIndex = currentIndex
                    cellWidth: painel.medida.w + 4; cellHeight: painel.medida.h + 4
                    keyNavigationWraps: true
                    highlightMoveDuration: 0
                    // as setas a grade já entende; Delete fecha a janela escolhida
                    Keys.onDeletePressed: if (currentIndex >= 0) caixa.model.close(currentIndex)
                    delegate: Item {
                        id: c
                        required property int index
                        required property string caption
                        required property var icon
                        required property var windowId
                        required property bool closeable
                        required property bool minimized
                        readonly property bool escolhida: GridView.isCurrentItem
                        width: lista.cellWidth - 4; height: lista.cellHeight - 4
                        Accessible.role: Accessible.ListItem
                        Accessible.name: caption
                        Rectangle {
                            anchors.fill: parent; radius: 20
                            color: c.escolhida ? (painel.escuro ? Qt.rgba(1, 1, 1, .14) : "#FFFFFF") : passa.hovered ? (painel.escuro ? Qt.rgba(1, 1, 1, .06) : Qt.rgba(1, 1, 1, .34)) : "transparent"
                            border { width: c.escolhida ? 3 : 0; color: painel.azul }
                        }
                        Item {
                            id: vista
                            x: 12; y: 12; width: parent.width - 24; height: parent.height - 62
                            // a miniatura com a proporção da janela, de cantos redondos
                            KWin.WindowThumbnail { id: original; visible: false; wId: c.windowId }
                            readonly property real iw: Math.max(1, original.implicitWidth)
                            readonly property real ih: Math.max(1, original.implicitHeight)
                            readonly property real esc: Math.min(width / iw, height / ih)
                            Item {
                                id: caixinha
                                anchors.centerIn: parent
                                width: Math.round(vista.iw * vista.esc); height: Math.round(vista.ih * vista.esc)
                                opacity: c.minimized ? .62 : 1
                                Rectangle { anchors { fill: parent; margins: -1 } y: 2; radius: molde.raio + 1; color: "transparent"; border { width: 1; color: Qt.rgba(0, 0, 0, painel.escuro ? .4 : .12) } }
                                Item { id: foto; anchors.fill: parent; visible: false; layer.enabled: true; layer.smooth: true; KWin.WindowThumbnail { anchors.fill: parent; wId: c.windowId } }
                                Item { id: molde; readonly property real raio: Math.max(7, 22 * vista.esc); anchors.fill: parent; visible: false; layer.enabled: true; Rectangle { anchors.fill: parent; radius: molde.raio } }
                                Kirigami.Icon { visible: GraphicsInfo.api === GraphicsInfo.Software; anchors.centerIn: parent; width: 56; height: 56; source: c.icon }
                                MultiEffect { anchors.fill: parent; source: foto; maskEnabled: true; maskSource: molde; maskThresholdMin: .5; maskSpreadAtMin: 1; autoPaddingEnabled: false }
                            }
                        }
                        Row {
                            x: 13; height: 26; spacing: 9
                            anchors { bottom: parent.bottom; bottomMargin: 13 }
                            Kirigami.Icon { width: 26; height: 26; source: c.icon }
                            Text { anchors.verticalCenter: parent.verticalCenter; width: c.width - 26 - 9 - 26; elide: Text.ElideRight; textFormat: Text.PlainText; text: painel.nome(c.caption); color: painel.tx; font { family: "Inter"; pixelSize: 14; weight: c.escolhida ? 600 : 500 } }
                        }
                        HoverHandler { id: passa }
                        TapHandler { onTapped: caixa.model.activate(c.index) }
                        TapHandler { acceptedButtons: Qt.MiddleButton; onTapped: if (c.closeable) caixa.model.close(c.index) }
                        // fechar: na escolhida e na que está embaixo do ponteiro
                        Rectangle {
                            visible: c.closeable && (c.escolhida || passa.hovered)
                            anchors { right: parent.right; top: parent.top; margins: 3 }
                            width: 28; height: 28; radius: 14
                            color: mf.pressed ? "#000000" : mf.containsMouse ? "#3A3F4C" : "#1C1F26"
                            border { width: 1; color: Qt.rgba(1, 1, 1, .25) }
                            Accessible.role: Accessible.Button; Accessible.name: "Fechar " + c.caption
                            Shape {
                                anchors.fill: parent; preferredRendererType: Shape.CurveRenderer
                                ShapePath { strokeColor: "white"; strokeWidth: 2; fillColor: "transparent"; capStyle: ShapePath.RoundCap; PathSvg { path: "M10 10L18 18M18 10L10 18" } }
                            }
                            MouseArea { id: mf; anchors.fill: parent; hoverEnabled: true; onClicked: caixa.model.close(c.index) }
                        }
                    }
                }
                Text { visible: painel.n === 0; anchors.centerIn: parent; text: "Nenhuma janela aberta"; color: painel.tx; font { family: "Inter"; pixelSize: 15; weight: 600 } }
              }
            }
        }
    }
}
