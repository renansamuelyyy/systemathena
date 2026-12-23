import QtQuick

// Repetidas: grupos de fotos iguais; fica a melhor e as outras vão para Apagadas
Item {
    id: v
    readonly property var grupos: Fotos.repetidas
    signal abrir(int id)
    readonly property int versao: Fotos.versao
    property int vista: -1
    onVisibleChanged: if (visible && vista !== versao && Fotos.procurando < 0) { vista = versao; Fotos.procurarRepetidas() }
    readonly property int sobram: grupos.reduce((s, g) => s + g.fotos.length - 1, 0)
    readonly property real peso: grupos.reduce((s, g) => s + g.sobra, 0)

    ListView {
        anchors.fill: parent
        visible: v.grupos.length > 0
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        model: v.grupos
        leftMargin: 24; rightMargin: 24; bottomMargin: 24
        spacing: 12
        header: Item {
            width: ListView.view ? ListView.view.width - 48 : 0; height: 72
            Column {
                y: 6; spacing: 4
                Text { text: v.sobram === 1 ? "1 foto sobrando" : v.sobram + " fotos sobrando"; font { family: Tema.fonte; pixelSize: 25; weight: 700; letterSpacing: -.5 } color: Tema.tx }
                Text { text: "Fica a maior de cada grupo, e as outras vão para Apagadas. Libera " + Formato.bytes(v.peso) + "."; font { family: Tema.fonte; pixelSize: 13 } color: Tema.tx62 }
            }
            Acao { anchors { right: parent.right; top: parent.top; topMargin: 14 } texto: "Arrumar tudo"; implicitHeight: 32; onClicado: Fotos.ficarComAMelhor(-1) }
        }
        delegate: Rectangle {
            id: g
            required property var modelData
            required property int index
            width: ListView.view.width - 48; height: 226
            radius: 16
            color: Tema.escuro ? Tema.card : "#F6F6F9"
            ListView {
                x: 16; y: 14; width: parent.width - 32; height: 158
                orientation: ListView.Horizontal; spacing: 10; clip: true
                boundsBehavior: Flickable.StopAtBounds
                model: g.modelData.fotos
                delegate: Item {
                    id: f
                    required property var modelData
                    required property int index
                    width: Math.max(150, Math.min(260, 118 * modelData.proporcao)); height: 158
                    FotoRedonda { width: parent.width; height: 118; endereco: f.modelData.mini; fundo: g.color }
                    Rectangle { visible: f.index === 0; x: 8; y: 8; width: tf.width + 16; height: 22; radius: 8; color: "#1F7A3D"; Text { id: tf; anchors.centerIn: parent; text: "Fica"; font { family: Tema.fonte; pixelSize: 12; weight: 600 } color: "#FFFFFF" } }
                    Text { y: 123; width: parent.width; elide: Text.ElideMiddle; text: f.modelData.nome; font { family: Tema.fonte; pixelSize: 12; weight: 500 } color: Tema.tx }
                    Text { y: 140; width: parent.width; elide: Text.ElideRight; text: f.modelData.sub; font { family: Tema.fonte; pixelSize: 11 } color: Tema.tx62 }
                    MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: v.abrir(f.modelData.id) }
                }
            }
            Text { x: 16; y: 190; text: g.modelData.fotos.length + " iguais, sobram " + g.modelData.sobraTexto; font { family: Tema.fonte; pixelSize: 13 } color: Tema.tx62 }
            Acao { anchors { right: parent.right; rightMargin: 16; bottom: parent.bottom; bottomMargin: 14 } texto: "Ficar com a melhor"; secundario: true; implicitHeight: 28; onClicado: Fotos.ficarComAMelhor(g.index) }
        }
    }
    Vazio {
        anchors.centerIn: parent
        visible: v.grupos.length === 0
        simbolo: "repetidas"
        titulo: Fotos.procurando >= 0 ? "Procurando fotos iguais, " + Fotos.procurando + "%" : "Nenhuma foto repetida"
        texto: Fotos.procurando >= 0 ? "Pode continuar usando o app enquanto isso." : "Quando houver cópias da mesma foto, elas aparecem aqui para arrumar com um clique."
    }
}
