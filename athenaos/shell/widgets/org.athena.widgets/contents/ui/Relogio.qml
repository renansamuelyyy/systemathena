import QtQuick
import org.athena.vidro

// Relógio de ponteiros (desenho 22), com a hora daqui ou de outra cidade (a cidade se troca no próprio cartão).
Item {
    id: raiz
    property var conf
    readonly property var lugar: { const p = String(conf ? conf.relogio || "" : "").split(";"); return p.length === 2 && p[1] ? { nome: p[0], fuso: p[1] } : null }
    property date agora: new Date()
    readonly property int minutos: { const d = lugar ? Fusos.minutosDoDia(lugar.fuso, agora) : -1; return d >= 0 ? d : agora.getHours() * 60 + agora.getMinutes() }
    readonly property bool noite: minutos < 360 || minutos >= 1080
    readonly property string diferenca: { if (!lugar) return ""; let d = Fusos.diferenca(lugar.fuso, agora); if (!d) return "Mesma hora daqui"; const h = Math.floor(Math.abs(d) / 60), m = Math.abs(d) % 60; return (d > 0 ? "+" : "−") + h + " h" + (m ? " " + m : "") }
    function abrirTroca() { troca.abrir() }
    // acerta o tique com a virada do segundo; um giro pequeno por segundo é tudo o que se redesenha
    Timer { running: raiz.visible; repeat: true; triggeredOnStart: true; interval: 1000; onTriggered: { raiz.agora = new Date(); interval = 1010 - raiz.agora.getMilliseconds() } }

    Cartao {
        id: c
        anchors.fill: parent
        cor1: "#2A2D35"; cor2: "#1B1D23"
        Item {
            visible: !troca.aberta; anchors.fill: parent
            Item {
                id: face
                anchors.horizontalCenter: parent.horizontalCenter; y: -3; width: 106; height: 106
                Rectangle { anchors.fill: parent; radius: 53; color: Qt.rgba(1, 1, 1, .06); border { width: 1.5; color: Qt.rgba(1, 1, 1, .2) } }
                Repeater {
                    model: 12
                    delegate: Item {
                        required property int index
                        anchors.fill: parent; rotation: index * 30
                        Rectangle { anchors.horizontalCenter: parent.horizontalCenter; y: 5; width: parent.index % 3 ? 1.5 : 2.5; height: parent.index % 3 ? 5 : 8; radius: 1; color: Qt.rgba(1, 1, 1, parent.index % 3 ? .45 : .9); antialiasing: true }
                    }
                }
                component Ponteiro: Item { id: pt; property real grossura: 3; property real alcance: 30; property real volta: 0; property color cor: "white"; anchors.fill: parent
                    Rectangle { anchors.horizontalCenter: parent.horizontalCenter; y: 53 - pt.alcance; width: pt.grossura; height: pt.alcance + pt.volta; radius: width / 2; color: pt.cor; antialiasing: true } }
                Ponteiro { grossura: 4; alcance: 27; rotation: (raiz.minutos % 720) / 2 }
                Ponteiro { grossura: 3; alcance: 40; rotation: (raiz.minutos % 60) * 6 }
                Ponteiro { grossura: 1.5; alcance: 43; volta: 9; cor: "#FF9F0A"; rotation: raiz.agora.getSeconds() * 6 }
                Rectangle { anchors.centerIn: parent; width: 7; height: 7; radius: 3.5; color: "#FF9F0A"; Rectangle { anchors.centerIn: parent; width: 2.5; height: 2.5; radius: 1.25; color: "#1B1D23" } }
            }
            Text { id: tNome; y: 113; width: parent.width - (raiz.lugar ? tDif.width + 6 : 0); elide: Text.ElideRight; horizontalAlignment: raiz.lugar ? Text.AlignLeft : Text.AlignHCenter; text: raiz.lugar ? raiz.lugar.nome : Formatos.hora(raiz.agora); color: "#F3F4F7"; font { family: "Inter"; pixelSize: 13; weight: 600; features: { "tnum": 1 } } }
            Text { id: tDif; visible: !!raiz.lugar; anchors.right: parent.right; y: 114; text: raiz.diferenca; color: Qt.rgba(243 / 255, 244 / 255, 247 / 255, .74); font { family: "Inter"; pixelSize: 12 } }
            MouseArea { anchors { fill: parent; margins: -14 } cursorShape: Qt.PointingHandCursor; Accessible.role: Accessible.Button; Accessible.name: "Escolher a cidade do relógio"; onClicked: raiz.abrirTroca() }
        }
        TrocaCidade { id: troca; anchors.fill: parent; papel: "#1B1D23"; onEscolhida: (x) => raiz.conf.relogio = String(x.name).replace(/;/g, " ") + ";" + x.timezone }
    }
}
