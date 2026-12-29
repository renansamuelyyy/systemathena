import QtQuick

// Os programas que mais usam o processador ou a memória agora
Column {
    id: lp
    property string por: "cpu"      // "cpu" ou "mem"
    width: parent ? parent.width : 0
    Component.onCompleted: Estatisticas.verProcessos = true
    Component.onDestruction: Estatisticas.verProcessos = false
    readonly property var lista: Estatisticas.processos.slice().sort((a, b) => b[lp.por] - a[lp.por]).slice(0, 6)
    Titulo { text: lp.por === "cpu" ? "Programas que mais usam o processador" : "Programas que mais usam a memória" }
    Cartao {
        Repeater {
            model: lp.lista
            delegate: Linha {
                required property var modelData
                required property int index
                titulo: modelData.nome
                valor: lp.por === "cpu" ? Formato.decimal(modelData.cpu, 1) + "%" : Formato.memoria(modelData.mem)
                ultima: index === lp.lista.length - 1
            }
        }
        Linha { visible: lp.lista.length === 0; titulo: "Medindo…"; ultima: true }
    }
}
