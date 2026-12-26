import QtQuick

// Programa baixado (desenho "Uso de verdade", pranchas 5 e 6): "Instalar o Firefox?" → instalando (4 passos) → pronto.
// Vale para pasta de programa compactada (.tar.*), .AppImage, .deb e executável solto. Nada roda sem passar por aqui.
Folha {
    id: f
    largura: 480
    fechavel: estado !== "instalando"
    property var janela
    property url url
    property var info: ({})
    property string estado: "pergunta"      // pergunta | instalando | pronto | erro
    property int tarefa: 0
    property int pct: 0
    property int passo: 0
    property string appId: ""
    property string erro: ""
    property bool querInstalar: false      // Enter antes de saber o nome do programa: instala assim que souber
    readonly property string nome: info.nome || decodeURIComponent(String(url)).split("/").pop()
    readonly property bool carregando: info.nome === undefined

    onConfirmado: { if (estado === "pergunta" && carregando) querInstalar = true; else if ((estado === "pergunta" || estado === "erro") && !carregando) instalar(); else if (estado === "pronto") { Sistema.abrirCom([], appId); fechar() } }
    function mostrar(u) { url = u; info = ({}); estado = "pergunta"; pct = 0; passo = 0; erro = ""; querInstalar = false; abrir(); Sistema.infoPrograma(u) }
    function andamento(id, p, ps, e, r) {
        if (id !== tarefa) return
        pct = p; if (ps > 0) passo = ps
        if (e === "pronto") { estado = "pronto"; appId = r }
        else if (e === "erro" || e === "cancelado") { estado = e === "erro" ? "erro" : "pergunta"; erro = r }
    }
    function instalar() {
        estado = "instalando"; passo = info.forma === "tar" ? 1 : 2
        tarefa = Sistema.instalarPrograma(url)
        const m = janela.minhas; m[tarefa] = { arquivo: url }; janela.minhas = m
    }
    Connections {
        target: Sistema
        function onProgramaInfo(u, i) {
            if (String(u) !== String(f.url)) return
            f.info = i
            if (f.querInstalar) { f.querInstalar = false; if (f.estado === "pergunta") f.instalar() }
        }
    }

    // ícone (o do próprio programa, quando há) e título
    Item {
        width: parent.width; height: 80
        Rectangle {
            anchors.horizontalCenter: parent.horizontalCenter
            width: 72; height: 72; radius: 17
            color: f.info.icone ? "transparent" : "#5E5CE6"
            Image { anchors.fill: parent; visible: !!f.info.icone; source: f.info.icone ? "file://" + f.info.icone : ""; sourceSize: Qt.size(144, 144); fillMode: Image.PreserveAspectFit; smooth: true }
            Simbolo { visible: !f.info.icone; anchors.centerIn: parent; nome: f.estado === "pronto" ? "check" : "instalar"; tamanho: 36; cor: "#FFFFFF" }
        }
    }
    Item { width: 1; height: 6 }
    Text {
        width: parent.width; horizontalAlignment: Text.AlignHCenter; wrapMode: Text.WordWrap
        text: f.estado === "instalando" ? "Instalando o " + f.nome + "…" : f.estado === "pronto" ? "O " + f.nome + " está instalado"
              : f.estado === "erro" ? "Não deu para instalar o " + f.nome : "Instalar o " + f.nome + "?"
        font { family: Tema.fonte; pixelSize: 19; weight: 700 } color: Tema.tx
    }
    Item { width: 1; height: 6 }
    Texto {
        width: parent.width; horizontalAlignment: Text.AlignHCenter; wrapMode: Text.WordWrap; tamanho: 13; cor: f.estado === "erro" ? "#FF3B30" : Tema.tx2
        text: f.estado === "instalando" ? (f.passo <= 1 ? "Extraindo o programa" : f.passo === 2 ? "Copiando para Programas" : "Criando o ícone no menu de apps")
              : f.estado === "pronto" ? "Ele já está no menu de apps e na busca, e abre como qualquer outro app."
              : f.estado === "erro" ? f.erro
              : f.info.forma === "deb" ? "O sistema vai pedir a sua senha. Depois ele fica no menu de apps."
              : "Ele vai para o menu de apps e para a busca, e abre como qualquer outro app, sem o Terminal."
    }

    // ── pergunta: detalhes, aviso e Loja ──
    Column {
        width: parent.width
        visible: f.estado === "pergunta"
        Item { width: 1; height: 16 }
        Repeater {
            model: [["Arquivo", String(f.info.arquivo || "")],
                    ["Baixado de", (f.info.origem ? f.info.origem : "Não informado") + (f.info.data ? " · " + Qt.formatDateTime(new Date(f.info.data), "dd/MM, " + Sistema.formatoHora()) : "")],
                    ["Tamanho instalado", f.info.tamanho === undefined ? "Calculando…" : Sistema.tamanhoBonito(Number(f.info.tamanho || 0))]]
            delegate: Item {
                required property var modelData
                width: parent.width; height: 36
                Texto { anchors.verticalCenter: parent.verticalCenter; text: modelData[0]; tamanho: 12.5; cor: Tema.tx2 }
                Texto { anchors { right: parent.right; verticalCenter: parent.verticalCenter } width: Math.min(implicitWidth, parent.width - 140); elide: Text.ElideMiddle
                        text: modelData[1]; tamanho: 12.5; peso: 500; cor: Tema.tx }
                Rectangle { anchors.bottom: parent.bottom; width: parent.width; height: 1; color: Tema.linha }
            }
        }
        Item { width: 1; height: 14 }
        Rectangle {
            width: parent.width; height: avisoTxt.implicitHeight + 24; radius: 12; color: Qt.rgba(1, 149 / 255, 0, .12)
            Simbolo { x: 14; y: 12; nome: "escudo"; tamanho: 18; cor: "#FF9500" }
            Texto { id: avisoTxt; x: 42; y: 12; width: parent.width - 56; wrapMode: Text.WordWrap; tamanho: 12; cor: Tema.tx
                    text: "Programa baixado da internet. Só instale se você confia no site de onde veio." }
        }
        Item { width: 1; height: f.info.loja ? 10 : 0 }
        Rectangle {
            visible: !!f.info.loja
            width: parent.width; height: 54; radius: 12
            color: Tema.escuro ? "#262830" : "#FFFFFF"
            border { width: 1; color: Tema.contorno }
            Rectangle { id: qLoja; x: 14; anchors.verticalCenter: parent.verticalCenter; width: 28; height: 28; radius: 7; color: Tema.destaque
                        Simbolo { anchors.centerIn: parent; nome: "loja"; tamanho: 16; cor: "#FFFFFF" } }
            Column {
                anchors { left: qLoja.right; leftMargin: 10; verticalCenter: parent.verticalCenter }
                spacing: 1
                Texto { text: "O " + f.nome + " também está na Loja"; tamanho: 12.5; peso: 600; cor: Tema.tx }
                Texto { text: "Pela Loja ele se atualiza sozinho"; tamanho: 11.5; cor: Tema.tx2 }
            }
            BotaoFolha { anchors { right: parent.right; rightMargin: 12; verticalCenter: parent.verticalCenter } texto: "Abrir na Loja"
                         onClicado: { Sistema.abrirNaLoja(f.info.loja); f.fechar() } }
        }
    }

    // ── instalando: barra e os quatro passos ──
    Column {
        width: parent.width
        visible: f.estado === "instalando"
        Item { width: 1; height: 18 }
        Rectangle { width: parent.width; height: 6; radius: 3; color: Tema.seg
            Rectangle { width: parent.width * Math.max(.04, f.pct / 100); height: parent.height; radius: 3; color: Tema.destaque; Behavior on width { NumberAnimation { duration: 200 } } } }
        Item { width: 1; height: 18 }
        Repeater {
            model: ["Extrair o programa", "Copiar para Programas", "Criar o ícone no menu de apps", "Ligar os arquivos que ele abre"]
            delegate: Row {
                required property string modelData
                required property int index
                readonly property int n: index + 1
                spacing: 10; height: 26
                Rectangle {
                    anchors.verticalCenter: parent.verticalCenter
                    width: 16; height: 16; radius: 8
                    color: f.passo > n ? "#34C759" : "transparent"
                    border { width: f.passo > n ? 0 : 1.5; color: f.passo === n ? Tema.destaque : Tema.tx3 }
                    Rectangle { visible: f.passo === n; anchors.centerIn: parent; width: 7; height: 7; radius: 4; color: Tema.destaque }
                    Simbolo { visible: f.passo > n; anchors.centerIn: parent; nome: "check"; tamanho: 11; cor: "#FFFFFF" }
                }
                Texto { anchors.verticalCenter: parent.verticalCenter; text: modelData; tamanho: 12.5; peso: f.passo === n ? 600 : 400
                        cor: f.passo >= n ? Tema.tx : Tema.tx3 }
            }
        }
    }

    Item { width: 1; height: 20 }
    Item {
        width: parent.width; height: 28
        BotaoFolha {
            visible: f.estado === "pergunta" && f.info.forma !== "deb"
            texto: "Só abrir desta vez"
            onClicado: { Sistema.abrirPrograma(f.url); f.fechar() }
        }
        Row {
            anchors.right: parent.right
            spacing: 8
            BotaoFolha { visible: f.estado !== "pronto"; texto: "Cancelar"; onClicado: { if (f.estado === "instalando") Sistema.cancelar(f.tarefa); f.fechar() } }
            BotaoFolha { visible: f.estado === "pronto"; texto: "Fechar"; onClicado: f.fechar() }
            BotaoFolha { visible: f.estado === "pronto"; texto: "Abrir agora"; principal: true; onClicado: { Sistema.abrirCom([], f.appId); f.fechar() } }
            BotaoFolha { visible: f.estado === "pergunta" || f.estado === "erro"; texto: f.estado === "erro" ? "Tentar de novo" : "Instalar"; principal: true; larguraMinima: 96
                         ativo: !f.carregando; onClicado: f.instalar() }
        }
    }
}
