import QtQuick
import QtQuick.Effects

// Folha por cima da janela (desenho "Bloco 4", janelinhas): véu, cartão de cantos 22, título, explicação, o conteúdo e os botões
Item {
    id: f
    property var dados: ({})
    property int largura: 480
    property string titulo
    property string texto
    property bool ocupada: false            // esperando o sistema: não fecha clicando fora
    default property alias conteudo: corpo.data
    property alias botoes: pes.data         // à direita
    property alias esquerda: esq.data       // à esquerda, na mesma linha dos botões
    signal fechou()
    signal confirmou()                      // Enter
    function fechar() { fechou() }
    Component.onDestruction: if (Uso) Uso.folhaFechou = Date.now()
    // clique fora fecha; com algo escrito, o primeiro só treme e o segundo fecha (um clique torto não joga nada fora)
    property string escritoAntes: ""
    property double tremeu: 0
    property string tremeuCom: ""                   // voltou a escrever depois do tremor: o aviso começa de novo
    function textos(i) { let t = ""; for (let k = 0; k < i.children.length; ++k) { const c = i.children[k]; if (c.semPerda === true) continue; t += (c instanceof TextInput || c instanceof TextEdit) && !c.readOnly ? (c.text ? c.text + "\u0001" : "") : textos(c) } return t }
    property double abriuEm: 0              // (e um clique duplo conta como um: o segundo só vale depois do tremor)
    function podeSair() { if (Date.now() - abriuEm < 450) return false; if (textos(corpo) === escritoAntes) return true; const d = Date.now() - tremeu, igual = textos(corpo) === tremeuCom; if (igual && d > 700 && d < 5000) return true; if (!igual || d >= 5000) { tremeu = Date.now(); tremeuCom = textos(corpo); tremida.restart() } return false }
    SequentialAnimation { id: tremida; loops: 2; NumberAnimation { target: treme; property: "x"; to: -7; duration: 45 } NumberAnimation { target: treme; property: "x"; to: 7; duration: 80 } NumberAnimation { target: treme; property: "x"; to: 0; duration: 45 } }
    anchors.fill: parent
    focus: true
    Component.onCompleted: { abriuEm = Date.now(); Qt.callLater(() => escritoAntes = textos(corpo)); surgir.start(); if (!activeFocus) forceActiveFocus() }
    ParallelAnimation { id: surgir
        NumberAnimation { target: f; property: "opacity"; from: 0; to: 1; duration: Tema.duracao }
        NumberAnimation { target: cartao; property: "scale"; from: .97; to: 1; duration: 200; easing.type: Easing.OutCubic } }
    Keys.onEscapePressed: if (!ocupada && podeSair()) fechar()
    Keys.onReturnPressed: confirmou()
    Keys.onEnterPressed: confirmou()
    Rectangle { anchors.fill: parent; radius: Tema.raioJanela; color: Tema.escuro ? Qt.rgba(0, 0, 0, .45) : Qt.rgba(0, 0, 0, .22) }
    MouseArea { anchors.fill: parent; hoverEnabled: true; onWheel: (w) => w.accepted = true; onClicked: if (!f.ocupada && f.podeSair()) f.fechar() }
    Rectangle {
        id: cartao
        transform: Translate { id: treme }
        x: Math.round((f.width - width) / 2); y: Math.max(12, Math.round((f.height - height) / 2) - 8)
        width: Math.min(f.largura, f.width - 40)
        height: Math.min(f.height - 24, topo.height + rol.contentHeight + linhaPes.height + 22 + 22)
        radius: 22; color: Tema.card
        layer.enabled: true
        layer.effect: MultiEffect { shadowEnabled: true; shadowColor: Qt.rgba(0, 0, 0, Tema.escuro ? .5 : .3); shadowVerticalOffset: 20; shadowBlur: 1; blurMax: 54; autoPaddingEnabled: true }
        MouseArea { anchors.fill: parent }
        Rectangle { anchors.fill: parent; radius: 22; color: "transparent"; border { width: 1; color: Tema.contorno } }
        Column {
            id: topo
            x: 24; y: 22; width: parent.width - 48
            Text { width: parent.width; wrapMode: Text.Wrap; text: f.titulo; font { family: Tema.fonte; pointSize: 12.4; weight: 650 } color: Tema.tx }
            Text { visible: f.texto !== ""; width: parent.width; topPadding: 6; wrapMode: Text.Wrap; lineHeight: 1.15; text: f.texto; font { family: Tema.fonte; pixelSize: 13 } color: Tema.tx2 }
            Item { width: 1; height: 16 }
        }
        Flickable {
            id: rol
            x: 20; width: parent.width - 40
            anchors { top: topo.bottom; bottom: linhaPes.top }
            contentHeight: corpo.implicitHeight; clip: contentHeight > height + 1; interactive: clip; boundsBehavior: Flickable.StopAtBounds
            Column { id: corpo; x: 4; width: rol.width - 8 }
        }
        Item {
            id: linhaPes
            x: 24; width: parent.width - 48; height: pes.children.length ? 54 : 0
            anchors { bottom: parent.bottom; bottomMargin: 22 }
            Row { id: esq; anchors { left: parent.left; bottom: parent.bottom; bottomMargin: 5 } spacing: 10 }
            Row { id: pes; anchors { right: parent.right; bottom: parent.bottom } spacing: 10 }
        }
    }
}
