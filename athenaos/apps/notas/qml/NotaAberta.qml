import QtQuick
import QtQuick.Window
import Athena.Notas.Pecas

// A nota: cabeçalho com o estado e os botões, o texto (um só, com círculos, bolinhas, fotos e gravações por cima) e a barra de formato
Item {
    id: n
    property var janela
    property color dourado
    readonly property real meio: 16.4        // onde fica o meio das letras numa linha de 26,4 (o Qt põe a folga toda em cima)
    property bool nova: false
    signal pedirSenha(string modo)
    signal avisar(string texto)
    property var antesDeDesfazer: () => false        // o Ctrl+Z logo depois de apagar uma nota traz a nota, e não mexe no texto
    readonly property bool podeEditar: !Notas.pedeSenha
    readonly property int margem: width < 640 ? 34 : 74

    // ─── guardar sozinha
    property bool mexida: false
    // antes de trocar de nota: o desenho aberto entra nela; e uma gravação em andamento segura a troca
    function podeSair() { if (Voz.gravando) { n.avisar("Termine a gravação primeiro"); return false } if (quadro.visible) quadro.guardar(); salvarJa(); return true }
    function salvarJa() { espera.stop(); if (!mexida || !podeEditar) return; mexida = false; Notas.guardar(doc.markdown(), doc.titulo()) }
    function fechar() { if (!podeSair()) return false; Notas.renomearArquivo(); return true }
    Timer { id: espera; interval: 700; onTriggered: n.salvarJa() }
    Timer { interval: 20000; repeat: true; running: n.janela.visible; onTriggered: estadoSalvo.atualizar() }
    Connections {
        target: Notas
        function onCarregar(md, nova) { espera.stop(); n.mexida = false; Voz.parar(); doc.carregar(md); ed.cursorPosition = nova ? 0 : ed.length; rolo.contentY = 0; if (nova && n.podeEditar) ed.forceActiveFocus(); estadoSalvo.atualizar(); campoSenha.texto = "" }
        function onAbertaMudou() { estadoSalvo.atualizar(); senhaErrada.visible = false; n.naFila = "" }
        function onSenhaErrada() {
            if (!Notas.pedeSenha) return
            if (n.naFila) { Qt.callLater(n.tentarSenha, n.naFila); n.naFila = ""; return }
            if (!campoSenha.texto) { senhaErrada.visible = true; campoSenha.focar() }        // (já digitando outra: não se mexe no campo)
        }
        function onDestrancou() { senhaErrada.visible = false; if (n.podeEditar) ed.forceActiveFocus() }
        function onMudouPorFora() { if (Notas.aberta && !n.mexida && !ed.activeFocus) { const a = Notas.aberta; Notas.abrir(""); Notas.abrir(a) } }
    }
    function conferir(md) { doc.carregar(md); Qt.callLater(() => { console.log("\n" + doc.markdown() + "<fim>"); Qt.quit() }) }

    function focar() { ed.forceActiveFocus(); rolo.ver(ed.cursorRectangle) }
    function linha(t) { if (!podeEditar) return; doc.alternar(t, ed.selectionStart, ed.selectionEnd); ed.forceActiveFocus(); verEstado() }
    function letra(q) { if (!podeEditar) return; doc.letra(q, ed.selectionStart, ed.selectionEnd); ed.forceActiveFocus(); verEstado() }
    function desfazer() { ed.undo() }
    function refazer() { ed.redo() }
    function copiar() { if (ed.selectionEnd <= ed.selectionStart) return false; const t = doc.trecho(ed.selectionStart, ed.selectionEnd); Notas.copiarNota(t.md, t.texto); return true }
    function recortar() { if (copiar()) ed.remove(ed.selectionStart, ed.selectionEnd) }
    function colar() {
        const a = Notas.areaDeTransferencia()
        if (a.nota) doc.colarNota(a.nota, ed.selectionStart, ed.selectionEnd)
        else if (a.foto) { const f = Notas.guardarFotoColada(); if (f) doc.porAnexo(f, "Foto", ed.selectionStart, ed.selectionEnd) }
        else if (a.arquivos && a.arquivos.length) porFotos(a.arquivos)
        else if (a.texto) doc.colarTexto(a.texto, ed.selectionStart, ed.selectionEnd)
        ed.forceActiveFocus()
    }
    function porFotos(l) { for (const u of l) { const f = Notas.guardarFoto(u); if (f) doc.porAnexo(f, decodeURIComponent(String(u).replace(/^.*\//, "")).replace(/\.[^.]*$/, ""), ed.selectionStart, ed.selectionEnd); else n.avisar("Essa foto não abriu") } ed.forceActiveFocus() }
    function exportar(tipo) {
        salvarJa()
        AbrirSalvar.salvar({ titulo: "Exportar a nota", nome: (Notas.info.titulo || "Nota").replace(/[\/\\:*?"<>|]/g, "-") + "." + tipo, em: "documentos", filtros: tipo === "pdf" ? [["PDF", ["*.pdf"]]] : [["Markdown", ["*.md"]]] },
            (u) => tipo === "pdf" ? Notas.exportarPdf(u) : Notas.exportarMarkdown(u))
    }
    function escolherFotos() { AbrirSalvar.abrir({ titulo: "Pôr fotos na nota", em: "fotos", varios: true, botao: "Pôr na nota", filtros: [["Fotos", ["*.jpg", "*.jpeg", "*.png", "*.webp", "*.gif", "*.heic", "*.avif", "*.bmp", "*.svg"]]] }, (l) => porFotos(l)) }
    function tranca() {
        salvarJa(); if (!Notas.aberta) return
        if (Notas.pedeSenha) { campoSenha.focar(); return }
        n.pedirSenha(Notas.info.trancada ? "tirar" : "trancar")
    }
    property var est: ({})
    function verEstado() { est = doc.estado(ed.selectionStart, ed.selectionEnd) }

    Connections { target: Voz; function onGravou(c, t) { const a = Notas.guardarAnexo(c, true); if (a) doc.porAnexo(a, "Gravação, " + t, ed.selectionStart, ed.selectionEnd) } function onAviso(t) { n.avisar(t) } }

    // ─── cabeçalho (56 px)
    Arrasta { janela: n.janela; width: parent.width; height: 56 }
    Texto { id: estadoSalvo; x: 24; y: 28 - height / 2; tamanho: 12.5; cor: Tema.escuro ? Tema.tx62 : Qt.rgba(28 / 255, 31 / 255, 38 / 255, .64); function atualizar() { text = Notas.pedeSenha ? "Nota trancada" : Notas.aberta ? Notas.agoraHaPouco() : "" } }
    Row {
        anchors { right: parent.right; rightMargin: 18 + 55 + 10 + 4 } y: 13; z: 10; spacing: 4; visible: Notas.aberta !== "" || (n.mexida && n.podeEditar)        // (já ao escrever o título: o primeiro clique guarda a nota)
        BotaoTraco { traco: "pino"; dica: Notas.info.fixada ? "Desafixar" : "Fixar"; cor: Notas.info.fixada ? n.dourado : Tema.tx; ligado: !!Notas.info.fixada; onClicado: { n.salvarJa(); Notas.fixar(Notas.aberta) } }
        BotaoTraco { traco: "cadeado"; dica: Notas.info.trancada ? "Tirar a senha" : "Trancar"; cor: Notas.info.trancada ? n.dourado : Tema.tx; ligado: !!Notas.info.trancada; onClicado: n.tranca() }
        BotaoTraco {
            id: bc
            traco: "comp"; dica: "Compartilhar"; ativo: n.podeEditar
            onClicado: {
                n.salvarJa(); const op = ["Copiar o texto", "Enviar por e-mail"], faz = [() => { Notas.copiar(doc.textoPuro()); n.avisar("Texto copiado") }, () => Notas.enviarPorEmail(doc.titulo(), doc.textoPuro())]
                if (Notas.temCelular()) { op.push("Enviar para o celular"); faz.push(() => Notas.enviarAoCelular(doc.textoPuro())) }
                op.push("-", "Imprimir…", "Exportar em PDF…", "Exportar em Markdown…"); faz.push(null, () => n.janela.imprimir(), () => n.exportar("pdf"), () => n.exportar("md"))
                Tema.pedirMenu(bc, op, -1, (i) => faz[i]())
            }
        }
    }

    // ─── o texto
    Documento { id: doc; alvo: ed.textDocument; corSuave: Tema.escuro ? Qt.rgba(242 / 255, 244 / 255, 248 / 255, .55) : Qt.rgba(28 / 255, 31 / 255, 38 / 255, .64); corLink: Tema.escuro ? "#8FB6FF" : "#1F5FD6"; procurar: Notas.busca; onMudou: { n.mexida = true; espera.restart() } onIrPara: (p) => { ed.cursorPosition = p; Qt.callLater(() => rolo.ver(ed.cursorRectangle)) } }
    Flickable {
        id: rolo
        anchors { fill: parent; topMargin: 56 }
        visible: n.podeEditar
        contentWidth: width; contentHeight: Math.max(height, ed.y + ed.height + 110); clip: true; boundsBehavior: Flickable.StopAtBounds
        function ver(r) { const y = ed.y + r.y; if (y < contentY + 14) contentY = Math.max(0, y - 14); else if (y + r.height > contentY + height - 96) contentY = Math.min(contentHeight - height, y + r.height - height + 96) }
        // clicar no vazio embaixo põe o cursor no fim
        MouseArea { width: rolo.width; height: rolo.contentHeight; cursorShape: Qt.IBeamCursor; onClicked: { ed.forceActiveFocus(); ed.cursorPosition = ed.length } }
        TextEdit {
            id: ed
            x: n.margem; y: 18; width: rolo.width - 2 * n.margem
            enabled: n.podeEditar
            textFormat: TextEdit.RichText; wrapMode: TextEdit.Wrap; selectByMouse: !Uso.dedo; persistentSelection: true
            font { family: Tema.fonte; pixelSize: 16 } color: Tema.tx
            selectionColor: Tema.escuro ? "#7A6418" : "#FFE48A"; selectedTextColor: Tema.tx
            cursorDelegate: Rectangle { visible: ed.cursorVisible; width: 2; color: n.dourado; SequentialAnimation on opacity { running: ed.cursorVisible; loops: Animation.Infinite; PauseAnimation { duration: 500 } PropertyAction { value: 0 } PauseAnimation { duration: 500 } PropertyAction { value: 1 } } }
            onCursorRectangleChanged: if (activeFocus) rolo.ver(cursorRectangle)
            onCursorPositionChanged: n.verEstado()
            onSelectedTextChanged: n.verEstado()
            Accessible.name: "Texto da nota"
            Keys.onShortcutOverride: (e) => { if (e.modifiers & Qt.ControlModifier && [Qt.Key_B, Qt.Key_I, Qt.Key_V, Qt.Key_C, Qt.Key_X, Qt.Key_Z].includes(e.key)) e.accepted = true }
            Keys.onPressed: (e) => {
                const c = e.modifiers & Qt.ControlModifier, s = e.modifiers & Qt.ShiftModifier
                e.accepted = true
                if (c && !s && e.key === Qt.Key_Z && n.antesDeDesfazer()) return
                if (c && e.key === Qt.Key_V) n.colar()
                else if (c && !s && e.key === Qt.Key_C) n.copiar()
                else if (c && !s && e.key === Qt.Key_X) n.recortar()
                else if (c && e.key === Qt.Key_B) n.letra("negrito")
                else if (c && e.key === Qt.Key_I) n.letra("italico")
                else if (c && s && e.key === Qt.Key_X) n.letra("riscado")
                else if (c && s && e.key === Qt.Key_L) n.linha(5)
                else if (c && e.key === Qt.Key_S) n.salvarJa()
                else if (c && e.key === Qt.Key_N) n.janela.pedido(["nova"])
                else if (c && e.key === Qt.Key_Return) { const p = doc.estado(ed.cursorPosition, ed.cursorPosition); if (p.tipo === 5 || p.tipo === 6) { for (const m of doc.marcas) if (m.pos <= ed.cursorPosition) alvoT = m.bloco; doc.marcar(alvoT) } }
                else if (doc.tecla(e.key, e.modifiers, e.text, ed.selectionStart, ed.selectionEnd)) { }
                else e.accepted = false
            }
            property int alvoT: 0
            TapHandler { acceptedDevices: PointerDevice.TouchScreen; onDoubleTapped: ed.selectWord() }        // dois toques com o dedo escolhem a palavra
            MouseArea {
                anchors.fill: parent; acceptedButtons: Qt.LeftButton | Qt.RightButton; hoverEnabled: true
                property string link: ""
                cursorShape: link ? Qt.PointingHandCursor : Qt.IBeamCursor
                onPositionChanged: (m) => { link = doc.linkEm(ed.positionAt(m.x, m.y)) }
                onPressed: (m) => { if (m.button === Qt.LeftButton && !(link && m.modifiers & Qt.ControlModifier)) m.accepted = false }
                onClicked: (m) => {
                    if (m.button === Qt.LeftButton) { if (link) Qt.openUrlExternally(link); return }
                    const p = ed.positionAt(m.x, m.y); if (p < ed.selectionStart || p > ed.selectionEnd) ed.cursorPosition = p
                    ed.forceActiveFocus(); toque.x = m.x; toque.y = m.y; const tem = ed.selectedText !== "", l = doc.linkEm(p), e = doc.estado(p, p)
                    const op = [], faz = [], por = (t, f) => { op.push(t); faz.push(f) }
                    if (l) { por("Abrir o link", () => Qt.openUrlExternally(l)); por("Copiar o link", () => Notas.copiar(l)); por("-", null) }
                    if (tem) { por("Recortar", () => n.recortar()); por("Copiar", () => n.copiar()) }
                    por("Colar", () => n.colar()); por("Selecionar tudo", () => ed.selectAll())
                    if (e.tabela) { por("-", null); por("Pôr uma linha", () => doc.mexerTabela("linha", p)); por("Pôr uma coluna", () => doc.mexerTabela("coluna", p)); por("Tirar esta linha", () => doc.mexerTabela("tirarLinha", p)); por("Tirar esta coluna", () => doc.mexerTabela("tirarColuna", p)); por("Tirar a tabela", () => doc.mexerTabela("tirarTabela", p)) }
                    Tema.pedirMenu(toque, op, -1, (i) => faz[i]())
                }
                Item { id: toque; width: 1; height: 1 }
            }
            Text { visible: doc.semTitulo; text: "Título"; font { family: Tema.fonte; pixelSize: 34; weight: 700; letterSpacing: -1.02 } color: Tema.tx3; height: 39; verticalAlignment: Text.AlignVCenter }
        }
        // ─── por cima do texto: círculos, bolinhas, fotos, gravações
        Item {
            x: ed.x; y: ed.y; width: ed.width
            Repeater {
                model: doc.marcas
                delegate: Loader {
                    id: marca
                    required property var modelData
                    y: modelData.y; width: ed.width; height: modelData.h
                    sourceComponent: modelData.tipo === 5 || modelData.tipo === 6 ? circulo : modelData.tipo === 3 ? bolinha : modelData.tipo === 4 ? numero : /\.(ogg|m4a|wav|mp3|opus|flac)$/i.test(modelData.arquivo || "") ? gravacao : figura
                    Component {
                        id: circulo
                        Item {
                            readonly property bool feita: marca.modelData.tipo === 6
                            Rectangle {
                                width: 22; height: 22; radius: 11; y: n.meio - 11
                                color: feita ? "#E8A600" : "transparent"
                                border { width: feita ? 0 : 2; color: Tema.escuro ? Qt.rgba(1, 1, 1, mc.containsMouse ? .6 : .36) : Qt.rgba(28 / 255, 31 / 255, 38 / 255, mc.containsMouse ? .5 : .3) }
                                Traco { visible: feita; anchors.centerIn: parent; nome: "ok"; tamanho: 13; grossura: 3; cor: "#FFFFFF" }
                                Accessible.role: Accessible.CheckBox; Accessible.checked: feita
                                Toque { id: mc; anchors { fill: parent; margins: -5 } hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: doc.marcar(marca.modelData.bloco) }
                            }
                        }
                    }
                    Component { id: bolinha; Item { Rectangle { x: 14; y: n.meio - 3; width: 6; height: 6; radius: 3; color: n.dourado } } }
                    Component { id: numero; Item { Texto { width: 26; horizontalAlignment: Text.AlignRight; y: n.meio - height / 2; text: marca.modelData.n + "."; tamanho: 16; peso: 500; cor: n.dourado } } }
                    Component {
                        id: figura
                        FotoNota {
                            id: fo
                            y: 4; width: ed.width; height: 232; arquivo: marca.modelData.arquivo || ""
                            MouseArea {
                                id: mf
                                anchors.fill: parent; hoverEnabled: true; acceptedButtons: Qt.LeftButton | Qt.RightButton
                                onClicked: (m) => { if (m.button === Qt.RightButton || fo.desenho) { if (m.button === Qt.RightButton) menuFoto(m.x, m.y); else quadro.abrir(fo.arquivo) } else { ed.forceActiveFocus(); ed.cursorPosition = marca.modelData.pos + 1 } }
                                onDoubleClicked: if (!fo.desenho) Notas.abrirAnexo(fo.arquivo)
                                function menuFoto(x, y) { cf.x = x; cf.y = y; const op = fo.desenho ? ["Continuar o desenho", "-", "Tirar da nota"] : ["Abrir a foto", "-", "Tirar da nota"]; Tema.pedirMenu(cf, op, -1, (i) => { if (i === 0) fo.desenho ? quadro.abrir(fo.arquivo) : Notas.abrirAnexo(fo.arquivo); else doc.tirarAnexo(marca.modelData.bloco) }) }
                                Item { id: cf; width: 1; height: 1 }
                                Rectangle {
                                    visible: mf.containsMouse || mm.containsMouse; anchors { right: parent.right; top: parent.top; margins: 12 } width: 32; height: 32; radius: 16; color: Qt.rgba(20 / 255, 20 / 255, 28 / 255, mm.containsMouse ? .75 : .55)
                                    Traco { anchors.centerIn: parent; nome: "x"; tamanho: 15; grossura: 2; cor: "#FFFFFF" }
                                    MouseArea { id: mm; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: doc.tirarAnexo(marca.modelData.bloco); onDoubleClicked: {} }
                                }
                            }
                        }
                    }
                    Component {
                        id: gravacao
                        Item { Rectangle {
                            id: gr
                            readonly property bool esta: Voz.arquivo === marca.modelData.arquivo
                            readonly property string leg: marca.modelData.legenda || "Gravação"
                            y: 4; width: Math.min(420, ed.width); height: 56; radius: 16; color: Tema.escuro ? "#2A2C35" : "#F5F5F7"
                            Rectangle {
                                x: 10; anchors.verticalCenter: parent.verticalCenter; width: 36; height: 36; radius: 18; color: "#E8A600"
                                Traco { anchors.centerIn: parent; anchors.horizontalCenterOffset: tocando ? 0 : 1; readonly property bool tocando: gr.esta && Voz.tocando; nome: tocando ? "pausa" : "play"; tamanho: 17; cor: "#FFFFFF" }
                                Row { visible: gr.esta && Voz.tocando; anchors.centerIn: parent; spacing: 4; Repeater { model: 2; delegate: Rectangle { width: 4; height: 13; radius: 1.5; color: "#FFFFFF" } } }
                                Toque { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: Voz.tocar(marca.modelData.arquivo, Notas.caminhoDoAnexo(marca.modelData.arquivo)) }
                            }
                            Texto { x: 58; y: 11; text: gr.leg.split(",")[0]; tamanho: 13.5; peso: 600 }
                            Texto { anchors { right: parent.right; rightMargin: 40 } y: 12; text: gr.esta && Voz.duracao > 0 ? gr.tempo(Voz.posicao) : (gr.leg.split(",")[1] || "").trim(); tamanho: 12; cor: Tema.tx62 }
                            function tempo(s) { s = Math.floor(s); return Math.floor(s / 60) + ":" + String(s % 60).padStart(2, "0") }
                            Rectangle {
                                x: 58; y: 37; width: parent.width - 58 - 40; height: 5; radius: 2.5; color: Tema.seg
                                Rectangle { width: gr.esta && Voz.duracao > 0 ? parent.width * Math.min(1, Voz.posicao / Voz.duracao) : 0; height: 5; radius: 2.5; color: "#E8A600" }
                                MouseArea { anchors { fill: parent; margins: -7 } onPressed: (m) => { if (gr.esta && Voz.duracao > 0) Voz.buscar(Voz.duracao * Math.max(0, Math.min(1, (m.x - 7) / parent.width))) } }
                            }
                            Traco { anchors { right: parent.right; rightMargin: 14; verticalCenter: parent.verticalCenter } nome: "x"; tamanho: 13; cor: Tema.tx62; Toque { anchors { fill: parent; margins: -8 } cursorShape: Qt.PointingHandCursor; onClicked: { if (gr.esta) Voz.parar(); doc.tirarAnexo(marca.modelData.bloco) } onDoubleClicked: {} } }
                        } }
                    }
                }
            }
        }
    }
    DropArea { anchors.fill: rolo; enabled: n.podeEditar; onDropped: (d) => { if (d.hasUrls) { const l = d.urls.filter((u) => Notas.ehFoto(u)); if (l.length) { const p = mapToItem(ed, d.x, d.y); ed.cursorPosition = ed.positionAt(p.x, p.y); n.porFotos(l); d.accept(Qt.CopyAction) } } } }
    Rectangle { visible: rolo.visible && rolo.contentY > 2; y: 56; width: parent.width; height: 1; color: Tema.linha6 }
    Rectangle {   // onde a página está
        visible: rolo.visible && rolo.contentHeight > rolo.height + 4; anchors.right: parent.right; anchors.rightMargin: 4; width: 5; radius: 2.5; color: Tema.escuro ? Qt.rgba(1, 1, 1, .22) : Qt.rgba(0, 0, 0, .18)
        y: 56 + 4 + rolo.contentY / rolo.contentHeight * (rolo.height - 8); height: Math.max(30, rolo.height / rolo.contentHeight * (rolo.height - 8)); opacity: rolo.moving || mb.pressed || mb.containsMouse ? 1 : .6
        MouseArea { id: mb; anchors { fill: parent; leftMargin: -6; rightMargin: -4 } hoverEnabled: true; property real y0: 0; onPressed: (m) => { y0 = m.y } onPositionChanged: (m) => { if (pressed) rolo.contentY = Math.max(0, Math.min(rolo.contentHeight - rolo.height, rolo.contentY + (m.y - y0) * rolo.contentHeight / rolo.height)) } }
    }

    // ─── trancada
    property string naFila: ""             // Enter enquanto a anterior ainda era conferida: vai em seguida
    function tentarSenha(t) {               // o campo esvazia no Enter: quem errou e já digita a certa não a emenda na errada
        if (!t) return
        if (campoSenha.texto === t) campoSenha.texto = ""
        if (Notas.ocupada) { naFila = t; return }
        senhaErrada.visible = false; Notas.destrancar(t)
    }
    Column {
        visible: Notas.pedeSenha
        anchors { horizontalCenter: parent.horizontalCenter; verticalCenter: parent.verticalCenter; verticalCenterOffset: -30 + (senhaErrada.visible ? (senhaErrada.height + 14) / 2 : 0) }        // (o aviso de senha errada entra sem empurrar o campo)
        width: 300; spacing: 14
        Traco { anchors.horizontalCenter: parent.horizontalCenter; nome: "cadeado"; tamanho: 46; grossura: 1.2; cor: n.dourado }
        Texto { width: parent.width; horizontalAlignment: Text.AlignHCenter; wrapMode: Text.WordWrap; text: Notas.info.titulo || ""; tamanho: 20; peso: 700 }
        Texto { width: parent.width; horizontalAlignment: Text.AlignHCenter; text: "Esta nota está trancada"; tamanho: 13; cor: Tema.tx62 }
        Campo { id: campoSenha; onEditado: senhaErrada.visible = false; width: parent.width; height: 36; segredo: true; dica: "Senha das notas"; onConfirmado: n.tentarSenha(texto) }
        Texto { id: senhaErrada; visible: false; anchors.horizontalCenter: parent.horizontalCenter; text: "Senha errada. Tente de novo"; tamanho: 12.5; cor: "#D92D20" }
        Acao { anchors.horizontalCenter: parent.horizontalCenter; implicitHeight: 32; texto: Notas.ocupada ? "Abrindo…" : "Abrir a nota"; ativo: !Notas.ocupada && campoSenha.texto !== ""; onClicado: n.tentarSenha(campoSenha.texto) }
        onVisibleChanged: if (visible) Qt.callLater(campoSenha.focar)
        Connections { target: Notas; function onAbertaMudou() { if (Notas.pedeSenha) Qt.callLater(campoSenha.focar) } }        // (de uma nota trancada para outra)
    }

    // ─── barra de formato
    Rectangle {
        id: barra
        visible: n.podeEditar && !quadro.visible
        anchors { horizontalCenter: parent.horizontalCenter; bottom: parent.bottom; bottomMargin: 20 }
        width: Voz.gravando ? gravando.width + 28 : ferramentas.width + 12; height: 48; radius: 18; z: 20
        color: Tema.escuro ? Qt.rgba(44 / 255, 46 / 255, 56 / 255, .97) : Qt.rgba(252 / 255, 252 / 255, 254 / 255, .97)
        border { width: 1; color: Tema.escuro ? Qt.rgba(1, 1, 1, .1) : Qt.rgba(0, 0, 0, .07) }
        BorderImage { z: -1; anchors { fill: parent; leftMargin: -40; rightMargin: -40; topMargin: -28; bottomMargin: -52 } border { left: 58; right: 58; top: 46; bottom: 70 } source: "image://sombra/barra" }
        MouseArea { anchors.fill: parent }
        Row {
            id: ferramentas
            visible: !Voz.gravando
            x: 6; y: 6; spacing: 2
            component Botao: Rectangle {
                id: bt
                property string traco: ""
                property string dica
                property bool ligado: false
                default property alias c: dentro.data
                signal clicado()
                width: Math.max(28, Math.min(40, Math.floor((n.width - 24 - 12 - 16) / 9))); height: 36; radius: 12
                color: ligado ? (Tema.escuro ? "#5C4C17" : "#FFF0B8") : mb2.containsMouse ? Tema.seg : "transparent"
                Accessible.role: Accessible.Button; Accessible.name: dica
                Item { id: dentro; anchors.fill: parent }
                Traco { visible: bt.traco !== ""; anchors.centerIn: parent; nome: bt.traco; tamanho: 18; cor: Tema.tx }
                Toque { id: mb2; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: bt.clicado(); onContainsMouseChanged: containsMouse ? et.restart() : (et.stop(), bal.visible = false) }
                Timer { id: et; interval: 600; onTriggered: bal.visible = true }
                Rectangle { id: bal; visible: false; anchors { horizontalCenter: parent.horizontalCenter; bottom: parent.top; bottomMargin: 12 } width: tb.implicitWidth + 16; height: 24; radius: 7; color: Tema.escuro ? "#3A3D49" : "#2B2E38"; Texto { id: tb; anchors.centerIn: parent; text: bt.dica; tamanho: 12; cor: "#FFFFFF" } }
            }
            Botao { dica: "Título de parte"; ligado: n.est.tipo === 2; onClicado: n.linha(2); Texto { anchors.centerIn: parent; text: "Aa"; tamanho: 15; peso: 700 } }
            Botao { dica: "Negrito"; ligado: !!n.est.negrito; onClicado: n.letra("negrito"); Texto { anchors.centerIn: parent; text: "N"; tamanho: 15; peso: 700 } }
            Botao { dica: "Itálico"; ligado: !!n.est.italico; onClicado: n.letra("italico"); Text { anchors.centerIn: parent; text: "I"; font { family: Tema.fonte; pixelSize: 15; weight: 500; italic: true } color: Tema.tx } }
            Botao { dica: "Lista"; traco: "lista"; ligado: n.est.tipo === 3 || n.est.tipo === 4; onClicado: n.linha(n.est.tipo === 3 ? 4 : n.est.tipo === 4 ? 4 : 3) }
            Botao { dica: "Tarefas"; traco: "check"; ligado: n.est.tipo === 5 || n.est.tipo === 6; onClicado: n.linha(5) }
            Botao { dica: "Tabela"; traco: "tabela"; ligado: !!n.est.tabela; onClicado: { doc.porTabela(3, 3, ed.selectionStart, ed.selectionEnd); ed.forceActiveFocus() } }
            Botao { dica: "Foto"; traco: "foto"; onClicado: n.escolherFotos() }
            Botao { dica: "Desenho"; traco: "pincel"; onClicado: quadro.abrir("") }
            Botao { dica: "Gravar voz"; traco: "microfone"; onClicado: Voz.gravar() }
        }
        Row {
            id: gravando
            visible: Voz.gravando; anchors.centerIn: parent; spacing: 12
            Rectangle { anchors.verticalCenter: parent.verticalCenter; width: 12; height: 12; radius: 6; color: "#E5372B"; SequentialAnimation on opacity { running: Voz.gravando; loops: Animation.Infinite; NumberAnimation { to: .35; duration: 700 } NumberAnimation { to: 1; duration: 700 } } }
            Texto { anchors.verticalCenter: parent.verticalCenter; width: 40; text: { const s = Math.floor(Voz.tempo); return Math.floor(s / 60) + ":" + String(s % 60).padStart(2, "0") } tamanho: 14; peso: 600 }
            Row { anchors.verticalCenter: parent.verticalCenter; spacing: 3; Repeater { model: 14; delegate: Rectangle { required property int index; anchors.verticalCenter: parent.verticalCenter; width: 3; radius: 1.5; height: 4 + 22 * Math.min(1, Voz.nivel * 1.6) * (.4 + .6 * Math.abs(Math.sin(index * 1.7 + Voz.tempo * 6))); color: n.dourado } } }
            Acao { anchors.verticalCenter: parent.verticalCenter; texto: "Descartar"; secundario: true; implicitHeight: 30; onClicado: Voz.terminar(false) }
            Acao { anchors.verticalCenter: parent.verticalCenter; texto: "Pôr na nota"; implicitHeight: 30; onClicado: Voz.terminar(true) }
        }
    }

    // ─── desenho
    Quadro { id: quadro; anchors { fill: parent; topMargin: 56 } dourado: n.dourado; onPronto: (json, velho) => { const f = Notas.guardarDesenho(json, velho); if (!f) return; if (velho) doc.trocarAnexo(velho, f); else doc.porAnexo(f, "Desenho", ed.selectionStart, ed.selectionEnd); ed.forceActiveFocus() } }
}
