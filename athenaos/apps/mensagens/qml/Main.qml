import QtQuick
import Qt.labs.platform as Plataforma

Moldura {
    id: jan
    title: "Mensagens"

    // ── barra de cima
    Plataforma.MenuBar {
        Plataforma.Menu { title: "Editar"
            Plataforma.MenuItem { text: "Marcar tudo como lido"; enabled: jan.lat.naoLidas > 0; onTriggered: Historico.marcarTudoComoLido() }
            Plataforma.MenuSeparator {}
            Plataforma.MenuItem { text: "Buscar"; shortcut: "Ctrl+F"; onTriggered: busca.focar() }
        }
        Plataforma.Menu { title: "Ver"
            Plataforma.MenuItem { text: "Todas"; shortcut: "Ctrl+1"; checkable: true; checked: Historico.filtro === "todas"; onTriggered: Historico.filtro = "todas" }
            Plataforma.MenuItem { text: "Não lidas"; shortcut: "Ctrl+2"; checkable: true; checked: Historico.filtro === "naolidas"; onTriggered: Historico.filtro = "naolidas" }
            Plataforma.MenuItem { text: "Hoje"; shortcut: "Ctrl+3"; checkable: true; checked: Historico.filtro === "hoje"; onTriggered: Historico.filtro = "hoje" }
            Plataforma.MenuSeparator {}
            Plataforma.MenuItem { text: "Não perturbe"; checkable: true; checked: Historico.naoPerturbe; onTriggered: Historico.definirNaoPerturbe(!Historico.naoPerturbe) }
        }
        MenuJanela { janela: jan }
    }

    readonly property var lat: Historico.lateral
    readonly property var atual: Historico.atual
    readonly property bool deApp: !!atual.chave

    // ─── lateral: busca, filtros, apps, navegador, celular e Não perturbe embaixo
    lateral: [
        Busca {
            id: busca
            x: 12; y: 16; width: 238
            dica: "Buscar nos avisos"
            onTextoChanged: Historico.busca = texto
        },
        Flickable {
            x: 4; y: 54; width: parent.width - 8
            height: parent.height - 54 - 68
            contentHeight: listaLateral.implicitHeight + 8
            clip: true
            boundsBehavior: Flickable.StopAtBounds
            Column {
                id: listaLateral
                width: parent.width
                spacing: 1
                Repeater {
                    model: [{ id: "todas", nome: "Todas", s: "sino", cor: "#0A84FF", n: jan.lat.todas },
                            { id: "naolidas", nome: "Não lidas", s: "ponto", cor: "#FF9F0A", n: jan.lat.naoLidas },
                            { id: "hoje", nome: "Hoje", s: "sol", cor: "#FFB800", n: jan.lat.hoje }]
                    delegate: ItemLateral {
                        required property var modelData
                        nome: modelData.nome
                        direita: String(modelData.n || 0)
                        selecionado: Historico.filtro === modelData.id
                        onClicado: Historico.filtro = modelData.id
                        Quadradinho { simbolo: modelData.s; color: modelData.cor; lado: 20 }
                    }
                }
                Repeater {
                    model: [{ titulo: "Apps", l: jan.lat.apps || [] }, { titulo: "Do navegador", l: jan.lat.sites || [] }, { titulo: "Do celular", l: jan.lat.celular || [] }]
                    delegate: Column {
                        required property var modelData
                        width: parent.width
                        spacing: 1
                        visible: modelData.l.length > 0
                        CapituloLateral { text: modelData.titulo }
                        Repeater {
                            model: modelData.l
                            delegate: ItemLateral {
                                required property var modelData
                                nome: modelData.nome
                                direita: String(modelData.n)
                                selecionado: Historico.filtro === modelData.chave
                                onClicado: Historico.filtro = modelData.chave
                                IconeFonte { lado: 20; dados: modelData }
                            }
                        }
                    }
                }
            }
        },
        Rectangle {
            x: 12; width: parent.width - 24; height: 40
            y: parent.height - 14 - height
            radius: 10
            color: Tema.fundoSuave
            Quadradinho { id: lua; x: 10; anchors.verticalCenter: parent.verticalCenter; simbolo: "lua"; color: "#5E5CE6"; lado: 20 }
            Text {
                anchors { left: lua.right; leftMargin: 9; verticalCenter: parent.verticalCenter }
                text: "Não perturbe"
                font { family: Tema.fonte; pixelSize: 13; weight: 500 }
                color: Tema.tx
            }
            Chave {
                anchors { right: parent.right; rightMargin: 10; verticalCenter: parent.verticalCenter }
                ligada: Historico.naoPerturbe
                onAlternada: (l) => Historico.definirNaoPerturbe(l)
            }
        }
    ]

    // ─── cabeçalho: nome do filtro (ou ícone + nome do app), quantos, "Marcar tudo como lido"
    cabecalho: Row {
        anchors.verticalCenter: parent.verticalCenter
        width: parent.width
        spacing: 12
        IconeFonte { visible: jan.deApp; lado: 24; dados: jan.atual; anchors.verticalCenter: parent.verticalCenter }
        Text {
            anchors.verticalCenter: parent.verticalCenter
            text: jan.deApp ? jan.atual.nome : (Historico.filtro === "naolidas" ? "Não lidas" : Historico.filtro === "hoje" ? "Hoje" : "Todas")
            font { family: Tema.fonte; pixelSize: 15; weight: 600 }
            color: Tema.tx
        }
        Texto {
            anchors.verticalCenter: parent.verticalCenter
            tamanho: 12.5
            cor: Tema.tx2
            text: jan.deApp ? (Historico.totalNoFiltro === 1 ? "1 aviso" : Historico.totalNoFiltro + " avisos")
                 : (Historico.naoLidasNoFiltro === 1 ? "1 não lida" : Historico.naoLidasNoFiltro > 0 ? Historico.naoLidasNoFiltro + " não lidas" : "")
        }
    }
    Botaozinho {
        parent: jan.areaConteudo.parent
        visible: Historico.naoLidasNoFiltro > 0
        anchors { right: parent.right; rightMargin: 120; top: parent.top; topMargin: 17 }
        texto: "Marcar tudo como lido"
        onClicado: Historico.marcarTudoComoLido()
    }

    // ─── lista
    Flickable {
        id: rolagem
        anchors.fill: parent
        contentHeight: coluna.implicitHeight + 4 + 24
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        flickDeceleration: 4000
        maximumFlickVelocity: 4500
        Column {
            id: coluna
            x: 40; y: 4
            width: rolagem.width - 80

            // Não perturbe ligado
            Item {
                width: parent.width
                height: Historico.naoPerturbe ? faixa.height + 16 : 0
                visible: Historico.naoPerturbe
                Rectangle {
                    id: faixa
                    y: 16
                    width: parent.width
                    height: 54
                    radius: 12
                    color: Qt.rgba(94/255, 92/255, 230/255, Tema.escuro ? .22 : .1)
                    Simbolo { id: luaG; x: 14; anchors.verticalCenter: parent.verticalCenter; nome: "lua-grande"; tamanho: 20; cor: "#5E5CE6" }
                    Column {
                        anchors { left: luaG.right; leftMargin: 12; right: desligar.left; rightMargin: 12; verticalCenter: parent.verticalCenter }
                        spacing: 2
                        Text {
                            text: Historico.naoPerturbeAte ? "Não perturbe ligado até " + Historico.naoPerturbeAte : "Não perturbe ligado"
                            font { family: Tema.fonte; pixelSize: 13; weight: 600 }
                            color: Tema.tx
                        }
                        Texto { width: parent.width; text: "Os avisos continuam chegando aqui, sem som e sem aparecer na tela"; tamanho: 12.5; cor: Tema.tx62; elide: Text.ElideRight }
                    }
                    Acao {
                        id: desligar
                        anchors { right: parent.right; rightMargin: 14; verticalCenter: parent.verticalCenter }
                        texto: "Desligar"
                        color: "#5E5CE6"
                        onClicado: Historico.definirNaoPerturbe(false)
                    }
                }
            }

            // escolhas do app (quando um app está escolhido na lateral)
            Item {
                width: parent.width
                height: jan.deApp ? escolhas.height + 18 : 0
                visible: jan.deApp
                Cartao {
                    id: escolhas
                    y: 18
                    Linha {
                        height: 44
                        titulo: "Avisos do " + (jan.atual.nome || "")
                        Chave { ligada: !!jan.atual.ligado; onAlternada: (l) => Historico.definirEscolha(jan.atual.chave, "desligado", !l) }
                    }
                    Linha {
                        height: 44
                        titulo: "Mostrar na tela de descanso"
                        Chave { ligada: !!jan.atual.naTela; onAlternada: (l) => Historico.definirEscolha(jan.atual.chave, "semTela", !l) }
                    }
                    Linha {
                        height: 44
                        ultima: true
                        titulo: jan.atual.pausadoAte ? "Avisos pausados até " + jan.atual.pausadoAte : "Pausar os avisos deste app"
                        Acao { visible: !jan.atual.pausadoAte; secundario: true; texto: "1 hora"; onClicado: Historico.pausar(jan.atual.chave, "1h") }
                        Acao { visible: !jan.atual.pausadoAte; secundario: true; texto: "Até amanhã"; onClicado: Historico.pausar(jan.atual.chave, "amanha") }
                        Acao { visible: !!jan.atual.pausadoAte; secundario: true; texto: "Retomar"; onClicado: Historico.pausar(jan.atual.chave, "") }
                    }
                }
            }

            Repeater {
                model: Historico.grupos
                delegate: Column {
                    id: grupo
                    required property var modelData
                    width: coluna.width
                    Titulo { text: grupo.modelData.titulo }
                    Cartao {
                        Repeater {
                            model: grupo.modelData.itens
                            delegate: LinhaAviso {
                                required property var modelData
                                required property int index
                                dados: modelData
                                ultima: index === grupo.modelData.itens.length - 1
                            }
                        }
                    }
                }
            }

            // vazio
            Item {
                width: parent.width
                height: 320
                visible: Historico.grupos.length === 0
                Column {
                    anchors.centerIn: parent
                    spacing: 10
                    Quadradinho { anchors.horizontalCenter: parent.horizontalCenter; simbolo: "sino"; color: Tema.tx3; lado: 48; proporcao: .7 }
                    Text {
                        anchors.horizontalCenter: parent.horizontalCenter
                        text: Historico.busca ? "Nenhum aviso com “" + Historico.busca + "”" : (Historico.filtro === "naolidas" ? "Tudo lido" : "Nenhum aviso por aqui")
                        font { family: Tema.fonte; pixelSize: 15; weight: 600 }
                        color: Tema.tx
                    }
                    Texto {
                        anchors.horizontalCenter: parent.horizontalCenter
                        text: "Os avisos dos apps, dos sites e do celular aparecem aqui."
                        tamanho: 12.5
                        cor: Tema.tx2
                    }
                }
            }
        }
    }
}
