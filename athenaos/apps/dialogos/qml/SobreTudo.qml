import QtQuick
import QtQuick.Window

// Pergunta por cima de tudo (compartilhar a tela e permissões): a mesa escurece e o cartão fica com o teclado até responder
Window {
    id: j
    property string nome: "athena-pergunta"
    property real larguraCartao: 356
    property real alturaCartao: 272
    property int folga: 24
    property int raio: 24
    property real alto: .36                 // onde fica o cartão, da folga que sobra em cima e embaixo
    property real referencia: 0             // altura usada para achar o topo (0: a do cartão). Quem muda de tamanho não pula de lugar
    property real escuro: .28
    property bool pronta: false             // os primeiros instantes não aceitam clique nem Enter: ninguém permite sem querer
    default property alias conteudo: dentro.data
    readonly property alias cartao: cart
    signal cancelar()
    visible: false
    color: "transparent"
    flags: Qt.FramelessWindowHint
    Binding { target: Tema; property: "escuro"; value: Aparencia.escuro }
    Binding { target: Tema; property: "destaque"; value: Aparencia.destaque }
    function vidro() { if (visible) Dialogo.vidroEm(j, cart.x, cart.y, cart.width, cart.height, j.raio) }
    function mostrar() { Dialogo.camada(j, j.nome); visible = true; aparece.start(); espera.start(); Qt.callLater(vidro) }
    onWidthChanged: Qt.callLater(vidro)
    onHeightChanged: Qt.callLater(vidro)
    Timer { id: espera; interval: 450; onTriggered: j.pronta = true }
    Rectangle { id: fundo; anchors.fill: parent; color: Qt.rgba(10 / 255, 12 / 255, 22 / 255, j.escuro); opacity: 0; MouseArea { anchors.fill: parent; acceptedButtons: Qt.AllButtons; hoverEnabled: true } }
    // sombra 0 30px 80px do desenho, em degraus suaves
    Repeater { model: 46; delegate: Rectangle { required property int index; readonly property real a: index * 2 - 30; opacity: cart.opacity; x: cart.x - a; y: cart.y + 24 - a; width: cart.width + 2 * a; height: cart.height + 2 * a; radius: Math.max(4, j.raio + a); color: Qt.rgba(0, 0, 0, .0145 * Math.exp(-Math.pow((a - 12) / 29, 2))) } }
    Rectangle {
        id: cart
        width: j.larguraCartao; height: Math.round(j.alturaCartao); radius: j.raio; opacity: 0
        x: Math.round((j.width - width) / 2); y: Math.round(Math.max(12, Math.min(j.height - height - 12, (j.height - (j.referencia || height)) * j.alto)))
        onHeightChanged: Qt.callLater(j.vidro)
        onYChanged: Qt.callLater(j.vidro)
        color: Tema.escuro ? Qt.rgba(36 / 255, 38 / 255, 47 / 255, .96) : Qt.rgba(253 / 255, 253 / 255, 254 / 255, .97)
        border { width: 1; color: Tema.escuro ? Qt.rgba(1, 1, 1, .1) : Qt.rgba(0, 0, 0, .06) }
        Item { id: dentro; anchors { fill: parent; margins: j.folga } }
        MouseArea { z: 9; anchors.fill: parent; enabled: !j.pronta; acceptedButtons: Qt.AllButtons }
    }
    ParallelAnimation { id: aparece
        NumberAnimation { target: fundo; property: "opacity"; to: 1; duration: 160 }
        NumberAnimation { target: cart; property: "opacity"; to: 1; duration: 130 } }
    Shortcut { sequences: ["Esc"]; onActivated: j.cancelar() }
}
