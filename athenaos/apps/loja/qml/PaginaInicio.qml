import QtQuick

// Início (desenho): o app do dia, os mais baixados e os leves
Flickable {
    id: f
    property var jan
    contentHeight: c.height + 40; clip: true; boundsBehavior: Flickable.StopAtBounds
    readonly property var mais: { Catalogo.versao; return Catalogo.lista("", "", "", 12) }
    readonly property bool duas: width > 760
    component Bloco: Column {
        id: bl
        property string titulo
        property string ver
        property var apps: []
        width: f.duas ? (f.width - 56 - 36) / 2 : f.width - 56
        Item { width: parent.width; height: 34; Texto { text: bl.titulo; tamanho: 20; peso: 700; espaco: -.4 } Texto { visible: bl.ver !== ""; anchors { right: parent.right } y: 5; text: "Ver todos"; tamanho: 13; peso: 500; cor: Tema.escuro ? "#8FB6FF" : "#1F5FD6"; MouseArea { anchors { fill: parent; margins: -8 } cursorShape: Qt.PointingHandCursor; Accessible.role: Accessible.Button; Accessible.name: "Ver todos: " + bl.titulo; onClicked: f.jan.ir(bl.ver) } } }
        Repeater { model: bl.apps; delegate: LinhaApp { required property var modelData; width: bl.width; app: modelData; onAbrir: f.jan.ir("app:" + modelData.id) } }
    }
    Column {
        id: c
        x: 28; y: 6; width: parent.width - 56
        FaixaSessao { width: parent.width }
        Destaque { width: parent.width; jan: f.jan; hoje: f.jan.doDia }
        Item { width: 1; height: 22 }
        Grid {
            columns: f.duas ? 2 : 1; columnSpacing: 36; rowSpacing: 26
            Bloco { titulo: "Os mais baixados"; ver: "mais"; apps: f.mais.slice(0, 4) }
            Bloco { titulo: "Leves, para PC com pouca memória"; ver: "leves"; apps: { Catalogo.versao; return Catalogo.porIds(f.jan.leves).slice(0, 4) } }
            Bloco { titulo: "Jogos que rodam em quase todo PC"; ver: "s:jogos"; apps: { Catalogo.versao; return Catalogo.porIds(f.jan.jogosLeves).slice(0, 4) } }
            Bloco { titulo: "Para estudar e trabalhar"; ver: "s:trabalho"; apps: { Catalogo.versao; return Catalogo.porIds(f.jan.estudo).slice(0, 4) } }
        }
    }
    Rolagem { alvo: f }
}
