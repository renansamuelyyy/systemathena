import QtQuick

// Os dois botões do pé dos avisos, dividindo a largura
Row {
    id: r
    property string um
    property string dois
    property string tipoUm: "claro"
    property string tipoDois: "azul"
    property bool doisLigado: true
    readonly property alias botaoUm: a
    readonly property alias botaoDois: b
    signal primeiro()
    signal segundo()
    spacing: 10
    Botao { id: a; texto: r.um; tipo: r.tipoUm; width: (r.width - 10) / 2; height: 40; onClicado: r.primeiro() }
    Botao { id: b; texto: r.dois; tipo: r.tipoDois; ligado: r.doisLigado; width: (r.width - 10) / 2; height: 40; onClicado: r.segundo() }
}
