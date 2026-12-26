import QtQuick

// Atalhos do teclado (desenho "Bloco 4", prancha 7): clicar nas teclas grava outras; se a combinação já é de alguém, pergunta.
Column {
    id: pag
    width: parent ? parent.width : 0
    property var info: null
    property string mudando: ""          // o atalho que está esperando as teclas novas
    property bool procurando: false      // a busca está esperando as teclas
    property string recusa: ""
    property var grupos: Atalhos.grupos
    readonly property string busca: campo.text.toLowerCase().normalize("NFD").replace(/[\u0300-\u036f]/g, "")
    property string teclasBusca: ""

    function limpo(s) { return s.toLowerCase().normalize("NFD").replace(/[\u0300-\u036f]/g, "") }
    function serve(it) { return teclasBusca ? it.teclas.indexOf(teclasBusca) >= 0 : !busca || limpo(it.nome).indexOf(busca) >= 0 || it.teclas.some((t) => limpo(t).indexOf(busca) >= 0) }
    readonly property int achados: grupos.reduce((n, g) => n + g.itens.filter(serve).length, 0)

    function comecar(id) { recusa = ""; mudando = id; procurando = false; Atalhos.gravar(pag.Window.window) }
    function cancelar() { Atalhos.parar(); mudando = ""; procurando = false; recusa = "" }
    Component.onDestruction: Atalhos.parar()
    Connections {
        target: Atalhos
        function onGravou(t) {
            if (pag.procurando) { pag.procurando = false; if (t && t !== "Esc") pag.teclasBusca = t; return }
            const id = pag.mudando
            if (!id || !t) return
            if (t === "Esc") { pag.cancelar(); return }
            const r = Atalhos.usar(id, t)
            if (r.ok) { pag.mudando = ""; pag.recusa = "" }
            else if (r.recusa) { pag.recusa = r.recusa; Atalhos.gravar(pag.Window.window) }
            else Tema.abrirFolha("FolhaAtalho.qml", { pedido: r, id: id, teclas: t, outro: () => pag.comecar(id), fim: () => { pag.mudando = "" } })
        }
    }

    // ─── busca e voltar ao padrão
    Item { width: 1; height: 18 }
    Item {
        width: parent.width; height: 36
        CampoBusca {
            id: campo
            width: tudo.x - 12
            dica: "Buscar pelo nome"
            entrada.anchors.rightMargin: ap.width + 40
            onTextChanged: if (text) pag.teclasBusca = ""
        }
        // buscar apertando as teclas: o sistema não reage a elas enquanto isso
        Item {
            id: ap
            anchors { right: campo.right; rightMargin: 7; verticalCenter: campo.verticalCenter }
            width: rap.width + 20; height: 24
            Rectangle { anchors.fill: parent; radius: 7; color: pag.procurando ? Qt.rgba(Tema.destaque.r, Tema.destaque.g, Tema.destaque.b, .12) : mb.containsMouse ? Tema.selecao : Tema.seg; border { width: pag.procurando || ap.activeFocus ? 1.5 : 0; color: Tema.destaque } }
            Row {
                id: rap
                anchors.centerIn: parent; spacing: 6
                Text { anchors.verticalCenter: parent.verticalCenter; text: pag.procurando ? (Atalhos.parcial ? Atalhos.parcial.replace(/\+$/, " +").replace(/\+(?=\S)/g, " + ") : "Aperte as teclas") : pag.teclasBusca ? pag.teclasBusca.replace(/\+(?=.)/g, " + ") : "Buscar pelas teclas"; font { family: Tema.fonte; pixelSize: 12; weight: 500 } color: pag.procurando ? Tema.destaque : Tema.tx }
                Simbolo { visible: pag.teclasBusca !== "" && !pag.procurando; anchors.verticalCenter: parent.verticalCenter; nome: "xis"; tamanho: 10; cor: Tema.tx2 }
            }
            activeFocusOnTab: true
            Accessible.role: Accessible.Button; Accessible.name: "Buscar apertando as teclas"
            function ir() { if (pag.procurando) { pag.cancelar(); return } if (pag.teclasBusca) { pag.teclasBusca = ""; return } campo.text = ""; pag.mudando = ""; pag.procurando = true; Atalhos.gravar(pag.Window.window) }
            Keys.onReturnPressed: ir()
            Keys.onSpacePressed: ir()
            MouseArea { id: mb; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: ap.ir() }
        }
        Acao { id: tudo; anchors { right: parent.right; verticalCenter: parent.verticalCenter } altura: 36; texto: "Voltar tudo ao padrão"; secundario: true; onClicado: { pag.cancelar(); Atalhos.voltarTudo() } }
    }

    Repeater {
        model: pag.grupos
        delegate: Column {
            id: gr
            required property var modelData
            readonly property var itens: modelData.itens.filter(pag.serve)
            width: pag.width
            visible: itens.length > 0
            Titulo { text: gr.modelData.titulo }
            Cartao {
                Repeater {
                    model: gr.itens
                    delegate: Linha {
                        id: li
                        required property var modelData
                        required property int index
                        readonly property bool aqui: pag.mudando === modelData.id
                        titulo: modelData.nome
                        sub: aqui ? pag.recusa : ""
                        iconeApp: modelData.icone; tamIcone: modelData.icone ? 26 : 24
                        realcada: aqui
                        espaco: 10
                        ultima: index === gr.itens.length - 1 && !maisApps.visible
                        // esperando as teclas novas
                        Rectangle {
                            visible: li.aqui; anchors.verticalCenter: parent.verticalCenter
                            width: esp.implicitWidth + 24; height: 30; radius: 9; color: Qt.rgba(Tema.destaque.r, Tema.destaque.g, Tema.destaque.b, .08); border { width: 2; color: Tema.destaque }
                            Text { id: esp; anchors.centerIn: parent; text: Atalhos.parcial && li.aqui ? Atalhos.parcial.replace(/\+$/, " + …").replace(/\+(?=\S)/g, " + ") : "Aperte as teclas novas"; font { family: Tema.fonte; pixelSize: 13; weight: 500 } color: Tema.escuro ? Qt.lighter(Tema.destaque, 1.2) : Qt.darker(Tema.destaque, 1.15) }
                        }
                        Botao { visible: li.aqui && li.modelData.teclas.length > 0; anchors.verticalCenter: parent.verticalCenter; texto: "Tirar"; perigo: true; onClicado: { pag.cancelar(); Atalhos.tirar(li.modelData.id) } }
                        Acao { visible: li.aqui; anchors.verticalCenter: parent.verticalCenter; texto: "Cancelar"; secundario: true; onClicado: pag.cancelar() }
                        // voltar só este ao padrão
                        Botao { visible: !li.aqui && li.modelData.mudado && (passa.hovered || activeFocus); anchors.verticalCenter: parent.verticalCenter; texto: "Voltar ao padrão"; onClicado: Atalhos.voltar(li.modelData.id) }
                        Item {
                            visible: !li.aqui && li.modelData.teclas.length > 0
                            anchors.verticalCenter: parent.verticalCenter
                            width: tk.width; height: 28
                            Row { id: tk; anchors.verticalCenter: parent.verticalCenter; spacing: 12; Repeater { model: li.modelData.teclas; delegate: Teclas { required property string modelData; atalho: modelData } } }
                            activeFocusOnTab: true
                            Accessible.role: Accessible.Button; Accessible.name: "Mudar o atalho de " + li.modelData.nome
                            Keys.onReturnPressed: pag.comecar(li.modelData.id)
                            Keys.onSpacePressed: pag.comecar(li.modelData.id)
                            Rectangle { visible: parent.activeFocus; anchors { fill: parent; margins: -4 } radius: 10; color: "transparent"; border { width: 2; color: Tema.destaque } }
                            MouseArea { anchors { fill: parent; margins: -5 } cursorShape: Qt.PointingHandCursor; onClicked: pag.comecar(li.modelData.id) }
                        }
                        Botao { visible: !li.aqui && li.modelData.teclas.length === 0; anchors.verticalCenter: parent.verticalCenter; texto: "Adicionar"; onClicado: pag.comecar(li.modelData.id) }
                        HoverHandler { id: passa }
                    }
                }
                Linha {
                    id: maisApps
                    visible: gr.modelData.titulo === "Apps" && !pag.busca && !pag.teclasBusca
                    titulo: "Outro app…"; ultima: true; clicavel: true
                    onClicado: { const l = Atalhos.appsParaAdicionar(); Tema.abrirFolha("FolhaApps.qml", { titulo: "Atalho para qual app?", apps: l, escolheu: (a) => { Atalhos.adicionarApp(a.id); Qt.callLater(() => pag.comecar(a.id + "|_launch")) } }) }
                    Simbolo { nome: "chevron"; tamanho: 13; cor: Tema.tx3; anchors.verticalCenter: parent.verticalCenter }
                }
            }
        }
    }
    Item { visible: pag.achados === 0; width: 1; height: 24 }
    Aviso { visible: pag.achados === 0; icone: "lat-teclado"; titulo: pag.teclasBusca ? "Nenhum atalho usa essas teclas" : "Nenhum atalho com esse nome"; texto: pag.teclasBusca ? "Elas estão livres para usar" : "Tente outra palavra" }
    Item { width: 1; height: 22 }
}
