import QtQuick
import Qt.labs.platform as Plataforma

Moldura {
    id: jan
    title: "Criptografia"

    // ── barra de cima
    Plataforma.MenuBar {
        Plataforma.Menu { title: "Arquivo"
            Plataforma.MenuItem { text: "Novo cofre…"; shortcut: "Ctrl+N"; onTriggered: folhaTipo.abrir() }
            Plataforma.MenuSeparator {}
            Plataforma.MenuItem { text: "Destrancar…"; enabled: !!jan.c && !jan.c.aberto && !Cofres.ocupado; onTriggered: folhaSenha.abrir() }
            Plataforma.MenuItem { text: "Abrir no Arquivos"; enabled: !!jan.c && jan.c.aberto; onTriggered: Cofres.abrir(jan.c.id) }
            Plataforma.MenuItem { text: "Trancar"; shortcut: "Ctrl+L"; enabled: !!jan.c && jan.c.aberto && !Cofres.ocupado && !Fortes.ocupado; onTriggered: jan.forte ? Fortes.trancar(jan.c.id, false) : Cofres.trancar(jan.c.id) }
            Plataforma.MenuSeparator {}
            Plataforma.MenuItem { text: "Apagar o cofre…"; enabled: !!jan.c; onTriggered: folhaApagar.aberta = true }
        }
        MenuJanela { janela: jan }
    }
    property string escolhido: ""
    property string filtro: ""
    property bool ajustes: false
    property string codigoUsado: ""
    readonly property bool forte: !!c && !!c.forte
    readonly property var lista: Cofres.lista.filter(c => !filtro || c.nome.toLowerCase().indexOf(filtro.toLowerCase()) >= 0)
    readonly property var c: Cofres.lista.find(x => x.id === escolhido) || Cofres.lista[0] || null
    readonly property var opcoesTrancar: [5, 15, 30, 60, 0]
    function textoTrancar(m) { return m === 0 ? "nunca" : m === 60 ? "depois de 1 hora sem uso" : "depois de " + m + " min sem uso" }

    Connections {
        target: Cofres
        function onResultado(acao, ok, msg) {
            if (acao === "criar") { if (ok) { jan.escolhido = msg; folhaNovo.aberta = false } else folhaNovo.erro = msg }
            else if (acao === "destrancar") { if (ok) folhaSenha.aberta = false; else { folhaSenha.erro = msg; if (!senha.texto) senha.focar() } }
            else if (!ok) recado.mostrar(msg)
        }
    }

    Connections {
        target: Fortes
        function onResultado(acao, ok, dado) {
            if (acao === "criar" && ok) { jan.escolhido = dado; jan.ajustes = false }
            else if (acao === "destrancar" && ok) { jan.ajustes = false; Cofres.abrir(dado) }
            else if (acao === "codigo" && ok) {
                // abriu com o código: senha nova e chaves de novo (o código usado deixa de valer)
                const id = dado, cod = jan.codigoUsado
                folhaPedido.abrir({ titulo: "Senha nova e chaves", semSenha: true, chaves: true, acao: "refazer", botao: "Salvar",
                                    texto: "O cofre abriu com o código de recuperação. Crie uma senha nova e cadastre as chaves físicas que estão com você.",
                                    extras: [{ dica: "Senha nova", segredo: true }, { dica: "Repita a senha nova", segredo: true }],
                                    depois: (novo) => { jan.codigoUsado = ""; folhaCodigo.mostrar(novo, jan.c ? jan.c.nome : "") },
                                    faz: (s, ex, ch) => {
                                        if (Fortes.forca(ex[0]) < 2) return "Use uma senha mais forte: pelo menos 10 caracteres, misturando letras e números."
                                        if (ex[0] !== ex[1]) return "As duas senhas não são iguais."
                                        if (!ch.length) return "Cadastre pelo menos uma chave física."
                                        Fortes.refazer(id, cod, ex[0], Fortes.temChip && !!Fortes.detalhes(id).chip, ch); return "" } })
            }
            else if (!ok && ["trancar", "copia", "chave", "panico", "chip", "apagar"].indexOf(acao) >= 0 && !folhaPedido.aberta) recado.mostrar(dado)
            else if (ok && acao === "copia") recado.mostrar("Cópia de segurança feita.")
            else if (ok && acao === "escondido") recado.mostrar("Cofre escondido criado. Para abrir, tranque e destranque com a senha dele.")
        }
        function onTocarChave() { recado.mostrar("Encoste o dedo na chave de segurança") }
    }
    Component.onCompleted: {
        if (Inicio.escolher) jan.escolhido = Inicio.escolher
        if (Inicio.ajustes) jan.ajustes = true
        if (Inicio.codigo) Qt.callLater(() => vistaForte.mostrarCodigoDemo())
        if (Inicio.novo !== undefined) { folhaTipo.abrir(); folhaTipo.demo(Inicio.novo) }
        if (Inicio.escolher || Inicio.novo !== undefined) return
        // treino da senha: de tempos em tempos pede a senha só para conferir que você lembra
        for (const x of Cofres.lista)
            if (x.forte && Fortes.treinoPendente(x.id)) {
                jan.escolhido = x.id
                folhaPedido.abrir({ titulo: "Treino da senha · " + x.nome, texto: "Só para conferir que você lembra (com a chave física conectada). Nada é aberto.",
                                    botao: "Conferir", acao: "treino", depois: () => recado.mostrar("Certo! Você lembra da senha."),
                                    faz: (s) => { Fortes.treinar(x.id, s); return "" } })
                break
            }
    }

    lateral: [
        Busca { x: 12; y: 16; width: 238; dica: "Buscar cofres"; onTextoChanged: jan.filtro = texto },
        Column {
            x: 4; y: 54; width: parent.width - 8
            spacing: 1
            Repeater {
                model: jan.lista
                delegate: ItemLateral {
                    required property var modelData
                    nome: modelData.nome
                    sub: modelData.aberto ? "aberto" : "trancado"
                    selo: modelData.forte ? "FORTE" : ""
                    selecionado: jan.c && jan.c.id === modelData.id
                    onClicado: { jan.escolhido = modelData.id; jan.ajustes = false }
                    Quadradinho { simbolo: modelData.aberto ? "cadab" : "cad"; color: modelData.aberto ? "#34C759" : "#5E5CE6"; lado: 30 }
                }
            }
        },
        Acao {
            visible: Cofres.lista.length > 0
            x: 12; y: parent.height - 14 - height
            texto: "Novo cofre…"
            onClicado: folhaTipo.abrir()
        }
    ]

    cabecalho: Row {
        visible: !!jan.c
        anchors.verticalCenter: parent.verticalCenter
        spacing: 12
        Text { anchors.verticalCenter: parent.verticalCenter; text: jan.c ? jan.c.nome : ""; font { family: Tema.fonte; pixelSize: 15; weight: 600 } color: Tema.tx }
        Texto {
            anchors.verticalCenter: parent.verticalCenter
            text: !jan.c ? "" : (jan.forte ? "cofre forte · " : "cofre ") + (jan.c.aberto ? "aberto" : "trancado") + (jan.forte && jan.c.aberto && jan.ajustes ? " · ajustes" : "")
            tamanho: 12.5; cor: Tema.tx2
        }
    }

    Flickable {
        id: rolagem
        anchors.fill: parent
        contentHeight: (vistaForte.visible ? vistaForte.implicitHeight : vistaAjustes.visible ? vistaAjustes.implicitHeight : corpo.implicitHeight) + 4 + 24
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        VistaForteTrancado {
            id: vistaForte
            visible: jan.forte && !jan.c.aberto
            x: 40; width: rolagem.width - 80
            cofre: jan.forte ? jan.c : null
            onUsouCodigo: (c) => jan.codigoUsado = c
        }
        VistaAjustes {
            id: vistaAjustes
            visible: jan.forte && jan.c.aberto && jan.ajustes
            x: 40; width: rolagem.width - 80
            cofre: visible ? jan.c : null
            onPedir: (p) => folhaPedido.abrir(p)
            onMostrarCodigo: (c) => folhaCodigo.mostrar(c, jan.c.nome)
        }
        Column {
            id: corpo
            visible: !!jan.c && !(jan.forte && (!jan.c.aberto || jan.ajustes))
            x: 40; y: 4
            width: rolagem.width - 80
            spacing: 12
            Item { width: 1; height: 44 - 12 }
            Escudo { visible: jan.forte; anchors.horizontalCenter: parent.horizontalCenter; lado: 96; cor: "#34C759" }
            Rectangle {
                visible: !jan.forte
                anchors.horizontalCenter: parent.horizontalCenter
                width: 96; height: 96; radius: 26
                color: jan.c && jan.c.aberto ? "#34C759" : "#5E5CE6"
                Behavior on color { ColorAnimation { duration: 250 } }
                Simbolo { anchors.centerIn: parent; nome: jan.c && jan.c.aberto ? "cadab" : "cad"; tamanho: 56; cor: "#FFFFFF" }
            }
            Text {
                anchors.horizontalCenter: parent.horizontalCenter
                text: jan.c && jan.c.aberto ? "Este cofre está aberto" : "Este cofre está trancado"
                font { family: Tema.fonte; pixelSize: 20; weight: 700 }
                color: Tema.tx
            }
            Text {
                anchors.horizontalCenter: parent.horizontalCenter
                width: Math.min(420, parent.width)
                horizontalAlignment: Text.AlignHCenter
                wrapMode: Text.Wrap
                text: jan.c && jan.c.aberto ? "Os arquivos estão em " + jan.c.pasta + ". Ao trancar, a pasta some até você destrancar de novo."
                                            : "Os arquivos dentro dele ficam embaralhados no disco. Só abrem com a senha do cofre."
                font { family: Tema.fonte; pixelSize: 13 }
                color: Tema.tx2
            }
            Row {
                anchors.horizontalCenter: parent.horizontalCenter
                spacing: 8
                topPadding: 6
                Acao { visible: jan.c && !jan.c.aberto; texto: "Destrancar…"; ativo: !Cofres.ocupado; onClicado: folhaSenha.abrir() }
                Acao { visible: jan.c && jan.c.aberto; texto: "Abrir no Arquivos"; onClicado: Cofres.abrir(jan.c.id) }
                Acao { visible: jan.c && jan.c.aberto; secundario: true; texto: "Trancar"; ativo: !Cofres.ocupado && !Fortes.ocupado; onClicado: jan.forte ? Fortes.trancar(jan.c.id, false) : Cofres.trancar(jan.c.id) }
                Acao { visible: jan.forte && jan.c.aberto; secundario: true; texto: "Ajustes do cofre…"; onClicado: jan.ajustes = true }
            }
            Item { width: 1; height: 28 - 12 }
            Cartao {
                visible: !jan.forte
                width: Math.min(560, corpo.width)
                anchors.horizontalCenter: parent.horizontalCenter
                Linha { titulo: "Pasta"; valor: jan.c ? jan.c.pasta : "" }
                Linha {
                    titulo: "Tamanho"
                    valor: !jan.c || jan.c.tamanho < 0 ? "medindo…" : Formato.bytes(jan.c.tamanho) + " · " + jan.c.arquivos + (jan.c.arquivos === 1 ? " arquivo" : " arquivos")
                }
                Linha {
                    id: linhaTrancar
                    titulo: "Trancar sozinho"
                    valor: jan.c ? jan.textoTrancar(jan.c.trancarApos) : ""
                    clicavel: true
                    onClicado: Tema.pedirMenu(linhaTrancar, jan.opcoesTrancar.map(m => m === 0 ? "Nunca" : m === 60 ? "Depois de 1 hora sem uso" : "Depois de " + m + " min sem uso"),
                                              jan.opcoesTrancar.indexOf(jan.c.trancarApos), (i) => Cofres.trancarApos(jan.c.id, jan.opcoesTrancar[i]))
                }
                Linha { titulo: "Criado em"; valor: jan.c ? jan.c.criadoTexto : ""; ultima: true }
            }
            Texto {
                anchors.horizontalCenter: parent.horizontalCenter
                visible: jan.c && jan.c.aberto
                text: "Mudar o tempo vale a partir da próxima vez que destrancar"
                opacity: jan.forte ? 0 : 1
                tamanho: 11.5; cor: Tema.tx3
            }
            Botaozinho {
                anchors.horizontalCenter: parent.horizontalCenter
                visible: jan.c && !jan.c.aberto
                texto: "Apagar cofre…"
                cor: "#FF3B30"
                onClicado: folhaApagar.aberta = true
            }
        }
        // sem cofres
        Column {
            visible: Cofres.lista.length === 0
            anchors.centerIn: parent
            spacing: 10
            Quadradinho { anchors.horizontalCenter: parent.horizontalCenter; simbolo: "cad"; color: "#5E5CE6"; lado: 64; proporcao: .6 }
            Text { anchors.horizontalCenter: parent.horizontalCenter; text: "Nenhum cofre ainda"; font { family: Tema.fonte; pixelSize: 15; weight: 600 } color: Tema.tx }
            Texto {
                anchors.horizontalCenter: parent.horizontalCenter
                text: "Um cofre guarda arquivos trancados com senha"
                tamanho: 12.5; cor: Tema.tx2
            }
            Item { width: 1; height: 4 }
            Acao { anchors.horizontalCenter: parent.horizontalCenter; texto: "Novo cofre…"; onClicado: folhaTipo.abrir() }
        }
    }

    Recado { id: recado; anchors { horizontalCenter: parent.horizontalCenter; bottom: parent.bottom; bottomMargin: 24 } fixo: Cofres.ocupado ? "Trabalhando…" : (Fortes.ocupado && !folhaTipo.aberta && !folhaPedido.aberta && !vistaForte.visible ? Fortes.etapa : "") }

    sobre: [
        FolhaNovoForte { id: folhaTipo; onEscolheuComum: folhaNovo.abrir() },
        FolhaPedido { id: folhaPedido },
        FolhaCodigo { id: folhaCodigo },
        Folha {
            id: folhaSenha
            property string erro: ""
            function abrir() { erro = ""; senha.texto = ""; aberta = true; senha.focar() }
            function confirmar() { if (senha.texto) Cofres.destrancar(jan.c.id, senha.texto); senha.texto = "" }
            onFora: aberta = false
            Text { text: "Destrancar “" + (jan.c ? jan.c.nome : "") + "”"; font { family: Tema.fonte; pixelSize: 15; weight: 600 } color: Tema.tx }
            Campo { id: senha; width: parent.width; segredo: true; dica: "Senha do cofre"; onConfirmado: folhaSenha.confirmar() }
            Texto { visible: folhaSenha.erro !== ""; text: folhaSenha.erro; tamanho: 12.5; cor: "#FF3B30" }
            Item {
                width: parent.width; height: 30
                Row {
                    anchors.right: parent.right
                    spacing: 8
                    Acao { secundario: true; texto: "Cancelar"; onClicado: folhaSenha.aberta = false }
                    Acao { texto: "Destrancar"; ativo: !Cofres.ocupado; onClicado: folhaSenha.confirmar() }
                }
            }
        },
        Folha {
            id: folhaNovo
            property string erro: ""
            function abrir() { erro = ""; nomeCofre.texto = ""; s1.texto = ""; s2.texto = ""; aberta = true; nomeCofre.focar() }
            function confirmar() {
                if (s1.texto !== s2.texto) { erro = "As duas senhas não são iguais."; return }
                erro = ""
                Cofres.criar(nomeCofre.texto, s1.texto)
                s1.texto = ""; s2.texto = ""
            }
            onFora: aberta = false
            Text { text: "Novo cofre"; font { family: Tema.fonte; pixelSize: 15; weight: 600 } color: Tema.tx }
            Campo { id: nomeCofre; width: parent.width; dica: "Nome (ex.: Documentos pessoais)"; onConfirmado: s1.focar() }
            Campo { id: s1; width: parent.width; segredo: true; dica: "Senha (pelo menos 6 caracteres)"; onConfirmado: s2.focar() }
            Campo { id: s2; width: parent.width; segredo: true; dica: "Repita a senha"; onConfirmado: folhaNovo.confirmar() }
            Texto { width: parent.width; wrapMode: Text.Wrap; text: "Se esquecer a senha, ninguém consegue abrir o cofre, nem a Athena."; tamanho: 12; cor: Tema.tx2 }
            Texto { visible: folhaNovo.erro !== ""; width: parent.width; wrapMode: Text.Wrap; text: folhaNovo.erro; tamanho: 12.5; cor: "#FF3B30" }
            Item {
                width: parent.width; height: 30
                Row {
                    anchors.right: parent.right
                    spacing: 8
                    Acao { secundario: true; texto: "Cancelar"; onClicado: folhaNovo.aberta = false }
                    Acao { texto: "Criar cofre"; ativo: !Cofres.ocupado && nomeCofre.texto.trim() !== ""; onClicado: folhaNovo.confirmar() }
                }
            }
        },
        Folha {
            id: folhaApagar
            onFora: aberta = false
            Text { text: "Apagar o cofre “" + (jan.c ? jan.c.nome : "") + "”?"; font { family: Tema.fonte; pixelSize: 15; weight: 600 } color: Tema.tx }
            Texto {
                width: parent.width; wrapMode: Text.Wrap; tamanho: 12.5; cor: Tema.tx2
                text: jan.forte ? "As fechaduras do cofre são destruídas e o arquivo é apagado. Não tem volta, nem com o código de recuperação."
                                : "Ele vai para a Lixeira, ainda trancado. Esvaziando a Lixeira, os arquivos dele somem de vez."
            }
            Item {
                width: parent.width; height: 30
                Row {
                    anchors.right: parent.right
                    spacing: 8
                    Acao { secundario: true; texto: "Cancelar"; onClicado: folhaApagar.aberta = false }
                    Acao { texto: "Apagar"; color: "#FF3B30"; onClicado: { jan.forte ? Fortes.apagar(jan.c.id) : Cofres.apagar(jan.c.id); folhaApagar.aberta = false } }
                }
            }
        }
    ]
}
