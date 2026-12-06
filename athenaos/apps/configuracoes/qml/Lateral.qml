import QtQuick

// Lateral de vidro: busca + páginas em grupos (quadradinho colorido + nome).
Rectangle {
    id: lat
    property int raio: 22
    property var grupos: []
    property string atual: ""
    signal escolhido(string id)

    color: Tema.lateral
    topLeftRadius: raio
    bottomLeftRadius: raio

    Rectangle { anchors { right: parent.right; top: parent.top; bottom: parent.bottom } width: 1; color: Tema.linha }

    // arrastar pelo alto da lateral também move a janela (não há barra de título)
    MouseArea {
        anchors { left: parent.left; right: parent.right; top: parent.top }
        height: 14
        onPressed: Janela.mover(Window.window)
    }

    readonly property string filtro: busca.text.trim().toLowerCase()
    function bate(p) {
        if (!filtro) return true
        const alvo = (p.nome + " " + (p.chaves || "")).toLowerCase()
        return filtro.split(/\s+/).every(t => alvo.indexOf(t) >= 0)
    }

    Column {
        x: 10; y: 14
        width: parent.width - 20
        spacing: 1

        // busca
        Rectangle {
            width: parent.width - 4; x: 2
            height: 30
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
        Item { width: 1; height: 12 }

        Repeater {
            model: lat.grupos
            delegate: Column {
                id: grupo
                required property var modelData
                required property int index
                width: parent.width
                spacing: 1
                Item { width: 1; height: grupo.index > 0 && visiveis > 0 ? 8 : 0 }
                readonly property int visiveis: modelData.filter(p => lat.bate(p)).length
                Repeater {
                    model: grupo.modelData
                    delegate: ItemLateral {
                        required property var modelData
                        width: grupo.width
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
            visible: lat.grupos.every(g => g.every(p => !lat.bate(p)))
            width: parent.width
            topPadding: 10
            horizontalAlignment: Text.AlignHCenter
            text: "Nada encontrado"
            font { family: Tema.fonte; pointSize: 9.375 }
            color: Tema.tx3
        }
    }
}
