import QtQuick
import QtQuick.Effects

// Folha por cima da janela (desenho "Uso de verdade"): véu escuro na janela inteira, cartão de cantos 18,
// 24 px por dentro, sombra 0 24px 60px. Esc ou clique fora fecha (quando pode).
Item {
    id: f
    anchors.fill: parent
    z: 900
    visible: false
    property int largura: 460
    property bool fechavel: true
    default property alias conteudo: col.data
    signal fechou()
    signal confirmado()      // Enter: o botão principal
    // clique fora fecha; com algo escrito, o primeiro só treme e o segundo fecha (um clique torto não joga nada fora)
    property string escritoAntes: ""
    property double tremeu: 0
    property string tremeuCom: ""                   // voltou a escrever depois do tremor: o aviso começa de novo
    function textos(i) { let t = ""; for (let k = 0; k < i.children.length; ++k) { const c = i.children[k]; if (c.semPerda === true) continue; t += (c instanceof TextInput || c instanceof TextEdit) && !c.readOnly ? (c.text ? c.text + "\u0001" : "") : textos(c) } return t }
    property double abriuEm: 0              // (e um clique duplo conta como um: o segundo só vale depois do tremor)
    function podeSair() { if (Date.now() - abriuEm < 450) return false; if (textos(col) === escritoAntes) return true; const d = Date.now() - tremeu, igual = textos(col) === tremeuCom; if (igual && d > 700 && d < 5000) return true; if (!igual || d >= 5000) { tremeu = Date.now(); tremeuCom = textos(col); tremida.restart() } return false }
    SequentialAnimation { id: tremida; loops: 2; NumberAnimation { target: treme; property: "x"; to: -7; duration: 45 } NumberAnimation { target: treme; property: "x"; to: 7; duration: 80 } NumberAnimation { target: treme; property: "x"; to: 0; duration: 45 } }
    function abrir() { visible = true; tremeu = 0; abriuEm = Date.now(); forceActiveFocus(); Qt.callLater(() => escritoAntes = textos(col)) }
    function fechar() { visible = false; Uso.folhaFechou = Date.now(); fechou() }
    Keys.onEscapePressed: if (fechavel && podeSair()) fechar()
    Keys.onReturnPressed: confirmado()
    Keys.onEnterPressed: confirmado()

    Rectangle { anchors.fill: parent; radius: Tema.raioJanela; color: Tema.escuro ? Qt.rgba(0, 0, 0, .45) : Qt.rgba(0, 0, 0, .22) }
    MouseArea { anchors.fill: parent; acceptedButtons: Qt.AllButtons; onClicked: if (f.fechavel && f.podeSair()) f.fechar(); onWheel: {} }

    Item {
        id: cartao
        width: f.largura
        height: col.implicitHeight + 48
        anchors.centerIn: parent
        transform: Translate { id: treme }
        Rectangle {
            anchors.fill: parent; radius: 18
            color: Tema.escuro ? "#2A2C35" : "#FFFFFF"
            border { width: 1; color: Tema.contorno }
            layer.enabled: f.visible
            layer.effect: MultiEffect { shadowEnabled: true; shadowVerticalOffset: 24; shadowBlur: 1; blurMax: 60; autoPaddingEnabled: true
                                        shadowColor: Tema.escuro ? Qt.rgba(0, 0, 0, .55) : Qt.rgba(0, 0, 0, .3) }
        }
        MouseArea { anchors.fill: parent }
        Column { id: col; x: 24; y: 24; width: parent.width - 48; spacing: 0 }
    }
}
