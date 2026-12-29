import QtQuick

// Procurar e trocar: um cartão no alto do texto, à direita
Item {
    id: b
    property var pg                     // PaginaTexto da frente
    property bool aberta: false
    readonly property bool solta: true         // dá para continuar escrevendo com ela aberta
    property bool trocar: false
    readonly property string texto: ent.text
    signal fechou()
    function abrir(comTroca, inicial) { aberta = true; if (comTroca) trocar = true; if (inicial) ent.text = inicial; campo.forceActiveFocus(); campo.selectAll(); jaja.restart() }
    function fechar() { aberta = false; fechou() }
    width: 416; height: trocar ? 88 : 48
    visible: opacity > 0; opacity: aberta ? 1 : 0; y: aberta ? 10 : 2
    Behavior on opacity { NumberAnimation { duration: Tema.duracao } }
    Behavior on y { NumberAnimation { duration: Tema.duracao; easing.type: Easing.OutCubic } }
    Behavior on height { NumberAnimation { duration: Tema.duracao; easing.type: Easing.OutCubic } }
    Timer { id: jaja; interval: 60; onTriggered: if (b.pg) { b.pg.marcado = -1; if (ent.text) b.pg.achar(false, true) } }
    Sombra { de: cartao; raio: 14; desce: 6; borrao: 22; forca: .18 }
    Rectangle { id: cartao; anchors.fill: parent; radius: 14; color: Tema.escuro ? "#2C2E38" : "#FFFFFF"; border { width: 1; color: Tema.escuro ? Qt.rgba(1, 1, 1, .08) : Qt.rgba(0, 0, 0, .07) } MouseArea { anchors.fill: parent; cursorShape: Qt.ArrowCursor; acceptedButtons: Qt.AllButtons; onWheel: (w) => {} } }
    component Entrada: Rectangle {
        property alias campo: ti; property alias text: ti.text; property string dica; property real livre: 8
        height: 30; radius: 9; color: Tema.escuro ? Qt.rgba(1, 1, 1, .08) : Qt.rgba(0, 0, 0, .055); border { width: ti.activeFocus ? 2 : 0; color: Tema.destaque }
        TextInput { activeFocusOnTab: true; id: ti; anchors { left: parent.left; leftMargin: 11; right: parent.right; rightMargin: parent.livre; verticalCenter: parent.verticalCenter } clip: true; font { family: Tema.fonte; pixelSize: 13 } color: Tema.tx; selectionColor: Tema.destaque; selectedTextColor: "#FFFFFF"; Accessible.name: parent.dica; Text { visible: !parent.text && !parent.preeditText; text: parent.parent.dica; font: parent.font; color: Tema.tx62 } }
    }
    component Letrinha: Rectangle { id: le; property string rotulo; property string dica; property bool ligado; signal clicado(); width: 26; height: 22; radius: 6; color: ligado ? Tema.destaque : mle.containsMouse ? Tema.selecao : "transparent"; Texto { anchors.centerIn: parent; text: le.rotulo; tamanho: 12; peso: 600; cor: le.ligado ? "#FFFFFF" : Tema.tx62 } Toque { id: mle; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: le.clicado() } Rectangle { visible: mle.containsMouse; z: 9; anchors.horizontalCenter: parent.horizontalCenter; y: 32; width: tl.implicitWidth + 16; height: 24; radius: 7; color: Tema.escuro ? "#3A3D49" : "#2B2E38"; Texto { id: tl; anchors.centerIn: parent; text: le.dica; tamanho: 12; cor: "#FFFFFF" } } }
    readonly property Item campo: ent.campo
    Entrada {
        id: ent; x: 9; y: 9; width: 262; dica: "Buscar"; livre: conta.width + 68
        campo.onTextChanged: jaja.restart()
        campo.KeyNavigation.tab: b.trocar ? por.campo : null; campo.KeyNavigation.backtab: b.trocar ? por.campo : null
        campo.Keys.onPressed: (e) => { if (e.key === Qt.Key_Escape) { b.fechar(); e.accepted = true } else if (e.key === Qt.Key_Return || e.key === Qt.Key_Enter || e.key === Qt.Key_Down || e.key === Qt.Key_Up) { b.pg.achar(e.key === Qt.Key_Up || (e.modifiers & Qt.ShiftModifier) !== 0, false); e.accepted = true } }
        Texto { id: conta; anchors { right: opc.left; rightMargin: 6; verticalCenter: parent.verticalCenter } tamanho: 12; cor: Tema.tx62; text: !b.pg || !ent.text ? "" : b.pg.texto.achados === 0 ? "nada" : (b.pg.marcado >= 0 ? (b.pg.marcado + 1) + " de " : "") + Formato.milhar(b.pg.texto.achados) }
        Row { id: opc; anchors { right: parent.right; rightMargin: 5; verticalCenter: parent.verticalCenter }
            Letrinha { rotulo: "Aa"; dica: "Diferenciar maiúsculas"; ligado: !!b.pg && b.pg.texto.igual; onClicado: { b.pg.texto.igual = !b.pg.texto.igual; jaja.restart() } }
            Letrinha { rotulo: "“a”"; dica: "Só a palavra inteira"; ligado: !!b.pg && b.pg.texto.inteira; onClicado: { b.pg.texto.inteira = !b.pg.texto.inteira; jaja.restart() } } }
    }
    Row { x: 277; y: 9; spacing: 0
        BotaoTraco { traco: "cima"; tamanho: 16; dica: "Anterior"; ativo: !!b.pg && b.pg.texto.achados > 0; onClicado: b.pg.achar(true, false) }
        BotaoTraco { traco: "baixo"; tamanho: 16; dica: "Próximo"; ativo: !!b.pg && b.pg.texto.achados > 0; onClicado: b.pg.achar(false, false) }
        BotaoTraco { traco: "repete"; tamanho: 16; dica: "Trocar por outra palavra"; ligado: b.trocar; onClicado: { b.trocar = !b.trocar; if (b.trocar) por.campo.forceActiveFocus(); else campo.forceActiveFocus() } }
        BotaoTraco { traco: "x"; tamanho: 14; dica: "Fechar"; onClicado: b.fechar() }
    }
    Item {
        visible: b.trocar; opacity: b.height > 80 ? 1 : 0; x: 9; y: 49; width: parent.width - 18; height: 30
        Entrada { id: por; width: 224; dica: "Trocar por"; campo.KeyNavigation.tab: ent.campo; campo.KeyNavigation.backtab: ent.campo; campo.Keys.onPressed: (e) => { if (e.key === Qt.Key_Escape) { b.fechar(); e.accepted = true } else if (e.key === Qt.Key_Return || e.key === Qt.Key_Enter) { b.pg.trocarUm(por.text); e.accepted = true } } }
        Row { anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter; spacing: 6
            Acao { implicitHeight: 30; radius: 9; secundario: true; texto: "Trocar"; ativo: !!b.pg && b.pg.texto.achados > 0 && !b.pg.texto.soLeitura; onClicado: b.pg.trocarUm(por.text) }
            Acao { implicitHeight: 30; radius: 9; texto: "Trocar todas"; ativo: !!b.pg && b.pg.texto.achados > 0 && !b.pg.texto.soLeitura; onClicado: { const n = b.pg.texto.trocarTodos(por.text); b.pg.marcado = -1; b.trocou(n) } }
        }
    }
    signal trocou(int n)
}
