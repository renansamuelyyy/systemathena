import QtQuick
import Qt.labs.platform as Plataforma

Moldura {
    id: jan
    title: "Gravador"

    // ── barra de cima
    Plataforma.MenuBar {
        Plataforma.Menu { title: "Arquivo"
            Plataforma.MenuItem { text: Gravador.gravando ? "Parar de gravar" : "Gravar"; shortcut: "Ctrl+R"; onTriggered: Gravador.gravando ? Gravador.pararGravacao() : Gravador.gravar() }
            Plataforma.MenuSeparator {}
            Plataforma.MenuItem { text: "Mostrar na pasta"; enabled: !!jan.atual && !Gravador.gravando; onTriggered: Gravador.mostrarNoArquivos(Gravador.atual) }
            Plataforma.MenuItem { text: "Copiar o arquivo"; enabled: !!jan.atual && !Gravador.gravando; onTriggered: Gravador.copiar(Gravador.atual) }
            Plataforma.MenuItem { text: "Enviar para o celular"; enabled: !!jan.atual && !Gravador.gravando && Gravador.temCelular; onTriggered: Gravador.enviarAoCelular(Gravador.atual) }
            Plataforma.MenuSeparator {}
            Plataforma.MenuItem { text: "Apagar"; enabled: !!jan.atual && !Gravador.gravando; onTriggered: Gravador.apagar(Gravador.atual) }
        }
        Plataforma.Menu { title: "Controles"
            Plataforma.MenuItem { text: "Tocar ou pausar"; enabled: !!jan.atual && !Gravador.gravando; onTriggered: Gravador.tocarOuPausar() }
            Plataforma.MenuItem { text: "Voltar 15 segundos"; enabled: !!jan.atual && !Gravador.gravando; onTriggered: Gravador.pular(-15000) }
            Plataforma.MenuItem { text: "Avançar 15 segundos"; enabled: !!jan.atual && !Gravador.gravando; onTriggered: Gravador.pular(15000) }
            Plataforma.MenuItem { text: "Mudar a velocidade"; enabled: !!jan.atual && !Gravador.gravando; onTriggered: Gravador.trocarVelocidade() }
        }
        MenuJanela { janela: jan }
    }
    readonly property var atual: Gravador.gravacoes.find(g => g.caminho === Gravador.atual) || null
    property string filtro: ""
    readonly property var lista: Gravador.gravacoes.filter(g => !filtro || g.nome.toLowerCase().indexOf(filtro.toLowerCase()) >= 0)
    onClosing: if (Gravador.gravando) Gravador.pararGravacao()

    // aviso rápido embaixo ("Copiado", "Nenhum microfone…")
    property string recado: ""
    Connections { target: Gravador; function onAviso(t) { jan.recado = t; apagarRecado.restart() } }
    Timer { id: apagarRecado; interval: 3500; onTriggered: jan.recado = "" }

    lateral: [
        Busca {
            x: 12; y: 16; width: 238
            dica: "Buscar gravações"
            onTextoChanged: jan.filtro = texto
        },
        ListView {
            x: 4; y: 54; width: parent.width - 8
            height: parent.height - 54 - 8
            clip: true
            spacing: 1
            boundsBehavior: Flickable.StopAtBounds
            model: jan.lista
            delegate: ItemLateral {
                required property var modelData
                width: ListView.view.width
                nome: modelData.nome
                sub: modelData.data
                direita: modelData.duracaoTexto
                selecionado: Gravador.atual === modelData.caminho
                onClicado: if (!Gravador.gravando) Gravador.atual = modelData.caminho
                Quadradinho { simbolo: "mic"; color: "#FF3B30"; lado: 30 }
            }
        },
        Texto {
            visible: Gravador.gravacoes.length === 0
            x: 16; y: 62; width: parent.width - 32
            text: "As gravações ficam em Música › Gravações"
            wrapMode: Text.Wrap
            tamanho: 12; cor: Tema.tx3
        }
    ]

    cabecalho: [
        Row {
            id: titulo
            visible: !!jan.atual && !Gravador.gravando
            anchors.verticalCenter: parent.verticalCenter
            spacing: 12
            Item {
                width: editando ? campoNome.width : nomeTxt.implicitWidth
                height: 22
                anchors.verticalCenter: parent.verticalCenter
                property bool editando: false
                id: nomeCaixa
                Text {
                    id: nomeTxt
                    visible: !nomeCaixa.editando
                    anchors.verticalCenter: parent.verticalCenter
                    text: jan.atual ? jan.atual.nome : ""
                    font { family: Tema.fonte; pixelSize: 15; weight: 600 }
                    color: Tema.tx
                    MouseArea { anchors.fill: parent; onDoubleClicked: { nomeCaixa.editando = true; entradaNome.text = nomeTxt.text; entradaNome.forceActiveFocus(); entradaNome.selectAll() } }
                }
                Rectangle {
                    id: campoNome
                    visible: nomeCaixa.editando
                    width: Math.max(160, entradaNome.contentWidth + 20); height: 26; radius: 7
                    anchors.verticalCenter: parent.verticalCenter
                    color: Tema.seg
                    border { width: 2; color: Tema.destaque }
                    TextInput { activeFocusOnTab: true
                        id: entradaNome
                        anchors { fill: parent; leftMargin: 8; rightMargin: 8 }
                        verticalAlignment: TextInput.AlignVCenter
                        font { family: Tema.fonte; pixelSize: 15; weight: 600 }
                        color: Tema.tx
                        selectionColor: Tema.destaque; selectedTextColor: "#fff"
                        onAccepted: { Gravador.renomear(Gravador.atual, text); nomeCaixa.editando = false }
                        onActiveFocusChanged: if (!activeFocus && nomeCaixa.editando) { Gravador.renomear(Gravador.atual, text); nomeCaixa.editando = false }
                        Keys.onEscapePressed: nomeCaixa.editando = false
                    }
                }
            }
            Texto {
                anchors.verticalCenter: parent.verticalCenter
                text: jan.atual ? jan.atual.data + (jan.atual.duracaoTexto ? " · " + jan.atual.duracaoTexto : "") : ""
                tamanho: 12.5; cor: Tema.tx2
            }
        },
        Text {
            visible: Gravador.gravando
            anchors.verticalCenter: parent.verticalCenter
            text: "Gravando…"
            font { family: Tema.fonte; pixelSize: 15; weight: 600 }
            color: "#FF3B30"
        },
        Row {
            visible: !!jan.atual && !Gravador.gravando
            anchors { right: parent.right; verticalCenter: parent.verticalCenter }
            spacing: 8
            Acao {
                id: compartilhar
                secundario: true
                texto: "Compartilhar"
                onClicado: {
                    const op = ["Mostrar na pasta", "Copiar o arquivo"].concat(Gravador.temCelular ? ["Enviar para o celular"] : [])
                    Tema.pedirMenu(compartilhar, op, -1, (i) => {
                        if (i === 0) Gravador.mostrarNoArquivos(Gravador.atual)
                        else if (i === 1) Gravador.copiar(Gravador.atual)
                        else Gravador.enviarAoCelular(Gravador.atual)
                    })
                }
            }
            Acao { secundario: true; texto: "Apagar"; onClicado: Gravador.apagar(Gravador.atual) }
        }
    ]

    // ─── onda e controles
    Item {
        anchors.fill: parent

        // tocar uma gravação
        Column {
            visible: !!jan.atual && !Gravador.gravando
            x: 40; y: 4 + 24
            width: parent.width - 80
            spacing: 0
            Cartao {
                Item {
                    width: parent.width
                    height: 220
                    Onda {
                        id: onda
                        x: 24; width: parent.width - 48
                        y: 20; height: parent.height - 40
                        picos: Gravador.picos
                        progresso: Gravador.duracao > 0 ? Gravador.posicao / Gravador.duracao : 0
                    }
                    Rectangle {   // onde está tocando
                        x: onda.x + onda.progresso * onda.width - 1
                        y: 20; width: 2; height: parent.height - 40
                        radius: 1
                        color: "#FF3B30"
                        visible: Gravador.picos.length > 0
                    }
                    Texto { visible: Gravador.picos.length === 0; anchors.centerIn: parent; text: "Desenhando a onda…"; tamanho: 12; cor: Tema.tx3 }
                    MouseArea {
                        anchors.fill: onda
                        cursorShape: Qt.PointingHandCursor
                        onPressed: (m) => Gravador.buscar(Math.max(0, Math.min(1, m.x / width)) * Gravador.duracao)
                        onPositionChanged: (m) => { if (pressed) Gravador.buscar(Math.max(0, Math.min(1, m.x / width)) * Gravador.duracao) }
                    }
                }
                Item {
                    width: parent.width; height: 32
                    Texto { x: 24; y: 0; text: Formato.duracao(Gravador.posicao); tamanho: 12; cor: Tema.tx2; recursos: { "tnum": 1 } }
                    Texto { anchors { right: parent.right; rightMargin: 24 } y: 0; text: Formato.duracao(Gravador.duracao); tamanho: 12; cor: Tema.tx2; recursos: { "tnum": 1 } }
                }
            }
            Item { width: 1; height: 22 }
            Row {
                anchors.horizontalCenter: parent.horizontalCenter
                spacing: 28
                Botaozinho { anchors.verticalCenter: parent.verticalCenter; texto: "−15 s"; cor: Tema.tx; onClicado: Gravador.pular(-15000) }
                Rectangle {
                    width: 56; height: 56; radius: 28
                    color: Tema.tx
                    opacity: maPlay.pressed ? .8 : 1
                    Simbolo { anchors.centerIn: parent; anchors.horizontalCenterOffset: Gravador.tocando ? 0 : 2; nome: Gravador.tocando ? "pausa" : "play"; tamanho: 20; cor: Tema.conteudo }
                    Toque { id: maPlay; anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: Gravador.tocarOuPausar() }
                }
                Botaozinho { anchors.verticalCenter: parent.verticalCenter; texto: "+15 s"; cor: Tema.tx; onClicado: Gravador.pular(15000) }
                Rectangle {
                    anchors.verticalCenter: parent.verticalCenter
                    width: vel.implicitWidth + 16; height: 22; radius: 6
                    color: Tema.seg
                    Texto { id: vel; anchors.centerIn: parent; text: String(Gravador.velocidade).replace(".", ",") + "×"; tamanho: 12.5; peso: 500; cor: Tema.tx2 }
                    Toque { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: Gravador.trocarVelocidade() }
                }
            }
        }

        // gravando: a onda ao vivo e o tempo
        Column {
            visible: Gravador.gravando
            x: 40; y: 28
            width: parent.width - 80
            spacing: 22
            Cartao {
                Item {
                    width: parent.width
                    height: 220
                    Onda {
                        x: 24; width: parent.width - 48
                        y: 20; height: parent.height - 40
                        picos: { const l = Gravador.aoVivo; return Array(Math.max(0, 120 - l.length)).fill(0).concat(l) }
                        barras: 120
                        progresso: 1
                    }
                }
            }
            Text {
                anchors.horizontalCenter: parent.horizontalCenter
                text: Formato.duracao(Gravador.tempoGravando)
                font { family: Tema.fonte; pixelSize: 48; weight: 300; letterSpacing: -1; features: { "tnum": 1 } }
                color: Tema.tx
            }
        }

        // sem gravações
        Column {
            visible: !jan.atual && !Gravador.gravando
            anchors { horizontalCenter: parent.horizontalCenter; verticalCenter: parent.verticalCenter; verticalCenterOffset: -40 }
            spacing: 10
            Quadradinho { anchors.horizontalCenter: parent.horizontalCenter; simbolo: "mic"; color: "#FF3B30"; lado: 56; proporcao: .7 }
            Text { anchors.horizontalCenter: parent.horizontalCenter; text: "Nenhuma gravação ainda"; font { family: Tema.fonte; pixelSize: 15; weight: 600 } color: Tema.tx }
            Texto { anchors.horizontalCenter: parent.horizontalCenter; text: Gravador.temMicrofone ? "Toque no botão vermelho para gravar." : "Conecte um microfone para gravar."; tamanho: 12.5; cor: Tema.tx2 }
        }

        // aviso rápido
        Rectangle {
            visible: opacity > 0
            opacity: jan.recado ? 1 : 0
            Behavior on opacity { NumberAnimation { duration: 200 } }
            anchors { horizontalCenter: parent.horizontalCenter; bottom: botaoGravar.top; bottomMargin: 16 }
            width: rec.implicitWidth + 28; height: 32; radius: 16
            color: Tema.escuro ? "#3A3D48" : "#1C1F26"
            Texto { id: rec; anchors.centerIn: parent; text: jan.recado; tamanho: 12.5; peso: 500; cor: "#FFFFFF" }
        }

        // gravar / parar
        Column {
            id: botaoGravar
            anchors { horizontalCenter: parent.horizontalCenter; bottom: parent.bottom; bottomMargin: 28 }
            spacing: 8
            opacity: Gravador.temMicrofone || Gravador.gravando ? 1 : .4
            Rectangle {
                anchors.horizontalCenter: parent.horizontalCenter
                width: 64; height: 64; radius: 32
                color: Tema.conteudo
                border { width: 4; color: Tema.escuro ? Qt.rgba(1, 1, 1, .2) : Qt.rgba(28/255, 31/255, 38/255, .15) }
                Rectangle {
                    anchors.centerIn: parent
                    width: Gravador.gravando ? 26 : 44
                    height: width
                    radius: Gravador.gravando ? 6 : 22
                    color: "#FF3B30"
                    Behavior on width { NumberAnimation { duration: 200; easing.type: Easing.OutCubic } }
                    Behavior on radius { NumberAnimation { duration: 200; easing.type: Easing.OutCubic } }
                    scale: maGravar.pressed ? .92 : 1
                }
                Toque {
                    id: maGravar
                    anchors.fill: parent
                    enabled: Gravador.temMicrofone || Gravador.gravando
                    cursorShape: Qt.PointingHandCursor
                    onClicked: Gravador.gravando ? Gravador.pararGravacao() : Gravador.gravar()
                }
            }
            Texto {
                anchors.horizontalCenter: parent.horizontalCenter
                text: Gravador.gravando ? "Parar" : (Gravador.temMicrofone ? "Gravar" : "Sem microfone")
                tamanho: 12; cor: Tema.tx2
            }
        }
    }

    Shortcut { sequence: "Space"; enabled: !Gravador.gravando && !nomeCaixa.editando; onActivated: Gravador.tocarOuPausar() }
}
