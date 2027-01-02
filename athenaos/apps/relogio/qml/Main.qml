import QtQuick
import Qt.labs.platform as Plataforma
import QtQuick.Shapes

Moldura {
    id: jan
    title: "Relógio"
    comLateral: false

    // ── barra de cima
    Plataforma.MenuBar {
        Plataforma.Menu { title: "Arquivo"
            Plataforma.MenuItem { text: "Novo alarme…"; shortcut: "Ctrl+N"; onTriggered: { jan.aba = 1; folhaAlarme.abrir(null) } }
            Plataforma.MenuItem { text: "Adicionar cidade…"; onTriggered: { jan.aba = 0; folhaCidade.aberta = true } }
        }
        Plataforma.Menu { title: "Ver"
            Plataforma.MenuItem { text: "Relógio mundial"; shortcut: "Ctrl+1"; checkable: true; checked: jan.aba === 0; onTriggered: jan.aba = 0 }
            Plataforma.MenuItem { text: "Alarmes"; shortcut: "Ctrl+2"; checkable: true; checked: jan.aba === 1; onTriggered: jan.aba = 1 }
            Plataforma.MenuItem { text: "Timer"; shortcut: "Ctrl+3"; checkable: true; checked: jan.aba === 2; onTriggered: jan.aba = 2 }
            Plataforma.MenuItem { text: "Cronômetro"; shortcut: "Ctrl+4"; checkable: true; checked: jan.aba === 3; onTriggered: jan.aba = 3 }
        }
        MenuJanela { janela: jan }
    }
    readonly property var abas: ["mundial", "alarmes", "timer", "cronometro"]
    property int aba: Math.max(0, abas.indexOf(abaInicial || "alarmes"))
    Binding { target: Relogio; property: "verMundo"; value: jan.aba === 0 }

    cabecalho: Segmentos {
        anchors.verticalCenter: parent.verticalCenter
        opcoes: ["Relógio mundial", "Alarmes", "Timer", "Cronômetro"]
        atual: jan.aba
        onEscolhido: (i) => jan.aba = i
    }

    // relógio que anda (timer e cronômetro), só enquanto a aba está aberta
    property double agora: Relogio.agora()
    Timer {
        interval: jan.aba === 3 ? 31 : 250
        running: jan.visible && (jan.aba === 2 && Relogio.timer.estado === "rodando" || jan.aba === 3 && Relogio.cronometro.inicio > 0)
        repeat: true
        onTriggered: jan.agora = Relogio.agora()
    }

    Flickable {
        id: rolagem
        anchors.fill: parent
        contentHeight: Math.max(height, carregador.height + 24 + 24)
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        Loader {
            id: carregador
            width: Math.min(640, rolagem.width - 80)
            x: (rolagem.width - width) / 2
            y: 24
            sourceComponent: [mundial, alarmes, timer, cronometro][jan.aba]
            onSourceComponentChanged: entrada.restart()
            NumberAnimation { id: entrada; target: carregador; property: "opacity"; from: 0; to: 1; duration: Tema.duracao; easing.type: Easing.OutCubic }
        }
    }

    // ─── Relógio mundial
    Component {
        id: mundial
        Column {
            Item {
                width: parent.width; height: 26
                Text { anchors.verticalCenter: parent.verticalCenter; text: "Relógio mundial"; font { family: Tema.fonte; pixelSize: 13; weight: 600 } color: Tema.tx }
                Acao { anchors { right: parent.right; verticalCenter: parent.verticalCenter } texto: "Adicionar cidade"; onClicado: { folhaCidade.aberta = true; buscaCidade.focar() } }
            }
            Item { width: 1; height: 10 }
            Cartao {
                Repeater {
                    model: Relogio.cidades
                    delegate: Item {
                        id: linhaCidade
                        required property var modelData
                        required property int index
                        width: parent.width
                        height: 76
                        MouseArea { id: maCid; anchors.fill: parent; hoverEnabled: true }
                        Column {
                            anchors { left: parent.left; leftMargin: 18; verticalCenter: parent.verticalCenter }
                            spacing: 2
                            Text { text: modelData.cidade; font { family: Tema.fonte; pixelSize: 15; weight: 500 } color: Tema.tx }
                            Texto { text: modelData.detalhe; tamanho: 12.5; cor: Tema.tx2 }
                        }
                        Text {
                            id: horaCid
                            anchors { right: parent.right; rightMargin: tirar.visible ? 48 : 18; verticalCenter: parent.verticalCenter }
                            text: modelData.hora
                            font { family: Tema.fonte; pixelSize: 40; weight: 300; letterSpacing: -1; features: { "tnum": 1 } }
                            color: Tema.tx
                        }
                        Rectangle {
                            id: tirar
                            visible: !modelData.daqui && (maCid.containsMouse || maTirar.containsMouse)
                            anchors { right: parent.right; rightMargin: 16; verticalCenter: parent.verticalCenter }
                            width: 22; height: 22; radius: 11
                            color: maTirar.containsMouse ? "#FF3B30" : Tema.seg
                            Simbolo { anchors.centerIn: parent; nome: "fechar"; tamanho: 12; cor: maTirar.containsMouse ? "#fff" : Tema.tx2 }
                            MouseArea { id: maTirar; anchors.fill: parent; hoverEnabled: true; onClicked: Relogio.removerCidade(modelData.zona); onDoubleClicked: {} }
                        }
                        Rectangle { visible: index < Relogio.cidades.length - 1; anchors { left: parent.left; right: parent.right; bottom: parent.bottom } height: 1; color: Tema.linha }
                    }
                }
            }
            Texto {
                width: parent.width
                topPadding: 14
                horizontalAlignment: Text.AlignHCenter
                visible: Relogio.cidades.length < 2
                text: "Adicione cidades para ver a hora delas aqui"
                tamanho: 12; cor: Tema.tx2
            }
        }
    }

    // ─── Alarmes (o desenho)
    Component {
        id: alarmes
        Column {
            Item {
                width: parent.width; height: 26
                Text { anchors.verticalCenter: parent.verticalCenter; text: "Alarmes"; font { family: Tema.fonte; pixelSize: 13; weight: 600 } color: Tema.tx }
                Acao { anchors { right: parent.right; verticalCenter: parent.verticalCenter } texto: "Novo alarme"; onClicado: folhaAlarme.abrir(null) }
            }
            Item { width: 1; height: 10 }
            Cartao {
                visible: Relogio.alarmes.length > 0
                Repeater {
                    model: Relogio.alarmes
                    delegate: Item {
                        required property var modelData
                        required property int index
                        width: parent.width
                        height: 14 + 48 + 2 + 16 + 14
                        Realce { visible: maAl.containsMouse }
                        Toque { id: maAl; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: folhaAlarme.abrir(modelData) }
                        Column {
                            anchors { left: parent.left; leftMargin: 18; verticalCenter: parent.verticalCenter }
                            spacing: 2
                            Text {
                                text: modelData.hora
                                font { family: Tema.fonte; pixelSize: 40; weight: 300; letterSpacing: -1; features: { "tnum": 1 } }
                                color: modelData.ligado ? Tema.tx : Tema.tx3
                                Behavior on color { ColorAnimation { duration: Tema.duracao } }
                            }
                            Texto { text: (modelData.nome ? modelData.nome + " · " : "") + modelData.diasTexto; tamanho: 12.5; cor: Tema.tx2 }
                        }
                        Chave {
                            anchors { right: parent.right; rightMargin: 18; verticalCenter: parent.verticalCenter }
                            ligada: modelData.ligado
                            onAlternada: (l) => Relogio.ligarAlarme(modelData.id, l)
                        }
                        Rectangle { visible: index < Relogio.alarmes.length - 1; anchors { left: parent.left; right: parent.right; bottom: parent.bottom } height: 1; color: Tema.linha }
                    }
                }
            }
            Item {
                visible: Relogio.alarmes.length === 0
                width: parent.width; height: 260
                Column {
                    anchors.centerIn: parent
                    spacing: 10
                    Quadradinho { anchors.horizontalCenter: parent.horizontalCenter; simbolo: "relogio"; color: "#FF9F0A"; lado: 48; proporcao: .7 }
                    Text { anchors.horizontalCenter: parent.horizontalCenter; text: "Nenhum alarme"; font { family: Tema.fonte; pixelSize: 15; weight: 600 } color: Tema.tx }
                    Texto { anchors.horizontalCenter: parent.horizontalCenter; text: "Toque em “Novo alarme” para criar um."; tamanho: 12.5; cor: Tema.tx2 }
                }
            }
            Texto {
                width: parent.width
                topPadding: 14
                horizontalAlignment: Text.AlignHCenter
                visible: Relogio.proximo !== ""
                text: Relogio.proximo
                tamanho: 12; cor: Tema.tx2
            }
        }
    }

    // ─── Timer
    Component {
        id: timer
        Column {
            id: ct
            readonly property var t: Relogio.timer
            readonly property bool ativo: t.estado !== "parado"
            readonly property double restante: t.estado === "rodando" ? Math.max(0, t.fim - jan.agora) : t.restante
            spacing: 0
            // escolher o tempo
            Column {
                visible: !parent.ativo
                width: parent.width
                spacing: 18
                Item { width: 1; height: 16 }
                Row {
                    anchors.horizontalCenter: parent.horizontalCenter
                    id: rodas
                    spacing: 6
                    Roda { id: rh; maximo: 23; valor: 0; tamanho: 56 }
                    Text { text: ":"; anchors.verticalCenter: parent.verticalCenter; font { family: Tema.fonte; pixelSize: 56; weight: 300 } color: Tema.tx3 }
                    Roda { id: rm; maximo: 59; valor: 5; tamanho: 56 }
                    Text { text: ":"; anchors.verticalCenter: parent.verticalCenter; font { family: Tema.fonte; pixelSize: 56; weight: 300 } color: Tema.tx3 }
                    Roda { id: rs; maximo: 59; valor: 0; tamanho: 56 }
                }
                Item {      // cada nome no meio do seu número
                    anchors.horizontalCenter: parent.horizontalCenter
                    width: rodas.width; height: 14
                    Repeater { model: [{ r: rh, n: "horas" }, { r: rm, n: "minutos" }, { r: rs, n: "segundos" }]; delegate: Texto { required property var modelData; x: Math.round(modelData.r.x + (modelData.r.width - implicitWidth) / 2); text: modelData.n; tamanho: 11.5; cor: Tema.tx2 } }
                }
                Row {
                    anchors.horizontalCenter: parent.horizontalCenter
                    spacing: 8
                    Repeater {
                        model: [1, 3, 5, 10, 15, 30]
                        delegate: Acao {
                            required property var modelData
                            secundario: true
                            texto: modelData + " min"
                            onClicado: { rh.valor = 0; rm.valor = modelData; rs.valor = 0 }
                        }
                    }
                }
                Acao {
                    anchors.horizontalCenter: parent.horizontalCenter
                    texto: "Iniciar"
                    implicitWidth: 140; implicitHeight: 32
                    ativo: rh.valor + rm.valor + rs.valor > 0
                    onClicado: Relogio.iniciarTimer(rh.valor * 3600 + rm.valor * 60 + rs.valor)
                }
            }
            // contando
            Column {
                visible: parent.ativo
                width: parent.width
                spacing: 22
                Item { width: 1; height: 4 }
                Item {
                    anchors.horizontalCenter: parent.horizontalCenter
                    width: 280; height: 280
                    Shape {
                        anchors.fill: parent
                        preferredRendererType: Shape.CurveRenderer
                        ShapePath {
                            strokeColor: Tema.seg; strokeWidth: 10; fillColor: "transparent"; capStyle: ShapePath.RoundCap
                            PathAngleArc { centerX: 140; centerY: 140; radiusX: 132; radiusY: 132; startAngle: -90; sweepAngle: 360 }
                        }
                        ShapePath {
                            strokeColor: "#FF9F0A"; strokeWidth: 10; fillColor: "transparent"; capStyle: ShapePath.RoundCap
                            PathAngleArc {
                                centerX: 140; centerY: 140; radiusX: 132; radiusY: 132; startAngle: -90
                                sweepAngle: 360 * Math.max(0, Math.min(1, ct.restante / Math.max(1, Relogio.timer.duracao)))
                            }
                        }
                    }
                    Column {
                        id: restanteT
                        anchors.centerIn: parent
                        spacing: 4
                        Text {
                            anchors.horizontalCenter: parent.horizontalCenter
                            text: Formato.duracao(ct.restante + 999)
                            font { family: Tema.fonte; pixelSize: 52; weight: 300; letterSpacing: -1; features: { "tnum": 1 } }
                            color: Tema.tx
                        }
                        Texto {
                            anchors.horizontalCenter: parent.horizontalCenter
                            text: Relogio.timer.estado === "rodando" ? "termina às " + Qt.formatTime(new Date(Relogio.timer.fim), Aparencia.formatoHora) : "pausado"
                            tamanho: 12.5; cor: Tema.tx2
                        }
                    }
                }
                Row {
                    anchors.horizontalCenter: parent.horizontalCenter
                    spacing: 12
                    Acao { secundario: true; texto: "Cancelar"; implicitWidth: 120; implicitHeight: 32; onClicado: Relogio.cancelarTimer() }
                    Acao {
                        texto: Relogio.timer.estado === "rodando" ? "Pausar" : "Continuar"
                        color: Relogio.timer.estado === "rodando" ? "#FF9F0A" : Tema.destaque
                        implicitWidth: 120; implicitHeight: 32
                        onClicado: Relogio.timer.estado === "rodando" ? Relogio.pausarTimer() : Relogio.continuarTimer()
                    }
                }
                Texto {
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: "O timer continua contando com o Relógio fechado"
                    tamanho: 12; cor: Tema.tx2
                }
            }
        }
    }

    // ─── Cronômetro
    Component {
        id: cronometro
        Column {
            id: cc
            readonly property var c: Relogio.cronometro
            readonly property bool rodando: c.inicio > 0
            readonly property double total: c.acumulado + (rodando ? Math.max(0, jan.agora - c.inicio) : 0)
            readonly property var voltas: c.voltas || []
            // tempo de cada volta (diferença entre os totais)
            readonly property var parciais: voltas.map((v, i) => v - (i ? voltas[i - 1] : 0))
            readonly property double melhor: parciais.length > 1 ? Math.min.apply(null, parciais) : -1
            readonly property double pior: parciais.length > 1 ? Math.max.apply(null, parciais) : -1
            function texto(ms) {
                const cs = Math.floor(ms / 10) % 100, s = Math.floor(ms / 1000)
                const h = Math.floor(s / 3600), m = Math.floor(s % 3600 / 60), ss = s % 60
                const d = (n) => (n < 10 ? "0" : "") + n
                return (h > 0 ? h + ":" + d(m) : d(m)) + ":" + d(ss) + "," + d(cs)
            }
            spacing: 22
            Item { width: 1; height: 20 }
            Text {
                anchors.horizontalCenter: parent.horizontalCenter
                text: cc.texto(cc.total)
                font { family: Tema.fonte; pixelSize: 72; weight: 300; letterSpacing: -1.5; features: { "tnum": 1 } }
                color: Tema.tx
            }
            Row {
                anchors.horizontalCenter: parent.horizontalCenter
                spacing: 12
                Acao {
                    secundario: true
                    texto: cc.rodando ? "Volta" : "Zerar"
                    ativo: cc.rodando || cc.total > 0
                    implicitWidth: 120; implicitHeight: 32
                    onClicado: cc.rodando ? Relogio.voltaCronometro() : Relogio.zerarCronometro()
                }
                Acao {
                    texto: cc.rodando ? "Parar" : (cc.total > 0 ? "Continuar" : "Iniciar")
                    color: cc.rodando ? "#FF3B30" : "#34C759"
                    implicitWidth: 120; implicitHeight: 32
                    onClicado: cc.rodando ? Relogio.pausarCronometro() : Relogio.iniciarCronometro()
                }
            }
            Cartao {
                visible: cc.voltas.length > 0 || cc.rodando
                // a volta que está correndo em cima, depois as já feitas (da mais nova para a mais velha)
                Linha {
                    titulo: "Volta " + (cc.voltas.length + 1)
                    ultima: cc.voltas.length === 0
                    Text {
                        text: cc.texto(cc.total - (cc.voltas.length ? cc.voltas[cc.voltas.length - 1] : 0))
                        font { family: Tema.fonte; pixelSize: 13; features: { "tnum": 1 } }
                        color: Tema.tx
                    }
                }
                Repeater {
                    model: cc.parciais.length
                    delegate: Linha {
                        id: volta
                        required property int index
                        readonly property int n: cc.parciais.length - index          // da mais nova para a mais velha
                        readonly property double ms: cc.parciais[n - 1]
                        titulo: "Volta " + n
                        ultima: index === cc.parciais.length - 1
                        Text {
                            text: cc.texto(volta.ms)
                            font { family: Tema.fonte; pixelSize: 13; features: { "tnum": 1 } }
                            color: volta.ms === cc.melhor ? "#34C759" : volta.ms === cc.pior ? "#FF3B30" : Tema.tx
                        }
                    }
                }
            }
        }
    }

    // ─── folhas
    sobre: [
        AvisoBaixo { id: aviso; anchors.bottomMargin: 40 },
        Folha {
            id: folhaAlarme
            property var editando: null
            property var dias: []
            function abrir(a) {
                editando = a
                const agora = new Date()
                fh.valor = a ? a.h : agora.getHours()
                fm.valor = a ? a.m : 0
                nomeAlarme.texto = a ? (a.nome || "") : ""
                dias = a ? (a.dias || []).slice() : []
                retrato = foto(); aberta = true
                Qt.callLater(() => fh.forceActiveFocus())
            }
            property string retrato: ""
            function foto() { return JSON.stringify([fh.valor, fm.valor, nomeAlarme.texto.trim(), dias]) }
            avisaAoSair: true; mudou: () => foto() !== retrato
            onSaiuSemGuardar: { const c = [editando, fh.valor, fm.valor, nomeAlarme.texto, dias, retrato]; aviso.mostrarCom("O alarme não foi guardado", "Voltar", () => { editando = c[0]; fh.valor = c[1]; fm.valor = c[2]; nomeAlarme.texto = c[3]; dias = c[4]; retrato = c[5]; aberta = true }) }
            function salvar() {
                const a = { h: fh.valor, m: fm.valor, nome: nomeAlarme.texto.trim(), dias: dias, ligado: true }
                if (editando) a.id = editando.id
                Relogio.salvarAlarme(a)
                aberta = false
            }
            onFora: sair()
            largura: 400
            Text { text: folhaAlarme.editando ? "Editar alarme" : "Novo alarme"; font { family: Tema.fonte; pixelSize: 15; weight: 600 } color: Tema.tx }
            Row {
                anchors.horizontalCenter: parent.horizontalCenter
                spacing: 6
                Roda { id: fh; maximo: 23 }
                Text { text: ":"; anchors.verticalCenter: parent.verticalCenter; font { family: Tema.fonte; pixelSize: 48; weight: 300 } color: Tema.tx3 }
                Roda { id: fm; maximo: 59 }
            }
            Campo { id: nomeAlarme; width: parent.width; dica: "Nome (ex.: Faculdade)"; onConfirmado: folhaAlarme.salvar() }
            Texto { text: "Repetir"; tamanho: 12.5; cor: Tema.tx2 }
            Row {
                spacing: 8
                Repeater {
                    model: [{ d: 0, l: "D" }, { d: 1, l: "S" }, { d: 2, l: "T" }, { d: 3, l: "Q" }, { d: 4, l: "Q" }, { d: 5, l: "S" }, { d: 6, l: "S" }]
                    delegate: Rectangle {
                        required property var modelData
                        readonly property bool marcado: folhaAlarme.dias.indexOf(modelData.d) >= 0
                        width: 36; height: 36; radius: 18
                        color: marcado ? Tema.destaque : Tema.seg
                        Text { anchors.centerIn: parent; text: modelData.l; font { family: Tema.fonte; pixelSize: 13; weight: 600 } color: parent.marcado ? "#fff" : Tema.tx }
                        Toque {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                const l = folhaAlarme.dias.slice(), i = l.indexOf(modelData.d)
                                if (i >= 0) l.splice(i, 1); else l.push(modelData.d)
                                folhaAlarme.dias = l
                            }
                        }
                    }
                }
            }
            Texto { text: Relogio.textoDias(folhaAlarme.dias) === "uma vez" ? "Sem dias marcados, toca uma vez só" : "Toca " + Relogio.textoDias(folhaAlarme.dias); tamanho: 11.5; cor: Tema.tx3 }
            Item {
                width: parent.width; height: 32
                Botaozinho {
                    visible: !!folhaAlarme.editando
                    anchors.verticalCenter: parent.verticalCenter
                    texto: "Apagar"
                    cor: "#FF3B30"
                    onClicado: { const a = Object.assign({}, folhaAlarme.editando); Relogio.apagarAlarme(a.id); folhaAlarme.aberta = false; aviso.mostrarCom("Alarme apagado", "Desfazer", () => Relogio.salvarAlarme(a)) }
                }
                Row {
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 8
                    Acao { secundario: true; texto: "Cancelar"; onClicado: folhaAlarme.aberta = false }
                    Acao {
                        texto: "Salvar"
                        onClicado: folhaAlarme.salvar()
                    }
                }
            }
        },
        Folha {
            id: folhaCidade
            onFora: aberta = false
            largura: 420
            Text { text: "Adicionar cidade"; font { family: Tema.fonte; pixelSize: 15; weight: 600 } color: Tema.tx }
            Busca { id: buscaCidade; width: parent.width; altura: 30; dica: "Buscar cidade ou país" }
            ListView {
                width: parent.width
                height: 300
                clip: true
                model: folhaCidade.aberta ? Relogio.zonas(buscaCidade.texto) : []
                delegate: Rectangle {
                    required property var modelData
                    width: ListView.view.width
                    height: 40
                    radius: 8
                    color: maZ.containsMouse ? Tema.passar : "transparent"
                    Column {
                        anchors { left: parent.left; leftMargin: 10; verticalCenter: parent.verticalCenter }
                        Text { text: modelData.cidade; font { family: Tema.fonte; pixelSize: 13; weight: 500 } color: Tema.tx }
                        Texto { text: modelData.regiao || modelData.zona; tamanho: 11.5; cor: Tema.tx3 }
                    }
                    MouseArea { id: maZ; anchors.fill: parent; hoverEnabled: true; onClicked: { Relogio.adicionarCidade(modelData.zona); folhaCidade.aberta = false; buscaCidade.texto = "" } }
                }
            }
            Item {
                width: parent.width; height: 30
                Acao { anchors.right: parent.right; secundario: true; texto: "Fechar"; onClicado: folhaCidade.aberta = false }
            }
        }
    ]
}
