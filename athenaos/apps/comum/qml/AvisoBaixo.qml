import QtQuick

// Aviso curto no pé da janela, com um botão opcional (Desfazer)
Rectangle {
    id: a
    property string texto
    property string botao: ""
    signal apertou()
    property var acao: null            // o que o botão faz só desta vez (sem ela, vale o "apertou" da tela)
    readonly property bool podeApertar: opacity > 0 && botao !== ""
    function mostrarCom(t, b, f) { mostrar(t, b); acao = f }
    function apertar() { const a = acao; opacity = 0; if (a) a(); else apertou() }
    function mostrar(t, b) { acao = null; texto = t; botao = b || ""; opacity = 1; some.restart() }
    anchors { horizontalCenter: parent.horizontalCenter; bottom: parent.bottom; bottomMargin: 84 }
    width: lin.width + 32; height: 40; radius: 20; z: 80
    color: Tema.escuro ? "#3A3D49" : "#2B2E38"; opacity: 0; visible: opacity > 0
    Behavior on opacity { NumberAnimation { duration: Tema.duracao } }
    Timer { id: some; interval: a.botao ? 7000 : 2600; onTriggered: a.opacity = 0 }
    Row {
        id: lin
        anchors.centerIn: parent; spacing: 14
        Texto { anchors.verticalCenter: parent.verticalCenter; text: a.texto; tamanho: 13; cor: "#FFFFFF" }
        Texto { visible: a.botao !== ""; anchors.verticalCenter: parent.verticalCenter; text: a.botao; tamanho: 13; peso: 600; cor: "#8FB6FF"; Toque { anchors { fill: parent; margins: -8 } cursorShape: Qt.PointingHandCursor; onClicked: a.apertar() } }
    }
}
