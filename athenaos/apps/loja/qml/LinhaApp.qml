import QtQuick

// Uma linha da lista: ícone de 50, nome, o que ele faz e o botão (76 px, linha fina em cima)
Item {
    id: l
    property var app: ({})
    property bool risco: true
    property int posicao: 0                // 1, 2, 3… na lista dos mais baixados
    readonly property var e: { Motor.mudancas; return Motor.estado(app.id || "") }
    signal abrir()
    height: 76
    activeFocusOnTab: true
    Accessible.role: Accessible.ListItem; Accessible.name: (app.nome || "") + ", " + (app.resumo || "")
    Keys.onReturnPressed: abrir()
    Rectangle { visible: ma.containsMouse || l.activeFocus; anchors { fill: parent; leftMargin: -10; rightMargin: -10; topMargin: 4; bottomMargin: 3 } radius: 14; color: Tema.passar; border { width: l.activeFocus ? 2 : 0; color: Tema.destaque } }
    Rectangle { visible: l.risco; width: parent.width; height: 1; color: Tema.linha6 }
    MouseArea { id: ma; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: l.abrir() }
    IconeApp { id: ic; anchors.verticalCenter: parent.verticalCenter; origem: l.app.icone || "" }
    Column {
        anchors { left: ic.right; leftMargin: 14; right: bt.left; rightMargin: 16; verticalCenter: parent.verticalCenter } spacing: 3
        Texto { width: parent.width; text: (l.posicao ? l.posicao + ". " : "") + (l.app.nome || ""); tamanho: 14.5; peso: 600; elide: Text.ElideRight }
        Texto { width: parent.width; text: l.e.erro ? l.e.erro : (l.app.resumoIngles && l.app.resumo ? "Em inglês: " : "") + (l.app.resumo || ""); tamanho: 13; cor: l.e.erro ? (Tema.escuro ? "#FF9A8F" : "#C2341F") : Tema.tx62; elide: Text.ElideRight }
    }
    BotaoLoja { id: bt; anchors { right: parent.right; verticalCenter: parent.verticalCenter } app: l.app.id || "" }
}
