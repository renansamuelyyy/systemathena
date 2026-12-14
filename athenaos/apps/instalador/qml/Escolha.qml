import QtQuick

// Caixinha de escolher (26 px, cinza, seta para baixo) que abre o menu do sistema
Rectangle {
    id: e
    property var opcoes: []
    property int atual: 0
    signal escolhido(int i)
    implicitWidth: t.implicitWidth + 12 + 6 + 14 + 8
    implicitHeight: 26
    radius: 7
    color: ma.containsMouse ? Qt.darker(Tema.seg, 1.05) : Tema.seg
    Text { id: t; x: 12; anchors.verticalCenter: parent.verticalCenter; text: e.opcoes[e.atual] || ""; font { family: Tema.fonte; pixelSize: 13; weight: 500 } color: Tema.tx }
    Simbolo { anchors { right: parent.right; rightMargin: 8; verticalCenter: parent.verticalCenter } nome: "inst-seta-baixo"; tamanho: 14; cor: Tema.tx2 }
    MouseArea { id: ma; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
        onClicked: if (e.opcoes.length > 1) Tema.pedirMenu(e, e.opcoes, e.atual, (i) => e.escolhido(i)) }
}
