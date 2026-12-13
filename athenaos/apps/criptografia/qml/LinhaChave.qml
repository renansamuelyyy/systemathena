import QtQuick

// linha de chave física: ícone (chave de segurança roxa ou pendrive cinza), nome, papel; à direita o que for passado
Item {
    id: l
    property string tipo: "pendrive"
    property string nome
    property string sub
    property bool ultima: false
    default property alias direita: dir.data
    width: parent ? parent.width : 0
    height: 46
    Rectangle {
        id: ic
        x: 14; anchors.verticalCenter: parent.verticalCenter
        width: 26; height: 26; radius: 7
        color: l.tipo === "fido" ? "#5E5CE6" : l.tipo === "chip" ? "#FF9500" : "#8E8E93"
        Simbolo { anchors.centerIn: parent; nome: l.tipo === "fido" ? "chave" : l.tipo === "chip" ? "chip" : "pendrive"; tamanho: 16; cor: "#FFFFFF" }
    }
    Column {
        anchors { left: ic.right; leftMargin: 10; right: dir.left; rightMargin: 10; verticalCenter: parent.verticalCenter }
        spacing: 1
        Text { width: parent.width; elide: Text.ElideRight; text: l.nome; font { family: Tema.fonte; pixelSize: 13; weight: 500 } color: Tema.tx }
        Texto { width: parent.width; elide: Text.ElideRight; text: l.sub; tamanho: 11.5; cor: Tema.tx3; visible: l.sub !== "" }
    }
    Row { id: dir; anchors { right: parent.right; rightMargin: 14; verticalCenter: parent.verticalCenter } spacing: 8 }
    Rectangle { visible: !l.ultima; anchors { left: parent.left; right: parent.right; bottom: parent.bottom } height: 1; color: Tema.linha }
}
