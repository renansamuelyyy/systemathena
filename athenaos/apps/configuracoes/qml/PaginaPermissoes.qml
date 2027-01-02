import QtQuick

// Permissões dos apps (desenho "Bloco 4"): os apps da Loja à esquerda; à direita, o que ele alcança e as pastas que ele vê
Item {
    id: pag
    property var info: null
    property string pedido: ""           // abre já neste app
    property var lista: Permissoes.apps()
    property string qual: ""
    property var m: ({ pastas: [] })
    readonly property var a: lista.find((x) => x.id === qual) || ({ nome: "", icone: "" })
    width: parent ? parent.width : 0
    height: Math.max(dir.implicitHeight, esq.implicitHeight, vazio.visible ? vazio.height + 22 : 0) + 20
    function ler() { m = qual ? Permissoes.app(qual) : { pastas: [] }; lista = Permissoes.apps() }
    onPedidoChanged: if (lista.some((x) => x.id === pedido)) qual = pedido
    onQualChanged: ler()
    Component.onCompleted: if (!qual && lista.length) qual = lista[0].id
    Connections { target: Permissoes; function onMudou() { pag.ler() } }

    Aviso { id: vazio; y: 22; visible: pag.lista.length === 0; icone: "seg-caixa"; cor: "#5E5CE6"; titulo: "Nenhum app para ajustar"; texto: "Os apps que você instalar pela Loja aparecem aqui. Os da própria Athena já vêm com o sistema e não entram nesta lista." }

    Column {
        id: esq
        visible: pag.lista.length > 0
        y: 20; width: 212; spacing: 4
        Repeater {
            model: pag.lista
            delegate: Rectangle {
                id: it
                required property var modelData
                readonly property bool on: modelData.id === pag.qual
                width: parent.width; height: 52; radius: 12
                color: on ? Tema.card : ma.containsMouse ? Tema.passar : "transparent"
                border { width: on ? 1 : 0; color: Tema.contorno }
                Image { id: ic; x: 12; anchors.verticalCenter: parent.verticalCenter; width: 32; height: 32; sourceSize: Qt.size(64, 64); source: "image://icone/" + it.modelData.icone }
                Column { anchors { left: ic.right; leftMargin: 11; right: parent.right; rightMargin: 8; verticalCenter: parent.verticalCenter } spacing: 2
                    Text { width: parent.width; elide: Text.ElideRight; text: it.modelData.nome; font { family: Tema.fonte; pixelSize: 13; weight: it.on ? 600 : 500 } color: Tema.tx }
                    Text { text: it.modelData.quantas === 1 ? "1 permissão" : it.modelData.quantas ? it.modelData.quantas + " permissões" : "Nenhuma permissão"; font { family: Tema.fonte; pixelSize: 12 } color: Tema.tx2 } }
                activeFocusOnTab: true
                Accessible.role: Accessible.RadioButton; Accessible.name: modelData.nome; Accessible.checked: on
                Keys.onSpacePressed: pag.qual = modelData.id
                Keys.onReturnPressed: pag.qual = modelData.id
                Rectangle { visible: it.activeFocus; anchors { fill: parent; margins: -2 } radius: 14; color: "transparent"; border { width: 2; color: Tema.destaque } }
                MouseArea { id: ma; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: pag.qual = it.modelData.id }
            }
        }
    }

    Column {
        id: dir
        visible: pag.lista.length > 0 && pag.qual !== ""
        anchors { left: esq.right; leftMargin: 24; right: parent.right }
        y: 20
        Item { width: parent.width; height: 52
            Image { id: grande; width: 52; height: 52; sourceSize: Qt.size(104, 104); source: pag.a.icone ? "image://icone/" + pag.a.icone : "" }
            Column { anchors { left: grande.right; leftMargin: 14; right: volta.left; rightMargin: 12; verticalCenter: parent.verticalCenter } spacing: 3
                Text { width: parent.width; elide: Text.ElideRight; text: pag.a.nome; font { family: Tema.fonte; pixelSize: 18; weight: 650 } color: Tema.tx }
                Text { width: parent.width; wrapMode: Text.Wrap; text: "As mudanças valem quando ele abrir de novo"; font { family: Tema.fonte; pixelSize: 12 } color: Tema.tx2 } }
            Acao { id: volta; anchors { right: parent.right; verticalCenter: parent.verticalCenter } texto: "Voltar ao padrão"; secundario: true; altura: 30; ativo: !!pag.m.mexido; onClicado: Permissoes.voltar(pag.qual) } }
        Titulo { text: "O que ele alcança" }
        Cartao {
            component L: Linha { id: li; required property string chave; tamIcone: 28; Chave { ligada: !!pag.m[li.chave]; onAlternada: (l) => Permissoes.ligar(pag.qual, li.chave, l) } }
            L { chave: "internet"; titulo: "Internet"; icone: "seg-globo"; corIcone: "#0A84FF" }
            L { chave: "som"; titulo: "Som e microfone"; sub: "Desligado, ele fica mudo e não ouve você"; icone: "mic"; corIcone: "#FF9500" }
            L { chave: "aparelhos"; titulo: "Câmera e aparelhos USB"; sub: "Inclui controle de videogame"; icone: "seg-camera"; corIcone: "#30B158" }
            L { chave: "avisos"; titulo: "Avisos na tela"; icone: "lat-sino"; corIcone: "#FF3B30" }
            L { chave: "sozinho"; titulo: "Abrir sozinho ao ligar"; icone: "seg-desligar"; corIcone: "#8E8E93"; ultima: true }
        }
        Cabeca { texto: "Pastas que ele vê"; acima: 22
            Botao { texto: "Adicionar pasta"; icone: "mais"; onClicado: AbrirSalvar.abrir({ titulo: "Que pasta o " + pag.a.nome + " pode ver?", pasta: true, em: "casa", botao: "Adicionar" }, (l) => Permissoes.adicionarPasta(pag.qual, l[0])) } }
        Cartao {
            Linha { visible: (pag.m.pastas || []).length === 0; titulo: "Nenhuma"; ultima: true }
            Repeater { model: pag.m.pastas || []
                delegate: Linha { required property var modelData; required property int index
                    titulo: modelData.nome; iconeApp: modelData.icone; tamIcone: 28; ultima: index === pag.m.pastas.length - 1; espaco: 12
                    Escolha { opcoes: ["Ver e mudar", "Só ver"]; atual: modelData.mudar ? 0 : 1; anchors.verticalCenter: parent.verticalCenter; onEscolhido: (i) => Permissoes.pasta(pag.qual, modelData.chave, i === 0) }
                    Item { width: 22; height: 22; anchors.verticalCenter: parent.verticalCenter; activeFocusOnTab: true; Accessible.role: Accessible.Button; Accessible.name: "Tirar " + modelData.nome
                        Keys.onSpacePressed: Permissoes.tirarPasta(pag.qual, modelData.chave)
                        Rectangle { anchors.fill: parent; radius: 6; color: mx.containsMouse || parent.activeFocus ? Tema.seg : "transparent" }
                        Simbolo { anchors.centerIn: parent; nome: "xis"; tamanho: 12; cor: Tema.tx2 }
                        MouseArea { id: mx; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: Permissoes.tirarPasta(pag.qual, modelData.chave); onDoubleClicked: {} } } } }
        }
        Text { width: parent.width; topPadding: 10; leftPadding: 2; wrapMode: Text.Wrap; lineHeight: 1.15; font { family: Tema.fonte; pixelSize: 12 } color: Tema.tx2
            text: (pag.m.pastas || []).some((p) => p.chave === "host" || p.chave === "home") ? "Tire a pasta grande e adicione só as que ele precisa: fora delas, ele só recebe o arquivo que você escolher na janela de abrir." : "Fora dessas pastas, ele só recebe o arquivo que você escolher na janela de abrir." }
    }
}
