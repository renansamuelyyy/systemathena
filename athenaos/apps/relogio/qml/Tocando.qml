import QtQuick
import QtQuick.Window

// O alarme (ou o timer) tocando: uma janelinha por cima de tudo, com Adiar e Parar. O som começa baixo e sobe.
// Para sozinho depois de 10 min.
Window {
    id: jan
    width: 420
    height: 236
    visible: true
    color: "transparent"
    flags: Qt.Window | Qt.FramelessWindowHint | Qt.WindowStaysOnTopHint
    title: tocando.tipo === "timer" ? "Timer" : "Alarme"
    readonly property bool deTimer: tocando.tipo === "timer"

    Binding { target: Tema; property: "escuro"; value: Aparencia.escuro }
    Binding { target: Tema; property: "destaque"; value: Aparencia.destaque }
    onVisibleChanged: if (visible) Qt.callLater(() => Janela.preparar(jan, Tema.raioJanela, Tema.escuro))
    Component.onCompleted: {
        x = (Screen.width - width) / 2
        y = Math.round(Screen.height * .22)
        Toque.tocar()
        console.info("athena-relogio: tocando", tocando.tipo, tocando.nome, tocando.hora)
    }
    function fim() { Toque.parar(); Qt.quit() }
    Timer { interval: 10 * 60 * 1000; running: true; onTriggered: jan.fim() }

    Rectangle {
        anchors.fill: parent
        radius: Tema.raioJanela
        color: Tema.conteudo
        MouseArea { anchors.fill: parent; onPressed: Janela.mover(jan) }
        Column {
            anchors.centerIn: parent
            spacing: 6
            Quadradinho {
                id: icone
                anchors.horizontalCenter: parent.horizontalCenter
                simbolo: "relogio"; color: "#FF9F0A"; lado: 36; proporcao: .72
                SequentialAnimation on rotation {
                    loops: Animation.Infinite
                    NumberAnimation { to: -10; duration: 90 }
                    NumberAnimation { to: 10; duration: 180 }
                    NumberAnimation { to: 0; duration: 90 }
                    PauseAnimation { duration: 900 }
                }
            }
            Text {
                anchors.horizontalCenter: parent.horizontalCenter
                text: jan.deTimer ? "Acabou o tempo" : (tocando.hora || Qt.formatTime(new Date(), Aparencia.formatoHora))
                font { family: Tema.fonte; pixelSize: jan.deTimer ? 28 : 48; weight: jan.deTimer ? 600 : 300; letterSpacing: jan.deTimer ? 0 : -1; features: { "tnum": 1 } }
                color: Tema.tx
            }
            Texto {
                anchors.horizontalCenter: parent.horizontalCenter
                text: tocando.nome || (jan.deTimer ? "Timer" : "Alarme")
                tamanho: 13; cor: Tema.tx2
            }
            Item { width: 1; height: 10 }
            Row {
                anchors.horizontalCenter: parent.horizontalCenter
                spacing: 10
                Acao {
                    visible: !jan.deTimer
                    secundario: true
                    texto: "Adiar 9 min"
                    implicitWidth: 130; implicitHeight: 32
                    onClicado: { Relogio.adiar(tocando.id, tocando.nome, 9); jan.fim() }
                }
                Acao {
                    texto: "Parar"
                    color: "#FF9F0A"
                    implicitWidth: 130; implicitHeight: 32
                    onClicado: jan.fim()
                }
            }
        }
    }
    Shortcut { sequences: ["Escape", "Return", "Space"]; onActivated: jan.fim() }
}
