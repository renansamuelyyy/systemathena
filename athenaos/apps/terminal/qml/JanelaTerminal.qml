import QtQuick
import QtQuick.Window
import Qt.labs.platform as Plataforma

// 14. Terminal (desenho): sempre escuro, abas no alto e, embaixo, há quanto tempo o comando está rodando
Moldura {
    id: jan
    property var primeiro: [""]
    signal foi()
    signal outra(string pasta)
    sempreEscuro: true
    title: (tela ? tela.titulo : "Terminal") + " — Terminal"
    width: Math.min(1100, (Screen.width || 4000) - 80); height: Math.min(730, (Screen.height || 4000) - 172)
    minimumWidth: 420; minimumHeight: 240
    comLateral: false; alturaCabecalho: 0; alturaBotoes: 52; corConteudo: Terminal.vidro ? Qt.rgba(20 / 255, 22 / 255, 32 / 255, .93) : "#141620"
    readonly property var folha: rep.count > atual ? rep.itemAt(atual) : null
    readonly property var tela: folha ? folha.tela : null
    property int atual: 0
    property int conta: 0
    ListModel { id: modelo }
    function nova(p) { modelo.append({ pedido: JSON.stringify(p || [tela ? tela.pasta : ""]), num: ++conta }); atual = modelo.count - 1 }
    Component.onCompleted: nova(primeiro)
    onAtualChanged: Qt.callLater(() => { if (folha) { folha.focar(); folha.chamou = false } abas.positionViewAtIndex(atual, ListView.Contain) })
    function tirar(i) { if (i < 0) return; const f = atual; modelo.remove(i); if (!modelo.count) { podeFechar = true; jan.close(); return } atual = Math.max(0, Math.min(modelo.count - 1, f > i ? f - 1 : f)); Qt.callLater(() => { if (folha) folha.focar() }) }
    function onde(n) { for (let i = 0; i < modelo.count; ++i) if (modelo.get(i).num === n) return i; return -1 }
    function fecharAba(i) { const o = rep.itemAt(i).ocupadas(); if (o.length) perguntar.abrir(o, () => tirar(i)); else tirar(i) }
    property bool podeFechar: false
    onClosing: (e) => { if (!podeFechar) { let o = []; for (let i = 0; i < rep.count; ++i) o = o.concat(rep.itemAt(i).ocupadas()); if (o.length) { e.accepted = false; perguntar.abrir(o, () => { podeFechar = true; jan.close() }); return } } jan.foi() }
    function mover(de, para) { modelo.move(de, para, 1); atual = para }

    Plataforma.MenuBar {
        Plataforma.Menu { title: "Terminal"
            Plataforma.MenuItem { text: "Nova janela"; shortcut: "Ctrl+Shift+N"; onTriggered: jan.outra(jan.tela ? jan.tela.pasta : "") }
            Plataforma.MenuItem { text: "Nova aba"; shortcut: "Ctrl+Shift+T"; onTriggered: jan.nova() }
            Plataforma.MenuItem { text: "Dividir a tela"; shortcut: "Ctrl+Shift+D"; onTriggered: jan.folha.dividir() }
            Plataforma.MenuSeparator {}
            Plataforma.MenuItem { text: "Limpar"; shortcut: "Ctrl+Shift+K"; onTriggered: jan.tela.limpar() }
            Plataforma.MenuItem { text: "Fechar a aba"; shortcut: "Ctrl+Shift+W"; onTriggered: jan.fecharAba(jan.atual) }
        }
        Plataforma.Menu { title: "Editar"
            Plataforma.MenuItem { text: "Copiar"; shortcut: "Ctrl+Shift+C"; enabled: !!jan.tela && jan.tela.temSelecao; onTriggered: jan.tela.copiar() }
            Plataforma.MenuItem { text: "Colar"; shortcut: "Ctrl+Shift+V"; onTriggered: jan.tela.colar() }
            Plataforma.MenuItem { text: "Selecionar tudo"; shortcut: "Ctrl+Shift+A"; onTriggered: jan.tela.escolherTudo() }
            Plataforma.MenuItem { text: "Procurar…"; shortcut: "Ctrl+Shift+F"; onTriggered: procurar.abrir() }
        }
        Plataforma.Menu { title: "Ver"
            Plataforma.MenuItem { text: "Letra maior"; shortcut: "Ctrl++"; onTriggered: Terminal.tamanho += 1 }
            Plataforma.MenuItem { text: "Letra menor"; shortcut: "Ctrl+-"; onTriggered: Terminal.tamanho -= 1 }
            Plataforma.MenuItem { text: "Tamanho normal"; shortcut: "Ctrl+0"; onTriggered: Terminal.tamanho = 15 }
            Plataforma.MenuSeparator {}
            Plataforma.MenuItem { text: "Fundo transparente"; checkable: true; checked: Terminal.vidro; onTriggered: Terminal.vidro = !Terminal.vidro }
        }
        Plataforma.Menu { title: "Janela"
            Plataforma.MenuItem { text: "Minimizar"; onTriggered: jan.showMinimized() }
            Plataforma.MenuItem { text: jan.maximizada ? "Restaurar" : "Ampliar"; onTriggered: jan.maximizada ? jan.showNormal() : jan.showMaximized() }
            Plataforma.MenuItem { text: "Fechar"; shortcut: "Ctrl+Shift+Q"; onTriggered: jan.close() }
        }
    }
    Shortcut { sequences: ["Ctrl+PgDown", "Ctrl+Tab"]; onActivated: jan.atual = (jan.atual + 1) % modelo.count }
    Shortcut { sequences: ["Ctrl+PgUp", "Ctrl+Shift+Tab"]; onActivated: jan.atual = (jan.atual + modelo.count - 1) % modelo.count }
    Shortcut { sequence: "Ctrl+="; onActivated: Terminal.tamanho += 1 }

    // ─── alto
    Item {
        id: alto
        width: parent.width; height: 52; z: 3
        Arrasta { janela: jan; anchors.fill: parent }
        ListView {
            id: abas
            x: 12; y: 9; height: 34; width: Math.min(contentWidth, parent.width - 12 - 36 - 190); orientation: ListView.Horizontal; spacing: 4; clip: contentWidth > width; interactive: false; model: modelo
            move: Transition { NumberAnimation { property: "x"; duration: Tema.duracao; easing.type: Easing.OutCubic } }
            moveDisplaced: Transition { NumberAnimation { property: "x"; duration: Tema.duracao; easing.type: Easing.OutCubic } }
            delegate: AbaTerminal { required property int index; required property int num; readonly property var fo: { void rep.count; return rep.itemAt(index) } nome: fo && fo.tela ? fo.tela.titulo : "Terminal"; atual: index === jan.atual; ocupada: !!fo && fo.chamou; lugar: index; limite: Math.max(96, Math.min(230, (alto.width - 240) / Math.max(1, modelo.count) - 4)); onEscolheu: jan.atual = index; onFechar: jan.fecharAba(index); onMudar: (p) => jan.mover(index, p)
                onMenu: { const i = index; Tema.pedirMenu(this, ["Nova aba", "Dividir a tela", "-", "Fechar"], -1, (k) => { if (k === 0) jan.nova(); else if (k === 1) { jan.atual = i; jan.folha.dividir() } else jan.fecharAba(i) }) } }
        }
        BotaoTraco { x: abas.x + abas.width + 4; y: 11; traco: "mais"; tamanho: 15; cor: Qt.rgba(1, 1, 1, .8); dica: "Nova aba"; onClicado: jan.nova() }
        Row { anchors { right: parent.right; rightMargin: 89 } y: 11; spacing: 4
            BotaoTraco { traco: "busca"; cor: Qt.rgba(1, 1, 1, .85); dica: "Procurar"; ligado: procurar.aberta; onClicado: procurar.aberta ? procurar.fechar() : procurar.abrir() }
            BotaoTraco { traco: "lado"; cor: Qt.rgba(1, 1, 1, .85); dica: "Dividir a tela"; ativo: !!jan.folha && jan.folha.paineis.count < 3; onClicado: jan.folha.dividir() } }
    }

    // ─── as abas
    Item {
        id: meio
        anchors { left: parent.left; right: parent.right; top: alto.bottom; bottom: parent.bottom; bottomMargin: pe.visible ? 66 + 6 : 6 }
        Repeater { id: rep; model: modelo
            delegate: Folhas { required property string pedido; required property int num; required property int index; anchors.fill: parent; visible: index === jan.atual; enabled: visible; primeiro: JSON.parse(pedido); onVazia: Qt.callLater(() => jan.tirar(jan.onde(num))); onZoom: (n) => Terminal.tamanho += n; onMenu: (t, x, y) => jan.menuTela(t, x, y)
                onFeito: (n, s, c) => { const t = s >= 60 ? Math.floor(s / 60) + " min" + (s % 60 ? " " + s % 60 + " s" : "") : s + (s === 1 ? " segundo" : " segundos"); if (index === jan.atual) { pronto.texto = (c === 130 || c === 137 ? n + " foi parado depois de " : c > 0 ? n + " parou com erro depois de " : n + " terminou em ") + t; pronto.restart() } if (!jan.active && s >= 8 && c !== 130) Terminal.avisar(c > 0 ? n + " parou com erro" : n + " terminou", "Levou " + t) } } }
    }
    function menuTela(t, x, y) {
        const p = t.mapToItem(meio, x, y), op = [], fz = [], por = (n, f) => { op.push(n); fz.push(f) }; if (t.temSelecao) { por("Copiar", () => { t.copiar(); t.largar() }); por("Procurar no terminal", () => procurar.abrir(t.escolhido().split("\n")[0].slice(0, 80))) }
        por("Colar", () => t.colar()); por("Selecionar tudo", () => t.escolherTudo()); por("-", null); por("Dividir a tela", () => jan.folha.dividir()); por("Nova aba", () => jan.nova()); por("Limpar", () => t.limpar())
        ponto.x = p.x; ponto.y = p.y; Tema.pedirMenu(ponto, op, -1, (i) => { fz[i](); if (!procurar.aberta) t.forceActiveFocus() })
    }
    Item { id: ponto; parent: meio; width: 1; height: 1 }

    // ─── comando demorado
    Timer { id: pronto; property string texto; interval: 5000 }
    Rectangle {
        id: pe
        readonly property bool roda: !!jan.tela && jan.tela.demorado
        visible: roda || pronto.running; x: 20; width: parent.width - 40; height: 46; anchors { bottom: parent.bottom; bottomMargin: 20 } radius: 15; color: Qt.rgba(1, 1, 1, .07)
        Texto { x: 16; anchors.verticalCenter: parent.verticalCenter; width: parent.width - 150; elide: Text.ElideRight; tamanho: 13; cor: Qt.rgba(1, 1, 1, .8); text: { if (!pe.roda) return pronto.texto; const s = jan.tela.ha; return jan.tela.rodando + " rodando há " + (s < 60 ? s + (s === 1 ? " segundo" : " segundos") : s < 3600 ? Math.floor(s / 60) + " min " + (s % 60) + " s" : Math.floor(s / 3600) + " h " + Math.floor(s % 3600 / 60) + " min") } }
        Rectangle { visible: pe.roda; anchors { right: parent.right; rightMargin: 16; verticalCenter: parent.verticalCenter } width: tp.implicitWidth + 32; height: 30; radius: 10; color: Qt.rgba(1, 1, 1, mp.pressed ? .28 : mp.containsMouse ? .22 : .16); property bool forca: false; property string de; Texto { id: tp; anchors.centerIn: parent; text: parent.forca ? "Parar à força" : "Parar"; tamanho: 13; peso: 600; cor: "#FFFFFF" }
            MouseArea { id: mp; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: { jan.tela.parar(parent.forca); parent.de = jan.tela.rodando; teimoso.restart(); jan.tela.forceActiveFocus() } }
            Timer { id: teimoso; interval: 3000; onTriggered: parent.forca = pe.roda && jan.tela.rodando === parent.de }
            onVisibleChanged: if (!visible) forca = false }
    }

    // ─── procurar
    Rectangle {
        id: procurar
        property bool aberta: false
        function abrir(t) { aberta = true; if (t) cp.text = t; cp.forceActiveFocus(); cp.selectAll(); if (cp.text) jan.tela.procurar(cp.text) }
        function fechar() { aberta = false; if (jan.tela) { jan.tela.acabarProcura(); jan.tela.forceActiveFocus() } }
        z: 6; anchors { right: parent.right; rightMargin: 16; top: alto.bottom; topMargin: 6 } width: 372; height: 48; radius: 14; color: "#2C2E3C"; border { width: 1; color: Qt.rgba(1, 1, 1, .09) } visible: opacity > 0; opacity: aberta ? 1 : 0; Behavior on opacity { NumberAnimation { duration: Tema.duracao } }
        MouseArea { anchors.fill: parent }
        Rectangle { x: 9; y: 9; width: 250; height: 30; radius: 9; color: Qt.rgba(1, 1, 1, .08); border { width: cp.activeFocus ? 2 : 0; color: Tema.destaque }
            TextInput { id: cp; anchors { left: parent.left; leftMargin: 11; right: nn.left; rightMargin: 6; verticalCenter: parent.verticalCenter } clip: true; font { family: Tema.fonte; pixelSize: 13 } color: "#FFFFFF"; selectionColor: Tema.destaque; onTextChanged: if (procurar.aberta) ep.restart(); Keys.onPressed: (e) => { if (e.key === Qt.Key_Escape) { procurar.fechar(); e.accepted = true } else if (e.key === Qt.Key_Return || e.key === Qt.Key_Enter || e.key === Qt.Key_Up || e.key === Qt.Key_Down) { jan.tela.proximo(e.key === Qt.Key_Down || (e.modifiers & Qt.ShiftModifier) ? false : true); e.accepted = true } } Text { visible: !cp.text; text: "Procurar"; font: cp.font; color: Qt.rgba(1, 1, 1, .55) } }
            Timer { id: ep; interval: 160; onTriggered: if (jan.tela) jan.tela.procurar(cp.text) }
            Texto { id: nn; anchors { right: parent.right; rightMargin: 10; verticalCenter: parent.verticalCenter } text: !cp.text || !jan.tela ? "" : jan.tela.achados ? (jan.tela.achado >= 0 ? (jan.tela.achado + 1) + " de " : "") + Formato.milhar(jan.tela.achados) : "nada"; tamanho: 12; cor: Qt.rgba(1, 1, 1, .6) } }
        Row { x: 264; y: 9; BotaoTraco { traco: "cima"; tamanho: 16; dica: "Mais antigo"; onClicado: jan.tela.proximo(true) } BotaoTraco { traco: "baixo"; tamanho: 16; dica: "Mais novo"; onClicado: jan.tela.proximo(false) } BotaoTraco { traco: "x"; tamanho: 14; dica: "Fechar"; onClicado: procurar.fechar() } }
    }

    sobre: [
        Folha {
            id: perguntar; largura: 390; property var l: []; property var depois: null; onFora: aberta = false; Keys.onEscapePressed: { aberta = false; if (jan.tela) jan.tela.forceActiveFocus() } Keys.onReturnPressed: { aberta = false; depois() }
            function abrir(o, f) { l = o.map((t) => t.rodando); depois = f; aberta = true; forceActiveFocus() }
            Texto { width: parent.width; wrapMode: Text.WordWrap; alturaLinha: 22; tamanho: 16; peso: 700; text: perguntar.l.length === 1 ? perguntar.l[0] + " ainda está rodando" : perguntar.l.length + " programas ainda estão rodando" }
            Texto { width: parent.width; wrapMode: Text.WordWrap; tamanho: 13; alturaLinha: 19; cor: Tema.tx62; text: "Se fechar agora, " + (perguntar.l.length === 1 ? "ele para" : "eles param") + " no meio" }
            Row { anchors.right: parent.right; spacing: 8; Acao { implicitHeight: 30; secundario: true; texto: "Cancelar"; onClicado: { perguntar.aberta = false; if (jan.tela) jan.tela.forceActiveFocus() } } Acao { implicitHeight: 30; texto: "Fechar mesmo assim"; onClicado: { perguntar.aberta = false; perguntar.depois() } } }
        }
    ]
}
