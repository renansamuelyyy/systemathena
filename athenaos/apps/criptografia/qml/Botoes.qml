import QtQuick

// rodapé das folhas: botão à esquerda (opcional) e botões à direita
Item {
    id: b
    property alias esquerda: esq.data
    default property alias direita: dir.data
    width: parent ? parent.width : 0
    height: 26
    Row { id: esq; spacing: 8 }
    Row { id: dir; anchors.right: parent.right; spacing: 8 }
}
