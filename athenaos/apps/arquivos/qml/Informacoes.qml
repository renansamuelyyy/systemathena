import QtQuick
import QtQuick.Window
import Athena.Arquivos.Modelo

// Informações (desenho "Bloco 4", prancha 2): 352 px, cantos 22, a foto ou o ícone em cima, o nome que já se muda ali mesmo,
// os dados, o que ocupa mais (pastas), etiquetas, o app que abre e quem pode mexer. Vale para um item ou para vários juntos.
Window {
    id: jan
    property var itens: []
    property bool recolhida: false          // botão verde: só o essencial
    property string aviso: ""
    readonly property var d: det.d
    // a raiz de um disco: o nome e o cartão que ele tem no "Este computador"
    readonly property var disco: { if (!d.disco || det.urls.length !== 1) return null; const u = String(det.urls[0]).replace(/\/$/, ""); return Sistema.discos.find(x => x.udi ? String(x.url).replace(/\/$/, "") === u : u === "file://") || null }
    onDiscoChanged: porNome()
    function porNome() { if (!nome.activeFocus) nome.text = disco && !d.renomeia ? disco.nome : d.nome || "" }
    readonly property bool grande: !!d.foto || !!d.video   // a foto larga em cima; senão, ícone de 72 ao lado do nome
    readonly property int maximo: (Screen.height || 4000) - 60

    width: 352; minimumWidth: 352; maximumWidth: 352
    readonly property int altura: Math.min(maximo, Math.ceil(col.implicitHeight) + 48 + 18)
    height: altura; minimumHeight: altura; maximumHeight: altura
    color: "transparent"
    flags: Qt.Window | Qt.FramelessWindowHint
    title: disco ? "Informações de " + disco.nome : d.nome ? "Informações de " + d.nome : "Informações"
    Component.onCompleted: { det.urls = itens; Sistema.preparar(jan) }
    onVisibleChanged: if (visible) Qt.callLater(() => Sistema.preparar(jan))

    Detalhes {
        id: det
        onErro: (t) => { jan.aviso = t; tempo.restart() }
        onSumiu: jan.close()
        onMudou: { jan.porNome(); etiquetas.ler() }
    }
    Timer { id: tempo; interval: 5000; onTriggered: jan.aviso = "" }
    Connections { target: Sistema; function onEtiquetasMudaram() { etiquetas.ler() } }

    component Risco: Item { width: parent ? parent.width : 0; height: 29; Rectangle { y: 14; width: parent.width; height: 1; color: Tema.escuro ? Qt.rgba(1, 1, 1, .09) : Qt.rgba(28 / 255, 31 / 255, 38 / 255, .08) } }
    component Secao: Texto { tamanho: 12.5; peso: 650; topPadding: 0 }
    component Ligacao: Text {
        id: lig
        signal clicado()
        property bool ativo: true
        font { family: Tema.fonte; pixelSize: 13; weight: 600; underline: activeFocus || (ml.containsMouse && ativo) }
        color: ativo ? (Tema.escuro ? Qt.lighter(Tema.destaque, 1.25) : Qt.darker(Tema.destaque, 1.1)) : Tema.tx2
        activeFocusOnTab: ativo
        Accessible.role: Accessible.Button; Accessible.name: text
        Keys.onReturnPressed: clicado()
        Keys.onSpacePressed: clicado()
        MouseArea { id: ml; anchors.fill: parent; anchors.margins: -4; hoverEnabled: true; enabled: lig.ativo; cursorShape: Qt.PointingHandCursor; onClicked: lig.clicado() }
    }
    // "Ver e mudar ⌄": abre o menu com as escolhas
    component Nivel: Item {
        id: nv
        property bool outros: false
        property int valor: 0
        property bool ativo: true
        readonly property var nomes: [outros ? "Não abrem" : "Não abro", "Só ver", "Ver e mudar"]
        width: parent.width; height: 32
        function abrir() {
            const p = seta.mapToItem(null, 0, 0), op = outros ? [2, 1, 0] : [2, 1]
            Tema.pedirMenu(jan, 352 - 220 - 12, p.y + 14, op.map((n) => ({ texto: nomes[n], check: nv.valor === n, acao: () => det.definirAcesso(nv.outros, n) })))
        }
        activeFocusOnTab: ativo
        Accessible.role: Accessible.ComboBox; Accessible.name: rot.text + ": " + val.text
        Keys.onReturnPressed: abrir()
        Keys.onSpacePressed: abrir()
        Text { id: rot; anchors.verticalCenter: parent.verticalCenter; text: nv.outros ? "Outras pessoas deste PC" : "Eu"; font { family: Tema.fonte; pixelSize: 13 } color: Tema.tx }
        Rectangle { anchors { right: parent.right; rightMargin: -8; verticalCenter: parent.verticalCenter } width: linha.width + 16; height: 26; radius: 7; color: nv.ativo && (mv.containsMouse || nv.activeFocus) ? Tema.seg : "transparent" }
        Row {
            id: linha
            anchors { right: parent.right; verticalCenter: parent.verticalCenter }
            spacing: 5
            Text { id: val; text: nv.valor < 0 ? "Varia" : nv.nomes[nv.valor]; font { family: Tema.fonte; pixelSize: 13 } color: Tema.tx2 }
            Simbolo { id: seta; visible: nv.ativo; anchors.verticalCenter: parent.verticalCenter; nome: "baixo"; tamanho: 13; cor: Tema.tx2 }
        }
        MouseArea { id: mv; anchors { right: parent.right; rightMargin: -8; top: parent.top; bottom: parent.bottom } width: linha.width + 16; hoverEnabled: true; enabled: nv.ativo; cursorShape: Qt.PointingHandCursor; onClicked: nv.abrir() }
    }
    component Miniatura: Item {
        id: mn
        property string foto
        property string icone
        property int raio: 8
        Image { id: im; anchors.fill: parent; visible: false; asynchronous: true; sourceSize: Qt.size(width * 2, height * 2); source: mn.foto ? "image://miniatura/" + encodeURIComponent(mn.foto) : ""; fillMode: Image.PreserveAspectCrop; layer.enabled: true }
        Redonda { anchors.fill: parent; visible: !!mn.foto && im.status === Image.Ready; origem: im; raio: mn.raio }
        Image { anchors.fill: parent; visible: !mn.foto; sourceSize: Qt.size(width * 2, height * 2); source: mn.icone ? "image://icone/" + mn.icone : "" }
    }

    Rectangle {
        anchors.fill: parent
        radius: Tema.raioJanela
        color: Tema.conteudo

        // cabeçalho: o título e os três botões; arrastar por ele move a janela
        Item {
            id: cab
            width: parent.width; height: 48
            z: 2
            MouseArea {
                anchors.fill: parent
                property real px: 0; property real py: 0; property bool indo: false
                onPressed: (e) => { px = e.x; py = e.y; indo = false; nome.focus = false }
                onPositionChanged: (e) => { if (!indo && Math.abs(e.x - px) + Math.abs(e.y - py) > 5) { indo = true; Sistema.moverJanela(jan) } }
            }
            Text { x: 20; y: 17; text: "Informações"; font { family: Tema.fonte; pixelSize: 14; weight: 650 } color: Tema.tx }
            Row {
                x: parent.width - width - 20; y: 19
                spacing: 8
                Repeater {
                    model: [{ cor: "#FEBC2E", acao: "min", nome: "Minimizar" }, { cor: "#28C840", acao: "max", nome: "Mostrar menos ou mais" }, { cor: "#FF5F57", acao: "fechar", nome: "Fechar" }]
                    delegate: Rectangle {
                        required property var modelData
                        width: 13; height: 13; radius: 6.5
                        color: jan.active || mb.containsMouse ? modelData.cor : Tema.escuro ? "#4B4E59" : "#D2D4DA"
                        border { width: 1; color: Qt.rgba(0, 0, 0, .06) }
                        Accessible.role: Accessible.Button; Accessible.name: modelData.nome
                        Rectangle { anchors.fill: parent; radius: width / 2; color: "#000"; opacity: mb.containsMouse ? (mb.pressed ? .22 : .1) : 0 }
                        MouseArea { id: mb; anchors.fill: parent; anchors.margins: -4; hoverEnabled: true; onClicked: modelData.acao === "min" ? jan.showMinimized() : modelData.acao === "max" ? (jan.recolhida = !jan.recolhida) : jan.close() }
                    }
                }
            }
        }

        Flickable {
            id: rolar
            anchors { fill: parent; topMargin: 48; bottomMargin: 6 }
            contentHeight: col.implicitHeight + 12
            interactive: contentHeight > height + 1
            clip: interactive
            boundsBehavior: Flickable.StopAtBounds
            Barra { alvo: rolar }

            Column {
                id: col
                x: 20; width: 312

                // ── a foto (ou um quadro do vídeo), larga
                Miniatura { visible: jan.grande; width: 312; height: 150; raio: 12; foto: jan.d.foto || (jan.d.video ? "video:" + jan.d.video : "") }
                Item { visible: jan.grande; width: 1; height: 12 }

                // ── ícone, nome e resumo
                Item {
                    width: parent.width
                    height: jan.grande ? 30 : Math.max(76, direita.height) + 12
                    Item {
                        id: esquerda
                        visible: !jan.grande
                        y: 4; width: 72; height: 72
                        Rectangle { anchors { fill: parent; margins: 4 } visible: !!jan.disco; radius: 15; color: jan.disco ? jan.disco.cor : "transparent"; Simbolo { anchors.centerIn: parent; nome: jan.disco ? jan.disco.icone : "disco"; tamanho: 36; cor: "#FFFFFF" } }
                        Image { anchors.fill: parent; visible: !jan.d.varios && !jan.disco; sourceSize: Qt.size(144, 144); source: jan.d.icone ? "image://icone/" + jan.d.icone : "" }
                        // vários: as três primeiras, empilhadas
                        Repeater {
                            model: jan.d.pilha || []
                            delegate: Item {     // 3 px de folga em volta: girada, a borda sai lisa
                                id: folhinha
                                required property var modelData
                                required property int index
                                z: 3 - index
                                x: [12, 0, 21][index] - 3; y: [25, 12, 2][index] - 3
                                width: 66; height: 50
                                rotation: jan.d.pilha.length > 1 ? [0, -7, 8][index] : 0
                                layer.enabled: true; layer.smooth: true; layer.textureSize: Qt.size(198, 150)
                                Rectangle { visible: !!folhinha.modelData.foto; anchors.fill: parent; anchors.margins: 1.5; radius: 8; color: Tema.conteudo; border { width: 1; color: Tema.escuro ? Qt.rgba(1, 1, 1, .12) : Qt.rgba(0, 0, 0, .12) } }
                                Miniatura { x: 3 + (foto ? 0 : 8); y: 3; width: foto ? 60 : 44; height: 44; foto: folhinha.modelData.foto; icone: folhinha.modelData.icone; raio: 7 }
                            }
                        }
                    }
                    Column {
                        id: direita
                        x: jan.grande ? 0 : 86; width: parent.width - x
                        y: jan.grande ? 0 : Math.max(0, Math.round(40 - height / 2))
                        Text { visible: !!jan.d.varios; text: jan.d.varios ? jan.d.nome : ""; font { family: Tema.fonte; pixelSize: 16; weight: 650 } color: Tema.tx }
                        // o nome: clicar escreve, Enter muda, Esc desiste
                        Rectangle {
                            visible: !jan.d.varios
                            width: parent.width; height: 30; radius: 8
                            color: !jan.d.renomeia ? "transparent" : Tema.escuro ? Qt.rgba(1, 1, 1, .06) : "#FFFFFF"      // (o que não muda de nome não parece um campo)
                            border { width: nome.activeFocus ? 2 : 1; color: nome.activeFocus ? Tema.destaque : jan.d.renomeia ? (Tema.escuro ? Qt.rgba(1, 1, 1, .16) : Qt.rgba(0, 0, 0, .14)) : "transparent" }
                            TextInput {
                                id: nome
                                anchors { left: parent.left; leftMargin: 10; right: parent.right; rightMargin: 10; verticalCenter: parent.verticalCenter }
                                clip: true
                                readOnly: !jan.d.renomeia
                                selectByMouse: true
                                activeFocusOnTab: true
                                font { family: Tema.fonte; pixelSize: 13; weight: jan.grande ? 400 : 500 }
                                color: Tema.tx; selectionColor: Tema.destaque; selectedTextColor: "#FFFFFF"
                                Accessible.name: "Nome"
                                // seleciona só o nome, sem o ".jpg", para ninguém apagar o tipo sem querer
                                onActiveFocusChanged: {
                                    if (activeFocus) { if (readOnly) return; const p = jan.d.pasta ? -1 : text.lastIndexOf("."); p > 0 ? select(0, p) : selectAll() }
                                    else { deselect(); if (!readOnly && text !== jan.d.nome) det.renomear(text); cursorPosition = 0 }
                                }
                                onAccepted: focus = false
                                Keys.onEscapePressed: { text = jan.d.nome; focus = false }
                            }
                        }
                        Item { visible: resumo.visible; width: 1; height: jan.d.varios ? 5 : 8 }
                        Text {
                            id: resumo
                            visible: text !== "" && !jan.grande
                            width: parent.width; wrapMode: Text.WordWrap; lineHeight: 1.15
                            text: jan.d.varios ? (det.conta.resumo ? det.conta.resumo + "\n" + det.conta.tamanho + " no total" + (det.conta.pronta ? "" : "…") : "") : jan.d.pasta ? (jan.d.disco ? "" : det.conta.resumo || "") : ""
                            font { family: Tema.fonte; pixelSize: 13 } color: Tema.tx2
                        }
                    }
                }
                Item { visible: jan.grande; width: 1; height: 10 }

                // ── dados
                Repeater {
                    model: jan.d.linhas || []
                    delegate: Item {
                        id: ln
                        required property var modelData
                        readonly property bool peso: modelData.rotulo === "Tamanho" && !!jan.d.pasta
                        width: col.width; height: valor.height + 10
                        Text { y: 5; width: 74; text: ln.modelData.rotulo; font { family: Tema.fonte; pixelSize: 13 } color: Tema.tx2 }
                        Text {
                            id: valor
                            x: 86; y: 5; width: parent.width - 86
                            visible: !ln.modelData.leva
                            text: ln.peso ? (det.conta.tamanho ? det.conta.tamanho + (det.conta.pronta ? "" : "…") : "Contando…") : ln.modelData.valor
                            wrapMode: Text.WrapAtWordBoundaryOrAnywhere; maximumLineCount: 3; elide: Text.ElideRight
                            font { family: Tema.fonte; pixelSize: 13; features: { "tnum": 1 } } color: Tema.tx
                        }
                        Ligacao { visible: !!ln.modelData.leva; x: 86; y: 5; width: Math.min(implicitWidth, parent.width - 86); elide: Text.ElideRight; text: ln.modelData.valor; onClicado: Sistema.mostrarNaPasta(det.urls) }
                    }
                }

                // ── o que ocupa mais
                Column {
                    id: ocupa
                    readonly property var partes: jan.d.varios ? [] : det.conta.partes || []
                    visible: !jan.recolhida && partes.length > 1
                    width: parent.width
                    Risco {}
                    Secao { text: "O que ocupa mais" }
                    Item { width: 1; height: 8 }
                    Item {
                        id: trilho
                        width: parent.width; height: 11
                        // pedaços com 2 px entre eles; o menor ainda aparece (4 px)
                        readonly property var larguras: { const n = ocupa.partes.length, u = width - 2 * (n - 1); let l = ocupa.partes.map((p) => Math.max(4, p.parte * u)); const s = l.reduce((a, b) => a + b, 0) - u; if (s > 0) { const m = l.indexOf(Math.max(...l)); l[m] -= s } return l }
                        Repeater {
                            model: ocupa.partes
                            delegate: Rectangle {
                                required property var modelData
                                required property int index
                                x: trilho.larguras.slice(0, index).reduce((a, b) => a + b + 2, 0); width: trilho.larguras[index] || 0; height: 11
                                color: modelData.cor
                                topLeftRadius: index === 0 ? 5.5 : 1.5; bottomLeftRadius: topLeftRadius
                                topRightRadius: index === ocupa.partes.length - 1 ? 5.5 : 1.5; bottomRightRadius: topRightRadius
                            }
                        }
                    }
                    Item { width: 1; height: 8 }
                    Repeater {
                        model: ocupa.partes
                        delegate: Item {
                            required property var modelData
                            width: ocupa.width; height: 23
                            Rectangle { y: 7; width: 9; height: 9; radius: 2.5; color: modelData.cor }
                            Text { x: 17; anchors.verticalCenter: parent.verticalCenter; text: modelData.nome; font { family: Tema.fonte; pixelSize: 13 } color: Tema.tx }
                            Text { anchors { right: parent.right; verticalCenter: parent.verticalCenter } text: modelData.texto; font { family: Tema.fonte; pixelSize: 13; features: { "tnum": 1 } } color: Tema.tx2 }
                        }
                    }
                }

                // ── etiquetas
                Column {
                    visible: !jan.recolhida && !!jan.d.local && !(jan.disco && !jan.disco.udi)
                    width: parent.width
                    Risco {}
                    Secao { text: "Etiquetas" }
                    Item { width: 1; height: 7 }
                    Flow {
                        id: etiquetas
                        width: parent.width; spacing: 6
                        property var ligadas: ({})
                        function ler() { ligadas = Sistema.etiquetasDe(det.urls) }
                        Repeater {
                            model: Sistema.etiquetas
                            delegate: Rectangle {
                                id: et
                                required property string modelData
                                readonly property int quanto: etiquetas.ligadas[modelData] || 0     // 0 nenhum, 1 alguns, 2 todos
                                width: txt.implicitWidth + 38; height: 28; radius: 14
                                color: quanto === 2 ? Qt.rgba(Tema.destaque.r, Tema.destaque.g, Tema.destaque.b, Tema.escuro ? .28 : .13) : me.containsMouse ? Tema.sel : Tema.seg
                                border { width: quanto === 2 || activeFocus ? 1.5 : 0; color: Tema.destaque }
                                activeFocusOnTab: true
                                Accessible.role: Accessible.CheckBox; Accessible.name: modelData; Accessible.checked: quanto === 2
                                Keys.onSpacePressed: Sistema.alternarEtiqueta(det.urls, modelData)
                                Keys.onReturnPressed: Sistema.alternarEtiqueta(det.urls, modelData)
                                Rectangle { x: 11; anchors.verticalCenter: parent.verticalCenter; width: 9; height: 9; radius: 4.5; color: Sistema.corDaEtiqueta(et.modelData) }
                                Texto { id: txt; x: 27; anchors.verticalCenter: parent.verticalCenter; text: et.modelData; tamanho: 12.5; peso: 500 }
                                MouseArea { id: me; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: Sistema.alternarEtiqueta(det.urls, et.modelData) }
                            }
                        }
                    }
                }

                // ── o app que abre
                Column {
                    visible: !jan.recolhida && !!det.app.mostra
                    width: parent.width
                    Risco {}
                    Item {
                        width: parent.width; height: 30
                        Image { id: iapp; visible: !!det.app.icone; width: 30; height: 30; sourceSize: Qt.size(60, 60); source: det.app.icone ? "image://icone/" + det.app.icone : "" }
                        Text { x: iapp.visible ? 40 : 0; width: trocar.x - x - 10; anchors.verticalCenter: parent.verticalCenter; elide: Text.ElideRight; textFormat: Text.StyledText
                               text: det.app.nome ? "Abre no <b>" + det.app.nome.replace(/&/g, "&amp;").replace(/</g, "&lt;") + "</b>" : "Nenhum app abre este tipo"; font { family: Tema.fonte; pixelSize: 13 } color: Tema.tx }
                        BotaoFolha {
                            id: trocar
                            anchors { right: parent.right; verticalCenter: parent.verticalCenter }
                            texto: det.app.nome ? "Trocar…" : "Escolher…"
                            onClicado: {
                                const l = Sistema.appsPara(jan.d.mime)
                                if (l.length < 2) { det.escolherApp(); return }
                                const p = trocar.mapToItem(null, 0, trocar.height + 2)
                                Tema.pedirMenu(jan, 352 - 220 - 12, p.y, l.map((a) => ({ texto: a.nome, check: a.id === det.app.id, acao: () => det.definirApp(a.id) })).concat([{ separador: true }, { texto: "Outro app…", acao: () => det.escolherApp() }]))
                            }
                        }
                    }
                }

                // ── quem pode mexer
                Column {
                    visible: !jan.recolhida && !!det.acesso.mostra && !(jan.disco && !jan.disco.udi)        // (o disco da Athena é do sistema: nada para marcar nem mudar)
                    width: parent.width
                    Risco {}
                    Secao { text: "Quem pode mexer" }
                    Item { width: 1; height: 5 }
                    Nivel { visible: !det.acesso.semDono; valor: det.acesso.eu === undefined ? 0 : det.acesso.eu; ativo: !!det.acesso.dono }
                    Nivel { visible: !det.acesso.semDono; outros: true; valor: det.acesso.outros === undefined ? 0 : det.acesso.outros; ativo: !!det.acesso.dono }
                    // programa ou script: liberar para abrir como programa
                    Item {
                        visible: (det.acesso.programa === 0 || det.acesso.programa === 1) && !!det.acesso.dono
                        width: parent.width; height: 32
                        Text { anchors.verticalCenter: parent.verticalCenter; text: "Pode abrir como programa"; font { family: Tema.fonte; pixelSize: 13 } color: Tema.tx }
                        Rectangle {
                            id: chave
                            readonly property bool ligada: det.acesso.programa === 1
                            anchors { right: parent.right; verticalCenter: parent.verticalCenter }
                            width: 38; height: 22; radius: 11
                            color: ligada ? Tema.destaque : (Tema.escuro ? Qt.rgba(1, 1, 1, .2) : Qt.rgba(0, 0, 0, .18))
                            border { width: activeFocus ? 2 : 0; color: Qt.darker(Tema.destaque, 1.3) }
                            activeFocusOnTab: true
                            Accessible.role: Accessible.CheckBox; Accessible.name: "Pode abrir como programa"; Accessible.checked: ligada
                            Keys.onSpacePressed: det.definirPrograma(!ligada)
                            Rectangle { y: 2; x: chave.ligada ? 18 : 2; width: 18; height: 18; radius: 9; color: "#FFFFFF"; Behavior on x { NumberAnimation { duration: Tema.duracao; easing.type: Easing.OutCubic } } }
                            MouseArea { anchors.fill: parent; anchors.margins: -5; cursorShape: Qt.PointingHandCursor; onClicked: det.definirPrograma(!chave.ligada) }
                        }
                    }
                    Texto { visible: !!det.acesso.nota; width: parent.width; wrapMode: Text.WordWrap; tamanho: 12; cor: Tema.tx2; text: det.acesso.nota || ""; topPadding: 3 }
                    Item { visible: valer.visible || conf.visible || prova.visible; width: 1; height: 9 }
                    Ligacao {
                        id: valer
                        visible: !!jan.d.pasta && !!det.acesso.dono && det.acesso.eu >= 0 && det.acesso.outros >= 0
                        ativo: !det.dentro.estado
                        text: det.dentro.estado === "rodando" ? "Mudando o que está dentro…" : det.dentro.estado === "pronto" ? "Pronto: vale para " + (det.dentro.itens === 1 ? "1 item" : det.dentro.itens.toLocaleString(Qt.locale("pt_BR"), "f", 0) + " itens") : "Valer também para o que está dentro"
                        onClicado: det.valerDentro()
                    }
                    // ── conferir se o arquivo chegou inteiro
                    Ligacao { id: conf; visible: !jan.d.varios && !jan.d.pasta && !!jan.d.local && !prova.aberta; text: "Conferir se o arquivo está inteiro…"; onClicado: { prova.aberta = true; codigo.focar() } }
                    Column {
                        id: prova
                        property bool aberta: false
                        readonly property string igual: det.prova.igual || ""
                        readonly property bool lendo: det.prova.estado === "lendo"
                        visible: aberta
                        width: parent.width
                        Texto { width: parent.width; wrapMode: Text.WordWrap; tamanho: 12; cor: Tema.tx2; text: "Cole o código que o site mostra (SHA-256 ou MD5)" }
                        Item { width: 1; height: 7 }
                        CampoFolha { id: codigo; width: parent.width; dica: "Código do site"; onTextChanged: espera.restart(); onConfirmar: { espera.stop(); if (text.trim()) det.conferir(text) } }
                        Timer { id: espera; interval: 500; onTriggered: if (codigo.text.trim().length >= 32) det.conferir(codigo.text) }
                        Item { width: 1; height: 8 }
                        Rectangle { visible: prova.lendo; width: parent.width; height: 5; radius: 2.5; color: Tema.seg; Rectangle { width: Math.max(5, parent.width * (det.prova.parte || 0)); height: 5; radius: 2.5; color: Tema.destaque } }
                        Item { visible: prova.lendo; width: 1; height: 8 }
                        Row {
                            visible: prova.igual !== "" || det.prova.estado === "erro"
                            width: parent.width; spacing: 8
                            Rectangle { width: 18; height: 18; radius: 9; color: prova.igual === "sim" ? "#28A745" : "#E5372B"; Simbolo { anchors.centerIn: parent; nome: prova.igual === "sim" ? "check" : "exclamacao"; tamanho: 12; cor: "#FFFFFF" } }
                            Text { width: parent.width - 26; wrapMode: Text.WordWrap; font { family: Tema.fonte; pixelSize: 13; weight: 500 } color: Tema.tx
                                   text: prova.igual === "sim" ? "Igual: o arquivo chegou inteiro" : prova.igual === "nao" ? "Diferente: o arquivo veio com defeito ou não é o mesmo do site. Baixe de novo antes de abrir" : prova.igual === "invalido" ? "Isso não é um código de arquivo. Copie só as letras e os números que o site mostra" : "Não deu para ler o arquivo" }
                        }
                        Item { width: 1; height: 8 }
                        Ligacao { ativo: !prova.lendo; text: copiado.running ? "Código copiado" : "Copiar o código deste arquivo"; onClicado: { codigo.text = ""; espera.stop(); det.conferir(""); copiado.restart() } Timer { id: copiado; interval: 2500 } }
                    }
                }
            }
        }

        // recado de erro (nome repetido, sem permissão…)
        Rectangle {
            visible: jan.aviso !== ""
            z: 5
            anchors { left: parent.left; right: parent.right; bottom: parent.bottom; margins: 12 }
            height: ta.implicitHeight + 20; radius: 11
            color: Tema.escuro ? "#3A3D49" : "#1C1F26"
            Text { id: ta; anchors { left: parent.left; right: parent.right; margins: 13; verticalCenter: parent.verticalCenter } wrapMode: Text.WordWrap; text: jan.aviso; font { family: Tema.fonte; pixelSize: 13; weight: 500 } color: "#FFFFFF" }
            MouseArea { anchors.fill: parent; onClicked: jan.aviso = "" }
        }
    }

    MenuFlutuante { id: menu }

    Shortcut { sequence: "Ctrl+W"; onActivated: jan.close() }
    Shortcut { sequence: "Esc"; enabled: !menu.visible && !nome.activeFocus; onActivated: jan.close() }
}
