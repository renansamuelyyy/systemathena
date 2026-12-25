import QtQuick

// Grade grande (todos os álbuns, todos os artistas): só existem na memória as capas que estão na tela
Item {
    id: g
    property var jan
    property var itens: []
    property bool redondas: false
    property Flickable vista
    readonly property int cols: Math.max(2, Math.floor((width + 20) / 182))
    readonly property int linhas: Math.ceil(itens.length / cols)
    readonly property int primeira: Math.max(0, Math.floor((vista.contentY - y) / 226) - 1)
    readonly property int quantas: Math.ceil(vista.height / 226) + 3
    height: linhas * 226
    Repeater {
        model: g.quantas
        delegate: GradeAlbuns {
            required property int index
            // as linhas são as mesmas peças, reaproveitadas conforme a página anda
            readonly property int linha: { const n = g.quantas, p = g.primeira; return p + ((index - p % n) + n) % n }
            visible: linha < g.linhas; y: linha * 226; width: g.width; jan: g.jan; redondas: g.redondas; linhas: 0
            albuns: visible ? g.itens.slice(linha * g.cols, (linha + 1) * g.cols) : []
        }
    }
}
