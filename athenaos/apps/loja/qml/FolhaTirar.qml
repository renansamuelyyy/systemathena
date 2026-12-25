import QtQuick

// Tirar um app: pergunta uma vez, com a opção de apagar também o que ele guardou
Folha {
    id: f
    property string app
    property string nome
    property real dados: 0
    property bool junto: false
    largura: 400
    onFora: aberta = false
    function perguntar(id, n) { app = id; nome = n; dados = 0; junto = false; aberta = true; Motor.tamanhoDosDados(id); f.forceActiveFocus() }
    Keys.onEscapePressed: aberta = false
    Keys.onReturnPressed: vai()
    function vai() { if (!aberta) return; aberta = false; Motor.tirar(app, junto) }
    Connections { target: Motor; function onDadosDe(id, b) { if (id === f.app) f.dados = b } }
    Texto { width: parent.width; text: "Tirar o " + f.nome + "?"; tamanho: 17; peso: 700; wrapMode: Text.WordWrap }
    Texto { width: parent.width; text: "Os seus arquivos continuam onde estão. Dá para instalar de novo quando quiser."; tamanho: 13.5; alturaLinha: 20; wrapMode: Text.WordWrap; cor: Tema.tx62 }
    Item {
        visible: f.dados > 0; width: parent.width; height: 40
        Rectangle { id: cx; y: 11; width: 18; height: 18; radius: 5; color: f.junto ? Tema.destaque : "transparent"; border { width: f.junto ? 0 : 1.5; color: Tema.tx3 } Traco { visible: f.junto; anchors.centerIn: parent; nome: "check"; tamanho: 14; grossura: 2.2; cor: "#FFFFFF" } }
        Texto { x: 28; anchors.verticalCenter: parent.verticalCenter; width: parent.width - 28; elide: Text.ElideRight; tamanho: 13.5; text: "Apagar também as contas e ajustes dele (" + Formato.memoria(f.dados) + ")" }
        MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; Accessible.role: Accessible.CheckBox; Accessible.name: "Apagar também as contas e ajustes dele"; Accessible.checked: f.junto; onClicked: f.junto = !f.junto }
    }
    Item { width: parent.width; height: 38; Row { anchors { right: parent.right; bottom: parent.bottom } spacing: 10; Pilula { texto: "Cancelar"; onClicado: f.aberta = false } Pilula { texto: "Tirar"; perigo: true; onClicado: f.vai() } } }
}
