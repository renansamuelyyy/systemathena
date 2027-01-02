import QtQuick
import QtQuick.Window
import QtQuick.Effects

// Copiados (Meta+V) — desenho "O que faltava", pranchas 7 (claro) e 8 (escuro): cartão de vidro de 480 px,
// "Copiados" e "Limpar tudo", busca, os itens (texto, link, imagem, senha escondida que some sozinha, fixados com a
// estrela laranja), o escolhido em azul, e o rodapé "Enter cola · ↑↓ escolhe · Esc fecha".
Window {
    id: jan
    width: 480
    height: cartao.height
    visible: true
    color: "transparent"
    title: "Copiados"
    flags: Qt.Tool | Qt.FramelessWindowHint | Qt.WindowStaysOnTopHint

    // claro/escuro e destaque do sistema (os outros apps ganham isso da Moldura; aqui a janela é só o cartão)
    Binding { target: Tema; property: "escuro"; value: Aparencia.escuro }
    Binding { target: Tema; property: "destaque"; value: Aparencia.destaque }
    Connections { target: Aparencia; function onMudou() { if (jan.visible) jan.preparar() } }
    readonly property color azul: Tema.destaque
    readonly property color laranja: "#FF9500"
    property var todos: Copiados.lista()
    property string busca: ""
    property int sel: 0
    property bool colando: false
    property double agora: Date.now()
    readonly property var lista: {
        const q = simples(busca.trim())
        if (!q.length) return todos
        return todos.filter(i => i.tipo !== "senha" && simples(i.tipo === "imagem" ? "imagem foto print captura" : i.texto).indexOf(q) >= 0)
    }
    onListaChanged: sel = Math.min(sel, Math.max(0, lista.length - 1))

    function simples(t) { return (t || "").toLowerCase().normalize("NFD").replace(/[\u0300-\u036f]/g, "") }
    property int tirados: 0                 // com Delete, nos últimos segundos: o rodapé oferece Desfazer
    Timer { id: volta; interval: 6500 }
    function trazer() { Copiados.desfazerApagar(); volta.stop(); recarregar() }
    function recarregar() { todos = Copiados.lista() }
    function preparar() { Janela.preparar(jan, 18, Tema.escuro) }
    onVisibleChanged: if (visible) { Qt.callLater(preparar); campo.forceActiveFocus(); jan.requestActivate() }
    onHeightChanged: if (visible) Qt.callLater(preparar)
    onActiveChanged: if (!active && visible && !colando) sair.restart()
    Timer { id: sair; interval: 120; onTriggered: if (!jan.active && jan.visible) Qt.quit() }
    // o "há 2 min" e o "some em 24 s" andam sozinhos; senha vencida some da lista
    Timer {
        interval: 1000; running: true; repeat: true
        onTriggered: {
            jan.agora = Date.now()
            if (jan.todos.some(i => i.tipo === "senha" && i.expira <= jan.agora)) jan.recarregar()
        }
    }

    function quando(i) {
        if (i.tipo === "senha") return "Senha · some em " + Math.max(0, Math.ceil((i.expira - agora) / 1000)) + " s"
        let tipo = i.tipo === "link" ? "Link" : i.tipo === "imagem" ? "Imagem · " + i.largura + " × " + i.altura : "Texto"
        if (i.fixo) return tipo + " · fixado"
        const s = Math.max(0, (agora - i.quando) / 1000)
        let t
        if (s < 60) t = "agora"
        else if (s < 3600) t = "há " + Math.floor(s / 60) + " min"
        else if (s < 86400) t = "há " + Math.floor(s / 3600) + " h"
        else t = new Date(i.quando).toLocaleDateString(Qt.locale("pt_BR"), "dd/MM")
        return tipo + " · " + t
    }
    function titulo(i) {
        if (i.tipo === "senha") return "••••••••••"
        if (i.tipo === "imagem") return "Imagem copiada"
        return i.texto.replace(/\s+/g, " ").trim()
    }
    function colar(n) {
        if (n < 0 || n >= lista.length) return
        colando = true
        Copiados.colar(lista[n].id, jan)
    }
    function fixar(n) {
        const i = lista[n]
        Copiados.fixar(i.id, !i.fixo)
        recarregar()
    }
    function mover(d) {
        if (!lista.length) return
        sel = Math.max(0, Math.min(lista.length - 1, sel + d))
        itens.positionViewAtIndex(sel, ListView.Contain)
    }

    Rectangle {
        id: cartao
        width: parent.width
        height: 12 + cabecalho.height + caixa.height + 6 + itens.height + rodape.height + 10
        radius: 18
        color: Tema.escuro ? Qt.rgba(42/255, 44/255, 53/255, .94) : Qt.rgba(1, 1, 1, .94)
        border { width: 1; color: Tema.escuro ? Qt.rgba(1, 1, 1, .08) : Qt.rgba(0, 0, 0, .06) }

        Item {
            id: cabecalho
            y: 12; width: parent.width; height: 34
            Text {
                x: 20; y: 2
                text: "Copiados"
                font { family: Tema.fonte; pixelSize: 15; weight: 650 }
                color: Tema.tx
            }
            Text {
                anchors { right: parent.right; rightMargin: 20 }
                y: 4
                visible: jan.todos.some(i => !i.fixo)
                text: "Limpar tudo"
                font { family: Tema.fonte; pixelSize: 13; weight: 500 }
                color: jan.azul
                opacity: limpa.pressed ? .6 : 1
                MouseArea { id: limpa; anchors.fill: parent; anchors.margins: -6; onClicked: { Copiados.limpar(); jan.recarregar(); campo.forceActiveFocus() } }
            }
        }

        Rectangle {
            id: caixa
            x: 12; y: cabecalho.y + cabecalho.height; width: parent.width - 24; height: 32; radius: 9
            color: Tema.seg
            Simbolo { x: 10; anchors.verticalCenter: parent.verticalCenter; nome: "busca"; tamanho: 15; cor: Tema.tx3 }
            TextInput { activeFocusOnTab: true
                id: campo
                x: 33; width: parent.width - 43; anchors.verticalCenter: parent.verticalCenter
                font { family: Tema.fonte; pixelSize: 14 }
                color: Tema.tx; selectionColor: jan.azul; clip: true
                focus: true
                onTextChanged: { jan.busca = text; jan.sel = 0 }
                Keys.onPressed: (ev) => {
                    if (ev.key === Qt.Key_Escape) { Qt.quit(); ev.accepted = true }
                    else if (ev.key === Qt.Key_Return || ev.key === Qt.Key_Enter) { ev.accepted = true }   // cola ao soltar a tecla
                    else if (ev.key === Qt.Key_Down) { jan.mover(1); ev.accepted = true }
                    else if (ev.key === Qt.Key_Up) { jan.mover(-1); ev.accepted = true }
                    else if (ev.key === Qt.Key_Delete && !campo.text.length && jan.lista.length) {
                        if (!ev.isAutoRepeat) { Copiados.apagar(jan.lista[jan.sel].id); jan.recarregar(); jan.tirados = volta.running ? jan.tirados + 1 : 1; volta.restart() }
                        ev.accepted = true
                    }
                    else if (ev.key === Qt.Key_Z && (ev.modifiers & Qt.ControlModifier) && volta.running) { jan.trazer(); ev.accepted = true }
                }
                Keys.onReleased: (ev) => {
                    if ((ev.key === Qt.Key_Return || ev.key === Qt.Key_Enter) && !ev.isAutoRepeat) { jan.colar(jan.sel); ev.accepted = true }
                }
                Text {
                    visible: !campo.text.length
                    anchors.verticalCenter: parent.verticalCenter
                    text: "Buscar no que foi copiado"
                    font { family: Tema.fonte; pixelSize: 14 }
                    color: Tema.tx3
                }
            }
        }

        ListView {
            id: itens
            y: caixa.y + caixa.height + 6
            width: parent.width
            height: jan.lista.length ? Math.min(jan.lista.length, 7) * 54 - 4 : vazio.height
            clip: true
            spacing: 4
            boundsBehavior: Flickable.StopAtBounds
            model: jan.lista
            delegate: Item {
                id: linha
                required property var modelData
                required property int index
                readonly property bool escolhido: jan.sel === index
                width: itens.width; height: 50
                Rectangle {
                    x: 8; width: parent.width - 16; height: parent.height; radius: 10
                    color: linha.escolhido ? jan.azul : "transparent"
                }
                // ícone: imagem em miniatura, ou o quadrado colorido do tipo
                Rectangle {
                    id: icone
                    x: 20; anchors.verticalCenter: parent.verticalCenter
                    width: 34; height: 34; radius: 8
                    color: modelData.tipo === "imagem" ? "transparent" : modelData.tipo === "link" ? jan.azul : modelData.tipo === "senha" ? "#636366" : "#8E8E93"
                    border { width: linha.escolhido && modelData.tipo === "link" ? 1 : 0; color: Qt.rgba(1, 1, 1, .5) }
                    Simbolo {
                        visible: modelData.tipo !== "imagem"
                        anchors.centerIn: parent; tamanho: 18; cor: "#FFFFFF"
                        nome: modelData.tipo === "link" ? "elo" : modelData.tipo === "senha" ? "trava" : "linhas"
                    }
                    // miniatura com os cantos de 8 px (máscara)
                    Image {
                        id: mini
                        visible: false
                        anchors.fill: parent
                        source: modelData.miniatura || ""
                        fillMode: Image.PreserveAspectCrop
                    }
                    Rectangle { id: mascara; anchors.fill: parent; radius: 8; visible: false; layer.enabled: true }
                    MultiEffect {
                        visible: modelData.tipo === "imagem"
                        anchors.fill: parent
                        source: mini
                        maskEnabled: true
                        maskSource: mascara
                    }
                }
                Column {
                    x: icone.x + icone.width + 12
                    width: parent.width - x - 20 - (estrela.visible ? 26 : 0)
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 2
                    Text {
                        width: parent.width
                        text: jan.titulo(modelData)
                        elide: Text.ElideRight; maximumLineCount: 1
                        font { family: Tema.fonte; pixelSize: 14; weight: 500 }
                        color: linha.escolhido ? "#FFFFFF" : Tema.tx
                    }
                    Text {
                        text: jan.quando(modelData)
                        font { family: Tema.fonte; pixelSize: 12 }
                        color: linha.escolhido ? Qt.rgba(1, 1, 1, .75) : Tema.tx3
                    }
                }
                MouseArea {
                    anchors.fill: parent
                    hoverEnabled: true
                    onEntered: jan.sel = linha.index
                    onClicked: jan.colar(linha.index)
                }
                // estrela: laranja nos fixados; vazia ao passar o mouse nos outros (senha não fixa)
                Item {
                    id: estrela
                    anchors { right: parent.right; rightMargin: 20; verticalCenter: parent.verticalCenter }
                    width: 22; height: 22
                    visible: modelData.tipo !== "senha" && (modelData.fixo || linha.escolhido)
                    Simbolo {
                        anchors.centerIn: parent; tamanho: 15
                        nome: modelData.fixo ? "estrela" : "estrela-vazia"
                        cor: linha.escolhido ? "#FFFFFF" : jan.laranja
                    }
                    MouseArea { anchors.fill: parent; anchors.margins: -4; onClicked: jan.fixar(linha.index) }
                }
            }
        }

        // nada copiado / nada achado
        Column {
            id: vazio
            visible: !jan.lista.length
            y: itens.y + 18
            width: parent.width
            height: 76
            spacing: 4
            Text {
                anchors.horizontalCenter: parent.horizontalCenter
                text: jan.busca.length ? "Nada com “" + jan.busca + "”" : "Nada copiado ainda"
                font { family: Tema.fonte; pixelSize: 14; weight: 600 }
                color: Tema.tx
            }
            Text {
                anchors.horizontalCenter: parent.horizontalCenter
                text: !Copiados.doca() ? "A lista fica na doca, e ela não está aberta"
                      : jan.busca.length ? "Tente outra palavra" : "O que você copiar (Ctrl+C) aparece aqui"
                font { family: Tema.fonte; pixelSize: 12 }
                color: Tema.tx3
            }
        }

        Item {
            id: rodape
            y: itens.y + itens.height + 6
            width: parent.width; height: 32
            Rectangle { width: parent.width; height: 1; color: Tema.linha6 }
            Row {
                visible: volta.running; x: 20; y: 11; spacing: 8
                Text { text: jan.tirados === 1 ? "Item tirado" : jan.tirados + " itens tirados"; font { family: Tema.fonte; pixelSize: 12 } color: Tema.tx62 }
                Text { text: "Desfazer"; font { family: Tema.fonte; pixelSize: 12; weight: 600 } color: jan.azul; MouseArea { anchors { fill: parent; margins: -8 } cursorShape: Qt.PointingHandCursor; onClicked: jan.trazer(); onDoubleClicked: {} } }
            }
            Text {
                visible: !volta.running
                x: 20; y: 11
                text: "Enter cola · ↑↓ escolhe · Esc fecha"
                font { family: Tema.fonte; pixelSize: 12 }
                color: Tema.tx3
            }
            Text {
                anchors { right: parent.right; rightMargin: 20 }
                y: 11
                text: "Clique na estrela para fixar"
                font { family: Tema.fonte; pixelSize: 12 }
                color: Tema.tx3
            }
        }
    }
}
