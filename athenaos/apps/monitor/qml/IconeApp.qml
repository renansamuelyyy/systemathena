import QtQuick

// Ícone do app; peça do sistema ganha uma engrenagem cinza
Item {
    id: i
    property string icone
    property int lado: 32
    width: lado; height: lado
    Image { visible: i.icone !== "athena-peca"; anchors.fill: parent; sourceSize: Qt.size(i.lado * 2, i.lado * 2); source: visible && i.icone ? "image://icone/" + i.icone : ""; smooth: true }
    Rectangle { visible: i.icone === "athena-peca"; anchors.fill: parent; anchors.margins: 1; radius: width * .26; color: Tema.escuro ? "#3A3D49" : "#E3E5EB"; Traco { anchors.centerIn: parent; nome: "engre"; tamanho: Math.round(i.lado * .56); cor: Tema.tx62 } }
}
