import QtQuick

// Botão só de ícone (32 × 30, cantos 9)
Rectangle {
    id: b
    property string nome
    property string rotulo
    property bool ligado: true
    property color cor: ligado ? Tema.tx : Tema.tx3
    signal clicado()
    width: 32; height: 30; radius: 9
    color: ma.containsMouse && ligado ? Tema.passar : "transparent"
    Traco { anchors.centerIn: parent; nome: b.nome; tamanho: 18; cor: b.ligado ? b.cor : Tema.tx3 }
    MouseArea { id: ma; anchors.fill: parent; hoverEnabled: true; enabled: b.ligado; onClicked: b.clicado() }
    Accessible.role: Accessible.Button; Accessible.name: rotulo
}
