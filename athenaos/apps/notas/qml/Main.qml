import QtQuick
import QtQuick.Window
import Qt.labs.platform as Plataforma

// 10. Notas (desenho): lateral de 204, lista de 304 e a nota. Guarda sozinha.
Moldura {
    id: jan
    title: "Notas"
    width: Math.min(1360, (Screen.width || 4000) - 80); height: Math.min(832, (Screen.height || 4000) - 172)
    minimumWidth: 820; minimumHeight: Math.min(520, (Screen.height || 4000) - 172)
    larguraLateral: 204; alturaCabecalho: 0; alturaBotoes: 56
    corConteudo: Tema.conteudo
    readonly property color dourado: Tema.escuro ? "#F0B429" : "#B27C00"

    function pedido(p) {
        if (p[0] === "nova") { if (nota.podeSair()) Notas.nova() }
        else if (p[0] === "mostrar") { if (nota.podeSair() && !Notas.abrirCaminho(p[1])) aviso.mostrar("Essa nota não existe mais") }
    }
    Connections { target: Unica; function onPediu(p) { jan.pedido(p); Unica.trazer(jan) } }
    Component.onCompleted: {
        if (pedidoInicial[0] === "volta") { nota.conferir(pedidoInicial[1]); return }
        if (pedidoInicial.length) pedido(pedidoInicial)
        else if (Notas.lista.length) Notas.abrir(Notas.lista[0].id)
        else Notas.nova()
    }
    onClosing: (e) => { if (e.accepted && !nota.fechar()) e.accepted = false }

    function trazer() {
        AbrirSalvar.abrir({ titulo: "De que pasta trazer as notas?", botao: "Trazer desta pasta", pasta: true, em: "casa" }, (l) => {
            nota.salvarJa(); const r = Notas.trazer(l[0]), n = (q, um, varios) => q === 1 ? "1 " + um : q + " " + varios
            const f = r.vieram ? n(r.vieram, "nota veio", "notas vieram") : r.iguais ? "Essas notas já estão aqui" : r.trancadas ? "" : "Não há notas nessa pasta"
            aviso.mostrarCom((f + (r.trancadas ? (f ? ". " : "") + n(r.trancadas, "trancada ficou de fora: a senha é outra", "trancadas ficaram de fora: a senha é outra") : "") + (r.semFoto ? ". " + n(r.semFoto, "foto não estava lá", "fotos não estavam lá") : "") + (r.falhou ? ". " + n(r.falhou, "arquivo não veio", "arquivos não vieram") : "")), r.vieram ? "Desfazer" : "", () => { nota.salvarJa(); Notas.desfazerTrazer() })
        })
    }
    // logo depois de apagar (ou de trazer), o Ctrl+Z desfaz isso, como o botão do aviso; depois volta a valer para o texto
    function desfazerAviso() { if (!aviso.podeApertar || aviso.botao !== "Desfazer") return false; aviso.apertar(); return true }
    function desfazer() { if (!desfazerAviso()) nota.desfazer() }
    Shortcut { sequence: "Ctrl+Z"; enabled: aviso.podeApertar && aviso.botao === "Desfazer"; onActivated: jan.desfazerAviso() }
    function imprimir() { nota.salvarJa(); const c = Notas.paraImprimir(); if (!c) { aviso.mostrar("Não consegui preparar a impressão"); return } folhaImp.pdf = c; folhaImp.abrir() }
    Connections { target: Impressora; function onFoi(ok, m) { aviso.mostrar(m) } }

    Plataforma.MenuBar {
        Plataforma.Menu { title: "Arquivo"
            Plataforma.MenuItem { text: "Nova nota"; shortcut: "Ctrl+N"; onTriggered: jan.pedido(["nova"]) }
            Plataforma.MenuItem { text: "Nova pasta…"; shortcut: "Ctrl+Shift+N"; onTriggered: nomePasta.abrir("") }
            Plataforma.MenuItem { text: "Trazer notas…"; onTriggered: jan.trazer() }
            Plataforma.MenuSeparator {}
            Plataforma.MenuItem { text: "Imprimir…"; shortcut: "Ctrl+P"; enabled: Notas.aberta !== "" && !Notas.pedeSenha; onTriggered: jan.imprimir() }
            Plataforma.MenuItem { text: "Exportar em PDF…"; enabled: Notas.aberta !== "" && !Notas.pedeSenha; onTriggered: nota.exportar("pdf") }
            Plataforma.MenuItem { text: "Exportar em Markdown…"; enabled: Notas.aberta !== "" && !Notas.pedeSenha; onTriggered: nota.exportar("md") }
            Plataforma.MenuSeparator {}
            Plataforma.MenuItem { text: "Apagar a nota"; enabled: Notas.aberta !== ""; onTriggered: { if (nota.podeSair()) Notas.apagar(Notas.aberta) } }
        }
        Plataforma.Menu { title: "Editar"
            Plataforma.MenuItem { text: "Desfazer\tCtrl+Z"; onTriggered: jan.desfazer() }
            Plataforma.MenuItem { text: "Refazer\tCtrl+Shift+Z"; onTriggered: nota.refazer() }
            Plataforma.MenuSeparator {}
            Plataforma.MenuItem { text: "Recortar\tCtrl+X"; onTriggered: nota.recortar() }
            Plataforma.MenuItem { text: "Copiar\tCtrl+C"; onTriggered: nota.copiar() }
            Plataforma.MenuItem { text: "Colar\tCtrl+V"; onTriggered: nota.colar() }
            Plataforma.MenuSeparator {}
            Plataforma.MenuItem { text: "Buscar nas notas"; shortcut: "Ctrl+F"; onTriggered: busca.focar() }
        }
        Plataforma.Menu { title: "Formato"
            Plataforma.MenuItem { text: "Título de parte"; onTriggered: nota.linha(2) }
            Plataforma.MenuItem { text: "Negrito"; onTriggered: nota.letra("negrito") }
            Plataforma.MenuItem { text: "Itálico"; onTriggered: nota.letra("italico") }
            Plataforma.MenuItem { text: "Riscado"; onTriggered: nota.letra("riscado") }
            Plataforma.MenuSeparator {}
            Plataforma.MenuItem { text: "Lista"; onTriggered: nota.linha(3) }
            Plataforma.MenuItem { text: "Lista com números"; onTriggered: nota.linha(4) }
            Plataforma.MenuItem { text: "Tarefas"; onTriggered: nota.linha(5) }
        }
        Plataforma.Menu { title: "Nota"
            Plataforma.MenuItem { text: Notas.info.fixada ? "Desafixar" : "Fixar no alto"; enabled: Notas.aberta !== ""; onTriggered: { nota.salvarJa(); Notas.fixar(Notas.aberta) } }
            Plataforma.MenuItem { text: Notas.info.trancada ? "Tirar a senha desta nota" : "Trancar com senha"; enabled: Notas.aberta !== ""; onTriggered: nota.tranca() }
            Plataforma.MenuItem { text: "Fechar as trancadas agora"; enabled: Notas.destrancadas; onTriggered: { if (nota.podeSair()) Notas.fecharTrancadas() } }
            Plataforma.MenuItem { text: "Trocar a senha das notas…"; enabled: Notas.temSenha; onTriggered: senha.abrir("trocar") }
        }
        Plataforma.Menu { title: "Janela"
            Plataforma.MenuItem { text: "Minimizar"; shortcut: "Ctrl+M"; onTriggered: jan.showMinimized() }
            Plataforma.MenuItem { text: jan.maximizada ? "Restaurar" : "Ampliar"; onTriggered: jan.maximizada ? jan.showNormal() : jan.showMaximized() }
            Plataforma.MenuItem { text: "Fechar"; shortcut: StandardKey.Close; onTriggered: jan.close() }
        }
    }

    // ─── lateral
    lateral: Nav {
        janela: jan; icone: "org.kde.knotes"; nome: "Notas"
        Repeater {
            model: [["todas", "Todas", "doc"], ["fixadas", "Fixadas", "pino"], ["tarefas", "Com tarefas", "check"], ["trancadas", "Trancadas", "cadeado"]]
            delegate: NavItem {
                required property var modelData
                nome: modelData[1]; traco: modelData[2]; cor: jan.dourado; atual: Notas.vista === modelData[0]
                numero: Notas.contas[modelData[0]] > 0 ? Formato.milhar(Notas.contas[modelData[0]]) : ""
                onClicado: { if (nota.podeSair()) Notas.vista = modelData[0] }
            }
        }
        NavGrupo { text: "Pastas" }
        Repeater {
            model: Notas.pastas
            delegate: NavItem {
                id: pa
                required property string modelData
                nome: modelData; traco: "pasta"; cor: jan.dourado; tem2: true; atual: Notas.vista === "pasta:" + modelData
                onClicado: { if (nota.podeSair()) Notas.vista = "pasta:" + modelData }
                onMenu: Tema.pedirMenu(pa, ["Mudar o nome…", "Apagar a pasta"], -1, (i) => { if (i === 0) nomePasta.abrir(modelData); else Notas.apagarPasta(modelData) })
                aceita: "nota"; onSoltaram: (o) => { nota.salvarJa(); Notas.mover(o.idNota, modelData) }
            }
        }
        NavItem { nome: "Nova pasta"; traco: "mais"; cor: jan.dourado; onClicado: nomePasta.abrir("") }
    }

    // ─── lista
    Item {
        id: painel
        width: jan.width < 1000 ? 264 : 304; height: parent.height
        Rectangle { anchors { right: parent.right; top: parent.top; bottom: parent.bottom } width: 1; color: Tema.escuro ? Qt.rgba(1, 1, 1, .07) : Qt.rgba(28 / 255, 31 / 255, 38 / 255, .07) }
        Arrasta { janela: jan; width: parent.width; height: 13 }
        CampoBusca { id: busca; x: 14; y: 13; width: painel.width - 14 - 12 - 2 - 32 - 8; onTextoChanged: esperaBusca.restart(); onDesceu: rolo.forceActiveFocus() }
        Timer { id: esperaBusca; interval: 120; onTriggered: { Notas.busca = busca.texto } }
        Connections { target: Notas; function onListaMudou() { if (Notas.busca === "" && busca.texto !== "" && !esperaBusca.running) busca.texto = "" } }
        BotaoTraco { z: 5; x: busca.x + busca.width + 8; y: 13; traco: "lapis"; dica: "Nova nota"; fundo: "#FFD43B"; cor: "#1C1F26"; onClicado: jan.pedido(["nova"]) }
        ListView {
            id: rolo
            anchors { fill: parent; topMargin: 55; leftMargin: 12; rightMargin: 12 }
            clip: true; boundsBehavior: Flickable.StopAtBounds; reuseItems: true; bottomMargin: 12
            model: Notas.lista
            currentIndex: { for (let i = 0; i < Notas.lista.length; ++i) if (Notas.lista[i].id === Notas.aberta) return i; return -1 }
            Keys.onDownPressed: if (currentIndex + 1 < count) { if (nota.podeSair()) Notas.abrir(Notas.lista[currentIndex + 1].id) }
            Keys.onUpPressed: if (currentIndex > 0) { if (nota.podeSair()) Notas.abrir(Notas.lista[currentIndex - 1].id) }
            Keys.onDeletePressed: if (currentIndex >= 0) { if (nota.podeSair()) Notas.apagar(Notas.aberta) }
            Keys.onReturnPressed: nota.focar()
            delegate: CartaoNota {
                required property var modelData
                required property int index
                width: rolo.width; d: modelData; atual: ListView.isCurrentItem
                onClicado: { if (nota.podeSair()) Notas.abrir(modelData.id); rolo.forceActiveFocus() }
                onMenu: (de) => jan.menuNota(de, modelData)
            }
        }
        Texto {
            visible: Notas.lista.length === 0
            anchors { left: parent.left; right: parent.right; margins: 26; top: parent.top; topMargin: 72 }
            wrapMode: Text.WordWrap; tamanho: 13; cor: Tema.tx62; alturaLinha: 18
            text: Notas.busca ? "Nada encontrado para “" + Notas.busca + "”" : ({ todas: "As notas que você escrever aparecem aqui", fixadas: "Fixe uma nota para ela ficar sempre no alto", tarefas: "Notas com lista de tarefas aparecem aqui", trancadas: "Notas com senha aparecem aqui. Abra uma nota e toque no cadeado" })[Notas.vista] || "Esta pasta está vazia. Toque no lápis para começar uma nota nela"
        }
    }
    function menuNota(de, d) {
        const p = Notas.pastas.filter((x) => x !== d.pasta), op = [d.fixada ? "Desafixar" : "Fixar no alto"], faz = [() => Notas.fixar(d.id)]
        const por = (t, f) => { op.push(t); faz.push(f) }
        if (!d.trancada) por("Duplicar", () => Notas.duplicar(d.id))
        if (p.length || d.pasta) por("Mover para…", () => Qt.callLater(() => { const l = (d.pasta ? ["Fora das pastas"] : []).concat(p); Tema.pedirMenu(de, l, -1, (i) => Notas.mover(d.id, d.pasta && i === 0 ? "" : l[i])) }))
        por("-", null); por("Apagar", () => Notas.apagar(d.id))
        nota.salvarJa(); Tema.pedirMenu(de, op, -1, (i) => faz[i]())
    }

    NotaAberta { id: nota; antesDeDesfazer: () => jan.desfazerAviso(); anchors { left: painel.right; right: parent.right; top: parent.top; bottom: parent.bottom } janela: jan; dourado: jan.dourado; onPedirSenha: (m) => senha.abrir(m); onAvisar: (t) => aviso.mostrar(t) }

    Connections {
        target: Notas
        function onAviso(t, d) { aviso.mostrarCom(t, d ? "Desfazer" : "", null) }
        function onDestrancou() { senha.pronto() }
        function onSenhaErrada() { senha.errada() }
    }
    sobre: [
        AvisoBaixo { id: aviso; onApertou: Notas.desfazerApagar() },
        FolhaImprimir { id: folhaImp; property string pdf; motor: Impressora; onPronto: (o) => Impressora.mandar(pdf, o, Notas.info.titulo || "Nota") },
        FolhaSenha { id: senha; onProntaPara: (o) => { if (o === "trancar") Notas.trancar(Notas.aberta); else if (o === "tirar") Notas.tirarTranca(Notas.aberta) } },
        Folha {
            id: nomePasta
            property string velha: ""
            function abrir(v) { velha = v; cp.texto = v; erroPasta.visible = false; aberta = true; cp.focar() }
            function ir() { const n = cp.texto.trim(); if (!n) return; if (velha ? Notas.renomearPasta(velha, n) : Notas.novaPasta(n)) aberta = false; else erroPasta.visible = true }
            onFora: aberta = false
            Texto { text: nomePasta.velha ? "Mudar o nome da pasta" : "Nova pasta"; tamanho: 16; peso: 700 }
            Campo { id: cp; width: parent.width; dica: "Nome da pasta"; onConfirmado: nomePasta.ir(); Keys.onEscapePressed: nomePasta.aberta = false }
            Texto { id: erroPasta; visible: false; text: "Já existe uma pasta com esse nome, ou ele tem uma barra"; tamanho: 12; cor: "#D92D20" }
            Row { anchors.right: parent.right; spacing: 8; Acao { texto: "Cancelar"; secundario: true; onClicado: nomePasta.aberta = false } Acao { texto: nomePasta.velha ? "Mudar" : "Criar"; onClicado: nomePasta.ir() } }
        }
    ]
}
