import QtQuick

// Cartão do desenho: fundo do cartão, cantos de 14 px, contorno de meio pixel. Os filhos ficam numa coluna.
Rectangle {
    id: c
    default property alias conteudo: col.data
    property int preenchimento: 0
    width: parent ? parent.width : 0
    height: col.implicitHeight + 2 * preenchimento
    radius: 14
    color: Tema.card
    border { width: 1; color: Tema.contorno }
    Column {
        id: col
        x: c.preenchimento; y: c.preenchimento
        width: c.width - 2 * c.preenchimento
    }
}
