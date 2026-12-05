import QtQuick
import QtQuick.Layouts
import org.kde.plasma.plasmoid
import org.kde.plasma.core as PlasmaCore

PlasmoidItem {
    id: raiz
    Plasmoid.backgroundHints: PlasmaCore.Types.NoBackground
    preferredRepresentation: fullRepresentation
    property date hoje: new Date()
    Timer {   // vira o dia à meia-noite
        running: true; repeat: true; triggeredOnStart: true
        interval: 60000
        onTriggered: { const d = new Date(); if (d.getDate() !== raiz.hoje.getDate()) raiz.hoje = d }
    }
    readonly property var meses: ["JANEIRO", "FEVEREIRO", "MARÇO", "ABRIL", "MAIO", "JUNHO", "JULHO", "AGOSTO", "SETEMBRO", "OUTUBRO", "NOVEMBRO", "DEZEMBRO"]

    fullRepresentation: Cartao {
        id: c
        Layout.preferredWidth: 158; Layout.preferredHeight: 158
        Layout.minimumWidth: 158; Layout.minimumHeight: 158

        Text {
            text: raiz.meses[raiz.hoje.getMonth()]
            color: c.acento
            font.family: "Inter"; font.pixelSize: 11; font.weight: 650; font.letterSpacing: 0.44
        }
        Grid {
            id: grade
            y: 14 + 7
            width: parent.width
            columns: 7
            rowSpacing: 2
            readonly property real col: width / 7
            readonly property int inicio: new Date(raiz.hoje.getFullYear(), raiz.hoje.getMonth(), 1).getDay()
            readonly property int dias: new Date(raiz.hoje.getFullYear(), raiz.hoje.getMonth() + 1, 0).getDate()
            Repeater {
                model: ["D", "S", "T", "Q", "Q", "S", "S"]
                delegate: Item {
                    required property string modelData
                    width: grade.col; height: 15
                    Text {
                        anchors.centerIn: parent
                        text: modelData
                        color: c.esc ? Qt.rgba(235 / 255, 238 / 255, 245 / 255, 0.42) : Qt.rgba(28 / 255, 31 / 255, 38 / 255, 0.38)
                        font.family: "Inter"; font.pointSize: 7.125; font.weight: 600
                    }
                }
            }
            Repeater {
                model: grade.inicio + grade.dias
                delegate: Item {
                    required property int index
                    readonly property int dia: index - grade.inicio + 1
                    readonly property bool eHoje: dia === raiz.hoje.getDate()
                    width: grade.col; height: 15
                    Rectangle {
                        anchors.centerIn: parent
                        width: 16; height: 15; radius: 7.5
                        color: c.acento
                        visible: parent.eHoje && parent.dia > 0
                    }
                    Text {
                        anchors.centerIn: parent
                        visible: parent.dia > 0
                        text: parent.dia
                        color: parent.eHoje ? "white" : c.tx
                        font.family: "Inter"; font.pointSize: 7.875; font.weight: parent.eHoje ? 650 : 500
                        font.features: { "tnum": 1, "cv11": 1 }
                    }
                }
            }
        }
    }
}
