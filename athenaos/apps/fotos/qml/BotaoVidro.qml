import QtQuick

// Botão translúcido sobre a foto: 36 px, cantos 11 (só símbolo, ou texto)
Rectangle {
    id: b
    property string simbolo: ""
    property string texto: ""
    property string dica: ""
    property bool ligado: false
    property bool ativo: true
    property bool claro: false          // branco com letra escura (a ação principal)
    property int tamanhoSimbolo: 18
    property bool umaVez: false         // um clique duplo vale um (apagar)
    signal clicado()
    activeFocusOnTab: ativo && visible
    Keys.onReturnPressed: clicado()
    Keys.onSpacePressed: clicado()
    Rectangle { visible: b.activeFocus; z: 5; anchors { fill: parent; margins: -3 } radius: 14; color: "transparent"; border { width: 2; color: "#FFFFFF" } }
    width: texto ? tx.width + 34 : 36; height: 36; radius: 11
    opacity: ativo ? 1 : .4
    color: claro ? (ma.pressed ? "#DDDFE6" : ma.containsMouse ? "#F0F1F5" : "#FFFFFF") : Qt.rgba(1, 1, 1, ma.pressed ? .34 : ligado ? .27 : ma.containsMouse ? .2 : .12)
    Accessible.role: Accessible.Button
    Accessible.name: dica || texto
    Simbolo { visible: b.simbolo !== ""; anchors.centerIn: parent; nome: b.simbolo; tamanho: b.tamanhoSimbolo; cor: b.claro ? "#1C1F26" : "#FFFFFF" }
    Text { id: tx; visible: b.texto !== ""; anchors.centerIn: parent; text: b.texto; font { family: Tema.fonte; pixelSize: 13; weight: b.claro ? 600 : 500 } color: b.claro ? "#1C1F26" : "#FFFFFF" }
    MouseArea { id: ma; anchors.fill: parent; hoverEnabled: true; enabled: b.ativo; onClicked: b.clicado(); onDoubleClicked: (e) => { if (!b.umaVez) b.clicado() } }
    // nome do botão quando o mouse para em cima
    Rectangle {
        visible: b.dica !== "" && b.texto === "" && ma.containsMouse && espera.passou
        z: 9; y: b.height + 7; x: Math.round((b.width - width) / 2)
        width: td.width + 18; height: 25; radius: 8; color: Qt.rgba(20 / 255, 21 / 255, 27 / 255, .92)
        Text { id: td; anchors.centerIn: parent; text: b.dica; font { family: Tema.fonte; pixelSize: 12 } color: "#FFFFFF" }
    }
    Timer { id: espera; property bool passou: false; interval: 600; running: ma.containsMouse; onTriggered: passou = true; onRunningChanged: if (running) passou = false }
}
