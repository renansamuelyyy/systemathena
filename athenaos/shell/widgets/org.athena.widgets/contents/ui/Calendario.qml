import QtQuick
import org.athena.vidro
import org.kde.plasma.plasma5support as P5Support

Item {
    id: raiz
    property var conf
    P5Support.DataSource { id: abrir; engine: "executable"; onNewData: (fonte) => disconnectSource(fonte) }
    // tamanhos fracionados do desenho (11,5 e 12,5 px): o Qt só aceita pixel inteiro, então convertemos para pontos
    // medindo a fonte de verdade (o DPI de fonte do sistema pode não ser 96)
    FontMetrics { id: _fmPx; font.family: "Inter"; font.pixelSize: 100 }
    FontMetrics { id: _fmPt; font.family: "Inter"; font.pointSize: 75 }
    readonly property real kPt: _fmPt.height > 0 ? 0.75 * _fmPx.height / _fmPt.height : 0.75

    property date hoje: new Date()
    Timer {   // vira o dia à meia-noite
        running: true; repeat: true; triggeredOnStart: true
        interval: 60000
        onTriggered: { const d = new Date(); if (d.getDate() !== raiz.hoje.getDate()) raiz.hoje = d }
    }
    readonly property var meses: ["JANEIRO", "FEVEREIRO", "MARÇO", "ABRIL", "MAIO", "JUNHO", "JULHO", "AGOSTO", "SETEMBRO", "OUTUBRO", "NOVEMBRO", "DEZEMBRO"]

    Cartao {
        anchors.fill: parent
        id: c

        Text {
            text: raiz.meses[raiz.hoje.getMonth()]
            color: c.acento
            font.family: "Inter"; font.pixelSize: 11; font.weight: 650; font.letterSpacing: 0.44
        }
        Grid {
            id: grade
            readonly property bool seis: inicio + dias > 35         // mês de seis semanas (janeiro de 2027): as linhas se juntam um pouco e o último dia não encosta na borda
            y: seis ? 17 : 14 + 7
            width: parent.width
            columns: 7
            rowSpacing: seis ? 0.9 : 2
            readonly property real col: width / 7
            readonly property int inicio: (new Date(raiz.hoje.getFullYear(), raiz.hoje.getMonth(), 1).getDay() + (Formatos.semanaSegunda ? 6 : 0)) % 7
            readonly property int dias: new Date(raiz.hoje.getFullYear(), raiz.hoje.getMonth() + 1, 0).getDate()
            Repeater {
                model: Formatos.semanaSegunda ? ["S", "T", "Q", "Q", "S", "S", "D"] : ["D", "S", "T", "Q", "Q", "S", "S"]
                delegate: Item {
                    required property string modelData
                    width: grade.col; height: 15
                    Text {
                        anchors.centerIn: parent
                        text: modelData
                        color: c.esc ? Qt.rgba(235 / 255, 238 / 255, 245 / 255, 0.6) : Qt.rgba(28 / 255, 31 / 255, 38 / 255, 0.62)
                        font.family: "Inter"; font.pointSize: 9.5 * raiz.kPt; font.hintingPreference: Font.PreferNoHinting; font.weight: 600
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
                        font.family: "Inter"; font.pointSize: 10.5 * raiz.kPt; font.hintingPreference: Font.PreferNoHinting; font.weight: parent.eHoje ? 650 : 500
                        font.features: { "tnum": 1, "cv11": 1 }
                    }
                }
            }
        }
        MouseArea { anchors { fill: parent; margins: -14 } cursorShape: Qt.PointingHandCursor; Accessible.role: Accessible.Button; Accessible.name: "Abrir o Calendário"; onClicked: abrir.connectSource("athena-calendario") }
    }
}
