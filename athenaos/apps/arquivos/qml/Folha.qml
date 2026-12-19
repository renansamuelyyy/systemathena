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
    function abrir() { visible = true; forceActiveFocus() }
    function fechar() { visible = false; fechou() }
    Keys.onEscapePressed: if (fechavel) fechar()
    Keys.onReturnPressed: confirmado()
    Keys.onEnterPressed: confirmado()

    Rectangle { anchors.fill: parent; radius: Tema.raioJanela; color: Tema.escuro ? Qt.rgba(0, 0, 0, .45) : Qt.rgba(0, 0, 0, .22) }
    MouseArea { anchors.fill: parent; acceptedButtons: Qt.AllButtons; onClicked: if (f.fechavel) f.fechar(); onWheel: {} }

    Item {
        id: cartao
        width: f.largura
        height: col.implicitHeight + 48
        anchors.centerIn: parent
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
