import QtQuick

// Hora: dá para digitar (14:30, 14h30, 1430, 14), usar as setas ou escolher na lista
Rectangle {
    id: h
    property int minutos: 0
    signal mudou(int m)
    width: 92; height: 30; radius: 8; color: Tema.seg
    border { width: t.activeFocus ? 2 : 0; color: Qt.rgba(Tema.destaque.r, Tema.destaque.g, Tema.destaque.b, .6) }
    function texto(m) { return Math.floor(m / 60) + ":" + String(m % 60).padStart(2, "0") }
    onMinutosChanged: t.text = texto(minutos)
    function valer() { const m = Datas.lerHora(t.text); if (m >= 0 && m !== minutos) mudou(m); t.text = texto(m >= 0 ? m : minutos) }
    TextInput {
        id: t
        anchors { left: parent.left; leftMargin: 10; right: seta.left; verticalCenter: parent.verticalCenter }
        text: h.texto(h.minutos); font { family: Tema.fonte; pixelSize: 13 } color: Tema.tx; selectByMouse: true; selectionColor: Tema.destaque; selectedTextColor: "#FFFFFF"; maximumLength: 5
        Accessible.name: "Hora"
        activeFocusOnTab: true
        onActiveFocusChanged: activeFocus ? selectAll() : h.valer()
        onAccepted: h.valer()
        Keys.onUpPressed: { h.valer(); h.mudou((h.minutos + 15) % 1440) }
        Keys.onDownPressed: { h.valer(); h.mudou((h.minutos + 1425) % 1440) }
    }
    Item {
        id: seta
        anchors { right: parent.right; top: parent.top; bottom: parent.bottom } width: 28
        Traco { anchors.centerIn: parent; nome: "baixo"; tamanho: 13; grossura: 1.8; cor: Tema.tx62 }
        MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: { h.valer(); const l = []; for (let i = 0; i < 48; ++i) l.push(h.texto(i * 30)); Tema.pedirMenu(h, l, Math.round(h.minutos / 30) % 48, (i) => h.mudou(i * 30)) } }
    }
}
