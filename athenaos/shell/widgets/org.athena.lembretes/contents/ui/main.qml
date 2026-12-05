import QtQuick
import QtQuick.Layouts
import org.kde.plasma.plasmoid
import org.kde.plasma.core as PlasmaCore

// Lembretes (desenho): quantos são, em azul, e os três primeiros com um círculo para marcar como feito.
// Clicar no título adiciona um lembrete; tudo fica salvo.
PlasmoidItem {
    id: raiz
    Plasmoid.backgroundHints: PlasmaCore.Types.NoBackground
    preferredRepresentation: fullRepresentation
    readonly property var itens: Plasmoid.configuration.itens || []
    function salvar(l) { Plasmoid.configuration.itens = l }

    fullRepresentation: Cartao {
        id: c
        Layout.preferredWidth: 158; Layout.preferredHeight: 158
        Layout.minimumWidth: 158; Layout.minimumHeight: 158

        Item {
            id: topo
            width: parent.width; height: 30
            Text {
                id: numero
                text: raiz.itens.length
                color: c.acento
                font.family: "Inter"; font.pixelSize: 26; font.weight: 650
                font.features: { "tnum": 1, "cv11": 1 }
            }
            Text {
                anchors.right: parent.right
                anchors.baseline: numero.baseline
                text: novo.visible ? "Enter salva" : "Lembretes"
                color: c.tx2
                font.family: "Inter"; font.pixelSize: 12; font.weight: 600
            }
            MouseArea { anchors.fill: parent; onClicked: { novo.visible = true; novo.forceActiveFocus() } }
        }
        Column {
            y: topo.height + 2
            width: parent.width
            TextInput {
                id: novo
                visible: false
                width: parent.width; height: 26
                verticalAlignment: TextInput.AlignVCenter
                color: c.tx; font.family: "Inter"; font.pointSize: 9.375
                Text { visible: !novo.text; anchors.verticalCenter: parent.verticalCenter; text: "Novo lembrete"; color: c.tx2; font: novo.font }
                Keys.onReturnPressed: { if (text.trim()) raiz.salvar([text.trim()].concat(raiz.itens)); text = ""; visible = false }
                Keys.onEscapePressed: { text = ""; visible = false }
                onActiveFocusChanged: if (!activeFocus) { text = ""; visible = false }
            }
            Repeater {
                model: raiz.itens.slice(0, novo.visible ? 2 : 3)
                delegate: Item {
                    required property string modelData
                    required property int index
                    width: parent.width; height: 28
                    Rectangle {
                        id: bola
                        width: 12; height: 12; radius: 6
                        anchors.verticalCenter: parent.verticalCenter
                        color: area.containsMouse ? Qt.alpha(c.acento, 0.25) : "transparent"
                        border.width: 1.5; border.color: c.acento
                        MouseArea {
                            id: area
                            anchors.fill: parent; anchors.margins: -6; hoverEnabled: true
                            // marcar como feito tira da lista
                            onClicked: { let l = raiz.itens.slice(); l.splice(index, 1); raiz.salvar(l) }
                        }
                    }
                    Text {
                        x: 21; width: parent.width - 21; elide: Text.ElideRight
                        anchors.verticalCenter: parent.verticalCenter
                        text: modelData
                        color: c.tx; font.family: "Inter"; font.pointSize: 9.375
                    }
                    Rectangle { anchors.bottom: parent.bottom; width: parent.width; height: 1; color: Qt.alpha(c.linha, c.linha.a * 0.5) }
                }
            }
            Text {
                visible: raiz.itens.length === 0 && !novo.visible
                width: parent.width; height: 60
                verticalAlignment: Text.AlignVCenter
                wrapMode: Text.Wrap
                text: "Toque no número para adicionar um lembrete"
                color: c.tx2; font.family: "Inter"; font.pixelSize: 12
            }
        }
    }
}
