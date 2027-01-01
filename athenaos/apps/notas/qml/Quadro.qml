import QtQuick
import Athena.Notas.Pecas

// A folha de desenhar, por cima da nota: canetas, cores, borracha, desfazer
Rectangle {
    id: q
    property color dourado
    property string velho: ""
    signal pronto(string json, string velho)
    visible: false; color: Tema.conteudo
    function abrir(nome) { velho = nome; visible = true; papel.abrir(nome ? Notas.lerDesenho(nome) : "{}"); papel.borracha = false; forceActiveFocus() }
    function fechar() { visible = false }
    focus: visible
    onVisibleChanged: Uso.desenhando = visible
    Keys.onPressed: (e) => {
        e.accepted = true
        if (e.key === Qt.Key_Escape) { if (papel.vazio) fechar(); else guardar() }        // as Notas guardam sozinhas: o desenho também não se perde com o Esc
        else if (e.modifiers & Qt.ControlModifier && e.key === Qt.Key_Z) e.modifiers & Qt.ShiftModifier ? papel.refazer() : papel.desfazer()
        else if (e.modifiers & Qt.ControlModifier && e.key === Qt.Key_Y) papel.refazer()
        else if (e.key === Qt.Key_Return) guardar()
    }
    function guardar() { if (!papel.vazio) pronto(papel.json(), velho); fechar() }
    MouseArea { anchors.fill: parent; onWheel: (w) => {} }
    Rectangle {
        id: folha
        readonly property real larg: Math.min(q.width - 48, (q.height - 110) * 1200 / 520)
        width: larg; height: larg * 520 / 1200
        anchors { horizontalCenter: parent.horizontalCenter; top: parent.top; topMargin: Math.max(12, (q.height - 90 - height) / 2) }
        radius: 18; color: Tema.escuro ? "#262831" : "#FFFFFF"; border { width: 1; color: Tema.escuro ? Qt.rgba(1, 1, 1, .12) : Qt.rgba(28 / 255, 31 / 255, 38 / 255, .16) }
        Folheto { id: papel; anchors.fill: parent; escuro: Tema.escuro; HoverHandler { cursorShape: Qt.CrossCursor } }
        Texto { visible: papel.vazio; anchors.centerIn: parent; text: "Desenhe aqui"; tamanho: 15; cor: Tema.tx50 }
    }
    Rectangle {
        anchors { horizontalCenter: parent.horizontalCenter; bottom: parent.bottom; bottomMargin: 20 }
        width: linha.width + 24; height: 48; radius: 18
        color: Tema.escuro ? "#2C2E38" : "#FCFCFE"; border { width: 1; color: Tema.escuro ? Qt.rgba(1, 1, 1, .1) : Qt.rgba(0, 0, 0, .09) }
        Row {
            id: linha
            anchors.centerIn: parent; spacing: 8
            Repeater {
                model: ["#1C1F26", "#D92D20", "#E8A600", "#1F9D55", "#3478F6", "#8E44AD"]
                delegate: Rectangle {
                    required property string modelData
                    anchors.verticalCenter: parent.verticalCenter; width: 24; height: 24; radius: 12; color: papel.tinta(modelData, Tema.escuro)
                    Rectangle { visible: !papel.borracha && String(papel.cor) === parent.modelData.toLowerCase(); anchors { fill: parent; margins: -4 } radius: 16; color: "transparent"; border { width: 2; color: Tema.tx } }
                    Toque { anchors { fill: parent; margins: -4 } cursorShape: Qt.PointingHandCursor; onClicked: { papel.cor = parent.modelData; papel.borracha = false } }
                }
            }
            Rectangle { anchors.verticalCenter: parent.verticalCenter; width: 1; height: 22; color: Tema.linha6 }
            Repeater {
                model: [2.5, 5, 10]
                delegate: Rectangle {
                    required property real modelData
                    anchors.verticalCenter: parent.verticalCenter; width: 32; height: 32; radius: 10; color: !papel.borracha && papel.grossura === modelData ? Tema.selecao : mg.containsMouse ? Tema.seg : "transparent"
                    Rectangle { anchors.centerIn: parent; width: 4 + parent.modelData * 1.1; height: width; radius: width / 2; color: Tema.tx }
                    MouseArea { id: mg; anchors.fill: parent; hoverEnabled: true; onClicked: { papel.grossura = parent.modelData; papel.borracha = false } }
                }
            }
            BotaoTraco { anchors.verticalCenter: parent.verticalCenter; traco: "borracha"; dica: "Borracha"; ligado: papel.borracha; onClicado: papel.borracha = !papel.borracha }
            Rectangle { anchors.verticalCenter: parent.verticalCenter; width: 1; height: 22; color: Tema.linha6 }
            BotaoTraco { anchors.verticalCenter: parent.verticalCenter; traco: "desfaz"; dica: "Desfazer"; ativo: papel.temDesfazer; onClicado: papel.desfazer() }
            BotaoTraco { anchors.verticalCenter: parent.verticalCenter; traco: "refaz"; dica: "Refazer"; ativo: papel.temRefazer; onClicado: papel.refazer() }
            Acao { anchors.verticalCenter: parent.verticalCenter; texto: "Cancelar"; secundario: true; implicitHeight: 30; onClicado: q.fechar() }
            Acao { anchors.verticalCenter: parent.verticalCenter; texto: q.velho ? "Salvar" : "Pôr na nota"; ativo: !papel.vazio; implicitHeight: 30; onClicado: q.guardar() }
        }
    }
}
