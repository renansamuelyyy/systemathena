import QtQuick

// Escolha de um número (horas, minutos): setas em cima e embaixo, roda do mouse e teclado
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
    activeFocusOnTab: true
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
