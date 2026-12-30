import QtQuick
import Qt.labs.platform as Plataforma

Moldura {
    id: jan
    title: "Unidades"
    // no meio de formatar, apagar ou ejetar, a janela não fecha: o disco ficaria pela metade, ou sem o relatório
    onClosing: (e) => { if (Discos.ocupado || Apagamento.trabalhando) { e.accepted = false; quisSair = true; if (Apagamento.trabalhando) recado.mostrar("O disco está sendo apagado. Pode minimizar a janela") } }

    // ── barra de cima
    Plataforma.MenuBar {
        Plataforma.Menu { title: "Disco"
            Plataforma.MenuItem { text: "Abrir no Arquivos"; shortcut: "Ctrl+O"; enabled: !!jan.d && !Discos.ocupado; onTriggered: Discos.abrir(jan.d.id) }
            Plataforma.MenuItem { text: "Ver o que ocupa espaço"; enabled: !!jan.d && jan.raizEspaco !== ""; onTriggered: jan.verEspaco() }
            Plataforma.MenuSeparator {}
            Plataforma.MenuItem { text: "Ejetar"; shortcut: "Ctrl+E"; enabled: !!jan.d && jan.d.conectado && !Discos.ocupado; onTriggered: Discos.ejetar(jan.d.id) }
            Plataforma.MenuItem { text: "Formatar…"; enabled: !!jan.d && jan.d.conectado && !Discos.ocupado; onTriggered: folha.abrir() }
            Plataforma.MenuItem { text: "Partições…"; enabled: !!jan.d && !jan.d.conectado && !jan.d.daAthena; onTriggered: Discos.particoes() }
            Plataforma.MenuSeparator {}
            Plataforma.MenuItem { text: "Apagar com segurança…"; enabled: !!jan.d && !jan.d.daAthena && !Discos.ocupado && !Apagamento.trabalhando; onTriggered: folhaApagar.abrir(jan.d) }
        }
        MenuJanela { janela: jan }
    }
    property string escolhido: ""
    readonly property var d: Discos.lista.find(x => x.id === escolhido) || Discos.lista[0] || null
    readonly property var internos: Discos.lista.filter(x => !x.conectado)
    readonly property var conectados: Discos.lista.filter(x => x.conectado)
    // "o que ocupa espaço": a pasta pessoal no disco do sistema; nos outros, onde o disco abre
    property bool espaco: false
    readonly property string raizEspaco: !d ? "" : d.sistema ? Espaco.pastaPessoal() : (d.pontos && d.pontos.length ? d.pontos[0] : "")
    function verEspaco() { espaco = true; paginaEspaco.abrir(raizEspaco) }
    onEscolhidoChanged: if (espaco) { espaco = false; Espaco.parar() }
    Component.onCompleted: {
        if (discoInicial) {
            const t = discoInicial.toLowerCase()
            const a = Discos.lista.find(x => (x.nome + " " + x.sub + " " + x.dispositivo + " " + x.tipo).toLowerCase().indexOf(t) >= 0)
            if (a) escolhido = a.id
        }
        if (demoApagar) Qt.callLater(() => folhaApagar.demo(jan.d, demoApagar))   // SOMENTE TESTE
        if (abrirEspaco) Qt.callLater(jan.verEspaco)
    }
    Connections { target: Discos; function onAviso(t) { recado.mostrar(t) } }

    lateral: Flickable {
        x: 4; y: 54 - 14; width: parent.width - 8
        height: parent.height - y - 8
        contentHeight: col.implicitHeight
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        Column {
            id: col
            width: parent.width
            spacing: 1
            Repeater {
                model: [{ t: "Neste computador", l: jan.internos }, { t: "Conectados", l: jan.conectados }]
                delegate: Column {
                    id: grupo
                    required property var modelData
                    width: col.width
                    spacing: 1
                    visible: modelData.l.length > 0 || modelData.t === "Conectados"
                    CapituloLateral { text: grupo.modelData.t }
                    Texto {
                        visible: grupo.modelData.l.length === 0
                        leftPadding: 8; topPadding: 2
                        text: "Nenhum pendrive ou HD conectado"
                        tamanho: 12; cor: Tema.tx3
                    }
                    Repeater {
                        model: grupo.modelData.l
                        delegate: Item {
                            required property var modelData
                            width: col.width; height: 44
                            ItemLateral {
                                anchors.fill: parent
                                nome: modelData.nome
                                sub: modelData.sub
                                selecionado: jan.d && jan.d.id === modelData.id
                                onClicado: jan.escolhido = modelData.id
                                Quadradinho { simbolo: modelData.simbolo; color: modelData.cor; lado: 30 }
                            }
                            Rectangle {
                                visible: modelData.conectado
                                anchors { right: parent.right; rightMargin: 6; verticalCenter: parent.verticalCenter }
                                width: 24; height: 24; radius: 6
                                color: maEj.containsMouse ? Tema.selecao : "transparent"
                                Simbolo { anchors.centerIn: parent; nome: "ejetar"; tamanho: 13; cor: Tema.tx3 }
                                Toque { id: maEj; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: Discos.ejetar(modelData.id) }
                            }
                        }
                    }
                }
            }
        }
    }

    cabecalho: [
        Row {
            visible: jan.espaco
            anchors.verticalCenter: parent.verticalCenter
            spacing: 10
            Text {
                anchors.verticalCenter: parent.verticalCenter
                text: "‹"; font { family: Tema.fonte; pixelSize: 22 } color: Tema.destaque
                Toque { anchors.fill: parent; anchors.margins: -8; cursorShape: Qt.PointingHandCursor; onClicked: paginaEspaco.voltar() }
            }
            Text { anchors.verticalCenter: parent.verticalCenter; text: paginaEspaco.pilha.length > 1 ? paginaEspaco.pasta.split("/").pop() : "O que ocupa espaço"
                   font { family: Tema.fonte; pixelSize: 15; weight: 600 } color: Tema.tx }
            Texto { anchors.verticalCenter: parent.verticalCenter; tamanho: 12.5; cor: Tema.tx2
                    text: (jan.d ? jan.d.nome : "") + (paginaEspaco.total > 0 ? " · " + (jan.d && jan.d.sistema && paginaEspaco.pilha.length === 1 ? "sua pasta, " : "") + Espaco.tamanho(paginaEspaco.total) : "") }
        },
        Row {
            visible: jan.espaco
            anchors { right: parent.right; verticalCenter: parent.verticalCenter }
            spacing: 8
            Acao { secundario: true; texto: "Abrir no Arquivos"; onClicado: Espaco.abrir(paginaEspaco.pasta) }
            Acao { secundario: true; texto: "Atualizar"; ativo: !Espaco.medindo; onClicado: paginaEspaco.medir() }
        },
        Row {
            visible: !!jan.d && !jan.espaco
            anchors { left: parent.left; right: acoes.left; rightMargin: 12; verticalCenter: parent.verticalCenter }
            clip: true
            spacing: 12
            Text { anchors.verticalCenter: parent.verticalCenter; text: jan.d ? jan.d.nome : ""; font { family: Tema.fonte; pixelSize: 15; weight: 600 } color: Tema.tx }
            Texto { anchors.verticalCenter: parent.verticalCenter; text: jan.d ? jan.d.sub : ""; tamanho: 12.5; cor: Tema.tx2; width: Math.min(implicitWidth, Math.max(0, parent.width - x)); elide: Text.ElideRight; visible: width > 60 }
        },
        Row {
            id: acoes
            visible: !!jan.d && !jan.espaco
            anchors { right: parent.right; verticalCenter: parent.verticalCenter }
            spacing: 8
            Acao { secundario: true; texto: "Abrir no Arquivos"; ativo: !Discos.ocupado; onClicado: Discos.abrir(jan.d.id) }
            Acao { visible: jan.d && jan.d.conectado; secundario: true; texto: "Ejetar"; ativo: !Discos.ocupado; onClicado: Discos.ejetar(jan.d.id) }
            Acao { visible: jan.d && jan.d.conectado; secundario: true; texto: "Formatar…"; ativo: !Discos.ocupado; onClicado: folha.abrir() }
            Acao { visible: jan.d && !jan.d.conectado && !jan.d.daAthena; secundario: true; texto: "Partições…"; onClicado: Discos.particoes() }
            Acao { visible: !!jan.d && !jan.d.daAthena; secundario: true; texto: "Apagar com segurança…"; ativo: !Discos.ocupado && !Apagamento.trabalhando; onClicado: folhaApagar.abrir(jan.d) }
        }
    ]

    PaginaEspaco {
        id: paginaEspaco
        anchors.fill: parent
        visible: jan.espaco
        onSair: jan.espaco = false
    }

    Flickable {
        id: rolagem
        visible: !jan.espaco
        anchors.fill: parent
        contentHeight: corpo.implicitHeight + 4 + 24
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        Column {
            id: corpo
            visible: !!jan.d
            x: 40; y: 4
            width: rolagem.width - 80
            readonly property var p: Discos.partes
            readonly property bool comPartes: jan.d && jan.d.sistema && corpo.p.apps !== undefined
            Item { width: 1; height: 24 }
            Cartao {
                Item {
                    width: parent.width
                    height: 18 + 32 + 12 + 14 + 10 + 16 + 18
                    Row {
                        x: 20; y: 18
                        spacing: 8
                        Text {
                            text: jan.d && jan.d.montado ? Formato.bytes(jan.d.usado) : (jan.d ? Formato.bytes(jan.d.tamanho) : "")
                            font { family: Tema.fonte; pixelSize: 26; weight: 700 }
                            color: Tema.tx
                        }
                        Text {
                            anchors.baseline: parent.children[0].baseline
                            text: jan.d && jan.d.montado ? "usados de " + Formato.bytes(jan.d.total) : (jan.d && jan.d.formato === "sem formato" ? "sem formato: precisa formatar para usar" : "não está aberto agora")
                            font { family: Tema.fonte; pixelSize: 13 }
                            color: Tema.tx2
                        }
                    }
                    Rectangle {
                        id: barra
                        x: 20; y: 18 + 32 + 12
                        width: parent.width - 40; height: 14; radius: 7
                        color: Tema.escuro ? Qt.rgba(1, 1, 1, .08) : Qt.rgba(0, 0, 0, .06)
                        clip: true
                        layer.enabled: true
                        readonly property real tot: jan.d && jan.d.total > 0 ? jan.d.total : 1
                        Row {
                            Repeater {
                                model: !jan.d || !jan.d.montado ? []
                                       : corpo.comPartes ? [{ v: corpo.p.sistema, c: "#8E8E93" }, { v: corpo.p.apps, c: "#5E5CE6" }, { v: corpo.p.pessoal, c: "#0A84FF" }]
                                       : [{ v: jan.d.usado, c: jan.d.sistema ? "#8E8E93" : "#0A84FF" }]
                                delegate: Rectangle {
                                    required property var modelData
                                    width: Math.max(0, modelData.v / barra.tot * barra.width); height: barra.height
                                    color: modelData.c
                                    Behavior on width { NumberAnimation { duration: 400; easing.type: Easing.OutCubic } }
                                }
                            }
                        }
                    }
                    Row {
                        x: 20; y: barra.y + 14 + 10
                        spacing: 18
                        visible: jan.d && jan.d.montado
                        Repeater {
                            model: corpo.comPartes ? [{ t: "Sistema", v: corpo.p.sistema, c: "#8E8E93" }, { t: "Apps", v: corpo.p.apps, c: "#5E5CE6" }, { t: "Seus arquivos", v: corpo.p.pessoal, c: "#0A84FF" }]
                                   : jan.d && jan.d.sistema ? [{ t: "Usado (separando o que é de cada um…)", v: -1, c: "#8E8E93" }] : [{ t: "Usado", v: -1, c: "#0A84FF" }]
                            delegate: Row {
                                required property var modelData
                                spacing: 5
                                Rectangle { width: 8; height: 8; radius: 4; color: modelData.c; anchors.verticalCenter: parent.verticalCenter }
                                Texto { text: modelData.t + (modelData.v >= 0 ? " " + Formato.bytes(modelData.v) : ""); tamanho: 12; cor: Tema.tx2 }
                            }
                        }
                    }
                    Texto {
                        visible: jan.d && jan.d.montado
                        anchors { right: parent.right; rightMargin: 20 }
                        y: barra.y + 14 + 10
                        text: jan.d ? Formato.bytes(jan.d.livre) + " livres" : ""
                        tamanho: 12; cor: Tema.tx2
                    }
                    // fechado: "Abrir"; sem formato (pendrive novo ou apagado): "Formatar…"
                    Acao {
                        readonly property bool semFormato: jan.d && jan.d.formato === "sem formato"
                        visible: jan.d && !jan.d.montado && (!semFormato || jan.d.conectado)
                        anchors { right: parent.right; rightMargin: 20; top: parent.top; topMargin: 20 }
                        texto: semFormato ? "Formatar…" : "Abrir"
                        ativo: !Discos.ocupado
                        onClicado: semFormato ? folha.abrir() : Discos.abrir(jan.d.id)
                    }
                }
            }
            Titulo { text: "Informações" }
            Cartao {
                Linha { titulo: "Tipo"; valor: jan.d ? jan.d.tipo : "" }
                Linha { titulo: "Formato"; valor: jan.d ? jan.d.formato : "" }
                Linha { titulo: "Saúde"; valor: jan.d ? jan.d.saude : "" }
                Linha { titulo: "Temperatura"; valor: jan.d ? jan.d.temperatura : ""; ultima: !(jan.d && jan.d.conectado) }
                Linha { visible: jan.d && jan.d.conectado; titulo: "Onde abre"; valor: jan.d && jan.d.pontos.length ? jan.d.pontos[0] : "fechado"; ultima: true }
            }
            Titulo { visible: jan.raizEspaco !== ""; text: jan.d && jan.d.sistema ? "Seus arquivos" : "Conteúdo" }
            Cartao {
                visible: jan.raizEspaco !== ""
                Linha {
                    titulo: "Ver o que ocupa espaço"
                    clicavel: true; ultima: true
                    onClicado: jan.verEspaco()
                    Texto { anchors.verticalCenter: parent.verticalCenter; text: "Pastas e arquivos maiores primeiro"; tamanho: 12.5; cor: Tema.tx2 }
                    Simbolo { anchors.verticalCenter: parent.verticalCenter; nome: "chevron"; tamanho: 12; cor: Tema.tx3 }
                }
            }
            Texto {
                width: parent.width
                topPadding: 14
                wrapMode: Text.Wrap
                tamanho: 12; cor: Tema.tx2
                text: !jan.d ? "" : jan.d.daAthena ? "A Athena está rodando deste pendrive agora: ele não pode ser ejetado nem formatado. Desligue antes de tirar."
                    : jan.d.sistema ? "O disco do sistema não pode ser formatado daqui. Em um pendrive ou HD externo aparecem \"Ejetar\" e \"Formatar…\"."
                    : jan.d.conectado ? "Antes de tirar, toque em Ejetar: assim nada fica pela metade."
                    : "Para mudar as partições deste disco, use \"Partições…\"."
            }
        }
    }

    property bool quisSair: false
    Connections { target: Discos; ignoreUnknownSignals: true; function onOcupadoMudou() { jan.quisSair = false } }
    sobre: [
    FolhaApagar {
        id: folhaApagar
        onFormatar: folha.abrir()
    },
    Folha {
        id: folha
        largura: 420
        property int tipo: 0
        readonly property var tipos: [
            { id: "exfat", nome: "exFAT", t: "Funciona no Windows, no Mac, na TV e no celular. Aceita arquivos grandes." },
            { id: "vfat", nome: "FAT32", t: "Funciona em quase tudo, até em som de carro. Arquivos de até 4 GB." },
            { id: "ntfs", nome: "NTFS", t: "O formato do Windows." },
            { id: "ext4", nome: "ext4", t: "Só para computadores com Linux." }]
        function abrir() { nomeNovo.texto = jan.d && jan.d.rotulo ? jan.d.rotulo : "PENDRIVE"; tipo = 0; aberta = true }
        onFora: aberta = false
        Text { text: "Formatar " + (jan.d ? jan.d.nome.toLowerCase() : ""); font { family: Tema.fonte; pixelSize: 15; weight: 600 } color: Tema.tx }
        Texto { width: parent.width; wrapMode: Text.Wrap; text: "Tudo o que está nele será apagado. Não tem como desfazer."; tamanho: 12.5; cor: "#FF3B30" }
        Campo { id: nomeNovo; width: parent.width; dica: "Nome" }
        Segmentos { opcoes: folha.tipos.map(t => t.nome); atual: folha.tipo; onEscolhido: (i) => folha.tipo = i }
        Texto { width: parent.width; wrapMode: Text.Wrap; text: folha.tipos[folha.tipo].t; tamanho: 12; cor: Tema.tx2 }
        Item {
            width: parent.width; height: 30
            Row {
                anchors.right: parent.right
                spacing: 8
                Acao { secundario: true; texto: "Cancelar"; onClicado: folha.aberta = false }
                Acao {
                    texto: "Apagar e formatar"
                    color: "#FF3B30"
                    onClicado: { Discos.formatar(jan.d.id, nomeNovo.texto, folha.tipos[folha.tipo].id); folha.aberta = false }
                }
            }
        }
    },
    Recado {
        id: recado
        anchors { horizontalCenter: parent.horizontalCenter; bottom: parent.bottom; bottomMargin: 24 }
        fixo: Discos.ocupado ? (jan.quisSair ? "Trabalhando no disco… Espere terminar" : "Trabalhando…") : ""
    }
    ]
}
