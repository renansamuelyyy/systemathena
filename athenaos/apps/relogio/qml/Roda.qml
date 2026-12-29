import QtQuick

// Escolha de um número (horas, minutos): setas em cima e embaixo, roda do mouse, setas do teclado ou digitando (07)
Item {
    id: r
    property int valor: 0
    property int minimo: 0
    property int maximo: 59
    property int tamanho: 48
    signal mudou(int valor)
    width: Math.max(72, t.implicitWidth + 12)
    height: tamanho + 60
    function passo(d) {
        const n = maximo - minimo + 1
        valor = minimo + ((valor - minimo + d) % n + n) % n
        mudou(valor)
    }
    // digitar: "7" vale 07; o segundo número completa, e o foco vai para o campo do lado
    property string digitado: ""
    Timer { id: esquece; interval: 1600; onTriggered: r.digitado = "" }
    onActiveFocusChanged: digitado = ""
    function digitar(d) {
        let s = digitado + d; if (Number(s) > maximo) s = d
        valor = Math.max(minimo, Number(s)); mudou(valor)
        if (s.length > 1 || Number(s) * 10 > maximo) { digitado = ""; const p = nextItemInFocusChain(true); if (p && p.passo) p.forceActiveFocus(Qt.TabFocusReason) }
        else { digitado = s; esquece.restart() }
    }
    activeFocusOnTab: true
    Accessible.role: Accessible.SpinBox; Accessible.name: String(valor)
    Keys.onPressed: (e) => {
        if (/^[0-9]$/.test(e.text)) { digitar(e.text); e.accepted = true }
        else if (e.key === Qt.Key_Backspace || e.key === Qt.Key_Delete) { digitado = ""; valor = minimo; mudou(valor); e.accepted = true }
        else if (e.key === Qt.Key_Left || e.key === Qt.Key_Right || e.text === ":") { const p = nextItemInFocusChain(e.key !== Qt.Key_Left); if (p && p.passo) p.forceActiveFocus(Qt.TabFocusReason); e.accepted = true }
    }
    Keys.onUpPressed: passo(1)
    Keys.onDownPressed: passo(-1)
    Rectangle {
        anchors { fill: t; margins: -4 }
        radius: 10
        color: r.activeFocus ? Tema.seg : "transparent"
    }
    Simbolo { anchors.horizontalCenter: parent.horizontalCenter; y: 4; nome: "chevron"; tamanho: 18; cor: maC.containsMouse ? Tema.tx : Tema.tx3; rotation: -90 }
    MouseArea { id: maC; anchors { left: parent.left; right: parent.right; top: parent.top } height: 28; hoverEnabled: true; onClicked: { r.forceActiveFocus(); r.passo(1) } }
    Text {
        id: t
        anchors.centerIn: parent
        text: (r.valor < 10 ? "0" : "") + r.valor
        font { family: Tema.fonte; pixelSize: r.tamanho; weight: 300; features: { "tnum": 1 } }
        color: Tema.tx
    }
    Simbolo { anchors.horizontalCenter: parent.horizontalCenter; anchors.bottom: parent.bottom; anchors.bottomMargin: 4; nome: "chevron"; tamanho: 18; cor: maB.containsMouse ? Tema.tx : Tema.tx3; rotation: 90 }
    MouseArea { id: maB; anchors { left: parent.left; right: parent.right; bottom: parent.bottom } height: 28; hoverEnabled: true; onClicked: { r.forceActiveFocus(); r.passo(-1) } }
    MouseArea {
        anchors { left: parent.left; right: parent.right; top: maC.bottom; bottom: maB.top }
        onClicked: r.forceActiveFocus()
        onWheel: (w) => r.passo(w.angleDelta.y > 0 ? 1 : -1)
    }
}
