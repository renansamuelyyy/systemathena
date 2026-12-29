import QtQuick
import QtQuick.Shapes
import org.athena.vidro
import org.kde.plasma.plasma5support as P5Support

// Computador (desenho 22): processador e memória em dois anéis, e a temperatura. Lido a cada 3 s, só com o cartão na tela.
Item {
    id: raiz
    property var conf
    P5Support.DataSource { id: abrir; engine: "executable"; onNewData: (fonte) => disconnectSource(fonte) }
    Maquina { id: m; ativa: raiz.visible }
    Cartao {
        id: c
        anchors.fill: parent
        Item {
            width: 66; height: 66
            Anel { raio: 29; valor: m.processador; cor: "#3478F6" }
            Anel { raio: 19; valor: m.memoria; cor: "#34C759" }
        }
        Column {
            x: 78; y: 13; visible: m.temperatura >= 0
            Text { text: m.temperatura + "°"; color: m.temperatura >= 95 ? "#FF3B30" : m.temperatura >= 85 ? "#FF9500" : c.tx; font { family: "Inter"; pixelSize: 24; weight: 600; features: { "tnum": 1, "cv11": 1 } } }
            Text { text: m.temperatura >= 95 ? "Quente!" : m.temperatura >= 85 ? "Esquentando" : "Normal"; color: c.tx2; font { family: "Inter"; pixelSize: 11 } }
        }
        Linha { y: 84; cor: "#3478F6"; nome: "Processador"; valor: m.processador + "%" }
        Linha { y: 106; cor: "#34C759"; nome: "Memória"; valor: m.memoriaUsada }
        MouseArea { anchors { fill: parent; margins: -14 } cursorShape: Qt.PointingHandCursor; Accessible.role: Accessible.Button; Accessible.name: "Abrir o Monitor"; onClicked: abrir.connectSource("athena-monitor") }
    }
    component Anel: Shape {
        id: an
        property real raio
        property real valor
        property color cor
        property real visto: valor
        Behavior on visto { NumberAnimation { duration: 500; easing.type: Easing.OutCubic } }
        width: 66; height: 66; preferredRendererType: Shape.CurveRenderer
        ShapePath { fillColor: "transparent"; strokeColor: Qt.alpha(an.cor, .18); strokeWidth: 7; PathAngleArc { centerX: 33; centerY: 33; radiusX: an.raio; radiusY: an.raio; startAngle: 0; sweepAngle: 360 } }
        ShapePath { fillColor: "transparent"; strokeColor: an.cor; strokeWidth: 7; capStyle: ShapePath.RoundCap; PathAngleArc { centerX: 33; centerY: 33; radiusX: an.raio; radiusY: an.raio; startAngle: -90; sweepAngle: 3.6 * Math.max(1, an.visto) } }
    }
    component Linha: Item {
        id: li
        property color cor
        property string nome
        property string valor
        width: parent.width; height: 18
        Rectangle { y: 5; width: 8; height: 8; radius: 4; color: li.cor }
        Text { x: 14; text: li.nome; color: c.tx2; font { family: "Inter"; pixelSize: 12 } }
        Text { anchors.right: parent.right; text: li.valor; color: c.tx; font { family: "Inter"; pixelSize: 12; weight: 600; features: { "tnum": 1 } } }
    }
}
