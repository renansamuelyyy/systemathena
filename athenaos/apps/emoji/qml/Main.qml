import QtQuick
import QtQuick.Window

// Emoji (Meta+.) — desenho "O que faltava", pranchas 9 (claro) e 10 (escuro): cartão de vidro de 380 px junto do
// ponteiro, já buscando (é só digitar em português), abas por grupo, "Usados há pouco", grade de 9 colunas de
// 38 px, e embaixo o emoji escolhido com o nome. Enter insere e fecha; clique insere e continua aberto.
Window {
    id: jan
    width: 380
    height: 452
    visible: true
    color: "transparent"
    title: "Emoji"
    flags: Qt.Tool | Qt.FramelessWindowHint | Qt.WindowStaysOnTopHint

    // claro/escuro e destaque do sistema (os outros apps ganham isso da Moldura; aqui a janela é só o cartão)
    Binding { target: Tema; property: "escuro"; value: Aparencia.escuro }
    Binding { target: Tema; property: "destaque"; value: Aparencia.destaque }
    Connections { target: Aparencia; function onMudou() { if (jan.visible) jan.preparar() } }
    readonly property color azul: Tema.destaque
    property string busca: ""
    property int sel: 0                 // índice em "lista" (a lista que está na tela)
    property var lista: []              // [[emoji, nome], …] na ordem da tela
    property var linhas: []             // linhas da ListView: {cab: "Carinhas"} ou {ini: n, fim: m}
    property var abaInicio: []          // primeira linha de cada aba
    property bool fechando: false

    function preparar() { Janela.preparar(jan, 18, Tema.escuro) }
    onVisibleChanged: if (visible) { Qt.callLater(preparar); campo.forceActiveFocus(); jan.requestActivate() }
    onActiveChanged: if (!active && visible && !fechando) sair.restart()
    Timer { id: sair; interval: 120; onTriggered: if (!jan.active && jan.visible) Qt.quit() }

    // ── a busca: sem acento, cada palavra digitada tem que começar uma palavra do nome (ou de um apelido)
    function simples(t) { return t.toLowerCase().normalize("NFD").replace(/[\u0300-\u036f]/g, "") }
    readonly property var apelidos: ({
        "rindo": "rir risonho rindo gargalhada", "kkk": "rir chorando de rir", "haha": "rir risonho",
        "amor": "coracao apaixonado beijo", "coracao": "coracao", "triste": "triste chorando choro", "choro": "chorando",
        "joinha": "polegar para cima", "legal": "polegar para cima", "ok": "ok", "obrigado": "maos unidas", "por favor": "maos unidas",
        "fogo": "fogo", "festa": "festa confete", "palmas": "palmas", "beijo": "beijo", "raiva": "raiva bravo zangado",
        "medo": "medo assustado gritando", "sono": "sono dormindo bocejando", "pensando": "pensativo pensando",
        "olhos": "olhos", "estrela": "estrela brilho", "brasil": "brasil", "bandeira": "bandeira", "sol": "sol",
        "chuva": "chuva guarda-chuva", "dinheiro": "dinheiro", "cachorro": "cachorro", "gato": "gato", "futebol": "futebol bola"
    })
    function casa(nome, palavras) {
        const n = " " + simples(nome)
        for (const p of palavras) {
            let ok = n.indexOf(" " + p) >= 0
            // apelidos: vale também enquanto ainda digita ("rin" já acha os de "rindo")
            if (!ok) for (const k in apelidos) {
                if (k.indexOf(p) !== 0) continue
                for (const e of apelidos[k].split(" ")) if (n.indexOf(" " + e) >= 0) { ok = true; break }
                if (ok) break
            }
            if (!ok) return false
        }
        return true
    }

    function montar() {
        const L = [], R = [], ab = []
        const porLinha = 9
        function secao(titulo, itens) {
            if (!itens.length) return
            R.push({ cab: titulo })
            for (let i = 0; i < itens.length; i += porLinha) R.push({ ini: L.length + i, fim: Math.min(L.length + i + porLinha, L.length + itens.length) })
            for (const e of itens) L.push(e)
        }
        const q = simples(busca.trim())
        if (q.length) {
            const palavras = q.split(/\s+/)
            const achados = []
            for (const g of Emojis.grupos) for (const e of g.lista) if (casa(e[1], palavras)) achados.push(e)
            secao(achados.length ? "Resultados" : "", achados)
        } else {
            const nomes = {}
            for (const g of Emojis.grupos) for (const e of g.lista) nomes[e[0]] = e[1]
            ab.push(Emojis.recentes.length ? 0 : -1)        // sem nada usado ainda, a aba do relógio fica apagada
            secao("Usados há pouco", Emojis.recentes.map(e => [e, nomes[e] || ""]))
            for (const g of Emojis.grupos) { ab.push(R.length); secao(g.grupo, g.lista) }
        }
        lista = L; linhas = R; abaInicio = ab; sel = 0
        grade.positionViewAtBeginning()
    }
    Component.onCompleted: montar()
    onBuscaChanged: montar()
    Connections { target: Emojis; function onRecentesMudou() { if (!jan.busca.length) jan.montar() } }

    function inserir(i, continuar) {
        if (i < 0 || i >= lista.length) return
        fechando = !continuar
        Emojis.inserir(lista[i][0], jan, continuar)
    }
    function mover(d) {
        if (!lista.length) return
        sel = Math.max(0, Math.min(lista.length - 1, sel + d))
        for (let r = 0; r < linhas.length; ++r) if (linhas[r].fim !== undefined && sel >= linhas[r].ini && sel < linhas[r].fim) { grade.positionViewAtIndex(r, ListView.Contain); break }
    }
    // ↑ e ↓ andam uma linha da grade (respeitando as linhas mais curtas no fim de cada grupo)
    function linhaDe(i) { for (let r = 0; r < linhas.length; ++r) if (linhas[r].fim !== undefined && i >= linhas[r].ini && i < linhas[r].fim) return r; return -1 }
    function vertical(d) {
        let r = linhaDe(sel); if (r < 0) return
        const col = sel - linhas[r].ini
        for (r += d; r >= 0 && r < linhas.length; r += d)
            if (linhas[r].fim !== undefined) { sel = Math.min(linhas[r].ini + col, linhas[r].fim - 1); grade.positionViewAtIndex(r, ListView.Contain); return }
    }
    readonly property int abaAtual: {
        let a = 0
        const topo = Math.max(0, grade.indexAt(10, grade.contentY + 4))
        for (let i = 0; i < abaInicio.length; ++i) if (abaInicio[i] >= 0 && abaInicio[i] <= topo) a = i
        return a
    }

    Rectangle {
        id: cartao
        anchors.fill: parent
        radius: 18
        color: Tema.escuro ? Qt.rgba(42/255, 44/255, 53/255, .95) : Qt.rgba(1, 1, 1, .95)
        border { width: 1; color: Tema.escuro ? Qt.rgba(1, 1, 1, .08) : Qt.rgba(0, 0, 0, .06) }

        // busca (já com o foco: a borda azul de 2 px)
        Rectangle {
            id: caixa
            x: 12; y: 12; width: parent.width - 24; height: 32; radius: 9
            color: Tema.seg
            border { width: 2; color: jan.azul }
            Simbolo { x: 10; anchors.verticalCenter: parent.verticalCenter; nome: "busca"; tamanho: 15; cor: Tema.tx3 }
            TextInput { activeFocusOnTab: true
                id: campo
                x: 33; width: parent.width - 43; anchors.verticalCenter: parent.verticalCenter
                font { family: Tema.fonte; pixelSize: 14 }
                color: Tema.tx; selectionColor: jan.azul; clip: true
                focus: true
                onTextChanged: jan.busca = text
                Keys.onPressed: (ev) => {
                    if (ev.key === Qt.Key_Escape) { Qt.quit(); ev.accepted = true }
                    else if (ev.key === Qt.Key_Return || ev.key === Qt.Key_Enter) { ev.accepted = true }   // insere ao soltar a tecla
                    else if (ev.key === Qt.Key_Right && (cursorPosition === text.length)) { jan.mover(1); ev.accepted = true }
                    else if (ev.key === Qt.Key_Left && (cursorPosition === 0)) { jan.mover(-1); ev.accepted = true }
                    else if (ev.key === Qt.Key_Down) { jan.vertical(1); ev.accepted = true }
                    else if (ev.key === Qt.Key_Up) { jan.vertical(-1); ev.accepted = true }
                }
                // Enter insere ao soltar: a tecla já subiu quando o app de trás recebe o Ctrl+V (nada de Enter a mais lá)
                Keys.onReleased: (ev) => {
                    if ((ev.key === Qt.Key_Return || ev.key === Qt.Key_Enter) && !ev.isAutoRepeat) { jan.inserir(jan.sel, false); ev.accepted = true }
                }
                Text {
                    visible: !campo.text.length
                    anchors.verticalCenter: parent.verticalCenter
                    text: "Buscar emoji (ex.: rindo, coração)"
                    font { family: Tema.fonte; pixelSize: 14 }
                    color: Tema.tx3
                }
            }
        }

        // abas por grupo (somem na busca)
        Row {
            id: abas
            x: 12; y: caixa.y + caixa.height + 8; spacing: 2
            height: 30
            opacity: jan.busca.length ? .35 : 1
            Repeater {
                model: ["🕘", "😀", "👋", "🐶", "🍕", "✈️", "⚽", "💡", "❤️", "🏳️"]
                Rectangle {
                    readonly property bool vazia: !jan.busca.length && index < jan.abaInicio.length && jan.abaInicio[index] < 0
                    opacity: vazia ? .35 : 1
                    width: 32; height: 30; radius: 8
                    color: !jan.busca.length && jan.abaAtual === index ? Tema.selecao : (ma.containsMouse ? Tema.passar : "transparent")
                    Text { anchors.centerIn: parent; text: modelData; font { family: "Noto Color Emoji"; pixelSize: 17 } }
                    MouseArea {
                        id: ma; anchors.fill: parent; hoverEnabled: true
                        onClicked: {
                            if (jan.busca.length) campo.text = ""
                            if (index < jan.abaInicio.length && jan.abaInicio[index] >= 0) { grade.positionViewAtIndex(jan.abaInicio[index], ListView.Beginning); jan.sel = jan.linhas[jan.abaInicio[index] + 1] ? jan.linhas[jan.abaInicio[index] + 1].ini : 0 }
                            campo.forceActiveFocus()
                        }
                    }
                }
            }
        }

        ListView {
            id: grade
            x: 0; y: abas.y + abas.height + 4
            width: parent.width; height: rodape.y - y - 4
            clip: true
            model: jan.linhas.length
            boundsBehavior: Flickable.StopAtBounds
            cacheBuffer: 400
            delegate: Item {
                required property int index
                readonly property var linha: jan.linhas[index]
                width: grade.width
                height: linha.cab !== undefined ? 26 : 40
                Text {
                    visible: linha.cab !== undefined
                    x: 20; y: 9
                    text: linha.cab || ""
                    font { family: Tema.fonte; pixelSize: 12; weight: 600 }
                    color: Tema.tx3
                }
                Row {
                    visible: linha.fim !== undefined
                    x: 14; spacing: 2
                    Repeater {
                        model: linha.fim !== undefined ? linha.fim - linha.ini : 0
                        Rectangle {
                            required property int index
                            readonly property int i: linha.ini + index
                            width: 38; height: 38; radius: 9
                            color: jan.sel === i ? Tema.selecao : (m.containsMouse ? Tema.passar : "transparent")
                            Text {
                                anchors.centerIn: parent
                                text: jan.lista[parent.i] ? jan.lista[parent.i][0] : ""
                                font { family: "Noto Color Emoji"; pixelSize: 24 }
                            }
                            MouseArea {
                                id: m; anchors.fill: parent; hoverEnabled: true
                                onEntered: jan.sel = parent.i
                                onClicked: jan.inserir(parent.i, true)
                            }
                        }
                    }
                }
            }
        }

        // nada achado
        Column {
            visible: jan.busca.length > 0 && jan.lista.length === 0
            anchors.centerIn: grade
            spacing: 4
            Text { anchors.horizontalCenter: parent.horizontalCenter; text: "Nenhum emoji para “" + jan.busca + "”"; font { family: Tema.fonte; pixelSize: 14; weight: 600 } color: Tema.tx }
            Text { anchors.horizontalCenter: parent.horizontalCenter; text: "Tente outra palavra, como rir, coração ou gato"; font { family: Tema.fonte; pixelSize: 12 } color: Tema.tx3 }
        }

        // rodapé: o escolhido e o nome
        Item {
            id: rodape
            x: 0; y: parent.height - 44; width: parent.width; height: 44
            Rectangle { width: parent.width; height: 1; color: Tema.linha6 }
            Row {
                x: 20; anchors.verticalCenter: parent.verticalCenter; anchors.verticalCenterOffset: 2; spacing: 8
                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    text: jan.lista[jan.sel] ? jan.lista[jan.sel][0] : ""
                    font { family: "Noto Color Emoji"; pixelSize: 22 }
                }
                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    width: 230; elide: Text.ElideRight
                    text: jan.lista[jan.sel] ? jan.lista[jan.sel][1] : ""
                    font { family: Tema.fonte; pixelSize: 13; weight: 500 }
                    color: Tema.tx
                }
            }
            Text {
                anchors { right: parent.right; rightMargin: 20; verticalCenter: parent.verticalCenter; verticalCenterOffset: 2 }
                text: "Enter insere"
                font { family: Tema.fonte; pixelSize: 12 }
                color: Tema.tx3
            }
        }
    }
}
