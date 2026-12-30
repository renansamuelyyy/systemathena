import QtQuick

// Pergunta curta por cima da janela: um campo e dois botões (nova pasta, ir para um caminho)
Rectangle {
    id: c
    property string titulo
    property string dica
    property string botao: "Certo"
    property string erro: ""
    signal feito(string texto)
    signal fechado()
    property string comecou: ""
    function abrir(t) { campo.text = comecou = t || ""; erro = ""; visible = true; campo.forceActiveFocus(); campo.cursorPosition = campo.text.length }
    function fechar() { visible = false; fechado() }
    anchors.fill: parent; z: 60; visible: false; radius: 22
    color: Tema.escuro ? Qt.rgba(0, 0, 0, .4) : Qt.rgba(20 / 255, 22 / 255, 32 / 255, .16)
    MouseArea { anchors.fill: parent; acceptedButtons: Qt.AllButtons; hoverEnabled: true; onPressed: { if (campo.text === c.comecou) c.fechar(); else campo.forceActiveFocus() }        // (clique torto não joga fora o nome já escrito)
        onReleased: {} onWheel: (w) => {} }
    Rectangle {
        width: 400; height: colu.implicitHeight + 44; radius: 20; anchors.horizontalCenter: parent.horizontalCenter; y: Math.round((parent.height - height) * .36)
        color: Tema.escuro ? "#2A2C36" : "#FFFFFF"; border { width: 1; color: Tema.escuro ? Qt.rgba(1, 1, 1, .1) : Qt.rgba(0, 0, 0, .08) }
        MouseArea { anchors.fill: parent }
        Column {
            id: colu
            anchors { left: parent.left; right: parent.right; top: parent.top; margins: 22 }
            spacing: 12
            Text { width: parent.width; text: c.titulo; elide: Text.ElideRight; font { family: Tema.fonte; pixelSize: 15; weight: 700 } color: Tema.tx }
            Rectangle {
                width: parent.width; height: 36; radius: 10; color: Tema.conteudo; border { width: campo.activeFocus || c.erro ? 2 : 1; color: c.erro ? "#D92D20" : campo.activeFocus ? Tema.destaque : Tema.escuro ? Qt.rgba(1, 1, 1, .16) : Qt.rgba(0, 0, 0, .14) }
                TextInput { activeFocusOnTab: true; id: campo; anchors { left: parent.left; right: parent.right; margins: 12; verticalCenter: parent.verticalCenter } clip: true; font { family: Tema.fonte; pixelSize: 14 } color: Tema.tx; selectionColor: Tema.destaque; selectedTextColor: "#FFFFFF"; onTextEdited: c.erro = ""; onAccepted: if (text.trim()) c.feito(text.trim()); Keys.onEscapePressed: (e) => { e.accepted = true; c.fechar() }
                    Text { anchors.verticalCenter: parent.verticalCenter; visible: !campo.text; text: c.dica; font: campo.font; color: Tema.tx50 } }
            }
            Texto { visible: c.erro !== ""; text: c.erro; tamanho: 12.5; cor: Tema.escuro ? "#FF8A80" : "#B42318" }
            Row { anchors.right: parent.right; spacing: 8; Botao { texto: "Cancelar"; onClicado: c.fechar() } Botao { texto: c.botao; tipo: "azul"; ligado: campo.text.trim() !== ""; onClicado: c.feito(campo.text.trim()) } }
        }
    }
}
