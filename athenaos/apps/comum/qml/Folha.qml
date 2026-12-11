import QtQuick

// Folha por cima da janela (novo alarme, renomear…): escurece o fundo e mostra um cartão no centro
Item {
    id: f
    property bool aberta: false
    property int largura: 380
    default property alias conteudo: col.data
    signal fora()
    anchors.fill: parent
    visible: opacity > 0
    opacity: aberta ? 1 : 0
    Behavior on opacity { NumberAnimation { duration: Tema.duracao; easing.type: Easing.OutCubic } }
    Rectangle {
        anchors.fill: parent
        radius: Tema.raioJanela
        color: Tema.escurecer
        MouseArea { anchors.fill: parent; acceptedButtons: Qt.AllButtons; onClicked: f.fora(); onWheel: (w) => {} }
    }
    Rectangle {
        id: cartao
        anchors.centerIn: parent
        width: f.largura
        height: col.implicitHeight + 40
        radius: 16
        color: Tema.card
        border { width: 1; color: Tema.contorno }
        scale: f.aberta ? 1 : .96
        Behavior on scale { NumberAnimation { duration: Tema.duracao; easing.type: Easing.OutCubic } }
        MouseArea { anchors.fill: parent }
        Column { id: col; x: 20; y: 20; width: parent.width - 40; spacing: 12 }
    }
}
