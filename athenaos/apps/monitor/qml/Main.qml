import QtQuick
import QtQuick.Window
import Qt.labs.platform as Plataforma
import org.kde.taskmanager as Tarefas

// 13. Monitor (desenho): memória em uma barra, os apps embaixo e o botão de fechar
Moldura {
    id: jan
    title: "Monitor"
    width: Math.min(1180, (Screen.width || 4000) - 80); height: Math.min(660, (Screen.height || 4000) - 172)
    minimumWidth: 860; minimumHeight: 460
    comLateral: false; alturaCabecalho: 0; alturaBotoes: 62; margemBotoes: 26; corConteudo: Tema.conteudo
    property int aba: abaInicial
    property string escolhido: ""
    readonly property var lista: aba === 0 ? Monitor.apps : Monitor.tudo
    property var atual: ({})
    function rever() { const lista = aba === 0 ? Monitor.apps : Monitor.tudo, i = lista.onde(escolhido); if (i >= 0) atual = lista.em(i); else if (aba === 0 && lista.quantos > 0 && (!busca.digitando || busca.texto)) { atual = lista.em(0); escolhido = atual.id } else { atual = ({}); escolhido = "" } }
    onAbaChanged: { escolhido = ""; rever(); if (aba === 2) ligar = Monitor.aoLigar; rolo.contentY = 0 }
    onEscolhidoChanged: rever()
    Connections { target: Monitor; function onMediu() { jan.rever(); if (jan.aba === 2) jan.ligar = Monitor.aoLigar } function onAoLigarMudou() { jan.ligar = Monitor.aoLigar } function onAviso(t) { aviso.mostrar(t) } function onOrdemMudou() { jan.rever(); if (jan.aba === 2) jan.ligar = Monitor.aoLigar } }
    Connections { target: Unica; function onPediu(p) { if (p[0]) jan.aba = parseInt(p[0]); Unica.trazer(jan) } }
    Binding { target: Monitor; property: "ativo"; value: jan.visible && jan.visibility !== Window.Minimized }
    Component.onCompleted: { if (aba === 2) ligar = Monitor.aoLigar; rolo.forceActiveFocus() }

    // ─── janelas abertas (do KWin)
    Tarefas.TasksModel { id: tarefas; groupMode: Tarefas.TasksModel.GroupDisabled; filterByVirtualDesktop: false; filterByScreen: false; filterByActivity: false }
    Instantiator {
        id: jans
        model: tarefas
        delegate: QtObject { required property var model; required property int index; readonly property bool janela: model.IsWindow === true; readonly property int pid: model.AppPid || 0; readonly property string app: String(model.AppId || ""); readonly property string nome: String(model.AppName || ""); readonly property bool mini: model.IsMinimized === true; onPidChanged: jaja.restart(); onAppChanged: jaja.restart(); onMiniChanged: jaja.restart(); Component.onDestruction: jaja.restart() }
        onObjectAdded: jaja.restart(); onObjectRemoved: jaja.restart()
    }
    Timer { id: jaja; interval: 80; onTriggered: { const r = []; for (let i = 0; i < jans.count; ++i) { const t = jans.objectAt(i); if (t && t.janela && t.pid) r.push({ pid: t.pid, app: t.app, nome: t.nome, minimizada: t.mini, linha: i }) } Monitor.janelas = r } }
    function fechar(d) {
        if (!d.id) return; const id = d.id, o = d.o; let n = 0
        if (aba === 0 && d.janelas > 0) { const pids = Monitor.janelas.filter((j) => j.app.replace(/\.desktop$/, "") === id || j.app === id).map((j) => j.linha); for (const i of pids.reverse()) { tarefas.requestClose(tarefas.makeModelIndex(i)); ++n } }
        if (n) return       // com janela: quem não responde, o próprio sistema pergunta se quer fechar à força
        Monitor.terminar(id); vigia.id = id; vigia.o = o; vigia.restart()
    }
    // ainda aberto depois de um tempo: pode estar perguntando algo, ou travado
    Timer { id: vigia; property string id; property string o; interval: 7000; onTriggered: if (Monitor.vivo(id)) { forcar.id = id; forcar.o = o; aviso.acao = "forcar"; aviso.mostrar(o.charAt(0).toUpperCase() + o.slice(1) + " ainda está aberto", "Fechar à força") } }

    Plataforma.MenuBar {
        Plataforma.Menu { title: "Ver"
            Plataforma.MenuItem { text: "Apps"; shortcut: "Ctrl+1"; onTriggered: jan.aba = 0 }
            Plataforma.MenuItem { text: "Tudo que está rodando"; shortcut: "Ctrl+2"; onTriggered: jan.aba = 1 }
            Plataforma.MenuItem { text: "Abre ao ligar"; shortcut: "Ctrl+3"; onTriggered: jan.aba = 2 }
            Plataforma.MenuSeparator {}
            Plataforma.MenuItem { text: "Buscar"; shortcut: "Ctrl+F"; onTriggered: busca.focar() }
            Plataforma.MenuItem { text: "Gráficos do computador"; onTriggered: Monitor.abrirGrafico() }
        }
        Plataforma.Menu { title: "App"
            Plataforma.MenuItem { text: "Mais detalhes"; enabled: !!jan.atual.id && jan.aba < 2; onTriggered: det.abrir(jan.atual.id) }
            Plataforma.MenuItem { text: "Fechar"; enabled: !!jan.atual.id && jan.aba < 2 && jan.atual.pode; onTriggered: jan.fechar(jan.atual) }
            Plataforma.MenuItem { text: "Fechar à força…"; enabled: !!jan.atual.id && jan.aba < 2 && jan.atual.pode; onTriggered: forcar.abrir(jan.atual) }
        }
        Plataforma.Menu { title: "Janela"
            Plataforma.MenuItem { text: "Minimizar"; shortcut: "Ctrl+M"; onTriggered: jan.showMinimized() }
            Plataforma.MenuItem { text: jan.maximizada ? "Restaurar" : "Ampliar"; onTriggered: jan.maximizada ? jan.showNormal() : jan.showMaximized() }
            Plataforma.MenuItem { text: "Fechar"; shortcut: StandardKey.Close; onTriggered: jan.close() }
        }
    }

    // ─── alto
    Item {
        id: alto
        width: parent.width; height: 62
        Arrasta { janela: jan; anchors.fill: parent }
        IconeApp { id: logo; x: 26; anchors.verticalCenter: parent.verticalCenter; icone: "org.kde.plasma-systemmonitor"; lado: 30 }
        Texto { id: nm; anchors { left: logo.right; leftMargin: 12; verticalCenter: parent.verticalCenter } text: "Monitor"; tamanho: 17; peso: 700 }
        Segmentos { anchors { left: nm.right; leftMargin: 36; verticalCenter: parent.verticalCenter } tamanho: 13; opcoes: ["Apps", "Tudo que está rodando", "Abre ao ligar"]; atual: jan.aba; onEscolhido: (i) => jan.aba = i }
        CampoBusca { id: busca; anchors { right: parent.right; rightMargin: 93; verticalCenter: parent.verticalCenter } width: 190; onTextoChanged: Monitor.busca = texto; onDesceu: { rolo.forceActiveFocus(); if (jan.aba !== 2 && !jan.escolhido) rolo.andar(1) } }
    }

    // ─── memória
    Item {
        id: mem
        visible: jan.aba !== 2; x: 26; y: 62; width: parent.width - 52; height: visible ? 137 : 0
        Texto { id: grande; y: 6; text: Formato.memoria(Monitor.usada); tamanho: 40; peso: 700; espaco: -1.4 }
        Texto { anchors { left: grande.right; leftMargin: 12 } y: 28; text: "de " + Formato.memoria(Monitor.total) + " de memória em uso" + (Monitor.troca > 60e6 ? ", mais " + Formato.memoria(Monitor.troca) + " compactada" : ""); tamanho: 15; cor: Tema.tx62 }
        Row { anchors.right: parent.right; y: 29; spacing: 5; Texto { text: "Processador"; tamanho: 14; peso: 500; cor: Tema.tx62 } Texto { text: Math.round(Monitor.cpu) + "%"; tamanho: 14; peso: 600; recursos: ({ "tnum": 1 }) } }
        // a barra: 3 px entre as partes, pontas redondas
        Rectangle {
            id: barra
            y: 73; width: parent.width; height: 20; radius: 10; color: Tema.escuro ? Qt.rgba(1, 1, 1, .1) : Qt.rgba(28 / 255, 31 / 255, 38 / 255, .08)
            Row { spacing: 3
                Repeater { id: rb; model: Monitor.partes.length
                    delegate: Rectangle { required property int index; readonly property var m: Monitor.partes[index] || ({ mem: 0, cor: "#888" }); width: Math.max(0, m.mem / Math.max(1, Monitor.total) * barra.width - 3); height: 20; color: m.cor; topLeftRadius: index === 0 ? 10 : 0; bottomLeftRadius: index === 0 ? 10 : 0; Behavior on width { NumberAnimation { duration: 300; easing.type: Easing.OutCubic } } } } }
        }
        Row {
            y: 106; spacing: 26
            component Rotulo: Row { id: ro; property color cor; property string nome; property real valor; spacing: 8; Rectangle { width: 10; height: 10; radius: 3; color: ro.cor; anchors.verticalCenter: parent.verticalCenter } Texto { text: ro.nome; tamanho: 13; cor: Tema.tx62 } Texto { text: Formato.memoria(ro.valor); tamanho: 13; peso: 600; recursos: ({ "tnum": 1 }) } }
            Repeater { model: Monitor.partes.length; delegate: Rotulo { required property int index; readonly property var m: Monitor.partes[index] || ({ mem: 0, cor: "#888", nome: "" }); cor: m.cor; nome: m.nome; valor: m.mem } }
            Rotulo { cor: Tema.escuro ? Qt.rgba(1, 1, 1, .2) : Qt.rgba(28 / 255, 31 / 255, 38 / 255, .14); nome: "Livre"; valor: Monitor.total - Monitor.usada }
        }
    }

    // ─── cabeçalho das colunas
    Item {
        id: cols
        x: 26; y: mem.y + mem.height + (jan.aba === 2 ? 4 : 0); width: parent.width - 52; height: 34
        component Coluna: Item { id: co; property string nome; property string chave; readonly property bool usa: Monitor.ordem === chave && jan.aba !== 2; width: tc.implicitWidth + 18; height: 34; Texto { id: tc; anchors.verticalCenter: parent.verticalCenter; text: co.nome; tamanho: 12.5; peso: co.usa ? 600 : 500; cor: co.usa ? Tema.tx : Tema.tx62 } Traco { visible: co.usa; anchors { left: tc.right; leftMargin: 5; verticalCenter: parent.verticalCenter } nome: "baixo"; tamanho: 12; grossura: 2.2 } MouseArea { anchors.fill: parent; enabled: jan.aba !== 2; cursorShape: Qt.PointingHandCursor; onClicked: Monitor.ordem = co.chave } }
        Coluna { x: 16; nome: "App"; chave: "nome" }
        Coluna { visible: jan.aba !== 2; x: parent.width - 306 - (Monitor.ordem === "cpu" ? width : width - 18); nome: "Processador"; chave: "cpu" }
        Coluna { visible: jan.aba !== 2; x: parent.width - 260; nome: "Memória"; chave: "mem" }
        Texto { visible: jan.aba === 2; anchors { right: parent.right; rightMargin: 90; verticalCenter: parent.verticalCenter } text: "Memória agora"; tamanho: 12.5; peso: 500; cor: Tema.tx62 }
        Rectangle { y: 34; width: parent.width; height: 1; color: Tema.escuro ? Qt.rgba(1, 1, 1, .08) : Qt.rgba(28 / 255, 31 / 255, 38 / 255, .08) }
    }

    ListView {
        id: rolo
        visible: jan.aba !== 2
        anchors { left: parent.left; right: parent.right; top: cols.bottom; topMargin: 1; bottom: pe.top; leftMargin: 26; rightMargin: 26 }
        topMargin: 7; clip: true; boundsBehavior: Flickable.StopAtBounds; model: jan.lista
        move: Transition { NumberAnimation { property: "y"; duration: 220; easing.type: Easing.OutCubic } }
        moveDisplaced: Transition { NumberAnimation { property: "y"; duration: 220; easing.type: Easing.OutCubic } }
        displaced: Transition { NumberAnimation { property: "y"; duration: 220; easing.type: Easing.OutCubic } }
        delegate: LinhaApp { required property var model; width: rolo.width; d: model.d; baixa: jan.aba === 1; atual: jan.escolhido === d.id; onClicado: { jan.escolhido = d.id; rolo.forceActiveFocus() } onDuplo: det.abrir(d.id); onMenu: { const k = d; Tema.pedirMenu(this, k.pode ? ["Mais detalhes", "-", "Fechar", "Fechar à força…"] : ["Mais detalhes"], -1, (i) => { if (i === 0) det.abrir(k.id); else if (i === 2) jan.fechar(k); else forcar.abrir(k) }) } }
        Rolagem { alvo: rolo }
        function andar(n) { const i = Math.max(0, Math.min(count - 1, jan.lista.onde(jan.escolhido) + n)), d = jan.lista.em(i); if (d.id) { jan.escolhido = d.id; positionViewAtIndex(i, ListView.Contain) } }
        Keys.onDownPressed: andar(1)
        Keys.onUpPressed: andar(-1)
        Keys.onReturnPressed: if (jan.escolhido) det.abrir(jan.escolhido)
        Keys.onDeletePressed: if (jan.atual.pode) jan.fechar(jan.atual)
    }
    Texto { visible: jan.aba !== 2 && jan.lista.quantos === 0; anchors { horizontalCenter: parent.horizontalCenter; top: cols.bottom; topMargin: 60 } text: Monitor.busca ? "Nada encontrado para “" + Monitor.busca + "”" : Monitor.total > 0 ? "Nenhum app aberto" : ""; tamanho: 14; cor: Tema.tx62 }

    // ─── abre ao ligar
    property var ligar: []
    ListView {
        id: rl
        visible: jan.aba === 2
        anchors { left: parent.left; right: parent.right; top: cols.bottom; topMargin: 1; bottom: pe.top; leftMargin: 26; rightMargin: 26 }
        topMargin: 7; clip: true; boundsBehavior: Flickable.StopAtBounds; model: jan.ligar.length
        delegate: Rectangle { id: al; required property int index; readonly property var d: jan.ligar[index] || ({}); width: rl.width; height: 54; radius: 14; color: mal.containsMouse ? Tema.passar : "transparent"
            MouseArea { id: mal; anchors.fill: parent; hoverEnabled: true; acceptedButtons: Qt.RightButton; onClicked: { const k = al.d; Tema.pedirMenu(al, [k.meu ? "Tirar da lista" : "Não abrir ao ligar"], -1, () => Monitor.tirarAoLigar(k.id)) } }
            IconeApp { x: 16; anchors.verticalCenter: parent.verticalCenter; icone: al.d.icone || "" }
            Texto { x: 62; y: 9; text: al.d.nome || ""; tamanho: 14; peso: 600 }
            Texto { x: 62; y: 29; text: al.d.ligado ? "Abre junto com a Athena" : "Só abre quando você quiser"; tamanho: 12.5; cor: Tema.tx62 }
            Texto { anchors { right: parent.right; rightMargin: 90; verticalCenter: parent.verticalCenter } text: al.d.mem > 0 ? Formato.memoria(al.d.mem) : "Fechado"; tamanho: 14; peso: al.d.mem > 0 ? 500 : 400; cor: al.d.mem > 0 ? Tema.tx : Tema.tx3 }
            Chave { anchors { right: parent.right; rightMargin: 16; verticalCenter: parent.verticalCenter } ligada: !!al.d.ligado; onAlternada: (x) => Monitor.ligarCom(al.d.id, x) } }
        Texto { visible: jan.ligar.length === 0; anchors { horizontalCenter: parent.horizontalCenter; top: parent.top; topMargin: 60 } text: Monitor.busca ? "Nada encontrado para “" + Monitor.busca + "”" : "Nenhum app abre sozinho. A Athena liga mais rápido assim"; tamanho: 14; cor: Tema.tx62 }
    }

    // ─── embaixo
    Item {
        id: pe
        anchors { left: parent.left; right: parent.right; bottom: parent.bottom; leftMargin: 26; rightMargin: 26 } height: 74
        component Botao: Rectangle { id: bt; property string texto; property color fundo: Tema.escuro ? Qt.rgba(1, 1, 1, .1) : Qt.rgba(0, 0, 0, .06); property color letra: Tema.tx; property bool ativo: true; signal clicado(); width: tb.implicitWidth + 32; height: 34; radius: 10; color: fundo; opacity: !ativo ? .4 : mb.pressed ? .75 : mb.containsMouse ? .9 : 1; Texto { id: tb; anchors.centerIn: parent; text: bt.texto; tamanho: 13; peso: 600; cor: bt.letra } MouseArea { id: mb; anchors.fill: parent; hoverEnabled: true; enabled: bt.ativo; cursorShape: Qt.PointingHandCursor; onClicked: bt.clicado() } }
        Texto { anchors { left: parent.left; right: bts.left; rightMargin: 16; verticalCenter: parent.verticalCenter } elide: Text.ElideRight; tamanho: 13.5; cor: Tema.tx62; text: jan.dica }
        Row { id: bts; anchors { right: parent.right; verticalCenter: parent.verticalCenter } spacing: 10
            Botao { visible: jan.aba !== 2; texto: jan.atual.id ? "Mais detalhes" : "Gráficos do computador"; onClicado: jan.atual.id ? det.abrir(jan.atual.id) : Monitor.abrirGrafico() }
            Botao { visible: jan.aba !== 2 && !!jan.atual.id; ativo: !!jan.atual.pode; texto: "Fechar " + (jan.aba === 0 ? jan.atual.o || "" : ""); fundo: "#D92D20"; letra: "#FFFFFF"; onClicado: jan.fechar(jan.atual) }
            Botao { visible: jan.aba === 2; texto: "Adicionar app"; onClicado: novo.abrir() } }
    }
    readonly property string dica: {
        if (aba === 2) { let n = 0, m = 0; for (const l of ligar) if (l.ligado) { ++n; m += l.mem } return n === 0 ? "Com menos apps aqui, a Athena liga mais rápido" : (n === 1 ? "1 app abre" : n + " apps abrem") + " ao ligar" + (m > 0 ? " e usam " + Formato.memoria(m) + " agora" : "") }
        if (!atual.id) return aba === 1 ? lista.quantos + " processos rodando" : ""
        void Monitor.usada; const d = Monitor.detalhes(atual.id)
        if (aba === 1 && !atual.pode) return "Faz parte da Athena. Sem isso a tela fecha"
        if (aba === 0 && d.pesada > 40e6) return "A página mais pesada " + (/^a /.test(atual.o) ? "da " + atual.o.slice(2) : "d" + atual.o) + " usa " + Formato.memoria(d.pesada)
        return "Fechar devolve uns " + Formato.memoria(d.mem || 0)
    }

    sobre: [
        Folha {
            id: det; largura: 460; property string qual; property var f: ({}); property var guarda: ({}); onFora: aberta = false; Keys.onEscapePressed: aberta = false; Keys.onReturnPressed: aberta = false
            function abrir(i) { qual = i; f = Monitor.detalhes(i); aberta = true; forceActiveFocus() }
            Connections { target: Monitor; enabled: det.aberta; function onMediu() { const n = Monitor.detalhes(det.qual); if (n.nome) det.f = n; else det.aberta = false } }
            Row { spacing: 12; height: 40; IconeApp { icone: det.f.icone || ""; lado: 40 } Column { anchors.verticalCenter: parent.verticalCenter; spacing: 1; Texto { text: det.f.nome || ""; tamanho: 16; peso: 700 } Texto { text: det.f.sub || ""; tamanho: 12.5; cor: Tema.tx62 } } }
            Grid { columns: 2; columnSpacing: 0; rowSpacing: 0; width: parent.width
                Repeater { model: (det.f.fatos || []).length; delegate: Item { required property int index; readonly property var par: (det.f.fatos || [])[index] || ["", ""]; width: 210; height: 40; Texto { y: 2; text: parent.par[0]; tamanho: 12; cor: Tema.tx62 } Texto { y: 18; text: parent.par[1]; tamanho: 14; peso: 600; recursos: ({ "tnum": 1 }) } } } }
            Texto { visible: !!det.f.comando; width: parent.width; wrapMode: Text.WrapAnywhere; text: (det.f.comando || "").slice(0, 300); tamanho: 12; alturaLinha: 17; cor: Tema.tx62 }
            Rectangle { visible: (det.f.processos || []).length > 1; width: parent.width; height: Math.min(200, lp.contentHeight + 12); radius: 12; color: Tema.fundoSuave
                ListView { id: lp; anchors { fill: parent; margins: 6 } clip: true; boundsBehavior: Flickable.StopAtBounds; model: (det.f.processos || []).length
                    delegate: Item { required property int index; readonly property var p: (det.f.processos || [])[index] || ({}); width: lp.width; height: 28; Texto { x: 8; width: 200; elide: Text.ElideRight; anchors.verticalCenter: parent.verticalCenter; text: parent.p.nome || ""; tamanho: 13 } Texto { anchors { right: parent.right; rightMargin: 150; verticalCenter: parent.verticalCenter } text: parent.p.pid || ""; tamanho: 12.5; cor: Tema.tx3; recursos: ({ "tnum": 1 }) } Texto { anchors { right: parent.right; rightMargin: 88; verticalCenter: parent.verticalCenter } text: parent.p.cpu || ""; tamanho: 13; cor: Tema.tx62; recursos: ({ "tnum": 1 }) } Texto { anchors { right: parent.right; rightMargin: 10; verticalCenter: parent.verticalCenter } text: parent.p.mem || ""; tamanho: 13; peso: 500; recursos: ({ "tnum": 1 }) } }
                    Rolagem { alvo: lp } } }
            Item { width: parent.width; height: 30
                Acao { width: implicitWidth; height: 30; visible: !!jan.atual.pode; secundario: true; texto: "Fechar à força…"; onClicado: { det.aberta = false; forcar.abrir(jan.atual) } }
                Acao { anchors.right: parent.right; width: implicitWidth + 8; height: 30; texto: "Pronto"; onClicado: det.aberta = false } }
        },
        Folha {
            id: forcar; largura: 380; property string id; property string o; onFora: aberta = false; Keys.onEscapePressed: aberta = false
            function abrir(d) { id = d.id; o = d.o; aberta = true; forceActiveFocus() }
            Texto { width: parent.width; wrapMode: Text.WordWrap; alturaLinha: 22; text: "Fechar " + forcar.o + " à força?"; tamanho: 16; peso: 700 }
            Texto { width: parent.width; wrapMode: Text.WordWrap; tamanho: 13; alturaLinha: 19; cor: Tema.tx62; text: "Use só se travou. O que não foi salvo nele se perde" }
            Row { anchors.right: parent.right; spacing: 8; Acao { implicitHeight: 30; secundario: true; texto: "Cancelar"; onClicado: forcar.aberta = false } Rectangle { width: tf.implicitWidth + 24; height: 30; radius: 7; color: "#D92D20"; Texto { id: tf; anchors.centerIn: parent; text: "Fechar à força"; tamanho: 13; peso: 500; cor: "#FFFFFF" } MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: { forcar.aberta = false; Monitor.terminar(forcar.id, true) } } } }
        },
        Folha {
            id: novo; largura: 380; property var l: []; onFora: aberta = false; Keys.onEscapePressed: aberta = false
            function abrir() { bn.texto = ""; l = Monitor.instalados(""); aberta = true; bn.focar() }
            Texto { text: "Abrir ao ligar"; tamanho: 16; peso: 700 }
            CampoBusca { id: bn; width: parent.width; dica: "Buscar app"; onTextoChanged: if (novo.aberta) novo.l = Monitor.instalados(texto); onConfirmado: if (novo.l.length) { Monitor.porAoLigar(novo.l[0].id); novo.aberta = false } }
            ListView { id: ln; width: parent.width; height: 264; clip: true; boundsBehavior: Flickable.StopAtBounds; model: novo.l
                delegate: Rectangle { id: ap; required property var modelData; width: ln.width; height: 40; radius: 10; color: map.containsMouse ? Tema.seg : "transparent"; IconeApp { x: 8; anchors.verticalCenter: parent.verticalCenter; icone: ap.modelData.icone; lado: 26 } Texto { x: 44; anchors.verticalCenter: parent.verticalCenter; text: ap.modelData.nome; tamanho: 13.5 } MouseArea { id: map; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: { Monitor.porAoLigar(ap.modelData.id); novo.aberta = false } } }
                Rolagem { alvo: ln } }
            Row { anchors.right: parent.right; Acao { implicitHeight: 30; secundario: true; texto: "Cancelar"; onClicado: novo.aberta = false } }
        },
        AvisoBaixo { id: aviso; property string acao; onApertou: if (acao === "forcar") Monitor.terminar(forcar.id, true) }
    ]
}
