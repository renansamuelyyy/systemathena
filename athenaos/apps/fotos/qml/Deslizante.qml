import QtQuick

// Controle do editor: nome, valor e a barrinha (arrastar, roda do mouse, dois cliques volta ao zero)
Item {
    id: d
    property string nome
    property real valor: 0
    property real de: -100
    property real ate: 100
    property real neutro: 0
    property string mostrado: (valor > 0 && de < 0 ? "+" : "") + Math.round(valor)
    signal moveu(real v)
    signal soltou()
    width: parent ? parent.width : 0; height: 49
    Accessible.role: Accessible.Slider; Accessible.name: nome
    Text { y: 5; text: d.nome; font { family: Tema.fonte; pixelSize: 13; weight: 500 } color: "#F2F4F8" }
    Text { y: 5; anchors.right: parent.right; text: d.mostrado; font { family: Tema.fonte; pixelSize: 13; features: { "tnum": 1 } } color: Qt.rgba(242 / 255, 244 / 255, 248 / 255, .72) }
    Item {
        id: t
        y: 26; width: parent.width; height: 20
        readonly property real f: (d.valor - d.de) / (d.ate - d.de)
        readonly property real zr: (d.neutro - d.de) / (d.ate - d.de)
        Rectangle { anchors.verticalCenter: parent.verticalCenter; width: parent.width; height: 4; radius: 2; color: Qt.rgba(1, 1, 1, .2) }
        Rectangle { anchors.verticalCenter: parent.verticalCenter; x: 9 + (parent.width - 18) * Math.min(t.f, t.zr); width: (parent.width - 18) * Math.abs(t.f - t.zr); height: 4; radius: 2; color: "#7DAAFF" }
        Rectangle { x: (parent.width - 18) * t.f; anchors.verticalCenter: parent.verticalCenter; width: 18; height: 18; radius: 9; color: "#FFFFFF"; border { width: 1; color: Qt.rgba(0, 0, 0, .2) } }
        MouseArea {
            anchors.fill: parent; anchors.topMargin: -5; anchors.bottomMargin: -5
            preventStealing: true
            function em(e) { let v = d.de + (d.ate - d.de) * Math.max(0, Math.min(1, (e.x - 9) / (width - 18))); if (Math.abs(v - d.neutro) < (d.ate - d.de) * .012) v = d.neutro; d.moveu(d.ate - d.de > 20 ? Math.round(v) : v) }
            onPressed: (e) => em(e)
            onPositionChanged: (e) => em(e)
            onReleased: d.soltou()
            onDoubleClicked: { d.moveu(d.neutro); d.soltou() }
            onWheel: (w) => { const p = (d.ate - d.de) / 100 * (w.angleDelta.y > 0 ? 1 : -1); d.moveu(Math.max(d.de, Math.min(d.ate, d.valor + p))); espera.restart() }
        }
    }
    Timer { id: espera; interval: 500; onTriggered: d.soltou() }
}
