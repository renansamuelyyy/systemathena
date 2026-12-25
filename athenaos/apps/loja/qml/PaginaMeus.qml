import QtQuick

// Instalados: o que a pessoa pôs no computador, com o tamanho, abrir e tirar
Item {
    id: p
    property var jan
    readonly property alias vista: l
    readonly property var todos: Motor.instalados
    readonly property real soma: todos.reduce((s, a) => s + a.tamanho, 0)
    Item { id: cab; x: 28; width: parent.width - 56; height: 84; Text { y: 2; text: "Instalados"; font { family: Tema.fonte; pixelSize: 32; weight: 700; letterSpacing: -.9 } color: Tema.tx } Texto { y: 45; text: p.todos.length === 0 ? "" : (p.todos.length === 1 ? "1 app" : p.todos.length + " apps") + (p.soma > 0 ? ", " + Formato.memoria(p.soma) : ""); tamanho: 14; cor: Tema.tx62 } }
    ListView {
        id: l
        anchors { left: parent.left; right: parent.right; top: cab.bottom; bottom: parent.bottom } leftMargin: 28; bottomMargin: 20; clip: true; boundsBehavior: Flickable.StopAtBounds; model: p.todos
        delegate: Item {
            id: li
            required property var modelData
            readonly property var e: { Motor.mudancas; return Motor.estado(modelData.id) }
            width: l.width - 56; height: 68
            Rectangle { visible: ml.containsMouse; anchors { fill: parent; leftMargin: -10; rightMargin: -10; topMargin: 3; bottomMargin: 2 } radius: 14; color: Tema.passar }
            Rectangle { width: parent.width; height: 1; color: Tema.linha6 }
            MouseArea { id: ml; anchors.fill: parent; hoverEnabled: true; acceptedButtons: Qt.LeftButton | Qt.RightButton; cursorShape: li.modelData.cat ? Qt.PointingHandCursor : Qt.ArrowCursor; onClicked: (m) => { if (m.button === Qt.RightButton) p.menu(mp, li.modelData); else if (li.modelData.cat) p.jan.ir("app:" + li.modelData.cat) } }
            IconeApp { id: ic; lado: 44; anchors.verticalCenter: parent.verticalCenter; origem: li.modelData.icone }
            Column { anchors { left: ic.right; leftMargin: 14; right: tm.left; rightMargin: 16; verticalCenter: parent.verticalCenter } spacing: 3
                Texto { width: parent.width; text: li.modelData.nome; tamanho: 14.5; peso: 600; elide: Text.ElideRight }
                Texto { width: parent.width; tamanho: 13; elide: Text.ElideRight; cor: li.e.erro ? (Tema.escuro ? "#FF9A8F" : "#C2341F") : Tema.tx62; text: li.e.erro ? li.e.erro : (li.modelData.versao ? "Versão " + li.modelData.versao : "") + (li.modelData.de === "flathub" ? "" : (li.modelData.versao ? ", " : "") + (li.modelData.de === "programa" ? "Baixado por você, na pasta Programas" : "Pacote do sistema")) || li.modelData.resumo } }
            Texto { id: tm; anchors { right: bt.left; rightMargin: 24; verticalCenter: parent.verticalCenter } text: li.modelData.tamanho > 0 ? Formato.memoria(li.modelData.tamanho) : ""; tamanho: 13; cor: Tema.tx62; recursos: ({ "tnum": 1 }) }
            BotaoLoja { id: bt; anchors { right: mp.left; rightMargin: 8; verticalCenter: parent.verticalCenter } app: li.modelData.id }
            BotaoTraco { id: mp; anchors { right: parent.right; verticalCenter: parent.verticalCenter } traco: "pontos"; dica: "Mais"; onClicado: p.menu(mp, li.modelData) }
        }
        Rolagem { alvo: l }
    }
    function menu(de, a) { const op = ["Abrir"].concat(a.cat ? ["Ver na Loja"] : [], ["-", "Tirar do computador…"]); Tema.pedirMenu(de, op, -1, (i) => { const t = op[i]; if (t === "Abrir") Motor.abrir(a.id); else if (t === "Ver na Loja") jan.ir("app:" + a.cat); else jan.tirar(a.id, a.nome) }) }
    Column { visible: p.todos.length === 0; anchors.centerIn: parent; anchors.verticalCenterOffset: -30; spacing: 8; Texto { anchors.horizontalCenter: parent.horizontalCenter; text: "Nada instalado ainda"; tamanho: 20; peso: 700 } Texto { anchors.horizontalCenter: parent.horizontalCenter; text: "Os apps que o senhor instalar aparecem aqui"; tamanho: 14; cor: Tema.tx62 } }
}
