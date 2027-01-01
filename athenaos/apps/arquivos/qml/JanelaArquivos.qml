import QtQml
import QtQuick
import QtQuick.Window
import Qt.labs.platform as Plataforma
import Athena.Arquivos.Modelo

// Janela do Arquivos, como no desenho: 1040 × 672, cantos 22, sem barra de título do sistema. Lateral de 236 px;
// cabeçalho de 52 px (voltar, avançar, nome da pasta, grade/lista, compartilhar, busca e os três botões);
// grade de ícones; rodapé de 30 px (caminho e espaço livre).
Window {
    id: jan
    // em tela pequena (ou com escala alta) a janela nasce menor, para caber entre a barra (30) e a doca (131)
    width: Math.min(1040, Math.max(minimumWidth, (Screen.width || 4000) - 40))
    height: Math.min(672, Math.max(minimumHeight, (Screen.height || 4000) - 172))
    minimumWidth: 720
    minimumHeight: Math.min(420, (Screen.height || 4000) - 172)
    color: "transparent"
    flags: Qt.Window | Qt.FramelessWindowHint
    title: pasta.titulo

    property url inicial
    property var selecionarInicial: []
    signal novaJanelaPedida(url url)

    readonly property bool maximizada: visibility === Window.Maximized || visibility === Window.FullScreen
    readonly property int raio: maximizada ? 0 : Tema.raioJanela
    property string modo: Sistema.lembrado("Ver", "grade") === "lista" ? "lista" : "grade"          // grade | lista
    onModoChanged: Sistema.lembrar("Ver", modo)
    // zoom dos ícones: Ctrl + rodinha, Ctrl + mais e menos, dois dedos no touchpad ou o controle do rodapé. Vale para todas as pastas
    readonly property var tamanhos: [48, 62, 78, 100, 130, 170, 220]
    property int nivel: Math.max(0, Math.min(tamanhos.length - 1, Number(Sistema.lembrado("Zoom", 2))))
    function irParaNivel(n) {
        if (modo === "lista") { if (n > nivel) { modo = "grade"; irParaNivel(0) } return }
        if (n < 0) { modo = "lista"; return }           // menor que o menor: vira lista, como no Windows
        n = Math.min(tamanhos.length - 1, n)
        if (n === nivel) return
        grade.antesDoZoom(); nivel = n; Sistema.lembrar("Zoom", n)
    }
    property var voltarLista: []
    property var avancarLista: []
    property var aSelecionar: []           // depois de listar, escolhe estes (voltar sobe com a pasta de onde veio escolhida)
    property string aviso: ""
    property int especialInicial: 0   // aberto de fora: 1 num .zip ou programa, já mostra o que fazer com ele; 2 já mostra a folha de compactar

    // ─── arquivos compactados e programas baixados (desenho "Uso de verdade")
    property var dentroDe: ({})            // pasta onde o .zip foi aberto "por dentro" → url do .zip
    property var minhas: ({})              // tarefas que esta janela começou → { arquivo, destino, dentro }
    property string analisando: ""
    property url selecionarDepois
    property var novos: ({})               // o que esta janela extraiu ou criou agora: ganha o selo "Novo"
    readonly property var dentroAtual: {
        const k = String(pasta.url)
        for (const d in dentroDe) if (k === d || k.startsWith(d + "/")) return { pasta: d, arquivo: dentroDe[d] }
        return null
    }
    function ehCompactado(nome) { return /\.(zip|rar|7z|tar|tgz|tbz2?|txz|tzst|iso|cab|gz|bz2|xz)$/i.test(nome || "") }
    function ehPrograma(it) {
        return /\.(appimage|deb)$/i.test(it.nome || "") || ["application/x-executable", "application/x-pie-executable",
                "application/vnd.appimage", "application/x-iso9660-appimage", "application/vnd.debian.binary-package"].indexOf(it.mime) >= 0
    }
    function nomeDe(u) { const s = decodeURIComponent(String(u)); return s.substring(s.lastIndexOf("/") + 1) }
    function pastaDe(u) { const s = String(u); return s.substring(0, s.lastIndexOf("/")) }
    // (clicar de novo enquanto abre não começa outra vez; se demora, a janela diz que está abrindo)
    function analisar(u) {
        const k = String(u)
        if (analisando === k) return
        for (const id in minhas) if (minhas[id].dentro && String(minhas[id].arquivo) === k) return
        analisando = k; demorando.restart(); Sistema.analisar(u)
    }
    Timer { id: demorando; interval: 350; onTriggered: { jan.aviso = "Abrindo…"; tempoAviso.restart() } }
    function chegou() { demorando.stop(); if (aviso === "Abrindo…") aviso = "" }
    function verDentro(u) {
        const d = String(Sistema.pastaDentro(u))
        if (Sistema.existe(d) && Sistema.temAlgo(d)) { const m = dentroDe; m[d] = u; dentroDe = m; ir(d); return }
        comecar(Sistema.extrair(u, d, "", true), { arquivo: u, destino: d, dentro: true })
    }
    function extrairAqui(u) { comecar(Sistema.extrair(u, pastaDe(u), "", false), { arquivo: u, destino: pastaDe(u), dentro: false }) }
    function comecar(id, info) { const m = minhas; m[id] = info; minhas = m }
    function abrirPrograma(u) { folhaPrograma.mostrar(u) }

    Connections {
        target: Sistema
        function onRecado(texto) { if (jan.active) { jan.aviso = texto; tempoAviso.restart() } }
        function onAnalisado(u, info) {
            if (String(u) !== jan.analisando) return
            jan.analisando = ""
            if (info.tipo === "compactado") { jan.verDentro(u); return }
            jan.chegou()
            if (info.tipo === "programa") jan.abrirPrograma(u)
            else Sistema.abrir([u])
        }
        function onTarefa(id, tipo, titulo, pct, passo, estado, resultado) {
            const info = jan.minhas[id]
            if (!info) return
            if (estado === "rodando" && tipo === "dentro" && jan.aviso === "Abrindo…") tempoAviso.restart(); else jan.chegou()      // (o aviso fica até abrir ou pedir a senha)
            if (tipo === "instalar") { folhaPrograma.andamento(id, pct, passo, estado, resultado); return }
            tarefas.atualizar(id, tipo, titulo, pct, estado, resultado)
            if (estado === "rodando") return
            const m = jan.minhas; delete m[id]; jan.minhas = m
            if (estado === "senha" || estado === "senha_errada") { folhaSenha.pedir(info, estado === "senha_errada"); return }
            if (estado !== "pronto") return
            if (tipo === "dentro") { const d = jan.dentroDe; d[info.destino] = info.arquivo; jan.dentroDe = d; jan.ir(info.destino) }
            else if (resultado) {
                const u = "file://" + resultado.split("/").map(encodeURIComponent).join("/")
                const nv = jan.novos; nv[u] = true; jan.novos = nv
                if (jan.pastaDe(u) === String(pasta.url)) { jan.selecionarDepois = u; pasta.recarregar() }
            }
        }
    }

    Pasta {
        id: pasta
        onListado: {
            if (jan.aSelecionar.length) {
                const pedidos = jan.aSelecionar
                pasta.selecionarUrls(pedidos); vista.mostrar(pasta.atual); jan.aSelecionar = []
                const oque = jan.especialInicial; jan.especialInicial = 0
                if (oque === 2) folhaCompactar.mostrar(pedidos); else if (oque && pedidos.length === 1) jan.analisar(pedidos[0])
            }
        }
    }

    readonly property bool noComputador: /^computador:/.test(String(pasta.url)) && etiquetaAtual === ""      // a página dos discos
    // ─── navegação
    function ir(u, semHistorico) {
        if (!u || String(u) === "") return
        if (String(u) === String(pasta.url) && etiquetaAtual === "") return
        vista.guardarNome()
        if (!semHistorico) { voltarLista = voltarLista.concat([{ url: pasta.url, etiqueta: etiquetaAtual }]); avancarLista = [] }
        etiquetaAtual = ""; aviso = ""
        busca.text = ""
        vista.editando = -1
        pasta.url = u
    }
    property string etiquetaAtual: ""
    function irEtiqueta(e) {
        vista.guardarNome()
        voltarLista = voltarLista.concat([{ url: pasta.url, etiqueta: etiquetaAtual }]); avancarLista = []
        etiquetaAtual = e
        busca.text = ""
        pasta.mostrarEtiqueta(e)
    }
    function irPara(o) { vista.guardarNome(); if (o.etiqueta) { etiquetaAtual = o.etiqueta; pasta.mostrarEtiqueta(o.etiqueta) } else { etiquetaAtual = ""; pasta.url = o.url } }
    function voltar() {
        if (!voltarLista.length) return
        const o = voltarLista[voltarLista.length - 1]
        avancarLista = avancarLista.concat([{ url: pasta.url, etiqueta: etiquetaAtual }])
        voltarLista = voltarLista.slice(0, -1)
        aSelecionar = [pasta.url]
        irPara(o)
    }
    function avancar() {
        if (!avancarLista.length) return
        const o = avancarLista[avancarLista.length - 1]
        voltarLista = voltarLista.concat([{ url: pasta.url, etiqueta: etiquetaAtual }])
        avancarLista = avancarLista.slice(0, -1)
        irPara(o)
    }
    function subir() {
        const m = pasta.migalhas
        if (m.length > 1) { aSelecionar = [pasta.url]; ir(m[m.length - 2].url) }
    }

    function abrirIndice(i) {
        const it = pasta.item(i)
        if (!it.url) return
        if (it.ehPasta) {
            const destino = it.url
            if (modo === "grade") { abrirDepois.destino = destino; abrirDepois.restart() }   // deixa o motion da pasta tocar
            else ir(destino)
        } else if (pasta.urlsSelecionadas().length > 1 && pasta.selecionado(i)) Sistema.abrir(pasta.urlsSelecionadas())
        else if (pasta.local && (ehCompactado(it.nome) || ehPrograma(it))) analisar(it.url)
        else Sistema.abrir([it.url])
    }
    Timer { id: abrirDepois; property url destino; interval: 200; onTriggered: jan.ir(destino) }

    function renomear(i, novo) {
        const it = pasta.item(i)
        vista.editando = -1
        if (it.url && novo !== it.nome) Sistema.renomear(it.url, novo)
        vista.forceActiveFocus()
    }

    Component.onCompleted: {
        aSelecionar = selecionarInicial
        pasta.url = String(inicial) !== "" ? inicial : Sistema.lugares.inicio
        vista.forceActiveFocus()
    }
    onVisibleChanged: if (visible) Qt.callLater(() => Sistema.preparar(jan))

    Connections {
        target: Sistema
        function onCriado(u) {     // pasta nova: escolhida e já com o nome para editar
            jan.aSelecionar = []
            pasta.selecionarUrls([u])
            if (pasta.selecionados === 1) { vista.mostrar(pasta.atual); vista.editando = pasta.atual }
            else jan.novaPendente = u
        }
        function onMontado(u) { if (jan.active) jan.ir(u) }
        function onEtiquetasMudaram() { if (jan.etiquetaAtual) pasta.mostrarEtiqueta(jan.etiquetaAtual); else pasta.recarregar() }
        function onErro(t) { if (jan.active) { jan.aviso = t; tempoAviso.restart() } }
    }
    property url novaPendente
    Connections {
        target: pasta
        function onContagemMudou() {
            if (String(jan.selecionarDepois) !== "") {
                const k = pasta.indiceDe(jan.selecionarDepois)
                if (k >= 0) { jan.selecionarDepois = ""; pasta.selecionar(k, 0); vista.mostrar(k) }
            }
            if (String(jan.novaPendente) === "") return
            const i = pasta.indiceDe(jan.novaPendente)
            if (i < 0) return
            jan.novaPendente = ""
            pasta.selecionar(i, 0); vista.mostrar(i); vista.editando = i
        }
        function onErroMudou() { if (pasta.erro && pasta.contagem > 0) {      // com a pasta vazia, o erro já está escrito no meio dela
 jan.aviso = pasta.erro; tempoAviso.restart() } }
    }
    Timer { id: tempoAviso; interval: Math.max(4500, 2500 + jan.aviso.length * 60); onTriggered: jan.aviso = "" }

    // ─── menus
    function itensEtiquetas(urls) {
        return Sistema.etiquetas.map(e => ({ texto: e, cor: Sistema.corDaEtiqueta(e), acao: () => Sistema.alternarEtiqueta(urls, e) }))
    }
    function menuDoItem(i, x, y) {
        const sel = pasta.urlsSelecionadas()
        const it = pasta.item(i)
        const varios = sel.length > 1
        let l = []
        if (pasta.lixeira) {
            l = [{ texto: "Restaurar", icone: "restaurar", acao: () => Sistema.restaurar(sel) },
                 { separador: true },
                 { texto: "Apagar de vez…", icone: "lixeira", acao: () => Sistema.apagar(sel) }]
        } else {
            const apps = it.ehPasta ? [] : Sistema.appsPara(it.mime)
            l.push({ texto: "Abrir", icone: "abrir", acao: () => jan.abrirIndice(i) })
            if (!it.ehPasta && !varios && pasta.local && ehCompactado(it.nome)) {
                l.push({ texto: "Extrair aqui", icone: "extrair", acao: () => jan.extrairAqui(it.url) })
                l.push({ texto: "Extrair para…", icone: "extrairpara", acao: () => AbrirSalvar.abrir({ titulo: "Extrair para", botao: "Extrair aqui", pasta: true, em: String(pasta.url) }, (l) => jan.comecar(Sistema.extrair(it.url, l[0], "", false), { arquivo: it.url, destino: String(l[0]), dentro: false })) })
            }
            if (!it.ehPasta && !varios && pasta.local && ehPrograma(it))
                l.push({ texto: "Instalar…", icone: "instalar", acao: () => jan.abrirPrograma(it.url) })
            // programa extraído (o .desktop dele, a pasta ou o executável): entra no menu de apps e pode ir para a doca
            if (!varios && pasta.local && Sistema.podeVirarApp(it.url))
                l.push({ texto: "Adicionar aos apps", icone: "instalar", acao: () => Sistema.adicionarAosApps(it.url) })
            if (it.ehPasta) l.push({ texto: "Abrir em nova janela", icone: "janela", acao: () => jan.novaJanelaPedida(it.url) })
            else l.push({ texto: "Abrir com", icone: "abrir",
                          sub: apps.map(a => ({ texto: a.nome, acao: () => Sistema.abrirCom(sel, a.id) }))
                               .concat([{ separador: true }, { texto: "Outro app…", acao: () => Sistema.abrirCom(sel, "") }]) })
            l.push({ separador: true })
            l.push({ texto: "Mostrar informações", icone: "info", acao: () => Sistema.propriedades(sel) })
            l.push({ texto: "Renomear", icone: "renomear", apagado: varios || !it.escrevivel, acao: () => { vista.editando = i } })
            l.push({ texto: "Duplicar", icone: "duplicar", apagado: !pasta.local, acao: () => Sistema.duplicar(sel) })
            l.push({ texto: varios ? "Compactar " + sel.length + " itens…" : "Compactar…", icone: "compactar", apagado: !pasta.local || jan.dentroAtual !== null,
                     acao: () => folhaCompactar.mostrar(sel) })
            l.push({ separador: true })
            l.push({ texto: "Copiar", icone: "copiar", acao: () => Sistema.copiar(sel, false) })
            l.push({ texto: "Recortar", icone: "recortar", acao: () => Sistema.copiar(sel, true) })
            if (it.ehPasta) l.push({ texto: "Colar dentro", icone: "colar", apagado: !Sistema.podeColar, acao: () => Sistema.colar(it.url) })
            l.push({ separador: true })
            l.push({ texto: "Etiquetas", icone: "etiqueta", apagado: !pasta.local && !jan.etiquetaAtual, sub: itensEtiquetas(sel) })
            l.push({ texto: "Compartilhar", icone: "compartilhar", sub: [
                { texto: "Enviar por e-mail", acao: () => Sistema.enviarPorEmail(sel), apagado: it.ehPasta },
                { texto: "Copiar caminho", acao: () => Sistema.copiarCaminho(sel) }] })
            l.push({ separador: true })
            l.push({ texto: "Mover para a Lixeira", icone: "lixeira", acao: () => Sistema.lixeira(sel) })
        }
        Tema.pedirMenu(jan, x, y, l)
    }
    function menuDoVazio(x, y) {
        const u = pasta.url
        const ord = (t, o) => ({ texto: t, check: pasta.ordem === o, negrito: pasta.ordem === o, acao: () => pasta.ordem = o })
        let l
        if (pasta.lixeira) l = [{ texto: "Esvaziar Lixeira…", icone: "lixeira", apagado: pasta.contagem === 0, acao: () => Sistema.esvaziarLixeira() }]
        else l = [
            { texto: "Nova pasta", icone: "pasta", apagado: !pasta.local, acao: () => Sistema.novaPasta(u) },
            { texto: "Novo documento", icone: "documento", apagado: !pasta.local, sub: [
                { texto: "Texto", acao: () => Sistema.novoDocumento(u, "texto") },
                { texto: "Documento (Word)", acao: () => Sistema.novoDocumento(u, "documento") },
                { texto: "Planilha (Excel)", acao: () => Sistema.novoDocumento(u, "planilha") },
                { texto: "Apresentação (PowerPoint)", acao: () => Sistema.novoDocumento(u, "apresentacao") }] },
            { separador: true },
            { texto: "Colar", icone: "colar", apagado: !Sistema.podeColar || !pasta.local, acao: () => Sistema.colar(u) },
            { texto: Sistema.podeDesfazer ? Sistema.textoDesfazer : "Desfazer", icone: "desfazer", apagado: !Sistema.podeDesfazer, acao: () => Sistema.desfazer() },
            { separador: true },
            { texto: "Selecionar tudo", icone: "todos", apagado: pasta.contagem === 0, acao: () => pasta.selecionarTudo() },
            { texto: "Organizar por", icone: "ordenar", sub: [ord("Nome", 0), ord("Data de modificação", 1), ord("Tamanho", 2), ord("Tipo", 3)] },
            { texto: jan.modo === "grade" ? "Ver como lista" : "Ver como ícones", icone: jan.modo === "grade" ? "lista" : "grade", acao: () => jan.modo = jan.modo === "grade" ? "lista" : "grade" },
            { texto: "Tamanho dos ícones", icone: "busca", sub: [["Pequenos", 0], ["Normais", 2], ["Grandes", 4], ["Enormes", 6]].map((x) => ({ texto: x[0], check: jan.modo === "grade" && (jan.nivel === x[1] || (x[1] < 6 && jan.nivel === x[1] + 1)), acao: () => { jan.modo = "grade"; jan.irParaNivel(x[1]) } })) },
            { texto: pasta.ocultos ? "Esconder itens ocultos" : "Mostrar itens ocultos", icone: "olho", acao: () => pasta.ocultos = !pasta.ocultos },
            { separador: true },
            { texto: "Abrir no Terminal", icone: "terminal", apagado: !pasta.local, acao: () => Sistema.abrirTerminal(u) },
            { texto: "Mostrar informações", icone: "info", apagado: !pasta.local, acao: () => Sistema.propriedades([u]) }]
        Tema.pedirMenu(jan, x, y, l)
    }

    // ─── teclado
    property string digitado: ""
    Timer { id: limparDigitado; interval: 900; onTriggered: jan.digitado = "" }
    function mover(delta, shift) {
        const n = pasta.contagem
        if (!n) return
        let i = pasta.atual < 0 ? 0 : Math.max(0, Math.min(n - 1, pasta.atual + delta))
        if (pasta.atual < 0 && delta < 0) i = n - 1
        pasta.selecionar(i, shift ? 2 : 0)
        vista.mostrar(i)
    }
    // em "Este computador" vale o disco ou a pasta escolhida ali (o disco da Athena, e não a pasta da pessoa)
    readonly property var noPc: noComputador ? computador.escolhido : null
    function informar() { if (noComputador) { if (noPc && noPc.montado) Sistema.propriedades([noPc.total !== undefined && !noPc.udi ? "file:///" : noPc.url]) } else Sistema.propriedades(pasta.selecionados ? pasta.urlsSelecionadas() : [pasta.url]) }
    function abrirEscolhido() { if (noComputador) { if (noPc) computador.abrirDisco(noPc) } else if (pasta.atual >= 0) abrirIndice(pasta.atual) }
    function tecla(e) {
        const ctrl = e.modifiers & Qt.ControlModifier, shift = e.modifiers & Qt.ShiftModifier, alt = e.modifiers & Qt.AltModifier
        const cols = jan.modo === "grade" ? grade.colunas : 1
        const sel = pasta.urlsSelecionadas()
        if (ctrl) {      // atalhos (também estão no menu do app; aqui valem mesmo sem o menu global)
            const k = e.key
            if (k === Qt.Key_C && alt && !jan.noComputador) Sistema.copiarCaminho(sel.length ? sel : [pasta.url])
            else if (k === Qt.Key_C) Sistema.copiar(sel, false)
            else if (k === Qt.Key_X) Sistema.copiar(sel, true)
            else if (k === Qt.Key_V) { if (pasta.local) Sistema.colar(pasta.url) }
            else if (k === Qt.Key_A) pasta.selecionarTudo()
            else if (k === Qt.Key_Z) Sistema.desfazer()
            else if (k === Qt.Key_N && shift) { if (pasta.local) Sistema.novaPasta(pasta.url) }
            else if (k === Qt.Key_N) jan.novaJanelaPedida(pasta.url)
            else if (k === Qt.Key_H) pasta.ocultos = !pasta.ocultos
            else if (k === Qt.Key_Plus || k === Qt.Key_Equal) jan.irParaNivel(jan.nivel + 1)
            else if (k === Qt.Key_Minus) jan.irParaNivel(jan.nivel - 1)
            else if (k === Qt.Key_0) { jan.modo = "grade"; jan.irParaNivel(2) }
            else if (k === Qt.Key_1) jan.modo = "grade"
            else if (k === Qt.Key_2) jan.modo = "lista"
            else if (k === Qt.Key_F) { busca.forceActiveFocus(); busca.selectAll() }
            else if (k === Qt.Key_L) { busca.text = ""; busca.irPara = true; busca.forceActiveFocus() }
            else if (k === Qt.Key_W) jan.close()
            else if (k === Qt.Key_M) jan.showMinimized()
            else if (k === Qt.Key_D) { if (pasta.local) Sistema.duplicar(sel) }
            else if (k === Qt.Key_Down || k === Qt.Key_O) abrirEscolhido()
            else if (k === Qt.Key_Up) subir()
            else return
            e.accepted = true
            return
        }
        if (alt && (e.key === Qt.Key_Return || e.key === Qt.Key_Enter)) { jan.informar(); e.accepted = true; return }
        if (alt && e.key === Qt.Key_Home) { ir(Sistema.lugares.inicio); e.accepted = true; return }
        switch (e.key) {
        case Qt.Key_Right: if (alt) { avancar(); break } mover(jan.modo === "grade" ? 1 : 0, shift); break
        case Qt.Key_Left: if (alt) { voltar(); break } mover(jan.modo === "grade" ? -1 : 0, shift); break
        case Qt.Key_Down: mover(cols, shift); break
        case Qt.Key_Up: if (alt) { subir(); break } mover(-cols, shift); break
        case Qt.Key_Home: pasta.selecionar(0, shift ? 2 : 0); vista.mostrar(0); break
        case Qt.Key_End: pasta.selecionar(pasta.contagem - 1, shift ? 2 : 0); vista.mostrar(pasta.contagem - 1); break
        case Qt.Key_Return: case Qt.Key_Enter: if (pasta.atual >= 0) abrirIndice(pasta.atual); break
        case Qt.Key_Backspace: voltar(); break
        case Qt.Key_F2: if (sel.length === 1 && pasta.atual >= 0) vista.editando = pasta.atual; break
        case Qt.Key_F5: pasta.recarregar(); break
        case Qt.Key_Delete:
            if (pasta.lixeira || shift) Sistema.apagar(sel); else Sistema.lixeira(sel)
            break
        case Qt.Key_Escape: pasta.limparSelecao(); busca.text = ""; break
        default:
            if (!ctrl && !alt && e.text && e.text.trim().length === 1) {   // digitar o começo do nome vai até ele
                digitado += e.text; limparDigitado.restart()
                const i = pasta.indicePorInicio(digitado, digitado.length > 1 ? pasta.atual - 1 : pasta.atual)
                if (i >= 0) { pasta.selecionar(i, 0); vista.mostrar(i) }
                break
            }
            return
        }
        e.accepted = true
    }

    // ─── atalhos (também no menu do app, na barra do topo)
    Plataforma.MenuBar {
        Plataforma.Menu {
            title: "Arquivo"
            Plataforma.MenuItem { text: "Nova janela"; shortcut: "Ctrl+N"; onTriggered: jan.novaJanelaPedida(pasta.url) }
            Plataforma.MenuItem { text: "Nova pasta"; shortcut: "Ctrl+Shift+N"; enabled: pasta.local; onTriggered: Sistema.novaPasta(pasta.url) }
            Plataforma.MenuItem { text: "Abrir"; shortcut: "Ctrl+O"; enabled: jan.noComputador ? !!jan.noPc : pasta.atual >= 0; onTriggered: jan.abrirEscolhido() }
            Plataforma.MenuSeparator {}
            Plataforma.MenuItem { text: "Mostrar informações"; shortcut: "Alt+Enter"; enabled: jan.noComputador ? !!jan.noPc && !!jan.noPc.montado : pasta.selecionados > 0; onTriggered: jan.informar() }
            Plataforma.MenuItem { text: "Renomear"; enabled: pasta.selecionados === 1; onTriggered: vista.editando = pasta.atual }
            Plataforma.MenuItem { text: "Duplicar"; shortcut: "Ctrl+D"; enabled: pasta.selecionados > 0 && pasta.local; onTriggered: Sistema.duplicar(pasta.urlsSelecionadas()) }
            Plataforma.MenuItem { text: "Mover para a Lixeira"; enabled: pasta.selecionados > 0 && !pasta.lixeira; onTriggered: Sistema.lixeira(pasta.urlsSelecionadas()) }
            Plataforma.MenuItem { text: "Esvaziar Lixeira…"; onTriggered: Sistema.esvaziarLixeira() }
            Plataforma.MenuItem { text: "Abrir no Terminal"; enabled: jan.noComputador ? !!jan.noPc && !!jan.noPc.montado : pasta.local; onTriggered: Sistema.abrirTerminal(jan.noComputador ? jan.noPc.url : pasta.url) }
            Plataforma.MenuSeparator {}
            Plataforma.MenuItem { text: "Fechar janela"; shortcut: StandardKey.Close; onTriggered: jan.close() }
        }
        Plataforma.Menu {
            title: "Editar"
            Plataforma.MenuItem { text: Sistema.podeDesfazer ? Sistema.textoDesfazer : "Desfazer"; shortcut: StandardKey.Undo; enabled: Sistema.podeDesfazer; onTriggered: Sistema.desfazer() }
            Plataforma.MenuSeparator {}
            Plataforma.MenuItem { text: "Recortar"; shortcut: StandardKey.Cut; enabled: pasta.selecionados > 0 && !busca.activeFocus; onTriggered: Sistema.copiar(pasta.urlsSelecionadas(), true) }
            Plataforma.MenuItem { text: "Copiar"; shortcut: StandardKey.Copy; enabled: pasta.selecionados > 0 && !busca.activeFocus; onTriggered: Sistema.copiar(pasta.urlsSelecionadas(), false) }
            Plataforma.MenuItem { text: "Colar"; shortcut: StandardKey.Paste; enabled: Sistema.podeColar && pasta.local && !busca.activeFocus; onTriggered: Sistema.colar(pasta.url) }
            Plataforma.MenuItem { text: "Selecionar tudo"; shortcut: StandardKey.SelectAll; enabled: !busca.activeFocus && !jan.noComputador; onTriggered: pasta.selecionarTudo() }
            Plataforma.MenuSeparator {}
            Plataforma.MenuItem { text: "Buscar"; shortcut: StandardKey.Find; onTriggered: { busca.forceActiveFocus(); busca.selectAll() } }
            Plataforma.MenuItem { text: "Copiar caminho"; shortcut: "Ctrl+Alt+C"; enabled: !jan.noComputador; onTriggered: Sistema.copiarCaminho(pasta.selecionados ? pasta.urlsSelecionadas() : [pasta.url]) }
        }
        Plataforma.Menu {
            title: "Ver"
            Plataforma.MenuItem { text: "Como ícones"; shortcut: "Ctrl+1"; enabled: !jan.noComputador; checkable: true; checked: jan.modo === "grade"; onTriggered: jan.modo = "grade" }
            Plataforma.MenuItem { text: "Como lista"; shortcut: "Ctrl+2"; enabled: !jan.noComputador; checkable: true; checked: jan.modo === "lista"; onTriggered: jan.modo = "lista" }
            Plataforma.MenuSeparator {}
            Plataforma.MenuItem { text: "Ordenar por nome"; enabled: !jan.noComputador; checkable: true; checked: pasta.ordem === 0; onTriggered: pasta.ordem = 0 }
            Plataforma.MenuItem { text: "Ordenar por data"; enabled: !jan.noComputador; checkable: true; checked: pasta.ordem === 1; onTriggered: pasta.ordem = 1 }
            Plataforma.MenuItem { text: "Ordenar por tamanho"; enabled: !jan.noComputador; checkable: true; checked: pasta.ordem === 2; onTriggered: pasta.ordem = 2 }
            Plataforma.MenuItem { text: "Ordenar por tipo"; enabled: !jan.noComputador; checkable: true; checked: pasta.ordem === 3; onTriggered: pasta.ordem = 3 }
            Plataforma.MenuSeparator {}
            Plataforma.MenuItem { text: "Mostrar itens ocultos"; shortcut: "Ctrl+H"; checkable: true; checked: pasta.ocultos; onTriggered: pasta.ocultos = !pasta.ocultos }
            Plataforma.MenuItem { text: "Recarregar"; shortcut: "F5"; onTriggered: pasta.recarregar() }
        }
        Plataforma.Menu {
            title: "Ir"
            Plataforma.MenuItem { text: "Voltar"; shortcut: "Alt+Left"; enabled: jan.voltarLista.length > 0; onTriggered: jan.voltar() }
            Plataforma.MenuItem { text: "Avançar"; shortcut: "Alt+Right"; enabled: jan.avancarLista.length > 0; onTriggered: jan.avancar() }
            Plataforma.MenuItem { text: "Pasta de cima"; shortcut: "Alt+Up"; enabled: pasta.migalhas.length > 1; onTriggered: jan.subir() }
            Plataforma.MenuSeparator {}
            Plataforma.MenuItem { text: "Recentes"; onTriggered: jan.ir(Sistema.lugares.recentes) }
            Plataforma.MenuItem { text: "Pasta pessoal"; shortcut: "Alt+Home"; onTriggered: jan.ir(Sistema.lugares.inicio) }
            Plataforma.MenuItem { text: "Área de trabalho"; onTriggered: jan.ir(Sistema.lugares.mesa) }
            Plataforma.MenuItem { text: "Documentos"; onTriggered: jan.ir(Sistema.lugares.documentos) }
            Plataforma.MenuItem { text: "Downloads"; onTriggered: jan.ir(Sistema.lugares.downloads) }
            Plataforma.MenuItem { text: "Este computador"; onTriggered: jan.ir(Sistema.lugares.computador) }
            Plataforma.MenuItem { text: "Lixeira"; onTriggered: jan.ir(Sistema.lugares.lixeira) }
            Plataforma.MenuSeparator {}
            Plataforma.MenuItem { text: "Ir para a pasta…"; shortcut: "Ctrl+L"; onTriggered: { busca.text = ""; busca.irPara = true; busca.forceActiveFocus() } }
        }
        Plataforma.Menu {
            title: "Janela"
            Plataforma.MenuItem { text: "Minimizar"; shortcut: "Ctrl+M"; onTriggered: jan.showMinimized() }
            Plataforma.MenuItem { text: jan.maximizada ? "Restaurar" : "Ampliar"; onTriggered: jan.maximizada ? jan.showNormal() : jan.showMaximized() }
        }
    }

    // botão do cabeçalho: 30 × 28, cantos 8, ícone 17 em cinza
    component BotaoBarra: Rectangle {
        id: bb
        property string icone
        property string dica: ({ voltar: "Voltar", avancar: "Avançar", grade: "Como ícones", lista: "Como lista", compartilhar: "Compartilhar", organizar: "Organizar", ordenar: "Ordenar" })[icone] || ""
        property bool ativo: true
        signal clicado()
        width: 30; height: 28; radius: 8
        color: mbb.containsMouse && ativo ? Tema.passar : "transparent"
        opacity: ativo ? 1 : .4
        Simbolo { x: Math.round((parent.width - 17) / 2); y: Math.ceil((parent.height - 17) / 2); nome: bb.icone; tamanho: 17; cor: Tema.tx2 }
        Toque { id: mbb; anchors.fill: parent; hoverEnabled: true; enabled: bb.ativo; cursorShape: Qt.ArrowCursor; onClicked: bb.clicado() }
    }


    // ─── corpo
    Rectangle {
        id: corpo
        anchors.fill: parent
        radius: jan.raio
        color: Tema.conteudo
        clip: false

        Lateral {
            id: lateral
            width: Tema.larguraLateral
            anchors { left: parent.left; top: parent.top; bottom: parent.bottom }
            topLeftRadius: jan.raio
            bottomLeftRadius: jan.raio
            atual: pasta.url
            etiquetaAtual: jan.etiquetaAtual
            onIr: (u) => jan.ir(u)
            onIrEtiqueta: (e) => jan.irEtiqueta(e)
            onMenuDe: (o, x, y) => {
                const l = []
                if (o.tipo === "etiqueta") l.push({ texto: "Ver os arquivos", icone: "abrir", acao: () => jan.irEtiqueta(o.texto) })
                else if (o.tipo === "aparelho" && !o.montado) l.push({ texto: "Abrir", icone: "abrir", acao: () => Sistema.montar(o.udi) })
                else {
                    l.push({ texto: "Abrir", icone: "abrir", acao: () => jan.ir(o.url) }, { texto: "Abrir em nova janela", icone: "janela", acao: () => jan.novaJanelaPedida(o.url) })
                    if (/^file:/.test(String(o.url))) l.push({ separador: true }, { texto: "Abrir no Terminal", icone: "terminal", acao: () => Sistema.abrirTerminal(o.url) }, { texto: "Mostrar informações", icone: "info", acao: () => Sistema.propriedades([o.url]) })
                    if (o.tipo === "aparelho") l.push({ separador: true }, { texto: "Ejetar", icone: "disco", acao: () => Sistema.ejetar(o.udi) })
                }
                const p = mapToItem(corpo, x, y); Tema.pedirMenu(jan, p.x, p.y, l)
            }
            onSoltarEm: (urls, destino, copiar) => Sistema.soltar(urls, destino, copiar)
        }

        Item {
            id: direita
            anchors { left: lateral.right; right: parent.right; top: parent.top; bottom: parent.bottom }

            // ─── cabeçalho (52 px): 12 px à esquerda, 14 à direita, 4 entre os botões
            Item {
                id: cabecalho
                anchors { left: parent.left; right: parent.right; top: parent.top }
                height: 52
                Rectangle { anchors { left: parent.left; right: parent.right; bottom: parent.bottom } height: 1; color: Tema.linha }
                MouseArea {
                    anchors.fill: parent
                    onPressed: (e) => { px = e.x; py = e.y; indo = false }
                    onPositionChanged: (e) => { if (!indo && Math.abs(e.x - px) + Math.abs(e.y - py) > 5) { indo = true; Sistema.moverJanela(jan) } }
                    property real px: 0; property real py: 0; property bool indo: false
                    onDoubleClicked: jan.maximizada ? jan.showNormal() : jan.showMaximized()
                }

                Row {
                    x: 12
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 4
                    BotaoBarra { icone: "voltar"; ativo: jan.voltarLista.length > 0; onClicado: jan.voltar() }
                    BotaoBarra { icone: "avancar"; ativo: jan.avancarLista.length > 0; onClicado: jan.avancar() }
                    Text {
                        id: tituloPasta
                        anchors.verticalCenter: parent.verticalCenter
                        anchors.verticalCenterOffset: 1   // o navegador põe a linha da Inter 1 px abaixo da conta do Qt
                        leftPadding: 6
                        width: Math.min(implicitWidth, Math.max(90, direita.width - (jan.noComputador ? 360 : 340 + caixaBusca.width)))
                        text: pasta.titulo
                        elide: Text.ElideRight
                        font { family: Tema.fonte; pixelSize: 15; weight: 650 }
                        color: Tema.tx
                    }
                }

                Row {
                    anchors { right: parent.right; rightMargin: 14; verticalCenter: parent.verticalCenter }
                    spacing: 4
                    // grade / lista: 2 px por dentro, cantos 9; botões de 32 × 24 (o ativo com fundo e sombra)
                    Rectangle {
                        visible: !jan.noComputador
                        anchors.verticalCenter: parent.verticalCenter
                        width: 68; height: 28; radius: 9
                        color: Tema.seg
                        Repeater {
                            model: [{ m: "grade", i: "grade" }, { m: "lista", i: "lista" }]
                            delegate: Rectangle {
                                required property var modelData
                                required property int index
                                x: 2 + index * 32; y: 2
                                width: 32; height: 24; radius: 7
                                readonly property bool ativo: jan.modo === modelData.m
                                color: ativo ? Tema.segAtivo : "transparent"
                                // sombra 0 1px 2px rgba(0,0,0,.12)
                                Rectangle { visible: parent.ativo; z: -1; x: 0; y: 1; width: parent.width; height: parent.height; radius: 7; color: Qt.rgba(0, 0, 0, .12) }
                                Rectangle { visible: parent.ativo; z: -1; x: 3; y: parent.height + 1; width: parent.width - 6; height: 1; color: Qt.rgba(0, 0, 0, .03) }
                                Simbolo { x: Math.round((parent.width - 15) / 2); y: Math.ceil((parent.height - 15) / 2); nome: modelData.i; tamanho: 15; cor: parent.ativo ? Tema.tx : Tema.tx2 }
                                MouseArea { anchors.fill: parent; onClicked: jan.modo = modelData.m }
                            }
                        }
                    }
                    BotaoBarra {
                        id: botaoCompartilhar
                        visible: !jan.noComputador
                        anchors.verticalCenter: parent.verticalCenter
                        icone: "compartilhar"
                        ativo: pasta.selecionados > 0 && pasta.local
                        onClicado: {
                            const p = mapToItem(corpo, 0, height + 4), sel = pasta.urlsSelecionadas()
                            Tema.pedirMenu(jan, p.x, p.y, [
                                { texto: "Enviar por e-mail", icone: "compartilhar", acao: () => Sistema.enviarPorEmail(sel) },
                                { texto: "Copiar caminho", icone: "copiar", acao: () => Sistema.copiarCaminho(sel) }])
                        }
                    }
                    // busca: 180 × 28, cantos 8, 6 px antes e 10 depois; lupa 13, 7 px
                    Item { width: 2; height: 1 }
                    Rectangle {
                        id: caixaBusca
                        anchors.verticalCenter: parent.verticalCenter
                        width: direita.width < 640 ? 120 : 180; height: 28; radius: 8
                        color: Tema.seg
                        border { width: busca.activeFocus ? 1.5 : 0; color: Qt.rgba(Tema.destaque.r, Tema.destaque.g, Tema.destaque.b, .6) }
                        Simbolo { id: lupa; x: 9; y: Math.ceil((parent.height - 13) / 2); nome: "busca"; tamanho: 13; cor: Tema.tx3 }
                        TextInput {
                            id: busca
                            activeFocusOnTab: true
                            property bool irPara: false
                            anchors { left: lupa.right; leftMargin: 7; right: parent.right; rightMargin: 9; verticalCenter: parent.verticalCenter; verticalCenterOffset: 1 }
                            font { family: Tema.fonte; pixelSize: 13 }
                            color: Tema.tx
                            selectionColor: Tema.destaque
                            selectedTextColor: "#FFFFFF"
                            clip: true
                            onTextChanged: if (!irPara) pasta.filtro = text
                            onActiveFocusChanged: if (!activeFocus) irPara = false
                            Text {
                                anchors.fill: parent
                                verticalAlignment: Text.AlignVCenter
                                text: busca.irPara ? "Ir para…" : "Buscar"
                                font: busca.font
                                color: Tema.tx3
                                visible: !busca.text
                            }
                            // Enter: busca em todas as subpastas (ou vai para o endereço digitado)
                            Keys.onReturnPressed: {
                                if (irPara) { const u = Sistema.paraUrl(text); irPara = false; text = ""; jan.ir(u); vista.forceActiveFocus(); return }
                                if (!text.trim()) return
                                const base = pasta.local ? pasta.url : Sistema.lugares.inicio
                                jan.ir("filenamesearch:?search=" + encodeURIComponent(text.trim()) + "&url=" + encodeURIComponent(base) + "&checkContent=no")
                                vista.forceActiveFocus()
                            }
                            Keys.onEscapePressed: { text = ""; irPara = false; vista.forceActiveFocus() }
                            Keys.onDownPressed: vista.forceActiveFocus()
                        }
                    }
                    Item { width: 6; height: 1 }
                    // amarelo minimiza, verde amplia, vermelho fecha (13 px, 8 entre eles)
                    Row {
                        id: botoes
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 8
                        Repeater {
                            model: [{ cor: "#FEBC2E", acao: "min" }, { cor: "#28C840", acao: "max" }, { cor: "#FF5F57", acao: "fechar" }]
                            delegate: Rectangle {
                                required property var modelData
                                width: 13; height: 13; radius: 6.5
                                color: jan.active || mb.containsMouse ? modelData.cor : Tema.escuro ? "#4B4E59" : "#D2D4DA"
                                border { width: 1; color: Qt.rgba(0, 0, 0, .06) }
                                Rectangle { anchors.fill: parent; radius: width / 2; color: "#000"; opacity: mb.containsMouse ? (mb.pressed ? .22 : .1) : 0 }
                                MouseArea {
                                    id: mb
                                    anchors { fill: parent; leftMargin: -4; rightMargin: -4; topMargin: -10; bottomMargin: -10 }
                                    hoverEnabled: true
                                    onClicked: modelData.acao === "min" ? jan.showMinimized()
                                             : modelData.acao === "max" ? (jan.maximizada ? jan.showNormal() : jan.showMaximized())
                                             : jan.close()
                                }
                            }
                        }
                    }
                }
            }

            // ─── faixa do .zip aberto por dentro: "fotos.zip é um arquivo compactado" + Extrair tudo
            Item {
                id: faixaDentro
                anchors { left: parent.left; right: parent.right; top: cabecalho.bottom }
                height: jan.dentroAtual ? 74 : 0
                clip: true
                Rectangle {
                    visible: jan.dentroAtual !== null
                    anchors { fill: parent; leftMargin: 26; rightMargin: 26; topMargin: 16; bottomMargin: 0 }
                    radius: 12
                    color: Tema.escuro ? "#262830" : "#F5F5F7"
                    border { width: 1; color: Tema.contorno }
                    Rectangle {
                        id: quadDentro
                        x: 14; anchors.verticalCenter: parent.verticalCenter
                        width: 30; height: 30; radius: 8; color: "#8E8E93"
                        Simbolo { anchors.centerIn: parent; nome: "compactar"; tamanho: 18; cor: "#FFFFFF" }
                    }
                    Column {
                        anchors { left: quadDentro.right; leftMargin: 12; right: botaoTudo.left; rightMargin: 12; verticalCenter: parent.verticalCenter }
                        spacing: 2
                        Text { width: parent.width; elide: Text.ElideRight; text: jan.dentroAtual ? jan.nomeDe(jan.dentroAtual.arquivo) + " é um arquivo compactado" : ""
                               font { family: Tema.fonte; pixelSize: 13; weight: 600 } color: Tema.tx }
                        Texto { width: parent.width; elide: Text.ElideRight; tamanho: 12; cor: Tema.tx2
                                text: "Você está vendo o que tem dentro. Para editar ou usar os arquivos, extraia primeiro." }
                    }
                    BotaoFolha {
                        id: botaoTudo
                        anchors { right: parent.right; rightMargin: 14; verticalCenter: parent.verticalCenter }
                        texto: "Extrair tudo"; principal: true
                        onClicado: jan.extrairAqui(jan.dentroAtual.arquivo)
                    }
                }
            }

            // ─── conteúdo
            FocusScope {
                id: area
                anchors { left: parent.left; right: parent.right; top: faixaDentro.bottom; bottom: rodape.top }
                Keys.onPressed: (e) => jan.tecla(e)
                // chegando pelo Tab, o primeiro item já fica escolhido (dá para ver onde o teclado está)
                Item { id: portaVista; activeFocusOnTab: !jan.noComputador; onActiveFocusChanged: if (activeFocus) { vista.forceActiveFocus(); if (pasta.atual < 0 && pasta.contagem > 0) pasta.selecionar(0, 0) } }
                Keys.onBacktabPressed: portaVista.nextItemInFocusChain(false).forceActiveFocus(Qt.BacktabFocusReason)

                Computador {
                    id: computador
                    anchors.fill: parent
                    visible: jan.noComputador
                    dica: jan.noComputador && !busca.irPara ? busca.text.trim() : ""
                    onIr: (u) => jan.ir(u)
                    onTrancado: (d) => folhaDisco.pedir({ arquivo: d.nome, udi: d.udi }, false)
                    onSoltarEm: (urls, destino, copiar) => Sistema.soltar(urls, destino, copiar)
                    onMenuDe: (d, de, x, y) => {
                        const l = [{ texto: d.trancado ? "Destrancar…" : "Abrir", icone: "abrir", acao: () => abrirDisco(d) }]
                        if (d.montado) l.push({ texto: "Abrir em nova janela", icone: "janela", acao: () => jan.novaJanelaPedida(d.url) }, { separador: true }, { texto: "Abrir no Terminal", icone: "terminal", acao: () => Sistema.abrirTerminal(d.url) })
                        if (d.montado && d.ejetavel) l.push({ texto: "Ejetar", icone: "disco", acao: () => Sistema.ejetar(d.udi) })
                        if (d.montado) l.push({ separador: true }, { texto: "Mostrar informações", icone: "info", acao: () => Sistema.propriedades([d.total !== undefined && !d.udi ? "file:///" : d.url]) })        // (o disco da Athena, e não a pasta da pessoa)
                        const p = de.mapToItem(corpo, x, y); Tema.pedirMenu(jan, p.x, p.y, l)
                    }
                }
                Grade {
                    id: grade
                    anchors.fill: parent
                    visible: jan.modo === "grade" && !jan.noComputador
                    focus: jan.modo === "grade"
                    model: jan.modo === "grade" ? pasta : null
                    pasta: pasta
                    novos: jan.novos
                    tam: jan.tamanhos[jan.nivel]
                    onZoom: (p) => jan.irParaNivel(jan.nivel + p)
                    onAbrirItem: (i) => jan.abrirIndice(i)
                    onMenuItem: (i, x, y) => { const p = mapToItem(corpo, x, y); jan.menuDoItem(i, p.x, p.y) }
                    onMenuVazio: (x, y) => { const p = mapToItem(corpo, x, y); jan.menuDoVazio(p.x, p.y) }
                    onRenomear: (i, novo) => jan.renomear(i, novo)
                    onSoltarEm: (urls, destino, copiar) => Sistema.soltar(urls, destino, copiar)
                }
                Lista {
                    id: lista
                    anchors.fill: parent
                    visible: jan.modo === "lista" && !jan.noComputador
                    focus: jan.modo === "lista"
                    model: jan.modo === "lista" ? pasta : null
                    pasta: pasta
                    onZoom: (p) => jan.irParaNivel(jan.nivel + p)
                    onAbrirItem: (i) => jan.abrirIndice(i)
                    onMenuItem: (i, x, y) => { const p = mapToItem(corpo, x, y); jan.menuDoItem(i, p.x, p.y) }
                    onMenuVazio: (x, y) => { const p = mapToItem(corpo, x, y); jan.menuDoVazio(p.x, p.y) }
                    onRenomear: (i, novo) => jan.renomear(i, novo)
                    onSoltarEm: (urls, destino, copiar) => Sistema.soltar(urls, destino, copiar)
                }

                // pasta vazia / sem resultado / carregando
                Text {
                    anchors.centerIn: parent
                    visible: pasta.contagem === 0 && !pasta.carregando && !jan.noComputador
                    text: pasta.erro ? pasta.erro : (pasta.filtro ? "Nada com “" + pasta.filtro + "” aqui" : (pasta.lixeira ? "A Lixeira está vazia" : "Pasta vazia"))
                    font { family: Tema.fonte; pixelSize: 13 }
                    color: Tema.tx3
                }
            }

            // ─── rodapé (30 px): caminho à esquerda (clicável), contagem e espaço livre à direita; 11,5 px
            Item {
                id: rodape
                anchors { left: parent.left; right: parent.right; bottom: parent.bottom }
                height: 30
                Rectangle { anchors { left: parent.left; right: parent.right; top: parent.top } height: 1; color: Tema.linha }
                Texto {
                    x: 16
                    anchors.verticalCenter: parent.verticalCenter
                    visible: jan.dentroAtual !== null
                    tamanho: 11.5
                    cor: Tema.tx3
                    text: jan.dentroAtual ? "Este computador › " + decodeURIComponent(jan.pastaDe(jan.dentroAtual.arquivo)).replace(/^file:\/\//, "").split("/").filter(x => x).slice(-2).join(" › ")
                                            + " › " + jan.nomeDe(jan.dentroAtual.arquivo) : ""
                }
                // sem lugar para o caminho todo, some o começo dele
                Texto { x: 16; anchors.verticalCenter: parent.verticalCenter; visible: caminhoPe.visible && caminhoPe.corta; text: "…"; tamanho: 11.5; cor: Tema.tx3 }
                Item {
                    id: caminhoPe
                    readonly property real cabe: (jan.noComputador ? rodape.width : quantosPe.x) - 16 - 16
                    readonly property bool corta: migas.width > cabe
                    x: corta ? 28 : 16; width: Math.max(0, corta ? cabe - 12 : migas.width); height: parent.height; clip: true
                    visible: jan.dentroAtual === null
                Row {
                    id: migas
                    x: caminhoPe.corta ? caminhoPe.width - width : 0
                    anchors.verticalCenter: parent.verticalCenter
                    Repeater {
                        model: pasta.migalhas
                        delegate: Row {
                            required property var modelData
                            required property int index
                            Texto {
                                visible: index > 0
                                text: " › "
                                tamanho: 11.5
                                cor: Tema.tx3
                            }
                            Texto {
                                text: modelData.nome
                                tamanho: 11.5
                                cor: mm.containsMouse ? Tema.tx2 : Tema.tx3
                                MouseArea { id: mm; anchors.fill: parent; hoverEnabled: true; onClicked: jan.ir(modelData.url) }
                            }
                        }
                    }
                }
                }
                Zoom {
                    id: controle
                    visible: !jan.noComputador
                    anchors { right: parent.right; rightMargin: 12; verticalCenter: parent.verticalCenter }
                    niveis: jan.tamanhos.length; nivel: jan.modo === "lista" ? -1 : jan.nivel
                    onEscolhido: (n) => { if (jan.modo === "lista") jan.modo = "grade"; jan.irParaNivel(n) }
                }
                Texto {
                    id: quantosPe
                    anchors { right: controle.left; rightMargin: 14; verticalCenter: parent.verticalCenter }
                    tamanho: 11.5
                    cor: Tema.tx3
                    visible: !jan.noComputador
                    text: {
                        const n = pasta.contagem
                        let t = n + (n === 1 ? " item" : " itens")      // como no desenho (mesmo com item escolhido)
                        if (pasta.espacoLivre) t += " · " + pasta.espacoLivre
                        return t
                    }
                }
            }
        }

        // aviso curto (erro de operação), em cima do rodapé
        Rectangle {
            visible: jan.aviso !== ""
            anchors { horizontalCenter: direita.horizontalCenter; bottom: parent.bottom; bottomMargin: 44 }
            width: Math.min(direita.width - 40, 620, avisoTexto.implicitWidth + 28)
            height: Math.max(32, avisoTexto.height + 14); radius: 10
            color: Tema.menuFundo
            border { width: 1; color: Tema.contorno }
            Text {
                id: avisoTexto
                anchors.centerIn: parent
                width: parent.width - 28
                horizontalAlignment: Text.AlignHCenter
                wrapMode: Text.Wrap; maximumLineCount: 4; elide: Text.ElideRight      // o recado inteiro, em mais de uma linha se precisar
                text: jan.aviso
                font { family: Tema.fonte; pixelSize: 13 }
                color: Tema.tx
            }
            MouseArea { anchors.fill: parent; onClicked: jan.aviso = "" }
        }

        Tarefas { id: tarefas; janela: jan }
        FolhaCompactar { id: folhaCompactar; onCompactar: (urls, nome, forma, senha) => jan.comecar(Sistema.compactar(urls, nome, forma, senha), { arquivo: urls[0], destino: pasta.url }) }
        FolhaSenha {
            id: folhaSenha
            onTentar: (info, senha) => jan.comecar(Sistema.extrair(info.arquivo, info.destino, senha, info.dentro), info)
        }
        FolhaSenha {
            id: folhaDisco
            explica: "É a senha que trancou o disco."; botao: "Abrir"
            onTentar: (info, senha) => Sistema.destrancar(info.udi, senha)
            Connections { target: Sistema; function onSenhaErrada(udi) { if (udi === folhaDisco.info.udi) folhaDisco.pedir(folhaDisco.info, true) } }
        }
        FolhaPrograma { id: folhaPrograma; janela: jan }
        // com uma folha aberta, minimizar, ampliar e fechar continuam valendo: ficam por cima do véu
        BotoesJanela {
            z: 950; visible: jan.folhaAberta !== null; janela: jan
            x: { void jan.width; return visible ? botoes.mapToItem(parent, 0, 0).x : 0 } y: { void jan.height; return visible ? botoes.mapToItem(parent, 0, 0).y : 0 }
        }
        MenuFlutuante { id: menu }
    }
    readonly property Item folhaAberta: [folhaCompactar, folhaSenha, folhaDisco, folhaPrograma].find((x) => x.visible) || null
    onClosing: (e) => { if (folhaAberta && folhaAberta.fechavel && !folhaAberta.podeSair()) e.accepted = false; else vista.guardarNome() }

    readonly property var vista: jan.modo === "grade" ? grade : lista

    // ─── bordas para redimensionar (a janela não tem moldura do sistema)
    Repeater {
        model: jan.maximizada ? [] : [
            { b: Qt.LeftEdge, x: 0, y: 12, w: 5, h: -24, c: Qt.SizeHorCursor }, { b: Qt.RightEdge, x: -5, y: 12, w: 5, h: -24, c: Qt.SizeHorCursor },
            { b: Qt.TopEdge, x: 12, y: 0, w: -24, h: 5, c: Qt.SizeVerCursor }, { b: Qt.BottomEdge, x: 12, y: -5, w: -24, h: 5, c: Qt.SizeVerCursor },
            { b: Qt.TopEdge | Qt.LeftEdge, x: 0, y: 0, w: 12, h: 12, c: Qt.SizeFDiagCursor }, { b: Qt.BottomEdge | Qt.RightEdge, x: -12, y: -12, w: 12, h: 12, c: Qt.SizeFDiagCursor },
            { b: Qt.TopEdge | Qt.RightEdge, x: -12, y: 0, w: 12, h: 12, c: Qt.SizeBDiagCursor }, { b: Qt.BottomEdge | Qt.LeftEdge, x: 0, y: -12, w: 12, h: 12, c: Qt.SizeBDiagCursor }]
        delegate: MouseArea {
            required property var modelData
            x: modelData.x < 0 ? jan.width + modelData.x : modelData.x
            y: modelData.y < 0 ? jan.height + modelData.y : modelData.y
            width: modelData.w <= 0 ? jan.width + modelData.w : modelData.w
            height: modelData.h <= 0 ? jan.height + modelData.h : modelData.h
            cursorShape: modelData.c
            z: 50
            onPressed: Sistema.redimensionar(jan, modelData.b)
        }
    }
}
