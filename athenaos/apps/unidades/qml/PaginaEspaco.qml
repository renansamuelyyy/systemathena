import QtQuick

// "O que ocupa espaço" (desenho "O que faltava", prancha 12): barra colorida das pastas, a lista de pastas (maiores
// primeiro; clicar entra nela) e os arquivos grandes (Mostrar / Apagar…). A conta só roda quando a página abre.
Item {
    id: p
    property var pilha: []                 // pastas abertas, da raiz até a atual
    readonly property string pasta: pilha.length ? pilha[pilha.length - 1] : ""
    property var itens: []
    property var grandes: []
    property double total: 0
    property string apagar: ""
    signal sair()
    readonly property var cores: ["#FF2D55", "#3478F6", "#FF9500", "#5E5CE6", "#34C759", "#AF52DE", "#30B0C7", "#FFCC00"]
    function cor(i, item) { return item.pasta ? cores[i % cores.length] : "#8E8E93" }
    function abrir(raiz) { pilha = [raiz]; medir() }
    function medir() { itens = []; grandes = []; total = 0; Espaco.medir(pasta) }
    function entrar(c) { pilha = pilha.concat([c]); medir() }
    function voltar() { if (pilha.length > 1) { pilha = pilha.slice(0, -1); medir() } else { Espaco.parar(); sair() } }
    Connections {
        target: Espaco
        function onPronto(pasta, itens, grandes, total) { if (pasta === p.pasta) { p.itens = itens; p.grandes = grandes; p.total = total } }
        function onMovido(c, ok) { if (ok) p.medir() }
    }

    Flickable {
        anchors.fill: parent
        contentHeight: col.implicitHeight + 28
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        Column {
            id: col
            x: 40; y: 22
            width: parent.width - 80

            // carregando
            Item {
                visible: Espaco.medindo
                width: parent.width; height: 140
                Column {
                    anchors.centerIn: parent
                    spacing: 10
                    Item {
                        anchors.horizontalCenter: parent.horizontalCenter
                        width: 22; height: 22
                        Rectangle { anchors.fill: parent; radius: 11; color: "transparent"; border { width: 2; color: Tema.seg } }
                        Rectangle { width: 5; height: 5; radius: 2.5; color: Tema.destaque; x: 8.5; y: -1.5 }
                        RotationAnimation on rotation { running: Espaco.medindo; from: 0; to: 360; duration: 900; loops: Animation.Infinite }
                    }
                    Texto { anchors.horizontalCenter: parent.horizontalCenter; text: "Somando o tamanho das pastas…"; tamanho: 12.5; cor: Tema.tx2 }
                }
            }

            // barra colorida
            Rectangle {
                visible: !Espaco.medindo && p.itens.length > 0
                width: parent.width; height: 14; radius: 7; clip: true; color: Tema.seg
                Row {
                    anchors.fill: parent
                    Repeater {
                        model: p.itens
                        delegate: Rectangle { required property var modelData; required property int index
                            width: p.total > 0 ? parent.width * modelData.bytes / p.total : 0; height: 14; color: p.cor(index, modelData) }
                    }
                }
            }
            Titulo { visible: !Espaco.medindo && p.itens.length > 0; text: "Pastas" }
            Cartao {
                visible: !Espaco.medindo && p.itens.length > 0
                Repeater {
                    model: p.itens
                    delegate: Item {
                        id: li
                        required property var modelData
                        required property int index
                        width: parent.width; height: 46
                        Rectangle { anchors.fill: parent; color: Tema.passar; visible: maL.containsMouse && li.modelData.pasta }
                        Rectangle {
                            id: qd
                            x: 14; anchors.verticalCenter: parent.verticalCenter
                            width: 26; height: 20; radius: 5; color: p.cor(li.index, li.modelData)
                            Rectangle { x: 0; y: -3; width: 11; height: 6; radius: 2; color: parent.color }
                        }
                        Text {
                            id: nm
                            anchors { left: qd.right; leftMargin: 12; verticalCenter: parent.verticalCenter }
                            width: 140; elide: Text.ElideRight
                            text: li.modelData.nome; font { family: Tema.fonte; pixelSize: 14; weight: 500 } color: Tema.tx
                        }
                        Rectangle {
                            anchors { left: nm.right; leftMargin: 12; right: tam.left; rightMargin: 14; verticalCenter: parent.verticalCenter }
                            height: 6; radius: 3; color: Tema.seg
                            Rectangle { width: p.itens.length ? parent.width * li.modelData.bytes / p.itens[0].bytes : 0; height: 6; radius: 3; color: p.cor(li.index, li.modelData) }
                        }
                        Texto {
                            id: tam
                            anchors { right: sta.left; rightMargin: 10; verticalCenter: parent.verticalCenter }
                            width: 72; horizontalAlignment: Text.AlignRight
                            text: Espaco.tamanho(li.modelData.bytes); tamanho: 13; peso: 500; cor: Tema.tx2
                        }
                        Simbolo { id: sta; anchors { right: parent.right; rightMargin: 14; verticalCenter: parent.verticalCenter }
                                  nome: "chevron"; tamanho: 12; cor: Tema.tx3; opacity: li.modelData.pasta ? 1 : 0 }
                        Rectangle { visible: li.index < p.itens.length - 1; anchors { left: parent.left; right: parent.right; bottom: parent.bottom } height: 1; color: Tema.linha }
                        MouseArea { id: maL; anchors.fill: parent; hoverEnabled: true; enabled: li.modelData.pasta; cursorShape: Qt.PointingHandCursor; onClicked: p.entrar(li.modelData.caminho) }
                    }
                }
            }
            Titulo { visible: !Espaco.medindo && p.grandes.length > 0; text: "Arquivos grandes" }
            Cartao {
                visible: !Espaco.medindo && p.grandes.length > 0
                Repeater {
                    model: p.grandes
                    delegate: Item {
                        id: gr
                        required property var modelData
                        required property int index
                        width: parent.width; height: 50
                        Column {
                            anchors { left: parent.left; leftMargin: 14; right: botoes.left; rightMargin: 12; verticalCenter: parent.verticalCenter }
                            spacing: 2
                            Text { width: parent.width; elide: Text.ElideMiddle; text: gr.modelData.nome; font { family: Tema.fonte; pixelSize: 14; weight: 500 } color: Tema.tx }
                            Texto { text: gr.modelData.onde + " · " + Espaco.tamanho(gr.modelData.bytes); tamanho: 11.5; cor: Tema.tx3 }
                        }
                        Row {
                            id: botoes
                            anchors { right: parent.right; rightMargin: 14; verticalCenter: parent.verticalCenter }
                            spacing: 8
                            Acao { secundario: true; texto: "Mostrar"; onClicado: Espaco.mostrar(gr.modelData.caminho) }
                            Acao { secundario: true; texto: "Apagar…"; onClicado: { p.apagar = gr.modelData.caminho; folhaLixo.aberta = true } }
                        }
                        Rectangle { visible: gr.index < p.grandes.length - 1; anchors { left: parent.left; right: parent.right; bottom: parent.bottom } height: 1; color: Tema.linha }
                    }
                }
            }
            Texto {
                visible: !Espaco.medindo && p.itens.length === 0 && p.pasta !== ""
                width: parent.width; topPadding: 40; horizontalAlignment: Text.AlignHCenter
                text: "Esta pasta está vazia."; tamanho: 13; cor: Tema.tx2
            }
        }
    }

    property alias folhaLixo: folhaLixo
    Folha {
        id: folhaLixo
        largura: 400
        onFora: aberta = false
        Text { width: parent.width; wrapMode: Text.Wrap; text: "Mover “" + p.apagar.split("/").pop() + "” para a Lixeira?"; font { family: Tema.fonte; pixelSize: 15; weight: 600 } color: Tema.tx }
        Texto { width: parent.width; wrapMode: Text.Wrap; text: "Dá para tirar de volta da Lixeira enquanto ela não for esvaziada."; tamanho: 12.5; cor: Tema.tx2 }
        Item {
            width: parent.width; height: 30
            Row {
                anchors.right: parent.right
                spacing: 8
                Acao { secundario: true; texto: "Cancelar"; onClicado: folhaLixo.aberta = false }
                Acao { texto: "Mover para a Lixeira"; color: "#FF3B30"; onClicado: { Espaco.paraLixeira(p.apagar); folhaLixo.aberta = false } }
            }
        }
    }
}
