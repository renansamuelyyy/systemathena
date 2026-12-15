import QtQuick
import QtQuick.Effects
import org.kde.plasma.plasmoid

// F8 / Meta+P: escolher tela (desenho "Athena OS · Teclas de atalho", prancha 9). No meio da tela, vidro.
// F8 de novo passa para a próxima opção · Enter escolhe · Esc fecha · clique escolhe.
Window {
    id: jt
    visible: false
    color: "transparent"
    flags: Qt.FramelessWindowHint

    property bool esc: false
    readonly property color tx: esc ? "#F2F4F8" : "#1C1F26"
    readonly property color tx2: esc ? Qt.rgba(242 / 255, 244 / 255, 248 / 255, 0.6) : Qt.rgba(28 / 255, 31 / 255, 38 / 255, 0.55)
    readonly property color tx3: esc ? Qt.rgba(242 / 255, 244 / 255, 248 / 255, 0.42) : Qt.rgba(28 / 255, 31 / 255, 38 / 255, 0.42)
    readonly property color vidro: esc ? Qt.rgba(44 / 255, 46 / 255, 56 / 255, 0.82) : Qt.rgba(252 / 255, 252 / 255, 254 / 255, 0.82)
    readonly property color contorno: esc ? Qt.rgba(1, 1, 1, 0.08) : Qt.rgba(0, 0, 0, 0.08)
    readonly property color azul: "#3478F6"

    readonly property int m: 50          // espaço da sombra
    width: m + caixa.width + m
    height: m + caixa.height + m

    readonly property var opcoes: [
        { id: "so", t: "Só esta tela", s: "O monitor ou TV fica desligado" },
        { id: "duplicar", t: "Duplicar", s: "As duas mostram a mesma coisa" },
        { id: "estender", t: "Estender", s: "Uma tela grande, dividida nas duas" },
        { id: "outra", t: "Só a outra tela", s: "A tela do notebook desliga" }]
    property int atual: 0
    property bool temOutra: false
    property string nomeOutra: ""

    Component.onCompleted: Plasmoid.prepararTelas(jt)

    function abrir() {
        if (visible) { if (temOutra) atual = (atual + 1) % 4; fechaSozinha.restart(); return }
        const l = Plasmoid.saidas()
        // só há o que escolher com duas telas ligadas (num PC de mesa com um monitor só, a única tela não é "a outra")
        const interna = l.find(x => x.interna) || l[0] || null
        const outra = l.length >= 2 ? l.find(x => x.nome !== interna.nome) : null
        temOutra = !!outra
        nomeOutra = outra ? outra.conexao : ""
        if (!outra) atual = 0
        else if (interna && interna.ligada && outra.ligada) atual = 2
        else if (outra.ligada && !(interna && interna.ligada)) atual = 3
        else atual = 0
        visible = true
        requestActivate()
        fechaSozinha.restart()
        Qt.callLater(() => Plasmoid.forma(jt, Qt.rect(caixa.x, caixa.y, caixa.width, caixa.height), 22, 1.6))
    }
    function escolher(i) {
        visible = false
        if (temOutra) Plasmoid.aplicarTelas(opcoes[i].id)
    }
    // sem outra tela ligada, o aviso some sozinho; com outra, espera a escolha (mas não fica aberto para sempre)
    Timer { id: fechaSozinha; interval: jt.temOutra ? 12000 : 2500; onTriggered: jt.visible = false }

    Connections { target: Plasmoid; function onPedirTelas() { jt.abrir() } }

    Item {
        anchors.fill: parent
        focus: true
        Keys.onPressed: (ev) => {
            if (ev.key === Qt.Key_Escape) { jt.visible = false; ev.accepted = true }
            else if (ev.key === Qt.Key_Return || ev.key === Qt.Key_Enter) { jt.escolher(jt.atual); ev.accepted = true }
            else if (jt.temOutra && (ev.key === Qt.Key_Right || ev.key === Qt.Key_F8 || ev.key === Qt.Key_Tab)) { jt.atual = (jt.atual + 1) % 4; fechaSozinha.restart(); ev.accepted = true }
            else if (jt.temOutra && (ev.key === Qt.Key_Left || ev.key === Qt.Key_Backtab)) { jt.atual = (jt.atual + 3) % 4; fechaSozinha.restart(); ev.accepted = true }
        }
    }

    // sombra (0 22px 60px) só por fora
    Item { id: fonteSombra; anchors.fill: parent; visible: false
        Rectangle { x: caixa.x; y: caixa.y; width: caixa.width; height: caixa.height; radius: 22; color: "black" } }
    Item { id: furo; anchors.fill: parent; visible: false; layer.enabled: true
        Rectangle { x: caixa.x; y: caixa.y; width: caixa.width; height: caixa.height; radius: 22; color: "black" } }
    MultiEffect {
        anchors.fill: parent; source: fonteSombra
        shadowEnabled: true; shadowColor: Qt.rgba(0, 0, 0, jt.esc ? 0.35 : 0.18); shadowVerticalOffset: 12
        blurMax: 36; shadowBlur: 1.0; maskEnabled: true; maskSource: furo; maskInverted: true; autoPaddingEnabled: false
    }

    Rectangle {
        id: caixa
        x: jt.m; y: jt.m
        width: 20 + 4 * 178 + 3 * 8 + 20
        height: col.implicitHeight + 40
        radius: 22
        color: jt.vidro
        border { width: 1; color: jt.contorno }
        Column {
            id: col
            x: 20; y: 20
            width: parent.width - 40
            spacing: 0
            Item {
                width: parent.width; height: 20
                Row { x: 4; spacing: 10; anchors.verticalCenter: parent.verticalCenter
                    Image { width: 20; height: 20; sourceSize: Qt.size(40, 40); anchors.verticalCenter: parent.verticalCenter
                            source: "data:image/svg+xml;utf8," + encodeURIComponent('<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" fill="none" stroke="' + String(jt.tx) + '" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round"><rect x="3" y="4.5" width="18" height="12" rx="2"/><path d="M9 20h6M12 16.5V20"/></svg>') }
                    Text { anchors.verticalCenter: parent.verticalCenter; text: "Escolher tela"; color: jt.tx; font { family: "Inter"; pixelSize: 15; weight: 650 } } }
                Text { anchors.right: parent.right; anchors.rightMargin: 4; anchors.verticalCenter: parent.verticalCenter
                       text: jt.temOutra ? jt.nomeOutra : "Nenhum monitor ou TV ligado"; color: jt.tx2; font { family: "Inter"; pixelSize: 12; weight: 500 } }
            }
            Item { width: 1; height: 16 }
            Row {
                spacing: 8
                Repeater {
                    model: jt.opcoes
                    delegate: Rectangle {
                        required property var modelData
                        required property int index
                        readonly property bool sel: index === jt.atual
                        width: 178; height: colOp.implicitHeight + 30; radius: 14
                        color: sel ? Qt.rgba(52 / 255, 120 / 255, 246 / 255, 0.14) : "transparent"
                        border { width: sel ? 2 : 0; color: jt.azul }
                        opacity: jt.temOutra || index === 0 ? 1 : 0.45
                        Column {
                            id: colOp
                            anchors.horizontalCenter: parent.horizontalCenter; y: 16; spacing: 10; width: parent.width - 24
                            // o desenho das duas telas (cheia = ligada; contorno = desligada)
                            Canvas {
                                anchors.horizontalCenter: parent.horizontalCenter
                                width: 72; height: 30
                                property bool s: parent.parent.sel
                                onSChanged: requestPaint()
                                Connections { target: jt; function onEscChanged() { requestPaint() } }
                                onPaint: {
                                    const c = getContext("2d"); c.reset()
                                    const a = s ? String(jt.azul) : String(jt.tx3), b = String(jt.tx3)
                                    function tela(x, cor, cheia) {
                                        c.beginPath(); c.roundedRect(x + 0.9, 6.9, 24.2, 16.2, 3, 3)
                                        if (cheia) { c.fillStyle = cor; c.fill() }
                                        c.lineWidth = 1.8; c.strokeStyle = cor; c.stroke()
                                    }
                                    const t = modelData.id
                                    if (t === "so") { tela(6, a, true); tela(40, b, false) }
                                    else if (t === "duplicar") { tela(6, a, true); tela(40, a, true) }
                                    else if (t === "estender") { tela(6, a, true); tela(34, a, true) }
                                    else { tela(6, b, false); tela(40, a, true) }
                                }
                            }
                            Text { width: parent.width; horizontalAlignment: Text.AlignHCenter; text: modelData.t; color: jt.tx; font { family: "Inter"; pixelSize: 13; weight: 650 } }
                            Text { width: parent.width; horizontalAlignment: Text.AlignHCenter; wrapMode: Text.WordWrap; lineHeight: 15; lineHeightMode: Text.FixedHeight
                                   text: modelData.s; color: jt.tx2; font { family: "Inter"; pointSize: 11.5 * 0.75 } }
                        }
                        MouseArea { anchors.fill: parent; enabled: jt.temOutra; cursorShape: Qt.PointingHandCursor; onClicked: jt.escolher(index) }
                    }
                }
            }
            Item { width: 1; height: 14 }
            Text { x: 4; text: jt.temOutra ? "Aperte F8 de novo para passar para a próxima · Enter escolhe · Esc fecha"
                                          : "Ligue um monitor ou TV no notebook para escolher como usar as duas telas"
                   color: jt.tx2; font { family: "Inter"; pixelSize: 12 } }
        }
    }
}
