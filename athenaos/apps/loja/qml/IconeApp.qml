import QtQuick

// Ícone de um app; se o do catálogo não abrir, entra a sacola da Loja num quadro cinza
Item {
    id: i
    property string origem
    property int lado: 50
    readonly property bool daAthena: origem.startsWith("image://icone/athena-") || /^image:\/\/icone\/(org\.mozilla\.firefox|com\.discordapp\.Discord|org\.torproject\.torbrowser-launcher)$/.test(origem)      // o desenho dela tem a folga da sombra em volta
    width: lado; height: lado
    Rectangle { visible: im.status !== Image.Ready; anchors.fill: parent; radius: width * .24; color: Tema.seg; Traco { visible: im.status === Image.Error || im.status === Image.Null; anchors.centerIn: parent; nome: "estrela"; tamanho: Math.round(i.lado * .42); cor: Tema.tx3 } }
    Image { id: im; anchors { fill: parent; margins: i.daAthena ? -Math.round(i.lado * .105) : 0 } source: i.origem; sourceSize: Qt.size(Math.max(64, i.lado * 2), Math.max(64, i.lado * 2)); smooth: true; mipmap: true; asynchronous: true; fillMode: Image.PreserveAspectFit }
}
