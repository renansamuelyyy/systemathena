import QtQuick

// Aviso curto no pé da janela, com um botão opcional (Desfazer)
Rectangle {
    id: a
    property string texto
    property string botao: ""
    signal apertou()
    function mostrar(t, b) { texto = t; botao = b || ""; opacity = 1; some.restart() }
    anchors { horizontalCenter: parent.horizontalCenter; bottom: parent.bottom; bottomMargin: 84 }
    width: lin.width + 32; height: 40; radius: 20; z: 80
    color: Tema.escuro ? "#3A3D49" : "#2B2E38"; opacity: 0; visible: opacity > 0
    Behavior on opacity { NumberAnimation { duration: Tema.duracao } }
    Timer { id: some; interval: a.botao ? 7000 : 2600; onTriggered: a.opacity = 0 }
    Row {
        id: lin
        anchors.centerIn: parent; spacing: 14
        Texto { anchors.verticalCenter: parent.verticalCenter; text: a.texto; tamanho: 13; cor: "#FFFFFF" }
        Texto { visible: a.botao !== ""; anchors.verticalCenter: parent.verticalCenter; text: a.botao; tamanho: 13; peso: 600; cor: "#8FB6FF"; MouseArea { anchors { fill: parent; margins: -8 } cursorShape: Qt.PointingHandCursor; onClicked: { a.opacity = 0; a.apertou() } } }
    }
}
