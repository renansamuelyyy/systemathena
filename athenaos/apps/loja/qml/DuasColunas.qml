import QtQuick

// Lista de apps em duas colunas (uma só em janela estreita). Só desenha as linhas que aparecem
GridView {
    id: g
    property var apps: []
    property var jan
    property bool numerar: false
    readonly property int colunas: width > 720 ? 2 : 1
    model: apps
    clip: true; boundsBehavior: Flickable.StopAtBounds; cacheBuffer: 400
    cellWidth: Math.floor(width / colunas); cellHeight: 76
    delegate: Item {
        id: cel
        required property var modelData
        required property int index
        width: g.cellWidth; height: 76
        LinhaApp { x: g.colunas === 1 || cel.index % 2 === 0 ? 28 : 18; width: parent.width - (g.colunas === 1 ? 56 : 46); app: cel.modelData; posicao: g.numerar ? cel.index + 1 : 0; onAbrir: g.jan.ir("app:" + cel.modelData.id) }
    }
    Rolagem { alvo: g }
}
