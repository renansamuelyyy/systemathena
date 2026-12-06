import QtQuick

// Lateral: busca + páginas em grupos (quadradinho colorido + nome).
// Medidas do desenho: itens de 30 px, separador de grupo de 8 px, 1 px entre tudo, 14 px em cima e embaixo.
// Quando não cabe tudo (janela de 700 px), o desenho encolhe itens, busca e separadores na mesma proporção
// (é o que a coluna flexível do desenho faz) — aqui a conta é a mesma, para ficar idêntico.
Rectangle {
    id: lat
    property int raio: 22
    property var grupos: []
    property string atual: ""
    signal escolhido(string id)
    function focarBusca() { busca.forceActiveFocus(); busca.selectAll() }

    color: Tema.lateral
    topLeftRadius: raio
    bottomLeftRadius: raio

    readonly property string filtro: busca.text.trim().toLowerCase()
    function bate(p) {
        if (!filtro) return true
        const alvo = (p.nome + " " + (p.chaves || "")).toLowerCase()
        return filtro.split(/\s+/).every(t => alvo.indexOf(t) >= 0)
    }
    // quantos itens e separadores aparecem (com a busca, os grupos vazios somem)
    readonly property var visiveis: grupos.map(g => g.filter(p => bate(p)).length)
    readonly property int nItens: visiveis.reduce((a, b) => a + b, 0)
    readonly property int nSeparadores: Math.max(0, visiveis.filter(n => n > 0).length - 1)
    readonly property real k: {
        const filhos = 1 + nItens + nSeparadores
        const fixo = 14 + Math.max(0, filhos - 1)            // margens da busca (2 + 12) e 1 px entre filhos
        const base = 30 + 30 * nItens + 8 * nSeparadores
        return Math.min(1, (height - 28 - fixo) / base)
    }

    // linha à direita (meio pixel no desenho)
    Rectangle { anchors { right: parent.right; top: parent.top; bottom: parent.bottom } width: 1; color: Tema.linha }

    // arrastar pelo alto da lateral também move a janela (não há barra de título)
    MouseArea {
        anchors { left: parent.left; right: parent.right; top: parent.top }
        height: 14
        onPressed: Janela.mover(Window.window)
    }

    Column {
        x: 10; y: 14
        width: parent.width - 20
        spacing: 1

        // busca (2 px de margem dos lados e em cima, 12 embaixo)
        Item {
            width: parent.width
            height: 2 + 30 * lat.k + 12
            Rectangle {
                x: 2; y: 2
                width: parent.width - 4
                height: 30 * lat.k
                radius: 8
                color: Tema.seg
                Simbolo { id: lupa; anchors { left: parent.left; leftMargin: 9; verticalCenter: parent.verticalCenter } nome: "busca"; tamanho: 13; cor: Tema.tx3 }
                TextInput {
                    id: busca
                    anchors { left: lupa.right; leftMargin: 7; right: parent.right; rightMargin: 9; verticalCenter: parent.verticalCenter }
                    font { family: Tema.fonte; pixelSize: 13 }
                    color: Tema.tx
                    selectionColor: Tema.destaque
                    selectedTextColor: "#fff"
                    clip: true
                    Text {
                        anchors.fill: parent
                        text: "Buscar"
                        font: busca.font
                        color: Tema.tx3
                        visible: !busca.text && !busca.activeFocus
                    }
                    Keys.onReturnPressed: {
                        for (const g of lat.grupos) for (const p of g) if (lat.bate(p)) { lat.escolhido(p.id); return }
                    }
                    Keys.onEscapePressed: text = ""
                }
            }
        }

        Repeater {
            model: lat.grupos
            delegate: Column {
                id: grupo
                required property var modelData
                required property int index
                width: parent.width
                spacing: 1
                visible: lat.visiveis[index] > 0
                // separador antes do grupo (menos no primeiro que aparece)
                readonly property bool comSeparador: lat.visiveis.slice(0, index).some(n => n > 0)
                Item { width: 1; height: 8 * lat.k; visible: grupo.comSeparador }
                Repeater {
                    model: grupo.modelData
                    delegate: ItemLateral {
                        required property var modelData
                        width: grupo.width
                        height: 30 * lat.k
                        visible: lat.bate(modelData)
                        nome: modelData.nome
                        icone: modelData.icone
                        cor: modelData.cor
                        selecionado: lat.atual === modelData.id
                        onClicado: lat.escolhido(modelData.id)
                    }
                }
            }
        }
        Text {
            visible: lat.nItens === 0
            width: parent.width
            topPadding: 10
            horizontalAlignment: Text.AlignHCenter
            text: "Nada encontrado"
            font { family: Tema.fonte; pixelSize: 13 }
            color: Tema.tx3
        }
    }
}
