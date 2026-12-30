import QtQuick
import Qt.labs.platform as Plataforma
import QtQuick.Window

Moldura {
    id: jan
    title: "Fotos"
    width: Math.min(1360, Math.max(minimumWidth, (Screen.width || 4000) - 80))
    height: Math.min(832, Math.max(minimumHeight, (Screen.height || 4000) - 172))
    minimumWidth: 820
    larguraLateral: width < 960 ? 196 : 220
    // (sem nenhuma lembrança ainda, a página tem o cabeçalho das outras)
    readonly property bool fotoNoTopo: vista === "lembrancas" && !lembrancas.vazia
    alturaCabecalho: fotoNoTopo ? 0 : 56
    alturaBotoes: fotoNoTopo ? 77 : 56
    margemBotoes: fotoNoTopo ? 32 : 18
    linhaCabecalho: false
    margemCabecalho: 24
    corConteudo: Tema.conteudo
    onClosing: (e) => { if (e.accepted && !editor.podeFechar()) e.accepted = false }          // (edição não salva: pergunta antes)

    // ── barra de cima
    Plataforma.MenuBar {
        Plataforma.Menu { title: "Arquivo"
            Plataforma.MenuItem { text: "Escolher uma pasta de fotos…"; onTriggered: jan.escolherPastaDeFotos() }
            Plataforma.MenuItem { text: "Novo álbum…"; onTriggered: novoAlbum.abrir("", jan.alvo()) }
            Plataforma.MenuSeparator {}
            Plataforma.MenuItem { text: "Imprimir…"; shortcut: "Ctrl+P"; onTriggered: jan.imprimir() }
            Plataforma.MenuItem { text: "Salvar uma cópia em…"; enabled: jan.paraFazer().length > 0; onTriggered: { jan.idsParaSalvar = jan.paraFazer(); Fotos.pedirPasta("Salvar uma cópia em", "Salvar aqui", "copia") } }
            Plataforma.MenuItem { text: "Mostrar na pasta"; enabled: jan.paraFazer().length === 1; onTriggered: Fotos.mostrarNoArquivos(jan.paraFazer()[0]) }
        }
        Plataforma.Menu { title: "Editar"
            Plataforma.MenuItem { text: "Desfazer o apagar\tCtrl+Z"; enabled: Fotos.podeDesfazer; onTriggered: Fotos.desfazerApagar() }
            Plataforma.MenuSeparator {}
            Plataforma.MenuItem { text: "Copiar\tCtrl+C"; enabled: jan.paraFazer().length > 0; onTriggered: Fotos.copiar(jan.paraFazer()) }
            Plataforma.MenuItem { text: "Selecionar tudo\tCtrl+A"; enabled: mos.visible; onTriggered: Grade.escolherTodas() }
            Plataforma.MenuSeparator {}
            Plataforma.MenuItem { text: "Buscar\tCtrl+F"; enabled: busca.visible; onTriggered: busca.focar() }
        }
        Plataforma.Menu { title: "Ver"
            Plataforma.MenuItem { text: "Biblioteca"; shortcut: "Ctrl+1"; checkable: true; checked: jan.vista === "biblioteca"; onTriggered: jan.ir("biblioteca") }
            Plataforma.MenuItem { text: "Lembranças"; shortcut: "Ctrl+2"; checkable: true; checked: jan.vista === "lembrancas"; onTriggered: jan.ir("lembrancas") }
            Plataforma.MenuItem { text: "Favoritas"; shortcut: "Ctrl+3"; checkable: true; checked: jan.vista === "favoritas"; onTriggered: jan.ir("favoritas") }
            Plataforma.MenuItem { text: "Vídeos"; shortcut: "Ctrl+4"; checkable: true; checked: jan.vista === "videos"; onTriggered: jan.ir("videos") }
            Plataforma.MenuSeparator {}
            Plataforma.MenuItem { text: "Fotos maiores"; enabled: mos.visible; onTriggered: jan.irParaNivel(jan.nivel + 1) }
            Plataforma.MenuItem { text: "Fotos menores"; enabled: mos.visible; onTriggered: jan.irParaNivel(jan.nivel - 1) }
        }
        MenuJanela { janela: jan }
    }

    property string vista: "biblioteca"        // biblioteca, lembrancas, favoritas, videos, camera, prints, album:X, lembranca:X, repetidas, apagadas
    property int escala: 2                     // Anos, Meses, Dias, Tudo
    property string tituloLembranca: ""
    readonly property string album: vista.startsWith("album:") ? vista.slice(6) : ""
    readonly property bool mosaico: vista !== "lembrancas" && vista !== "repetidas" && !(vista === "biblioteca" && escala < 2)
    readonly property bool avulsa: Grade.vista === "pasta"
    readonly property var nomes: ({ lembrancas: "Lembranças", favoritas: "Favoritas", videos: "Vídeos", camera: "Câmera", prints: "Prints", repetidas: "Repetidas", apagadas: "Apagadas" })

    function ir(v) {
        vista = v
        if (v !== "lembrancas" && v !== "repetidas") { Grade.modo = v === "biblioteca" && escala === 3 ? "tudo" : "dias"; Grade.vista = v }
        busca.texto = ""
        mos.forceActiveFocus()
    }
    function mudarEscala(i) { const y = mos.contentY, ch = Grade.dataEm(y + 40); escala = i; if (i >= 2) { Grade.modo = i === 3 ? "tudo" : "dias"; Grade.vista = "biblioteca"; Qt.callLater(() => { if (ch && y > 60) mos.irPara(Grade.alturaDe(ch), true) }) } }
    function atender(foto, lembranca) {
        if (editor.ligado) { raise(); requestActivate(); return }
        if (assistir.ligado) assistir.fechar()
        if (foto >= 0) { Grade.vista = "biblioteca"; Grade.vista = "pasta"; visor.lugar = null; visor.abrir(foto, null) }
        else if (lembranca) { Fotos.comecar(); if (visor.visible) visor.fechar(); ir("lembrancas"); if (lembranca !== "todas") { const m = Fotos.lembranca(lembranca); if (m.titulo) { tituloLembranca = m.titulo; ir("lembranca:" + lembranca) } } }
        else { Fotos.comecar(); if (avulsa && visor.visible) visor.fechar() }
        if (visibility === Window.Minimized) showNormal()
        raise(); requestActivate()
    }
    Component.onCompleted: {
        if (ABRIR_FOTO >= 0) { Grade.vista = "pasta"; Qt.callLater(() => visor.abrir(ABRIR_FOTO, null)) }
        else { Fotos.comecar(); if (ABRIR_LEMBRANCA) Qt.callLater(() => atender(-1, ABRIR_LEMBRANCA)) }
        mos.forceActiveFocus()
    }
    Connections { target: Fotos; function onAviso(t, d) { aviso.mostrar(t, d) } }

    // ── lateral
    lateral: [
        Row {
            x: 18; y: 14; spacing: 10
            Image { width: 30; height: 30; source: "image://icone/athena-fotos"; sourceSize: Qt.size(60, 60) }
            Text { anchors.verticalCenter: parent.verticalCenter; text: "Fotos"; font { family: Tema.fonte; pixelSize: 16; weight: 700 } color: Tema.tx }
        },
        Flickable {
            id: lista
            anchors { fill: parent; topMargin: 54; bottomMargin: 8 }
            contentHeight: itens.height
            clip: true; boundsBehavior: Flickable.StopAtBounds
            Column {
                id: itens
                width: lista.width
                component Grupo: Text { leftPadding: 20; topPadding: 18; bottomPadding: 6; font { family: Tema.fonte; pixelSize: 11; weight: 600 } color: Tema.tx62 }
                ItemNav { nome: "Biblioteca"; simbolo: "biblioteca"; atual: jan.vista === "biblioteca"; onClicado: jan.ir("biblioteca"); onMenu: pastas.aberta = true }
                ItemNav { nome: "Lembranças"; simbolo: "estrela"; atual: jan.vista === "lembrancas" || jan.vista.startsWith("lembranca:"); onClicado: jan.ir("lembrancas") }
                ItemNav { nome: "Favoritas"; simbolo: "coracao"; atual: jan.vista === "favoritas"; onClicado: jan.ir("favoritas"); recebe: true; onRecebeu: Fotos.favoritar(mos.idsNoAr, true) }
                ItemNav { nome: "Vídeos"; simbolo: "filme"; atual: jan.vista === "videos"; onClicado: jan.ir("videos") }
                ItemNav { nome: "Câmera"; simbolo: "cameraf"; atual: jan.vista === "camera"; onClicado: jan.ir("camera") }
                ItemNav { nome: "Prints"; simbolo: "prints"; atual: jan.vista === "prints"; onClicado: jan.ir("prints") }
                Grupo { text: "Álbuns" }
                Repeater {
                    model: Fotos.albuns
                    delegate: ItemNav {
                        id: al
                        required property var modelData
                        nome: modelData.nome; capa: modelData.capa; atual: jan.album === modelData.nome
                        onClicado: jan.ir("album:" + modelData.nome)
                        onMenu: jan.menuAlbum(al, modelData.nome)
                        recebe: true; onRecebeu: Fotos.porNoAlbum(modelData.nome, mos.idsNoAr)
                    }
                }
                ItemNav { nome: "Novo álbum"; simbolo: "mais"; acao: true; onClicado: novoAlbum.abrir("", []) ; recebe: true; onRecebeu: novoAlbum.abrir("", mos.idsNoAr) }
                Grupo { text: "Arrumar" }
                ItemNav { nome: "Repetidas"; simbolo: "repetidas"; atual: jan.vista === "repetidas"; onClicado: jan.ir("repetidas") }
                ItemNav { nome: "Apagadas"; simbolo: "apagadas"; atual: jan.vista === "apagadas"; numero: Fotos.nApagadas > 0 ? Formato.milhar(Fotos.nApagadas) : ""; onClicado: jan.ir("apagadas") ; recebe: true; onRecebeu: Fotos.apagar(mos.idsNoAr) }
                ItemNav { nome: "Pastas"; simbolo: "pasta"; onClicado: pastas.aberta = true }
            }
        }
    ]

    // zoom das fotos: guardado, e vale para a biblioteca, os álbuns e as outras vistas
    readonly property var tamanhos: [.42, .58, .78, 1, 1.35, 1.8, 2.5]
    property int nivel: Math.max(0, Math.min(tamanhos.length - 1, Fotos.zoomGuardado))
    function irParaNivel(n) {
        n = Math.max(0, Math.min(tamanhos.length - 1, n))
        if (vista === "biblioteca" && escala < 2) return
        if (n === nivel) return
        mos.ancorar(); nivel = n; Fotos.zoomGuardado = n
    }
    Binding { target: Grade; property: "zoom"; value: jan.tamanhos[jan.nivel] }
    function menuAlbum(de, nome) {
        Tema.pedirMenu(de, ["Mudar o nome…", "Apagar o álbum"], -1, (i) => { if (i === 0) novoAlbum.abrir(nome, []); else { if (album === nome) ir("biblioteca"); Fotos.apagarAlbum(nome) } })
    }

    // ── cabeçalho
    cabecalho: [
        Row {
            anchors.verticalCenter: parent.verticalCenter
            spacing: 10
            Rectangle {
                visible: jan.vista.startsWith("lembranca:")
                width: 30; height: 30; radius: 9; color: mv.containsMouse ? Tema.selecao : Tema.seg
                Simbolo { anchors.centerIn: parent; nome: "voltar"; tamanho: 16; cor: Tema.tx }
                MouseArea { id: mv; anchors.fill: parent; hoverEnabled: true; onClicked: jan.ir("lembrancas") }
            }
            Text { anchors.verticalCenter: parent.verticalCenter; visible: jan.vista !== "biblioteca"; text: jan.album || (jan.vista.startsWith("lembranca:") ? jan.tituloLembranca : jan.nomes[jan.vista] || ""); elide: Text.ElideRight; width: Math.min(implicitWidth, 260); font { family: Tema.fonte; pixelSize: 16; weight: 700 } color: Tema.tx }
            Text {
                anchors.verticalCenter: parent.verticalCenter
                visible: jan.vista !== "repetidas" && jan.vista !== "lembrancas" && !(escalas.visible && implicitWidth + 16 > escalas.x)
                font { family: Tema.fonte; pixelSize: 12 } color: Tema.tx62
                function conta(n, um, varios) { return Formato.milhar(n) + " " + (n === 1 ? um : varios) }
                text: Fotos.lendo && !Fotos.pronta ? "Lendo suas fotos, " + Formato.milhar(Fotos.nFotos + Fotos.nVideos) + " até agora"
                    : jan.vista === "biblioteca" && !Grade.busca ? conta(Fotos.nFotos, "foto", "fotos") + (Fotos.nVideos ? ", " + conta(Fotos.nVideos, "vídeo", "vídeos") : "")
                    : jan.vista === "videos" ? conta(Grade.total, "vídeo", "vídeos") : conta(Grade.total, "foto", "fotos")
            }
        },
        Rectangle {
            id: escalas
            visible: jan.vista === "biblioteca" && Fotos.nFotos + Fotos.nVideos > 0
            // no meio da parte branca (os botões da janela ocupam 120 px à direita)
            x: Math.max(0, Math.min((parent.width + 24 + 120) / 2 - 24 - width / 2, parent.width + 36 - busca.width - 70 - width))
            anchors.verticalCenter: parent.verticalCenter
            width: linhaEsc.width + 6; height: 32; radius: 10; color: Tema.seg
            Rectangle { y: 3; height: 26; radius: 8; color: Tema.segAtivo; border { width: 1; color: Tema.contorno } x: repEsc.count && repEsc.itemAt(jan.escala) ? repEsc.itemAt(jan.escala).x + 3 : 3; width: repEsc.count && repEsc.itemAt(jan.escala) ? repEsc.itemAt(jan.escala).width : 0; Behavior on x { NumberAnimation { duration: Tema.duracao; easing.type: Easing.OutCubic } } Behavior on width { NumberAnimation { duration: Tema.duracao; easing.type: Easing.OutCubic } } }
            Row {
                id: linhaEsc
                x: 3; y: 3; spacing: 2
                Repeater {
                    id: repEsc
                    model: ["Anos", "Meses", "Dias", "Tudo"]
                    delegate: Item {
                        required property string modelData
                        required property int index
                        width: te.implicitWidth + 30; height: 26
                        Text { id: te; anchors.centerIn: parent; text: modelData; font { family: Tema.fonte; pixelSize: 13; weight: index === jan.escala ? 600 : 500 } color: Tema.tx }
                        Toque { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: jan.mudarEscala(index) }
                    }
                }
            }
        },
        Row {
            anchors { right: parent.right; rightMargin: -36; verticalCenter: parent.verticalCenter }
            spacing: 10
            Acao { visible: jan.vista.startsWith("lembranca:"); anchors.verticalCenter: parent.verticalCenter; texto: "Assistir"; implicitHeight: 30; onClicado: assistir.abrir(jan.vista.slice(10)) }
            Acao { visible: jan.vista === "apagadas" && Grade.total > 0; anchors.verticalCenter: parent.verticalCenter; secundario: true; texto: "Restaurar todas"; implicitHeight: 30; onClicado: { Grade.escolherTodas(); Fotos.restaurar(Grade.escolhidas) } }
            Acao { visible: jan.vista === "apagadas" && Grade.total > 0; anchors.verticalCenter: parent.verticalCenter; secundario: true; texto: "Apagar todas de vez…"; implicitHeight: 30; onClicado: { Grade.escolherTodas(); deVez.perguntar(Grade.escolhidas) } }
            Zoom { visible: mos.visible && Grade.total > 0; anchors.verticalCenter: parent.verticalCenter; trilho: 0; nome: "Tamanho das fotos"; niveis: jan.tamanhos.length; nivel: jan.nivel; onEscolhido: (n) => jan.irParaNivel(n) }
            Busca {
                id: busca
                visible: jan.mosaico && jan.vista !== "apagadas" || jan.vista === "biblioteca"
                width: jan.width < 1000 ? 140 : 176; altura: 30; radius: 9
                onTextoChanged: { if (texto && jan.vista === "biblioteca" && jan.escala < 2) jan.mudarEscala(2); esperaBusca.restart() }
                Timer { id: esperaBusca; interval: 140; onTriggered: Grade.busca = busca.texto }
            }
        }
    ]

    // ── conteúdo
    Mosaico {
        id: mos
        anchors.fill: parent
        visible: jan.mosaico
        trilho: jan.vista !== "apagadas" && jan.vista !== "pasta"
        onAbrir: (id, r) => { visor.lugar = mos.lugarNaTela; visor.abrir(id, r) }
        onMenu: (id, x, y) => jan.menuFoto(id, x, y)
        onZoom: (p) => jan.irParaNivel(jan.nivel + p)
        Keys.onPressed: (e) => {
            const c = e.modifiers & Qt.ControlModifier
            if (tecla(e)) e.accepted = true
            else if (c && e.key === Qt.Key_A) { Grade.escolherTodas(); e.accepted = true }
            else if (c && (e.key === Qt.Key_Plus || e.key === Qt.Key_Equal)) { jan.irParaNivel(jan.nivel + 1); e.accepted = true }
            else if (c && e.key === Qt.Key_Minus) { jan.irParaNivel(jan.nivel - 1); e.accepted = true }
            else if (c && e.key === Qt.Key_0) { jan.irParaNivel(3); e.accepted = true }
            else if (c && e.key === Qt.Key_F) { busca.focar(); e.accepted = true }
            else if (c && e.key === Qt.Key_C && jan.alvo().length) { Fotos.copiar(jan.alvo()); e.accepted = true }
            else if (c && e.key === Qt.Key_Z) { Fotos.desfazerApagar(); e.accepted = true }
            else if (e.key === Qt.Key_Delete && jan.alvo().length) { jan.vista === "apagadas" ? deVez.perguntar(jan.alvo()) : Fotos.apagar(jan.alvo()); e.accepted = true }
            else if (e.key === Qt.Key_Escape) { if (Grade.escolhidas.length) Grade.largar(); else if (busca.texto) busca.texto = ""; mos.porTecla = false; mos.foco = -1; e.accepted = true }
            else if (/^[\p{L}\p{N}]/u.test(e.text) && !c && busca.visible) { busca.focar(); busca.texto = e.text; e.accepted = true }
        }
    }
    // o que os menus da barra usam: a foto aberta, ou as escolhidas
    function paraFazer() { return visor.visible && visor.foto >= 0 ? [visor.foto] : Grade.escolhidas.length ? Grade.escolhidas : mos.foco >= 0 ? [mos.foco] : [] }
    function imprimir(ids) { const c = Fotos.paraImprimir(ids || paraFazer()); if (!c) { aviso.mostrar("Escolha uma foto para imprimir", false); return } folhaImp.pdf = c; folhaImp.abrir() }
    Connections { target: Impressora; function onFoi(ok, m) { aviso.mostrar(m, false) } }
    function alvo() { return Grade.escolhidas.length ? Grade.escolhidas : mos.foco >= 0 ? [mos.foco] : [] }
    VistaMeses { anchors.fill: parent; visible: jan.vista === "biblioteca" && jan.escala < 2; anos: jan.escala === 0; onEscolheu: (ch) => { if (jan.escala === 0) { jan.escala = 1 } else { jan.escala = 2; Grade.modo = "dias"; Grade.vista = "biblioteca"; Qt.callLater(() => mos.irPara(Grade.alturaDe(ch), true)) } } }
    VistaLembrancas { id: lembrancas; anchors.fill: parent; visible: jan.vista === "lembrancas"; onAssistir: (c) => assistir.abrir(c); onAbrir: (c, t) => { jan.tituloLembranca = t; jan.ir("lembranca:" + c) } }
    VistaRepetidas { anchors.fill: parent; visible: jan.vista === "repetidas"; onAbrir: (id) => { Grade.vista = "biblioteca"; visor.lugar = null; visor.abrir(id, null) } }
    Vazio {
        anchors.centerIn: parent
        visible: jan.mosaico && Grade.total === 0 && Fotos.pronta && !(Fotos.lendo && Fotos.nFotos === 0)
        readonly property var t: Grade.busca ? ["biblioteca", "Nada encontrado para “" + Grade.busca + "”", "Procure pelo nome do arquivo, do álbum ou da pasta, ou por uma data, como “dezembro” ou “2025”.", ""]
            : ({ biblioteca: ["biblioteca", "Suas fotos aparecem aqui", "O app mostra tudo o que estiver nas pastas Imagens e Vídeos. Se as suas ficam em outro lugar, é só dizer qual.", "Escolher uma pasta"],
                 favoritas: ["coracao", "Nenhuma favorita ainda", "Abra uma foto e clique no coração, ou arraste fotos para Favoritas.", ""],
                 videos: ["filme", "Nenhum vídeo ainda", "Os vídeos das pastas Imagens e Vídeos aparecem aqui.", ""],
                 camera: ["cameraf", "Nenhuma foto de câmera ainda", "As fotos tiradas com o app Câmera, com o celular ou com uma câmera aparecem aqui.", ""],
                 prints: ["prints", "Nenhum print ainda", "Aperte Print Screen ou F11 para guardar uma imagem da tela.", ""],
                 apagadas: ["apagadas", "Nada apagado", "As fotos apagadas ficam aqui até a Lixeira ser esvaziada, e dá para trazer de volta.", ""] })[jan.vista]
            || ["biblioteca", "Este álbum está vazio", "Escolha fotos na biblioteca e use Pôr no álbum, ou arraste as fotos até o nome dele.", ""]
        simbolo: t[0]; titulo: t[1]; texto: t[2]; botao: t[3]
        onClicado: jan.escolherPastaDeFotos()
    }

    // ── o que fazer com as fotos
    function menuPorNoAlbum(de, ids) {
        const l = Fotos.albuns.map(a => a.nome)
        Tema.pedirMenu(de, l.concat(l.length ? ["-"] : [], ["Novo álbum…"]), -1, (i) => { if (i < l.length) { Fotos.porNoAlbum(l[i], ids); Grade.largar() } else novoAlbum.abrir("", ids) })
    }
    function menuCompartilhar(de, ids) {
        Tema.pedirMenu(de, ["Copiar", "Enviar para o celular", "Enviar por e-mail", "Salvar uma cópia em…"], -1, (i) => { if (i === 0) Fotos.copiar(ids); else if (i === 1) Fotos.enviarAoCelular(ids); else if (i === 2) Fotos.enviarPorEmail(ids); else { jan.idsParaSalvar = ids; Fotos.pedirPasta("Salvar uma cópia em", "Salvar aqui", "copia") } })
    }
    function menuFoto(id, x, y) {
        ancora.x = x; ancora.y = y - 4
        const ids = Grade.escolhida(id) ? Grade.escolhidas : [id], um = ids.length === 1, d = Fotos.dados(id)
        const l = []
        const por = (t, f) => l.push([t, f])
        if (vista === "apagadas") { por("Restaurar", () => Fotos.restaurar(ids)); por("-"); por("Apagar de vez…", () => deVez.perguntar(ids)) }
        else {
            if (um) por("Abrir", () => mos.abrir(id, mos.lugarNaTela(id)))
            if (um && !d.video && !d.animada) por("Editar", () => editor.abrir(id))
            const fav = ids.every(i => Fotos.dados(i).favorita)
            por(fav ? "Tirar das favoritas" : "Favorita", () => Fotos.favoritar(ids, !fav))
            por("Pôr no álbum…", () => Qt.callLater(() => menuPorNoAlbum(ancora, ids)))
            if (album) por("Tirar deste álbum", () => { Fotos.tirarDoAlbum(album, ids); Grade.largar() })
            por("Compartilhar…", () => Qt.callLater(() => menuCompartilhar(ancora, ids)))
            if (ids.some(i => !Fotos.dados(i).video)) por("Imprimir…", () => jan.imprimir(ids))
            por("-")
            if (um) por("Mostrar na pasta", () => Fotos.mostrarNoArquivos(id))
            if (um && !d.video) por("Usar como papel de parede", () => Fotos.papelDeParede(id))
            if (um && d.editada) por("Voltar à original", () => Edicao.voltarAOriginal(id))
            por("-"); por("Apagar", () => Fotos.apagar(ids))
        }
        Tema.pedirMenu(ancora, l.map(i => i[0]), -1, (i) => l[i][1]())
    }

    sobre: [
        Item { id: ancora; width: 1; height: 1 },
        BarraEscolha {
            id: barra
            anchors.bottom: parent.bottom; anchors.bottomMargin: 20
            x: jan.larguraLateral + (parent.width - jan.larguraLateral - width) / 2
            n: jan.mosaico && !visor.visible ? Grade.escolhidas.length : 0
            onSoltar: Grade.largar()
            acoes: jan.vista === "apagadas" ? [{ texto: "Restaurar", acao: () => Fotos.restaurar(Grade.escolhidas) }, { texto: "Apagar de vez", cor: "#FF9C95", acao: () => deVez.perguntar(Grade.escolhidas) }]
                : [{ texto: "Pôr no álbum", acao: (b) => jan.menuPorNoAlbum(b, Grade.escolhidas) }].concat(jan.album ? [{ texto: "Tirar do álbum", acao: () => { Fotos.tirarDoAlbum(jan.album, Grade.escolhidas); Grade.largar() } }] : [],
                  [{ texto: "Favorita", acao: () => { const l = Grade.escolhidas, todas = l.every(i => Fotos.dados(i).favorita); Fotos.favoritar(l, !todas) } }, { texto: "Compartilhar", acao: (b) => jan.menuCompartilhar(b, Grade.escolhidas) }, { texto: "Apagar", cor: "#FF9C95", acao: () => Fotos.apagar(Grade.escolhidas) }])
        },
        Visor {
            id: visor
            anchors.fill: parent
            janela: jan
            onFechou: {
                // aberta de fora (dois cliques no Arquivos): voltar leva para a biblioteca
                if (jan.avulsa) { Fotos.comecar(); jan.ir("biblioteca") }
                mos.forceActiveFocus()
            }
            onEditar: (id) => editor.abrir(id)
            onCompartilhar: (de, id) => jan.menuCompartilhar(de, [id])
            onAviso: (t) => aviso.mostrar(t, false)
        },
        TelaEditar { id: editor; anchors.fill: parent; janela: jan; onAviso: (t) => aviso.mostrar(t, false); onFechou: (id) => { if (visor.visible) { if (id >= 0 && id !== visor.foto) visor.trocar(id); visor.forceActiveFocus() } else mos.forceActiveFocus() } },
        Assistir { id: assistir; anchors.fill: parent; janela: jan },
        Aviso { id: aviso; anchors.horizontalCenter: parent.horizontalCenter; y: parent.height - (barra.visible ? 116 : visor.visible ? 142 : 62); onDesfazer: Fotos.desfazerApagar() },

        FolhaImprimir { id: folhaImp; property string pdf; motor: Impressora; onPronto: (o) => Impressora.mandar(pdf, o, "Fotos") },
        Folha {
            id: novoAlbum
            property string antigo: ""
            property var ids: []
            function abrir(nome, l) { antigo = nome; ids = l; nomeAlbum.texto = nome; aberta = true; Qt.callLater(nomeAlbum.focar) }
            function feito() { if (antigo ? Fotos.renomearAlbum(antigo, nomeAlbum.texto) : Fotos.criarAlbum(nomeAlbum.texto, ids)) { const n = nomeAlbum.texto.replace(/\s+/g, " ").trim(); aberta = false; if (antigo) { if (jan.album === antigo) jan.ir("album:" + n) } else { Grade.largar(); if (!ids.length) jan.ir("album:" + n) } mos.forceActiveFocus() } }
            onFora: aberta = false
            Text { text: novoAlbum.antigo ? "Mudar o nome do álbum" : "Novo álbum"; font { family: Tema.fonte; pixelSize: 16; weight: 700 } color: Tema.tx }
            Text { visible: novoAlbum.ids.length > 0; text: novoAlbum.ids.length === 1 ? "Com a foto escolhida" : "Com as " + novoAlbum.ids.length + " fotos escolhidas"; font { family: Tema.fonte; pixelSize: 13 } color: Tema.tx62 }
            Campo { id: nomeAlbum; width: parent.width; height: 34; dica: "Nome do álbum"; onConfirmado: novoAlbum.feito(); Keys.onEscapePressed: novoAlbum.aberta = false }
            Row {
                anchors.right: parent.right; spacing: 8
                Acao { texto: "Cancelar"; secundario: true; implicitHeight: 32; onClicado: novoAlbum.aberta = false }
                Acao { texto: novoAlbum.antigo ? "Salvar" : "Criar álbum"; ativo: nomeAlbum.texto.trim() !== ""; implicitHeight: 32; onClicado: novoAlbum.feito() }
            }
        },
        Folha {
            id: deVez
            property var ids: []
            function perguntar(l) { ids = l; aberta = true }
            onFora: aberta = false
            Text { width: parent.width; wrapMode: Text.Wrap; text: deVez.ids.length === 1 ? "Apagar esta foto de vez?" : "Apagar " + deVez.ids.length + " fotos de vez?"; font { family: Tema.fonte; pixelSize: 16; weight: 700 } color: Tema.tx }
            Text { width: parent.width; wrapMode: Text.Wrap; text: "Não dá para trazer de volta depois."; font { family: Tema.fonte; pixelSize: 13 } color: Tema.tx62 }
            Row {
                anchors.right: parent.right; spacing: 8
                Acao { texto: "Cancelar"; secundario: true; implicitHeight: 32; onClicado: deVez.aberta = false }
                Acao { texto: "Apagar de vez"; color: "#D93025"; implicitHeight: 32; onClicado: { deVez.aberta = false; Fotos.apagarDeVez(deVez.ids); Grade.largar() } }
            }
        },
        Folha {
            id: pastas
            largura: 440
            onFora: aberta = false
            Text { text: "Pastas da biblioteca"; font { family: Tema.fonte; pixelSize: 16; weight: 700 } color: Tema.tx }
            Text { width: parent.width; wrapMode: Text.Wrap; text: "O app mostra as fotos e vídeos destas pastas e das que estão dentro delas. Tirar uma pasta daqui não apaga nada."; font { family: Tema.fonte; pixelSize: 13 } color: Tema.tx62 }
            Column {
                width: parent.width; spacing: 6
                Repeater {
                    model: Fotos.pastas
                    delegate: Rectangle {
                        id: lp
                        required property var modelData
                        width: parent.width; height: 38; radius: 10; color: Tema.fundoSuave
                        Simbolo { x: 11; anchors.verticalCenter: parent.verticalCenter; nome: "pasta"; tamanho: 18; cor: Tema.destaque }
                        Text { anchors { left: parent.left; leftMargin: 39; right: parent.right; rightMargin: 74; verticalCenter: parent.verticalCenter } elide: Text.ElideMiddle; text: lp.modelData.nome; font { family: Tema.fonte; pixelSize: 13 } color: Tema.tx }
                        Botaozinho { visible: !lp.modelData.fixa; anchors { right: parent.right; rightMargin: 12; verticalCenter: parent.verticalCenter } texto: "Tirar"; onClicado: Fotos.tirarPasta(lp.modelData.caminho) }
                    }
                }
            }
            Item {
                width: parent.width; height: 32
                Acao { texto: "Adicionar pasta…"; secundario: true; implicitHeight: 32; onClicado: jan.escolherPastaDeFotos() }
                Acao { anchors.right: parent.right; texto: "Pronto"; implicitHeight: 32; onClicado: pastas.aberta = false }
            }
        }
    ]
    // escolher pasta: a janela do sistema; se ela não responder, a do Qt (criada só nessa hora)
    property var idsParaSalvar: []
    function escolherPastaDeFotos() { Fotos.pedirPasta("Escolher uma pasta de fotos", "Adicionar", "biblioteca") }
    function pastaPronta(p, para) { if (para === "biblioteca") { Fotos.comecar(); Fotos.porPasta(p) } else Fotos.copiarPara(idsParaSalvar, p) }
    Connections {
        target: Fotos
        function onPastaEscolhida(p, para) { jan.pastaPronta(p, para) }
        function onSemPortal(t, para) { escolher.para = para; escolher.active = false; escolher.active = true; escolher.item.title = t; escolher.item.open() }
    }
    Loader {
        id: escolher
        property string para
        active: false
        source: active ? "EscolherPasta.qml" : ""
        Connections { target: escolher.item; function onEscolheu(p) { jan.pastaPronta(p, escolher.para); Qt.callLater(() => escolher.active = false) } }
    }
}
