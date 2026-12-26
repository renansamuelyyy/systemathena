import QtQuick
import org.kde.taskmanager as TaskManager

// "O que o Discord pode ver?" (desenho "Compartilhar a tela"): uma janela, a tela inteira ou um pedaço dela. Quando o app quer
// também mexer no computador, a pergunta do controle vem antes, no mesmo lugar.
SobreTudo {
    id: j
    readonly property var p: Dialogo.pedido
    readonly property var q: Partilha.quem(p.app || "")
    readonly property bool podeJanela: ((p.tipos || 1) & 2) !== 0
    readonly property bool podeTela: ((p.tipos || 1) & 1) !== 0
    readonly property var guardada: Partilha.lembrada(p)
    readonly property var telas: Partilha.telas()
    readonly property var partes: (podeJanela ? ["Janelas"] : []).concat(podeTela ? ["Tela inteira", "Um pedaço"] : [])
    property bool controle: p.controle === true
    property bool nasTelas: p.fontes === true && !controle
    property string parte: p.controle && podeTela ? "Tela inteira" : partes[0]       // quem vai mexer no computador costuma precisar da tela toda
    property var marcadas: []                   // uuid das janelas ou nome das telas
    property bool lembrar: guardada.ligada === true
    property int vez: 0
    property var janelas: []
    readonly property bool escolheu: parte === "Um pedaço" ? recorte.valendo : marcadas.length > 0
    title: controle ? q.o + " quer mexer no seu computador" : "O que " + (q.para || "o app") + " pode ver?"
    nome: "athena-partilha"
    escuro: nasTelas ? .28 : .2
    larguraCartao: nasTelas ? 780 : 356
    alturaCartao: nasTelas ? 52 + tudo.implicitHeight : Math.max(272, perm.altura + 48)
    folga: nasTelas ? 26 : 24
    raio: nasTelas ? 26 : 24
    alto: nasTelas ? .42 : .36
    referencia: nasTelas ? 560 : 0
    onCancelar: Dialogo.responder({ ok: false })

    // ── as janelas abertas (a última usada primeiro; a do próprio app por último)
    TaskManager.TasksModel { id: modelo; groupMode: TaskManager.TasksModel.GroupDisabled; sortMode: TaskManager.TasksModel.SortLastActivated; filterByVirtualDesktop: false; filterByScreen: false; filterByActivity: false; filterHidden: false }
    Instantiator {
        id: rep
        model: modelo
        delegate: QtObject {
            required property var model
            readonly property bool janela: model.IsWindow === true && model.SkipTaskbar !== true
            readonly property string titulo: String(model.display || "")
            readonly property string uuid: String((model.WinIdList || [""])[0])
            readonly property string app: String(model.AppId || "").replace(/\.desktop$/, "")
            readonly property string nomeApp: String(model.AppName || "")
            readonly property rect geo: model.Geometry || Qt.rect(0, 0, 0, 0)
            onTituloChanged: juntaJa.restart()
        }
        onObjectAdded: juntaJa.restart()
        onObjectRemoved: juntaJa.restart()
    }
    Timer { id: juntaJa; interval: 60; onTriggered: j.juntar() }
    function juntar() {
        const l = [], n = {}
        for (let i = 0; i < rep.count; ++i) { const t = rep.objectAt(i); if (!t || !t.janela || !t.uuid) continue
            const a = Partilha.app(t.app); l.push({ uuid: t.uuid, app: t.app, nome: a.nome || t.nomeApp || t.titulo, icone: a.icone || "application-x-executable", titulo: t.titulo, x: t.geo.x, y: t.geo.y, w: t.geo.width, h: t.geo.height }); n[t.app] = (n[t.app] || 0) + 1 }
        // duas janelas do mesmo app: vale o título, sem o nome do app no fim
        for (const x of l) { x.rotulo = x.nome; if (n[x.app] > 1 && x.titulo) { const c = x.titulo.replace(/\s+[—–-]\s+[^—–-]+$/, "").trim(); x.rotulo = c || x.titulo } }
        const vistos = {}; for (const x of l) { const k = x.app + "\n" + x.rotulo; if (l.filter((y) => y.app === x.app && y.rotulo === x.rotulo).length > 1) { vistos[k] = (vistos[k] || 0) + 1; x.numero = vistos[k] } }
        for (const x of l) if (x.numero) x.rotulo = x.nome + " " + x.numero          // títulos iguais: "Terminal 1", "Terminal 2"
        l.sort((a, b) => (a.app === p.app) - (b.app === p.app))
        const velhas = janelas.map((x) => x.uuid).join(), novas = l.map((x) => x.uuid).join()
        janelas = l
        if (velhas === novas) return
        const some = marcadas.filter((m) => parte !== "Janelas" || l.some((x) => x.uuid === m)); if (some.length !== marcadas.length) marcadas = some
        if (visible) for (const x of l) if (!velhas.includes(x.uuid)) Partilha.fotografar("janela", x.uuid, 640)
    }
    // ── a escolha da outra vez: se ainda dá, nem pergunta
    function achar(f) {
        if (f.tipo === "tela") return telas.find((t) => t.nome === f.nome) || null
        if (f.tipo === "pedaco") { const t = telas.find((t) => t.nome === f.tela); return t && f.x >= t.x && f.y >= t.y && f.x + f.w <= t.x + t.w && f.y + f.h <= t.y + t.h ? t : null }
        const doApp = janelas.filter((x) => x.app === f.app)
        return janelas.find((x) => x.uuid === f.uuid) || doApp.find((x) => x.titulo === f.titulo) || (doApp.length === 1 ? doApp[0] : null)
    }
    function serve(f) { return f.tipo === "janela" ? podeJanela : podeTela }
    function retomar() {
        const l = guardada.fontes || []; if (!guardada.vale || (p.fontes && !l.length) || (l.length > 1 && !p.varios)) return false
        const r = []; for (const f of l) { const a = serve(f) ? achar(f) : null; if (!a) return false; r.push(f.tipo === "tela" ? comoTela(a) : f.tipo === "pedaco" ? f : comoJanela(a)) }
        entregar(r, guardada.ligada === true); return true
    }
    function comoTela(t) { return { tipo: "tela", nome: t.nome, rotulo: t.rotulo, x: t.x, y: t.y, w: t.w, h: t.h } }
    function comoJanela(x) { return { tipo: "janela", uuid: x.uuid, app: x.app, titulo: x.titulo, rotulo: x.rotulo, x: x.x, y: x.y, w: x.w, h: x.h } }
    function entregar(fontes, guarda) {
        const u = fontes.length === 1 ? fontes[0] : null, n = fontes.length
        const curto = !n ? "Controle" : u ? (u.tipo === "janela" ? u.rotulo : u.tipo === "tela" ? (telas.length > 1 ? u.rotulo : "Tela inteira") : "Pedaço da tela") : n + (fontes[0].tipo === "janela" ? " janelas" : " telas")
        const vendo = !n ? "" : u ? (u.tipo === "janela" ? "a janela " + u.rotulo : u.tipo === "tela" ? (telas.length > 1 ? "a tela " + u.rotulo : "a tela inteira") : "um pedaço da tela") : n + (fontes[0].tipo === "janela" ? " janelas" : " telas")
        const r = { ok: true, fontes: fontes, quem: { nome: q.nome, icone: q.icone, o: q.o, curto: curto, vendo: vendo } }
        const g = Partilha.guardar(p, fontes, guarda); if (Object.keys(g).length) r.guardar = g
        Dialogo.responder(r)
    }
    function compartilhar() {
        if (!pronta || !escolheu) return
        entregar(parte === "Janelas" ? janelas.filter((x) => marcadas.includes(x.uuid)).map(comoJanela) : parte === "Tela inteira" ? telas.filter((t) => marcadas.includes(t.nome)).map(comoTela) : [recorte.fonte()], lembrar)
    }
    function marcar(c) { if (p.varios) marcadas = marcadas.includes(c) ? marcadas.filter((x) => x !== c) : marcadas.concat([c]); else marcadas = [c] }
    function trocarParte(n) { if (n === parte) return; parte = n; marcadas = n === "Tela inteira" && telas.length === 1 ? [telas[0].nome] : [] }
    function abrirTelas() { nasTelas = true; controle = false; pronta = true; if (parte === "Tela inteira" && telas.length === 1) marcadas = [telas[0].nome]; Qt.callLater(() => grade.forceActiveFocus()) }

    // primeiro a lista das janelas chega; depois as fotos das telas (sem esta pergunta na frente); só então a pergunta aparece
    property int faltam: 0
    property bool andou: false
    Timer { id: largada; interval: 260; running: true; onTriggered: { j.juntar(); if (j.retomar()) return; if (j.p.fontes && j.podeTela) { j.faltam = j.telas.length; for (const t of j.telas) Partilha.fotografar("tela", t.nome, 1456); limite.start() } else j.abrir() } }
    Timer { id: limite; interval: 1200; onTriggered: j.abrir() }
    Connections { target: Partilha
        function onFotografada(quem, deu) { if (deu) j.vez++; if (!j.andou && j.telas.some((t) => t.nome === quem) && --j.faltam <= 0) j.abrir() } }
    function abrir() {
        if (andou) return
        andou = true; mostrar()
        if (p.fontes && podeJanela) for (const x of janelas) Partilha.fotografar("janela", x.uuid, 640)
        if (controle) perm.focar(); else abrirTelas()
    }
    // as prévias das janelas acompanham o que acontece nelas: uma por vez, sem pesar
    Timer { property int i: 0; interval: 1500; repeat: true; running: j.visible && j.nasTelas && j.parte === "Janelas" && j.janelas.length > 0; onTriggered: { i = (i + 1) % j.janelas.length; Partilha.fotografar("janela", j.janelas[i].uuid, 640) } }

    Permissao {
        id: perm
        visible: j.controle; anchors.fill: parent; pronta: j.pronta
        icone: j.q.icone; selo: "lat-mouse"; cor: "#8E8E93"
        titulo: j.q.o + " quer mexer no seu computador"
        texto: (j.q.ele === "ela" ? "Ela" : "Ele") + " vai poder usar o mouse e o teclado no seu lugar. Só permita se foi você que pediu"
        onNao: j.cancelar()
        onSim: if (j.p.fontes) j.abrirTelas(); else j.entregar([], false)
    }

    Column {
        id: tudo
        visible: j.nasTelas
        width: parent.width
        Item { width: parent.width; height: 52
            Image { id: fig; width: 52; height: 52; sourceSize: Qt.size(104, 104); source: "image://icone/" + j.q.icone }
            Column { anchors { left: fig.right; leftMargin: 15; right: segs.left; rightMargin: 14; verticalCenter: parent.verticalCenter } spacing: 5
                Text { width: parent.width; elide: Text.ElideRight; text: "O que " + (j.q.para || "o app") + " pode ver?"; font { family: Tema.fonte; pixelSize: 19; weight: 650 } color: Tema.tx }
                Texto { width: parent.width; elide: Text.ElideRight; tamanho: 13.5; cor: Tema.tx62
                    text: j.parte === "Tela inteira" ? "Tudo o que aparecer na tela vai junto, até os avisos" : j.p.controle ? "Quem estiver do outro lado vê só o que você escolher aqui" : j.q.chamada ? "Quem estiver na chamada vê só o que você escolher aqui" : (j.q.ele === "ela" ? "Ela" : "Ele") + " vê só o que você escolher aqui" } }
            Segmentos { id: segs; visible: j.partes.length > 1; anchors { right: parent.right; verticalCenter: parent.verticalCenter } opcoes: j.partes; atual: j.partes.indexOf(j.parte); onEscolhido: (i) => { j.trocarParte(j.partes[i]); grade.forceActiveFocus() } } }
        Item { width: 1; height: 22 }

        // janelas ou telas
        Flickable {
            id: grade
            readonly property bool dasTelas: j.parte === "Tela inteira"
            readonly property var lista: j.parte === "Um pedaço" ? [] : dasTelas ? j.telas : j.janelas
            readonly property int colunas: dasTelas ? Math.min(2, Math.max(1, j.telas.length)) : 3
            readonly property int vao: 13
            readonly property int larguraItem: dasTelas && colunas === 1 ? 540 : Math.floor((width - (colunas - 1) * vao) / colunas)
            readonly property real forma: dasTelas ? Math.max(.5, Math.min(.75, j.telas[0].h / j.telas[0].w)) : 832 / 1360
            readonly property int alturaFoto: Math.round((larguraItem - 20) * forma)
            readonly property int alturaItem: alturaFoto + 50
            readonly property int linhas: Math.ceil(lista.length / colunas)
            visible: j.parte !== "Um pedaço"
            width: parent.width; x: 0
            height: lista.length ? Math.min(linhas * (alturaItem + vao) - vao, Math.max(dasTelas ? 380 : alturaItem * 2 + vao, Math.min(alturaItem * 2.45, j.height - 230))) : 150
            contentHeight: linhas * (alturaItem + vao) - vao
            interactive: contentHeight > height + 1; boundsBehavior: Flickable.StopAtBounds
            clip: interactive
            activeFocusOnTab: true
            property int em: 0
            function andar(d) { if (!lista.length) return; const i = Math.max(0, Math.min(lista.length - 1, em + d)); em = i; if (!j.p.varios) j.marcadas = [chave(lista[i])]; const y = Math.floor(i / colunas) * (alturaItem + vao); if (y < contentY) contentY = y; else if (y + alturaItem > contentY + height) contentY = y + alturaItem - height; Dialogo.usouTeclado() }
            function chave(x) { return dasTelas ? x.nome : x.uuid }
            Keys.onPressed: (e) => {
                const k = e.key; e.accepted = true
                if (k === Qt.Key_Left) andar(-1); else if (k === Qt.Key_Right) andar(1); else if (k === Qt.Key_Up) andar(-colunas); else if (k === Qt.Key_Down) andar(colunas)
                else if (k === Qt.Key_Space && lista.length) j.marcar(chave(lista[em])); else if (k === Qt.Key_Return || k === Qt.Key_Enter) j.compartilhar(); else e.accepted = false
            }
            Accessible.role: Accessible.List; Accessible.name: dasTelas ? "Telas" : "Janelas abertas"
            Repeater {
                model: grade.lista.length
                delegate: Item {
                    id: it
                    required property int index
                    readonly property var m: grade.lista[index] || ({})
                    readonly property string chave: grade.dasTelas ? (m.nome || "") : (m.uuid || "")
                    readonly property bool on: j.marcadas.includes(chave)
                    x: (index % grade.colunas) * (grade.larguraItem + grade.vao) + (grade.colunas === 1 ? Math.round((grade.width - width) / 2) : 0); y: Math.floor(index / grade.colunas) * (grade.alturaItem + grade.vao)
                    width: grade.larguraItem; height: grade.alturaItem
                    Accessible.role: j.p.varios ? Accessible.CheckBox : Accessible.RadioButton; Accessible.name: rot.text; Accessible.checked: on
                    Rectangle { anchors { fill: parent; margins: it.on ? 0 : 0 } radius: 16; color: it.on ? Qt.rgba(52 / 255, 120 / 255, 246 / 255, Tema.escuro ? .22 : .1) : ma.containsMouse ? (Tema.escuro ? Qt.rgba(1, 1, 1, .1) : Qt.rgba(0, 0, 0, .06)) : (Tema.escuro ? Qt.rgba(1, 1, 1, .055) : Qt.rgba(0, 0, 0, .035))
                        border { width: it.on ? 2.5 : grade.activeFocus && Dialogo.teclado && grade.em === it.index ? 2 : 0; color: it.on ? Tema.destaque : Tema.tx3 } }
                    Rectangle { x: 10; y: 10; width: parent.width - 20; height: grade.alturaFoto; radius: 9; color: Tema.escuro ? Qt.rgba(1, 1, 1, .06) : Qt.rgba(28 / 255, 31 / 255, 38 / 255, .05)
                        // sem prévia (ou ainda chegando): o ícone do app no meio
                        Image { visible: previa.status !== Image.Ready || !previa.tem; anchors.centerIn: parent; width: 44; height: 44; sourceSize: Qt.size(88, 88); source: grade.dasTelas ? "" : "image://icone/" + (it.m.icone || "application-x-executable") }
                        Traco { visible: grade.dasTelas && !previa.tem; anchors.centerIn: parent; nome: "pc"; tamanho: 40; grossura: 1.2; cor: Tema.tx3 }
                        Image { id: previa; property bool tem: false; anchors.fill: parent; cache: false; asynchronous: false; sourceSize: Qt.size(width * Screen.devicePixelRatio, height * Screen.devicePixelRatio)
                            readonly property string base: "image://captura/" + Math.round(9 * Screen.devicePixelRatio) + "/" + encodeURIComponent(it.chave) + "?"
                            onBaseChanged: { tem = Partilha.temImagem(it.chave); source = tem ? base + j.vez : "" }
                            Component.onCompleted: { tem = Partilha.temImagem(it.chave); source = tem ? base + j.vez : "" }
                            Connections { target: Partilha; function onFotografada(quem, deu) { if (deu && quem === it.chave) { previa.tem = true; previa.source = previa.base + Date.now() } } } }
                        Rectangle { anchors.fill: parent; radius: 9; color: "transparent"; border { width: 1; color: Tema.escuro ? Qt.rgba(1, 1, 1, .08) : Qt.rgba(0, 0, 0, .08) } } }
                    Row { x: 10; y: grade.alturaFoto + 20; width: parent.width - 20; height: 20; spacing: 8
                        Image { id: icj; visible: !grade.dasTelas; width: 20; height: 20; sourceSize: Qt.size(40, 40); source: grade.dasTelas ? "" : "image://icone/" + (it.m.icone || "application-x-executable") }
                        Traco { id: ict; visible: grade.dasTelas; nome: "pc"; tamanho: 18; anchors.verticalCenter: parent.verticalCenter }
                        Text { id: rot; anchors.verticalCenter: parent.verticalCenter; width: Math.min(implicitWidth, parent.width - 28); elide: Text.ElideRight; textFormat: Text.PlainText; text: it.m.rotulo || ""; font { family: Tema.fonte; pixelSize: 13; weight: it.on ? 600 : 500 } color: Tema.tx }
                        Texto { visible: grade.dasTelas; anchors.verticalCenter: parent.verticalCenter; tamanho: 12.5; cor: Tema.tx62; text: grade.dasTelas ? Math.round(it.m.w * it.m.escala) + " × " + Math.round(it.m.h * it.m.escala) : "" } }
                    MouseArea { id: ma; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                        onClicked: { grade.em = it.index; grade.forceActiveFocus(); j.marcar(it.chave) }
                        onDoubleClicked: if (!j.p.varios) { j.marcadas = [it.chave]; j.compartilhar() } }
                }
            }
            Rolagem { parent: grade.parent; alvo: grade.visible && grade.interactive ? grade : null; anchors { right: parent.right; rightMargin: -14; top: grade.top; bottom: grade.bottom } }
            Column { visible: grade.lista.length === 0; anchors.centerIn: parent; spacing: 5
                Texto { anchors.horizontalCenter: parent.horizontalCenter; text: "Nenhuma janela aberta"; tamanho: 14; peso: 600 }
                Texto { anchors.horizontalCenter: parent.horizontalCenter; text: j.podeTela ? "Abra a que você quer mostrar ou escolha a tela inteira" : "Abra a que você quer mostrar e peça de novo"; tamanho: 13; cor: Tema.tx62 } }
        }
        Recorte { id: recorte; visible: j.parte === "Um pedaço"; width: parent.width; altura: Math.min(410, j.height - 230); telas: j.telas; vez: j.vez; onAceitar: j.compartilhar() }

        Item { width: 1; height: 18 }
        Item { width: parent.width; height: 36
            Row { id: lem; visible: !!j.p.app || j.p.guardar > 0; anchors.verticalCenter: parent.verticalCenter; spacing: 10
                Chave { ligada: j.lembrar; anchors.verticalCenter: parent.verticalCenter; activeFocusOnTab: true; Keys.onSpacePressed: j.lembrar = !j.lembrar; onAlternada: (l) => j.lembrar = l
                    Accessible.role: Accessible.CheckBox; Accessible.name: "Lembrar desta escolha"; Accessible.checked: ligada
                    Rectangle { visible: parent.activeFocus && Dialogo.teclado; anchors { fill: parent; margins: -3 } radius: 14; color: "transparent"; border { width: 2; color: Tema.destaque } } }
                Texto { anchors.verticalCenter: parent.verticalCenter; text: "Lembrar desta escolha" + (j.q.para ? " para " + j.q.para : ""); tamanho: 13.5; width: Math.min(implicitWidth, 380); elide: Text.ElideRight; MouseArea { anchors.fill: parent; onClicked: j.lembrar = !j.lembrar } } }
            Row { anchors.right: parent.right; spacing: 12
                Botao { height: 36; width: 144; texto: "Não compartilhar"; onClicado: if (j.pronta) j.cancelar() }
                Botao { height: 36; width: 126; texto: "Compartilhar"; tipo: "azul"; ligado: j.escolheu; onClicado: j.compartilhar() } } }
    }
}
