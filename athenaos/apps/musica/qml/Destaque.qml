import QtQuick

// O alto de um álbum, de uma lista ou do que se estava ouvindo: capa de 252 com a sombra da cor dela, nome grande, Tocar e Misturar
Item {
    id: d
    property string olho                 // "Continue de onde parou"
    property string nome
    property string sub
    property string capa
    property string origem
    property bool lista: false
    property bool vazia: false
    property alias extra: ex.data
    signal tocar()
    signal misturar()
    signal clicouSub()
    property bool subClicavel: false
    readonly property int lado: width < 640 ? 160 : 252
    height: lado
    Item {
        width: d.lado; height: d.lado
        Sombra { raio: 20; desce: 18; borrao: 44; forca: .42; cor: d.capa ? Acervo.corDaCapa(d.capa) : "#1C1F26" }
        Capa { anchors.fill: parent; raio: 20; capa: d.capa; visible: d.capa !== "" }
        Rectangle { visible: d.capa === ""; anchors.fill: parent; radius: 20; color: Tema.escuro ? "#2A2C35" : "#EEF0F4"; Traco { anchors.centerIn: parent; nome: "lista"; tamanho: 84; grossura: 1; cor: Tema.tx3 } }
    }
    Column {
        anchors { left: parent.left; leftMargin: d.lado + 28; right: parent.right; bottom: parent.bottom; bottomMargin: 4 }
        Texto { visible: d.olho !== ""; height: visible ? implicitHeight + 6 : 0; text: d.olho; tamanho: 14; peso: 500; cor: Tema.tx62 }
        Text { width: parent.width; text: d.nome; textFormat: Text.PlainText; wrapMode: Text.Wrap; maximumLineCount: 2; elide: Text.ElideRight; font { family: Tema.fonte; pixelSize: d.lado < 200 ? 30 : d.nome.length > 34 ? 34 : 46; weight: 700; letterSpacing: d.lado < 200 ? -.9 : -1.6 } color: Tema.tx; lineHeight: .92 }
        Item { width: parent.width; height: sb.height + 8; Texto { id: sb; y: 4; width: Math.min(implicitWidth, parent.width); elide: Text.ElideRight; text: d.sub; tamanho: 16; peso: 500; cor: Tema.tx62; sublinhado: ms.containsMouse; MouseArea { id: ms; anchors.fill: parent; enabled: d.subClicavel; hoverEnabled: enabled; cursorShape: Qt.PointingHandCursor; onClicked: d.clicouSub() } } }
        Item { width: 1; height: 16 }
        Row { spacing: 10; BotaoGrande { visible: !d.vazia; texto: "Tocar"; traco: "play"; onClicado: d.tocar() } BotaoGrande { visible: !d.vazia; texto: "Misturar"; traco: "embaralha"; forte: false; onClicado: d.misturar() } Row { id: ex; spacing: 4; height: 42 } }
    }
}
