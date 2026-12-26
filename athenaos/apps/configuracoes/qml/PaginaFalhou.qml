import QtQuick

// Falta um pedaço do sistema que esta página usa
Column {
    width: parent ? parent.width : 0
    Item { width: 1; height: 22 }
    Aviso { icone: "info"; cor: "#8E8E93"; titulo: "Esta página não abriu"; texto: "Falta uma parte do sistema que ela usa. Reinicie o computador; se continuar assim, procure atualizações na Loja." }
}
