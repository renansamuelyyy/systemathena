import QtQuick

// Uma seção (Jogos, Criar…), os mais baixados, os leves ou os que abrem um tipo de arquivo
Item {
    id: p
    property var jan
    property string titulo
    property string sub: ""
    property string secao: ""
    property var fixos: null               // lista pronta, em vez de uma seção
    property bool numerar: false
    property string parte: jan.parteDe[secao] || ""
    readonly property var partes: { Catalogo.versao; return secao ? Catalogo.partes(secao) : [] }
    readonly property alias vista: g
    onParteChanged: { const m = jan.parteDe; m[secao] = parte; jan.parteDe = m }
    Column {
        id: cab
        x: 28; width: parent.width - 56
        Item {
            width: parent.width; height: p.sub ? 72 : 52
            Text { y: 2; width: parent.width - 180; text: p.titulo; elide: Text.ElideRight; font { family: Tema.fonte; pixelSize: 32; weight: 700; letterSpacing: -.9 } color: Tema.tx }
            Texto { visible: p.sub !== ""; y: 45; width: parent.width; text: p.sub; tamanho: 14; cor: Tema.tx62; elide: Text.ElideRight }
            Rectangle { id: bo; visible: p.secao !== ""; anchors.right: parent.right; width: to.implicitWidth + 44; height: 30; radius: 9; y: 8; color: mo.containsMouse ? Tema.selecao : Tema.seg; Texto { id: to; x: 12; anchors.verticalCenter: parent.verticalCenter; text: p.jan.ordens.find((o) => o[0] === p.jan.ordem)[1]; tamanho: 13; peso: 500 } Traco { anchors { right: parent.right; rightMargin: 10; verticalCenter: parent.verticalCenter } nome: "baixo"; tamanho: 13; cor: Tema.tx62 } MouseArea { id: mo; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; Accessible.role: Accessible.ComboBox; Accessible.name: "Ordem: " + to.text; onClicked: Tema.pedirMenu(bo, p.jan.ordens.map((o) => o[1]), p.jan.ordens.findIndex((o) => o[0] === p.jan.ordem), (i) => p.jan.ordem = p.jan.ordens[i][0]) } }
        }
        Flow {
            visible: p.partes.length > 1; width: parent.width; spacing: 8
            Filtro { texto: "Todos"; ligado: p.parte === ""; onClicado: p.parte = "" }
            Repeater { model: p.partes; delegate: Filtro { required property var modelData; texto: modelData.nome; ligado: p.parte === modelData.nome; onClicado: p.parte = modelData.nome } }
        }
        Item { width: 1; height: 14 }
    }
    DuasColunas { id: g; anchors { left: parent.left; right: parent.right; top: cab.bottom; bottom: parent.bottom } bottomMargin: 20; jan: p.jan; numerar: p.numerar; apps: { Catalogo.versao; return p.fixos !== null ? p.fixos : Catalogo.lista(p.secao, p.parte, p.jan.ordem) } }
    Texto { visible: g.count === 0; anchors { horizontalCenter: parent.horizontalCenter; top: cab.bottom; topMargin: 80 } text: "Nada por aqui"; tamanho: 15; cor: Tema.tx62 }
}
