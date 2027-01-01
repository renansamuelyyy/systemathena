import QtQuick
import QtQuick.Window
import Athena.Fotos

// Editar: ajustar (luz, cor, filtros), cortar, retocar e escrever. A original fica guardada.
Item {
    id: t
    property Window janela
    property int aba: 0
    property int foto: -1
    property bool ligado: false
    onLigadoChanged: Uso.desenhando = ligado
    property real divisor: 0            // 0 a 1: até onde vai o "Antes"
    property int texto: -1              // texto escolhido na aba Escrever
    signal fechou(int id)
    signal aviso(string texto)
    visible: opacity > 0
    opacity: ligado ? 1 : 0
    Behavior on opacity { NumberAnimation { duration: 170 } }
    function abrir(id) { foto = id; aba = 0; divisor = 0; texto = -1; proporcao = 0; Edicao.abrir(id); ligado = true; forceActiveFocus() }
    property bool fecharJanela: false          // pediram para fechar a janela no meio da edição: depois da resposta, ela fecha
    function sairAgora(id) { ligado = false; fechou(id); if (fecharJanela) { fecharJanela = false; Qt.callLater(() => t.janela.close()) } }
    function podeFechar() { if (!ligado || (!Edicao.mudou && !Edicao.salvando)) return true; fecharJanela = true; if (!Edicao.salvando) pergunta.aberta = true; return false }
    onVisibleChanged: if (!visible && !ligado) Edicao.fechar()
    function cancelar() { if (Edicao.salvando) return; if (Edicao.mudou) pergunta.aberta = true; else sairAgora(foto) }
    onAbaChanged: { if (aba !== 3) texto = -1; divisor = 0; Edicao.passo() }
    Connections {
        target: Edicao
        function onSalvou(id) { if (t.ligado) t.sairAgora(id) }
        function onFalhou(m) { t.fecharJanela = false; t.aviso(m); if (t.ligado && !Edicao.pronto) t.sairAgora(t.foto) }
    }
    Keys.onPressed: (e) => {
        const c = e.modifiers & Qt.ControlModifier
        if (pergunta.aberta) { if (e.key === Qt.Key_Escape) { pergunta.aberta = false; fecharJanela = false } }
        else if (e.key === Qt.Key_Escape) cancelar()
        else if (c && e.key === Qt.Key_Z && e.modifiers & Qt.ShiftModifier) Edicao.refazer()
        else if (c && e.key === Qt.Key_Z) Edicao.desfazer()
        else if (c && e.key === Qt.Key_Y) Edicao.refazer()
        else if (c && e.key === Qt.Key_S) Edicao.salvar()
        else if (e.key === Qt.Key_Delete && aba === 3 && texto >= 0) { const i = texto; texto = -1; Edicao.tirarTexto(i) }
        e.accepted = true
    }

    Rectangle { anchors.fill: parent; radius: t.janela && t.janela.raio !== undefined ? t.janela.raio : 0; color: "#1D1F26" }
    MouseArea { anchors.fill: parent; onPressed: t.forceActiveFocus(); onWheel: (w) => {} acceptedButtons: Qt.AllButtons }

    // ── alto
    Item {
        id: alto
        anchors { left: parent.left; right: painel.left; top: parent.top }
        height: 64
        MouseArea { anchors.fill: parent; property real px; property real py; onPressed: (e) => { px = e.x; py = e.y } onPositionChanged: (e) => { if (Math.abs(e.x - px) + Math.abs(e.y - py) > 6) Janela.mover(t.janela) } onDoubleClicked: t.janela.maximizada ? t.janela.showNormal() : t.janela.showMaximized() }
        Row {
            id: esq
            x: 20; anchors.verticalCenter: parent.verticalCenter; spacing: 8
            BotaoVidro { texto: "Cancelar"; onClicado: t.cancelar() }
            BotaoVidro { simbolo: "desfazer"; dica: "Desfazer"; ativo: Edicao.podeDesfazer; onClicado: { t.texto = -1; Edicao.desfazer() } }
            BotaoVidro { simbolo: "refazer"; dica: "Refazer"; ativo: Edicao.podeRefazer; onClicado: { t.texto = -1; Edicao.refazer() } }
        }
        Rectangle {
            id: abas
            anchors.verticalCenter: parent.verticalCenter
            x: Math.max(esq.x + esq.width + 10, (parent.width - width) / 2)
            width: la.width + 6; height: 36; radius: 11; color: Qt.rgba(1, 1, 1, .08)
            Rectangle { y: 3; height: 30; radius: 8; color: Qt.rgba(1, 1, 1, .2); x: rep.count && rep.itemAt(t.aba) ? rep.itemAt(t.aba).x + 3 : 3; width: rep.count && rep.itemAt(t.aba) ? rep.itemAt(t.aba).width : 0; Behavior on x { NumberAnimation { duration: 160; easing.type: Easing.OutCubic } } Behavior on width { NumberAnimation { duration: 160; easing.type: Easing.OutCubic } } }
            Row {
                id: la
                x: 3; y: 3; spacing: 2
                Repeater {
                    id: rep
                    model: ["Ajustar", "Cortar", "Retocar", "Escrever"]
                    delegate: Item {
                        required property string modelData
                        required property int index
                        width: tb.implicitWidth + (t.width > 1000 ? 36 : 20); height: 30
                        Text { id: tb; anchors.centerIn: parent; text: modelData; font { family: Tema.fonte; pixelSize: 13; weight: index === t.aba ? 600 : 500 } color: "#F2F4F8" }
                        MouseArea { anchors.fill: parent; onClicked: t.aba = index }
                    }
                }
            }
        }
        BotaoVidro { anchors { right: parent.right; rightMargin: 16; verticalCenter: parent.verticalCenter } texto: "Voltar à original"; ativo: Edicao.temEdicao; visible: alto.width > 760; onClicado: { t.texto = -1; t.divisor = 0; Edicao.zerar() } }
    }

    // ── a foto
    Item {
        id: area
        anchors { left: parent.left; right: painel.left; top: alto.bottom; bottom: pe.top; leftMargin: 28; rightMargin: 28; topMargin: 6 }
        readonly property bool cortando: t.aba === 1
        readonly property size tam: cortando ? Edicao.virada : Edicao.cortada
        readonly property real esc: tam.width > 0 ? Math.min((width - (cortando ? 20 : 0)) / tam.width, (height - (cortando ? 20 : 0)) / tam.height) : 0
        Text { visible: !Edicao.pronto; anchors.centerIn: parent; text: "Abrindo a foto…"; font { family: Tema.fonte; pixelSize: 13 } color: Qt.rgba(1, 1, 1, .7) }
        Item {
            id: tela
            anchors.centerIn: parent
            width: area.tam.width * area.esc; height: area.tam.height * area.esc
            Rectangle { anchors.fill: parent; anchors.margins: -1; anchors.topMargin: 5; anchors.bottomMargin: -9; radius: 16; color: Qt.rgba(0, 0, 0, .22); visible: Edicao.pronto && !area.cortando }
            Recorte {
                anchors.fill: parent
                raio: area.cortando ? 0 : 12
                Previa { id: depois; anchors.fill: parent; editor: Edicao; semCorte: area.cortando }
                Item {
                    visible: t.aba === 0 && t.divisor > 0
                    width: tela.width * t.divisor; height: parent.height; clip: true
                    Previa { width: tela.width; height: tela.height; editor: t.aba === 0 && t.divisor > 0 ? Edicao : null; antes: true }
                }
            }
            // antes e depois
            Item {
                anchors.fill: parent
                visible: t.aba === 0 && Edicao.pronto && Edicao.temEdicao
                Rectangle { x: tela.width * t.divisor - 1; width: 2; height: parent.height; color: "#FFFFFF"; visible: t.divisor > 0 }
                component Rotulo: Rectangle { property string texto; y: 14; width: tr.width + 22; height: 27; radius: 8; color: Qt.rgba(0, 0, 0, .6); Text { id: tr; anchors.centerIn: parent; text: parent.texto; font { family: Tema.fonte; pixelSize: 12; weight: 600 } color: "#FFFFFF" } }
                Rotulo { texto: "Antes"; x: 14; visible: tela.width * t.divisor > 90 }
                Rotulo { texto: "Depois"; x: tela.width - width - 14; visible: t.divisor > 0 && tela.width * (1 - t.divisor) > 90 }
                Rectangle {
                    x: Math.max(4, Math.min(tela.width - 44, tela.width * t.divisor - 20)); y: (tela.height - 40) / 2
                    width: 40; height: 40; radius: 20; color: md.pressed ? "#E6E8EE" : "#FFFFFF"
                    border { width: 1; color: Qt.rgba(0, 0, 0, .14) }
                    Accessible.role: Accessible.Slider; Accessible.name: "Comparar antes e depois"
                    Simbolo { anchors.centerIn: parent; nome: "comparar"; tamanho: 19; cor: "#1C1F26" }
                    MouseArea {
                        id: md
                        anchors.fill: parent; anchors.margins: -6; preventStealing: true; cursorShape: Qt.SizeHorCursor
                        property bool foi: false
                        onPressed: foi = false
                        onPositionChanged: (e) => { foi = true; t.divisor = Math.max(0, Math.min(1, mapToItem(tela, e.x, 0).x / tela.width)) }
                        onClicked: if (!foi) meio.restart()
                    }
                }
                NumberAnimation { id: meio; target: t; property: "divisor"; to: t.divisor > 0 ? 0 : .5; duration: 260; easing.type: Easing.OutCubic }
            }
            Corte { id: corte; visible: area.cortando && Edicao.pronto; anchors.fill: parent; trava: t.razao }
            // retocar: pinta por cima da mancha
            MouseArea {
                id: pincel
                visible: t.aba === 2 && Edicao.pronto
                anchors.fill: parent
                hoverEnabled: true; preventStealing: true
                cursorShape: Qt.BlankCursor
                property var pontos: []
                readonly property real raio: tela.width * t.pincel / 100
                onPressed: (e) => { pontos = [Qt.point(e.x, e.y)]; rastro.requestPaint() }
                onPositionChanged: (e) => { if (!pressed) return; const u = pontos[pontos.length - 1]; if (Math.hypot(e.x - u.x, e.y - u.y) > Math.max(2, raio * .3)) { pontos.push(Qt.point(e.x, e.y)); rastro.requestPaint() } }
                onReleased: { const p = pontos.map(q => Qt.point(q.x / width, q.y / height)); pontos = []; rastro.requestPaint(); if (p.length) Edicao.retoque(p, raio / width) }
                Canvas {
                    id: rastro
                    anchors.fill: parent; opacity: .5
                    onPaint: { const c = getContext("2d"); c.clearRect(0, 0, width, height); const p = pincel.pontos; if (!p.length) return; c.strokeStyle = "#7DAAFF"; c.lineWidth = pincel.raio * 2; c.lineCap = c.lineJoin = "round"; c.beginPath(); c.moveTo(p[0].x, p[0].y); c.lineTo(p[0].x + .01, p[0].y); for (const q of p) c.lineTo(q.x, q.y); c.stroke() }
                }
                Rectangle { visible: pincel.containsMouse || pincel.pressed; x: pincel.mouseX - width / 2; y: pincel.mouseY - height / 2; width: pincel.raio * 2; height: width; radius: width / 2; color: "transparent"; border { width: 2; color: "#FFFFFF" } Rectangle { anchors.fill: parent; anchors.margins: -1; radius: width / 2; color: "transparent"; border { width: 1; color: Qt.rgba(0, 0, 0, .5) } } }
            }
            // escrever: arrastar o texto, puxar o canto para aumentar
            Item {
                anchors.fill: parent
                visible: t.aba === 3 && Edicao.pronto
                MouseArea { anchors.fill: parent; onClicked: { t.texto = -1; t.forceActiveFocus() } }
                Repeater {
                    model: t.aba === 3 ? Edicao.textos.length : 0
                    delegate: Item {
                        id: ct
                        required property int index
                        readonly property var o: Edicao.textos[index] || ({ caixa: Qt.rect(0, 0, 0, 0) })
                        x: o.caixa.x * tela.width; y: o.caixa.y * tela.height; width: o.caixa.width * tela.width; height: o.caixa.height * tela.height
                        readonly property bool este: t.texto === index
                        Rectangle { anchors.fill: parent; anchors.margins: -5; radius: 8; color: "transparent"; border { width: ct.este ? 2 : mt.containsMouse ? 1 : 0; color: "#FFFFFF" } }
                        MouseArea {
                            id: mt
                            anchors.fill: parent; anchors.margins: -5; hoverEnabled: true; preventStealing: true; cursorShape: Qt.SizeAllCursor
                            property real ax; property real ay; property real ox; property real oy
                            onPressed: (e) => { t.forceActiveFocus(); t.texto = ct.index; const p = mapToItem(tela, e.x, e.y); ax = p.x; ay = p.y; ox = ct.o.x; oy = ct.o.y }
                            onPositionChanged: (e) => { if (!pressed) return; const p = mapToItem(tela, e.x, e.y); let nx = ox + (p.x - ax) / tela.width, ny = oy + (p.y - ay) / tela.height; if (Math.abs(nx - .5) < .012) nx = .5; if (Math.abs(ny - .5) < .012) ny = .5; Edicao.mudarTexto(ct.index, { x: nx, y: ny }, false) }
                            onReleased: Edicao.passo()
                            onDoubleClicked: { escrita.certo(); escrita.focar() }
                        }
                        Rectangle {
                            visible: ct.este
                            x: parent.width - 4; y: parent.height - 4; width: 16; height: 16; radius: 8; color: "#FFFFFF"; border { width: 1; color: Qt.rgba(0, 0, 0, .3) }
                            MouseArea {
                                anchors.fill: parent; anchors.margins: -7; preventStealing: true; cursorShape: Qt.SizeFDiagCursor
                                property real d0; property real t0
                                function dist(e) { const p = mapToItem(tela, e.x, e.y); return Math.max(6, Math.hypot(p.x - ct.o.x * tela.width, p.y - ct.o.y * tela.height)) }
                                onPressed: (e) => { d0 = dist(e); t0 = ct.o.tam }
                                onPositionChanged: (e) => { if (pressed) Edicao.mudarTexto(ct.index, { tam: t0 * dist(e) / d0 }, false) }
                                onReleased: Edicao.passo()
                            }
                        }
                    }
                }
            }
        }
    }
    Text {
        id: pe
        anchors { left: parent.left; right: painel.left; bottom: parent.bottom }
        height: 56; horizontalAlignment: Text.AlignHCenter; verticalAlignment: Text.AlignVCenter
        text: !Edicao.guardaOriginal ? "Este tipo de foto não é alterado: a editada vira uma cópia em JPG ao lado"
            : ["A original fica guardada: dá para voltar a ela quando quiser, mesmo depois de salvar", "Puxe os cantos para cortar. Arraste por dentro para escolher a parte que fica", "Pinte por cima de uma mancha, um fio ou uma placa, e ela some", "Arraste o texto para o lugar. Puxe a bolinha para aumentar"][t.aba]
        font { family: Tema.fonte; pixelSize: 12 } color: Qt.rgba(242 / 255, 244 / 255, 248 / 255, .7)
    }

    // ── painel
    property int proporcao: 0
    readonly property real razao: { const v = Edicao.virada; return [0, v.height > 0 ? v.width / v.height : 0, 1, 4 / 3, 3 / 2, 16 / 9, 9 / 16, 4 / 5][proporcao] }
    property real pincel: 2.4
    Rectangle {
        id: painel
        anchors { right: parent.right; top: parent.top; bottom: parent.bottom }
        width: 304
        color: "#252730"
        topRightRadius: t.janela && t.janela.raio !== undefined ? t.janela.raio : 0
        bottomRightRadius: topRightRadius
        Rectangle { width: 1; height: parent.height; color: Qt.rgba(1, 1, 1, .06) }
        BotoesJanela { janela: t.janela; anchors { right: parent.right; rightMargin: 18; top: parent.top; topMargin: 25 } }
        Flickable {
            anchors { left: parent.left; right: parent.right; top: parent.top; bottom: salvar.top; topMargin: 60; bottomMargin: 10 }
            contentHeight: pilha.height
            clip: true
            boundsBehavior: Flickable.StopAtBounds
            interactive: contentHeight > height
            Item {
                id: pilha
                x: 18; width: 268
                height: [p0, p1, p2, p3][t.aba].height + 10
                component Rot: Text { topPadding: 16; bottomPadding: 6; font { family: Tema.fonte; pixelSize: 12; weight: 600 } color: Qt.rgba(242 / 255, 244 / 255, 248 / 255, .66) }
                component Botaozao: Rectangle {
                    id: bz
                    property string texto; property bool azul: false; property bool ativo: true
                    signal clicado()
                    width: 268; height: 42; radius: 12; opacity: ativo ? 1 : .45
                    color: azul ? (mz.pressed ? "#1A4FB4" : mz.containsMouse ? "#2A6BE4" : "#1F5FD6") : Qt.rgba(1, 1, 1, mz.containsMouse ? .16 : .1)
                    Text { anchors.centerIn: parent; text: bz.texto; font { family: Tema.fonte; pixelSize: 13; weight: 600 } color: "#FFFFFF" }
                    MouseArea { id: mz; anchors.fill: parent; hoverEnabled: true; enabled: bz.ativo; onClicked: bz.clicado() }
                }
                Column {
                    id: p0
                    visible: t.aba === 0
                    width: parent.width
                    Botaozao { azul: true; texto: "Melhorar sozinho"; onClicado: { Edicao.melhorarSozinho(); if (t.divisor === 0) meio.restart() } }
                    Rot { text: "Filtros" }
                    Row {
                        spacing: 5.75
                        Repeater {
                            model: ["Nenhum", "Vivo", "Quente", "Filme", "P&B"]
                            delegate: Item {
                                required property string modelData
                                required property int index
                                width: 49; height: 72
                                FotoRedondaSimples { width: 49; height: 49; endereco: Edicao.pronto ? Edicao.miniFiltro(index) : ""; fundo: painel.color }
                                Rectangle { visible: Edicao.filtro === index; anchors { fill: parent; bottomMargin: 23 } anchors.margins: -3; anchors.topMargin: -3; radius: 12; color: "transparent"; border { width: 2; color: "#7DAAFF" } }
                                Text { y: 55; anchors.horizontalCenter: parent.horizontalCenter; text: modelData; font { family: Tema.fonte; pixelSize: 11; weight: Edicao.filtro === index ? 600 : 500 } color: "#F2F4F8" }
                                MouseArea { anchors.fill: parent; onClicked: Edicao.filtro = index }
                            }
                        }
                    }
                    Rot { text: "Luz"; topPadding: 12; bottomPadding: 2 }
                    Deslizante { nome: "Exposição"; valor: Edicao.expo; onMoveu: (v) => Edicao.expo = v; onSoltou: Edicao.passo() }
                    Deslizante { nome: "Contraste"; valor: Edicao.cont; onMoveu: (v) => Edicao.cont = v; onSoltou: Edicao.passo() }
                    Rot { text: "Cor"; topPadding: 12; bottomPadding: 2 }
                    Deslizante { nome: "Saturação"; valor: Edicao.sat; onMoveu: (v) => Edicao.sat = v; onSoltou: Edicao.passo() }
                    Deslizante { nome: "Temperatura"; valor: Edicao.temp; onMoveu: (v) => Edicao.temp = v; onSoltou: Edicao.passo() }
                }
                Column {
                    id: p1
                    visible: t.aba === 1
                    width: parent.width
                    Rot { text: "Formato"; topPadding: 4 }
                    Escolhas { opcoes: ["Livre", "Original", "Quadrado", "4:3", "3:2", "16:9", "9:16", "4:5"]; atual: t.proporcao; onEscolheu: (i) => { t.proporcao = i; if (i > 0) corte.encaixar(t.razao) } }
                    Rot { text: "Virar" }
                    Row {
                        spacing: 8
                        BotaoVidro { width: 130; height: 40; texto: "Girar"; onClicado: { Edicao.girar(1); if (t.proporcao > 1) corte.encaixar(t.razao) } }
                        BotaoVidro { width: 130; height: 40; texto: "Espelhar"; onClicado: Edicao.espelhar() }
                    }
                    Item { width: 1; height: 12 }
                    Deslizante { nome: "Endireitar"; de: -45; ate: 45; valor: Edicao.nivel; mostrado: valor.toFixed(1).replace(".", ",") + "°"; onMoveu: (v) => Edicao.nivel = v; onSoltou: Edicao.passo() }
                    Item { width: 1; height: 12 }
                    Botaozao { texto: "Foto inteira de novo"; ativo: Edicao.corte.width < 1 || Edicao.corte.height < 1 || Edicao.nivel !== 0; onClicado: { t.proporcao = 0; Edicao.nivel = 0; Edicao.corte = Qt.rect(0, 0, 1, 1); Edicao.passo() } }
                }
                Column {
                    id: p2
                    visible: t.aba === 2
                    width: parent.width
                    Deslizante { nome: "Tamanho do pincel"; de: .5; ate: 9; neutro: 2.4; valor: t.pincel; mostrado: Math.round(tela.width * t.pincel / 50) + " px"; onMoveu: (v) => t.pincel = v }
                    Text { topPadding: 10; bottomPadding: 14; width: parent.width; wrapMode: Text.Wrap; lineHeight: 1.3; text: "O lugar pintado é refeito com um pedaço parecido da própria foto. Funciona melhor em coisas pequenas, com um fundo parecido em volta."; font { family: Tema.fonte; pixelSize: 12 } color: Qt.rgba(242 / 255, 244 / 255, 248 / 255, .72) }
                    Botaozao { texto: "Tirar o último retoque"; ativo: Edicao.nRetoques > 0; onClicado: Edicao.tirarRetoque() }
                }
                Column {
                    id: p3
                    visible: t.aba === 3
                    width: parent.width
                    readonly property var o: t.texto >= 0 ? Edicao.textos[t.texto] || null : null
                    Botaozao { azul: true; texto: "Novo texto"; onClicado: { t.forceActiveFocus(); t.texto = Edicao.porTexto("Texto"); Qt.callLater(() => { escrita.certo(); escrita.focar() }) } }
                    Text { visible: !p3.o; topPadding: 14; width: parent.width; wrapMode: Text.Wrap; lineHeight: 1.3; text: Edicao.textos.length ? "Clique em um texto da foto para mudar." : "Escreva um lugar, uma data ou um recado por cima da foto."; font { family: Tema.fonte; pixelSize: 12 } color: Qt.rgba(242 / 255, 244 / 255, 248 / 255, .72) }
                    Column {
                        visible: !!p3.o
                        width: parent.width
                        Rot { text: "O que está escrito" }
                        Rectangle {
                            width: parent.width; height: Math.max(64, escrita.implicitHeight + 20); radius: 11; color: Qt.rgba(0, 0, 0, .25)
                            border { width: 1; color: escrita.activeFocus ? "#7DAAFF" : Qt.rgba(1, 1, 1, .1) }
                            TextEdit {
                                id: escrita
                                function focar() { forceActiveFocus(); selectAll() }
                                property int de: t.texto
                                onDeChanged: Qt.callLater(certo)
                                function certo() { const n = p3.o ? p3.o.t : ""; if (text !== n) text = n }
                                Connections { target: Edicao; function onReceitaMudou() { if (!escrita.activeFocus) Qt.callLater(escrita.certo) } }
                                x: 12; y: 10; width: parent.width - 24
                                font { family: Tema.fonte; pixelSize: 14 } color: "#FFFFFF"; selectionColor: Tema.destaque; selectedTextColor: "#FFFFFF"; wrapMode: TextEdit.Wrap; selectByMouse: true
                                onTextChanged: if (t.texto >= 0 && p3.o && text !== p3.o.t) Edicao.mudarTexto(t.texto, { t: text }, false)
                                onActiveFocusChanged: if (!activeFocus) Edicao.passo()
                                Keys.onEscapePressed: t.forceActiveFocus()
                            }
                        }
                        Rot { text: "Letra" }
                        Escolhas { opcoes: [{ nome: "Inter" }, { nome: "Clássica", fonte: "Caladea" }, { nome: "À mão", fonte: "Comic Neue" }, { nome: "Máquina", fonte: "JetBrains Mono" }]; atual: p3.o ? p3.o.fonte : 0; onEscolheu: (i) => Edicao.mudarTexto(t.texto, { fonte: i }, true) }
                        Rot { text: "Cor" }
                        Row {
                            spacing: 9
                            Repeater {
                                model: ["#FFFFFF", "#1C1F26", "#FFD23F", "#FF8A3D", "#FF5A5F", "#C77DFF", "#5AA9FF", "#4CD08A"]
                                delegate: Rectangle {
                                    required property string modelData
                                    readonly property bool este: !!p3.o && p3.o.cor === modelData
                                    width: 25; height: 25; radius: 12.5; color: modelData; border { width: 1; color: Qt.rgba(1, 1, 1, .3) }
                                    Rectangle { visible: parent.este; anchors.fill: parent; anchors.margins: -4; radius: 17; color: "transparent"; border { width: 2; color: "#7DAAFF" } }
                                    MouseArea { anchors.fill: parent; onClicked: Edicao.mudarTexto(t.texto, { cor: modelData }, true) }
                                }
                            }
                        }
                        Item { width: 1; height: 14 }
                        Deslizante { nome: "Tamanho"; de: 2; ate: 40; neutro: 8; valor: p3.o ? p3.o.tam * 100 : 8; onMoveu: (v) => Edicao.mudarTexto(t.texto, { tam: v / 100 }, false); onSoltou: Edicao.passo() }
                        Item {
                            width: parent.width; height: 40
                            Text { anchors.verticalCenter: parent.verticalCenter; text: "Faixa atrás do texto"; font { family: Tema.fonte; pixelSize: 13; weight: 500 } color: "#F2F4F8" }
                            Chave { anchors { right: parent.right; verticalCenter: parent.verticalCenter } ligada: !!p3.o && p3.o.faixa; onAlternada: (l) => Edicao.mudarTexto(t.texto, { faixa: l }, true) }
                        }
                        Item { width: 1; height: 8 }
                        Botaozao { texto: "Tirar este texto"; onClicado: { const i = t.texto; t.texto = -1; Edicao.tirarTexto(i) } }
                    }
                }
            }
        }
        Rectangle {
            id: salvar
            anchors { left: parent.left; right: parent.right; bottom: parent.bottom; margins: 18 }
            height: 42; radius: 12
            readonly property bool pode: Edicao.pronto && !Edicao.salvando && Edicao.mudou
            color: ms.pressed ? "#DDDFE6" : ms.containsMouse && pode ? "#F0F1F5" : "#FFFFFF"
            opacity: pode || Edicao.salvando ? 1 : .45
            Text { anchors.centerIn: parent; text: Edicao.salvando ? "Salvando…" : Edicao.guardaOriginal ? "Salvar" : "Salvar uma cópia em JPG"; font { family: Tema.fonte; pixelSize: 13; weight: 600 } color: "#1C1F26" }
            MouseArea { id: ms; anchors.fill: parent; hoverEnabled: true; enabled: salvar.pode; onClicked: { t.forceActiveFocus(); Edicao.salvar() } }
        }
    }

    Folha {
        id: pergunta
        onFora: aberta = false
        Text { width: parent.width; text: "Sair sem salvar?"; font { family: Tema.fonte; pixelSize: 16; weight: 700 } color: Tema.tx }
        Text { width: parent.width; wrapMode: Text.Wrap; text: "O que foi mudado nesta foto se perde."; font { family: Tema.fonte; pixelSize: 13 } color: Tema.tx62 }
        Row {
            anchors.right: parent.right; spacing: 8
            Acao { texto: "Continuar editando"; secundario: true; implicitHeight: 32; onClicado: { pergunta.aberta = false; t.fecharJanela = false } }
            Acao { texto: "Sair sem salvar"; secundario: true; implicitHeight: 32; onClicado: { pergunta.aberta = false; t.sairAgora(t.foto) } }
            Acao { texto: "Salvar"; implicitHeight: 32; onClicado: { pergunta.aberta = false; Edicao.salvar() } }
        }
    }
}
