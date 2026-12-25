import QtQuick

// Botão de símbolo do desenho: 32 × 30, cantos 9
Rectangle {
    id: b
    property string traco
    property string dica
    property bool dicaAcima: false
    property color cor: Tema.tx
    property color fundo: "transparent"
    property bool ligado: false
    property bool ativo: true
    property real tamanho: 18
    signal clicado()
    width: 32; height: 30; radius: 9
    color: fundo.a > 0 ? (ma.pressed ? Qt.darker(fundo, 1.12) : ma.containsMouse ? Qt.darker(fundo, 1.05) : fundo) : ma.pressed ? Tema.selecao : ligado || ma.containsMouse ? Tema.seg : "transparent"
    opacity: ativo ? 1 : .35
    activeFocusOnTab: true
    Accessible.role: Accessible.Button; Accessible.name: dica
    Keys.onReturnPressed: clicado()
    Keys.onSpacePressed: clicado()
    Rectangle { visible: b.activeFocus; anchors { fill: parent; margins: -2 } radius: 11; color: "transparent"; border { width: 2; color: Tema.destaque } }
    Traco { anchors.centerIn: parent; nome: b.traco; tamanho: b.tamanho; cor: b.cor }
    MouseArea { id: ma; anchors.fill: parent; hoverEnabled: true; enabled: b.ativo; cursorShape: Qt.PointingHandCursor; onPressed: { espera.stop(); balao.visible = false } onClicked: b.clicado(); onContainsMouseChanged: containsMouse && b.dica ? espera.restart() : (espera.stop(), balao.visible = false) }
    Timer { id: espera; interval: 600; onTriggered: balao.visible = true }
    Rectangle {
        id: balao
        visible: false; z: 500
        anchors.horizontalCenter: parent.horizontalCenter; y: b.dicaAcima ? -height - 6 : parent.height + 5
        width: td.implicitWidth + 16; height: 24; radius: 7; color: Tema.escuro ? "#3A3D49" : "#2B2E38"
        Texto { id: td; anchors.centerIn: parent; text: b.dica; tamanho: 12; cor: "#FFFFFF" }
    }
}
