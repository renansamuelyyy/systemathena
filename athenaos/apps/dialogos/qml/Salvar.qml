import QtQuick
import QtQuick.Window

// 5. Salvar: nome, onde, formato e etiquetas; "Escolher outra pasta" abre a janela grande
Caixa {
    id: j
    raio: 22; folga: 0; vidro: false
    width: 540; altura: Math.max(col.implicitHeight + 44, aviso.visible ? aviso.altura + 40 : 0)
    minimumWidth: width; maximumWidth: width
    title: Dialogo.pedido.titulo || "Salvar"
    readonly property var p: Dialogo.pedido
    readonly property var filtros: p.filtros || []
    property int filtro: p.filtroAtual || 0
    readonly property var fins: filtros.length ? Escolher.terminacoes(filtros[filtro]) : []
    property string pasta: ""
    property var marcadas: []
    property var respostas: ({})
    property string erro: ""
    porDentro: menu
    onCancelar: aviso.visible ? aviso.fechar() : Dialogo.responder({ ok: false })

    // o nome aparece sem a terminação quando o formato já diz qual é
    function partir(n) { const i = n.lastIndexOf("."); return i > 0 && n.length - i <= 6 ? [n.substring(0, i), n.substring(i + 1).toLowerCase()] : [n, ""] }
    function nomeInteiro() {
        const t = nome.text.trim().replace(/\//g, "-")
        if (!t || !filtros.length || !fins.length) return t
        for (const f of fins) if (t.toLowerCase().endsWith("." + f)) return t
        return t + "." + (fins.indexOf(finalDado) >= 0 ? finalDado : fins[0])
    }
    property string finalDado: ""
    function salvar(certeza) {
        const n = nomeInteiro()
        if (!n) { nome.forceActiveFocus(); return }
        if (n === "." || n === "..") { erro = "Escolha outro nome"; return }
        if (!Escolher.podeGravar(pasta)) { erro = "Não dá para salvar em " + Escolher.nomeDaPasta(pasta) + ". Escolha outra pasta"; return }
        const c = (pasta === "/" ? "" : pasta) + "/" + n
        if (Escolher.ehPasta(c)) { erro = "Já existe uma pasta com esse nome"; return }
        if (!certeza && Escolher.existe(c)) { aviso.mostrar(c); return }
        const es = {}; for (const e of (p.escolhas || [])) es[e.id] = respostas[e.id] !== undefined ? respostas[e.id] : (e.inicial || (e.opcoes.length ? e.opcoes[0].id : "false"))
        if (pasta !== p.pasta) Dialogo.lembrar("Salvar", "pasta " + tipo, pasta)
        Dialogo.responder({ ok: true, arquivos: [c], filtro: filtro, escolhas: es, etiquetas: marcadas })
    }
    readonly property string tipo: Escolher.oQue(filtros.length ? [filtros[filtro]] : [{ padroes: ["*." + (partir(p.nome || "")[1] || "bin")] }], false, false).tipo
    Component.onCompleted: {
        // (a pasta pessoal como sugestão quase sempre é só "de onde o app abriu": vale a última usada ou Documentos)
        pasta = Escolher.inicial(p.pasta && p.pasta !== Escolher.casa() ? p.pasta : Dialogo.lembrado("Salvar", "pasta " + tipo, ""), tipo)
        const n = p.nome || "", pt = partir(n)
        if (filtros.length && pt[1]) for (let i = 0; i < filtros.length; ++i) { const k = (filtro + i) % filtros.length; if (Escolher.terminacoes(filtros[k]).indexOf(pt[1]) >= 0) { filtro = k; break } }
        finalDado = pt[1]
        const some = filtros.length && fins.indexOf(pt[1]) >= 0
        nome.text = some ? pt[0] : n
        nome.forceActiveFocus()
        nome.select(0, some ? nome.text.length : pt[0].length)
    }

    component Rotulado: Item {
        property string rotulo
        default property alias dentro: cx.data
        width: col.width; height: 36
        Texto { width: 78; anchors.verticalCenter: parent.verticalCenter; horizontalAlignment: Text.AlignRight; text: parent.rotulo; tamanho: 13.5; peso: 500; cor: Tema.tx62 }
        Item { id: cx; x: 92; width: parent.width - 92; height: parent.height }
    }
    Column {
        id: col
        Keys.onReturnPressed: j.salvar(false)       // Enter salva com o foco em qualquer campo
        Keys.onEnterPressed: j.salvar(false)
        anchors { left: parent.left; right: parent.right; top: parent.top; leftMargin: 26; rightMargin: 26; topMargin: 24 }
        spacing: 14
        Rotulado {
            rotulo: "Nome"
            Rectangle {
                anchors.fill: parent; radius: 10; color: Tema.escuro ? "#15171D" : "#FFFFFF"
                border { width: nome.activeFocus ? 2 : 1; color: nome.activeFocus ? Tema.destaque : (Tema.escuro ? Qt.rgba(1, 1, 1, .2) : Qt.rgba(0, 0, 0, .18)) }
                TextInput {
                    id: nome
                    anchors { left: parent.left; right: parent.right; margins: 12; verticalCenter: parent.verticalCenter }
                    clip: true; activeFocusOnTab: true
                    font { family: Tema.fonte; pixelSize: 15; weight: 500 } color: Tema.tx; selectionColor: Tema.destaque; selectedTextColor: "#FFFFFF"
                    onTextEdited: j.erro = ""
                    onAccepted: j.salvar(false)
                }
            }
        }
        Rotulado {
            rotulo: "Onde"
            Escolha {
                id: onde
                anchors.fill: parent; height: 36
                icone: Escolher.iconeDaPasta(j.pasta); texto: Escolher.nomeDaPasta(j.pasta)
                onClicado: {
                    const cs = [], ops = []
                    const por = (c) => { if (c && cs.indexOf(c) < 0 && Escolher.ehPasta(c)) { cs.push(c); ops.push({ nome: Escolher.nomeDaPasta(c), icone: Escolher.iconeDaPasta(c) }) } }
                    por(j.pasta)
                    for (const l of Escolher.lugares) if (l.nome !== "Recentes") por(Escolher.caminho(l.url))
                    por(Escolher.casa())
                    for (const a of Escolher.aparelhos) if (a.url.toString() !== "") { const c = Escolher.caminho(a.url); if (cs.indexOf(c) < 0) { cs.push(c); ops.push({ nome: a.nome, traco: a.icone }) } }
                    ops.push({ linha: true }); ops.push({ nome: "Outra pasta…", icone: "folder-open" })
                    menu.abrir(onde, ops, 0, (i) => { if (i < cs.length) { j.pasta = cs[i]; j.erro = "" } else grande.active = true })
                }
            }
        }
        Rotulado {
            visible: j.filtros.length > 1 || j.fins.length > 0
            rotulo: "Formato"
            Escolha { id: formato; anchors.fill: parent; height: 36; texto: j.nomeDoFormato(j.filtro); onClicado: if (j.filtros.length > 1) menu.abrir(formato, j.filtros.map((f, i) => ({ nome: j.nomeDoFormato(i) })), j.filtro, (i) => { j.filtro = i }) }
        }
        Rotulado {
            rotulo: "Etiquetas"; height: 30
            Row {
                spacing: 10; anchors.verticalCenter: parent.verticalCenter
                Repeater {
                    model: Escolher.cores()
                    delegate: Item {
                        id: bola
                        required property var modelData
                        required property int index
                        readonly property string et: Escolher.etiquetas()[index]
                        readonly property bool sim: j.marcadas.indexOf(et) >= 0
                        width: 20; height: 20
                        activeFocusOnTab: true
                        Rectangle { visible: bola.sim || bola.activeFocus; anchors { fill: parent; margins: -4 } radius: 14; color: "transparent"; border { width: 2; color: bola.modelData } }
                        Rectangle { anchors.fill: parent; radius: 10; color: bola.modelData; scale: mb.containsMouse ? 1.08 : 1; Behavior on scale { NumberAnimation { duration: 90 } } }
                        function trocar() { j.marcadas = sim ? j.marcadas.filter((x) => x !== et) : j.marcadas.concat([et]) }
                        MouseArea { id: mb; anchors { fill: parent; margins: -4 } hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: bola.trocar() }
                        Keys.onSpacePressed: trocar()
                        Accessible.role: Accessible.CheckBox; Accessible.name: "Etiqueta " + et; Accessible.checked: sim
                    }
                }
            }
            Texto { anchors { right: parent.right; verticalCenter: parent.verticalCenter } text: j.marcadas.join(", "); width: Math.min(implicitWidth, 170); elide: Text.ElideRight; tamanho: 12.5; cor: Tema.tx62 }
        }
        Repeater {   // opções extras do próprio app
            model: j.p.escolhas || []
            delegate: Item {
                required property var modelData
                readonly property string agora: j.respostas[modelData.id] !== undefined ? j.respostas[modelData.id] : modelData.inicial
                width: col.width; height: modelData.opcoes.length ? 36 : 22
                Marca { visible: !modelData.opcoes.length; x: 92; texto: modelData.rotulo; marcada: agora === "true"; onClicado: { const r = Object.assign({}, j.respostas); r[modelData.id] = agora === "true" ? "false" : "true"; j.respostas = r } }
                Texto { visible: modelData.opcoes.length > 0; width: 78; elide: Text.ElideRight; anchors.verticalCenter: parent.verticalCenter; horizontalAlignment: Text.AlignRight; text: modelData.rotulo; tamanho: 13.5; peso: 500; cor: Tema.tx62 }
                Escolha { id: ex; visible: modelData.opcoes.length > 0; x: 92; width: parent.width - 92; height: 36; texto: { const o = modelData.opcoes.find((x) => x.id === agora) || modelData.opcoes[0]; return o ? o.rotulo : "" } onClicado: menu.abrir(ex, modelData.opcoes.map((o) => ({ nome: o.rotulo })), modelData.opcoes.findIndex((o) => o.id === agora), (i) => { const r = Object.assign({}, j.respostas); r[modelData.id] = modelData.opcoes[i].id; j.respostas = r }) }
            }
        }
        Texto { visible: j.erro !== ""; x: 92; width: parent.width - 92; wrapMode: Text.Wrap; text: j.erro; tamanho: 12.5; cor: Tema.escuro ? "#FF8A80" : "#B42318" }
        Item {
            width: parent.width; height: 42
            Texto { y: 8; height: 34; topPadding: 8; text: "Escolher outra pasta"; tamanho: 13.5; peso: 500; cor: Tema.escuro ? "#7FB0FF" : "#1F5FD6"; opacity: mo.pressed ? .6 : 1; MouseArea { id: mo; anchors { fill: parent; margins: -4 } cursorShape: Qt.PointingHandCursor; onClicked: grande.active = true } }
            Row { anchors.right: parent.right; y: 8; spacing: 8; Botao { texto: "Cancelar"; onClicado: Dialogo.responder({ ok: false }) } Botao { texto: Escolher.rotulo(j.p.aceitar || "", "Salvar"); tipo: "azul"; ligado: nome.text.trim() !== ""; onClicado: j.salvar(false) } }
        }
    }
    function nomeDoFormato(i) { const f = filtros[i]; if (!f) return ""; const t = Escolher.terminacoes(f); return /[*.(]/.test(f.nome) || !t.length ? f.nome : f.nome + " (." + t[0] + ")" }
    Menu { id: menu }

    // já existe um arquivo com esse nome
    Rectangle {
        id: aviso
        property string caminho
        readonly property int altura: ca.implicitHeight + 44
        function mostrar(c) { caminho = c; visible = true; bt.botaoUm.forceActiveFocus() }
        function fechar() { visible = false; nome.forceActiveFocus() }
        anchors.fill: parent; radius: 22; visible: false; z: 50
        color: Tema.escuro ? Qt.rgba(0, 0, 0, .45) : Qt.rgba(20 / 255, 22 / 255, 32 / 255, .2)
        MouseArea { anchors.fill: parent; acceptedButtons: Qt.AllButtons; hoverEnabled: true }
        Rectangle {
            anchors.centerIn: parent; width: 440; height: aviso.altura; radius: 20
            color: Tema.escuro ? "#2A2C36" : "#FFFFFF"; border { width: 1; color: Tema.escuro ? Qt.rgba(1, 1, 1, .1) : Qt.rgba(0, 0, 0, .08) }
            Column {
                id: ca
                anchors { left: parent.left; right: parent.right; top: parent.top; margins: 22 }
                Cab { width: parent.width; titulo: "Já existe “" + aviso.caminho.split("/").pop() + "” em " + Escolher.nomeDaPasta(j.pasta); texto: aviso.visible ? "Trocar apaga o que está lá (" + (Escolher.sobre(aviso.caminho).texto || "") + ")" : "" }
                Item { width: 1; height: 20 }
                Dois { id: bt; width: parent.width; um: "Trocar"; dois: "Guardar os dois"; onPrimeiro: j.salvar(true); onSegundo: { const n = Escolher.nomeLivre(aviso.caminho); const pt = j.partir(n); nome.text = j.fins.indexOf(pt[1]) >= 0 ? pt[0] : n; if (j.fins.indexOf(pt[1]) >= 0) j.finalDado = pt[1]; j.salvar(true) } }
            }
        }
    }

    Loader {
        id: grande
        active: false
        sourceComponent: Caixa {
            id: g
            raio: 22; folga: 0; vidro: false; presa: j
            width: Math.min(960, Screen.width - 80); height: Math.min(600, Screen.height - 172); minimumWidth: 700; minimumHeight: 420
            title: "Escolher a pasta"
            onCancelar: grande.active = false
            escPreso: sg.janelinha
            porDentro: sg.menuAberto
            Seletor { id: sg; anchors.fill: parent; soPasta: true; aceitar: "Usar esta pasta"; frase: "Vai ficar em " + (sg.pasta.selecionados === 1 ? sg.pasta.item(sg.pasta.atual).nome : sg.titulo); onCancelado: grande.active = false; onPronto: (c) => { j.pasta = c[0]; j.erro = ""; grande.active = false; j.requestActivate() } }
            Component.onCompleted: sg.comecar(j.pasta, "")
        }
    }
}
