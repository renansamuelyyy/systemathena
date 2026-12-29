import QtQuick

// Os arquivos de uma versão da cópia: entrar nas pastas, escolher um arquivo (ou uma pasta) e trazer de volta
Folha {
    id: f
    largura: 620
    titulo: dados.quando || ""
    property var caminho: []              // [{ nome, caminho }]
    property var itens: []
    property bool lendo: true
    property string erro: ""
    property var escolhido: null
    property string disse: ""
    property bool tudo: false              // "Voltar tudo": falta confirmar
    property int vez: 0                    // só vale a resposta do último pedido
    onDadosChanged: if (dados.id) entrar(-1)
    readonly property var deGente: ({ notas: "Notas", calendario: "Calendário", cofres: "Cofres", fotos: "Álbuns e edições do Fotos", musica: "Listas do Música", editor: "Rascunhos do Editor de texto", leitor: "Assinaturas do Leitor de PDF", copiados: "Copiados fixados",
        icones: "Ícones escolhidos", certificados: "Certificados do Wi-Fi", buscas: "Buscas feitas", "avisos.jsonl": "Avisos antigos", "avisos-lidos.json": "Avisos já lidos", "contas.jsonl": "Contas da Calculadora", "uso-camera-microfone.json": "Quem usou a câmera e o microfone", "emoji-recentes": "Emojis recentes", "dados.json": "Dados", ".anexos": "Anexos" })
    function nome(i) { return /\/\.local\/share\/athena\/[^/]+$/.test(i.caminho) || i.nome === "dados.json" || i.nome === ".anexos" ? deGente[i.nome] || i.nome : i.nome === "athena" && /\/\.local\/share\/athena$/.test(i.caminho) ? "Notas e Calendário" : /\/plasma-org\.kde\.plasma\.desktop-appletsrc$/.test(i.caminho) ? "Lembretes e área de trabalho" : i.nome }
    function entrar(n, item) {      // n: até que ponto do caminho voltar; item: a pasta em que entrar
        caminho = n < 0 && !item ? [] : item ? caminho.concat([{ nome: nome(item), caminho: item.caminho }]) : caminho.slice(0, n + 1)
        itens = []; escolhido = null; erro = ""; lendo = true; const c = caminho.length ? caminho[caminho.length - 1].caminho : "", quem = dados.id, esta = ++vez
        Copia.fazer(["listar", quem].concat(c ? [c] : []), "", (r) => { if (esta !== vez) return; lendo = false; if (r.erro) { erro = r.erro; return } itens = (r.itens || []).slice().sort((a, b) => a.pasta !== b.pasta ? (a.pasta ? -1 : 1) : nome(a).localeCompare(nome(b))) })
    }
    function trazerTudo() {
        const l = itens.slice(); tudo = false; ocupada = true; disse = ""; erro = ""; let feitas = 0
        const um = () => { const e = l.shift(); if (!e) { ocupada = false; disse = "Voltaram " + feitas + " pastas. As de hoje ficaram ao lado, com “(de antes de voltar)” no nome"; return }
            Copia.fazer(["voltar", dados.id, e.caminho], "", (r) => { if (r.erro) { ocupada = false; erro = "“" + nome(e) + "”: " + r.erro; return } feitas++; um() }) }
        um()
    }
    function trazer(para) {
        const e = escolhido; if (!e) return; ocupada = true; disse = ""
        Copia.fazer((para ? ["trazer", dados.id, e.caminho, para] : ["voltar", dados.id, e.caminho]), "", (r) => { ocupada = false; if (r.erro) { erro = r.erro; return } erro = ""; disse = para ? "“" + nome(e) + "” está em “" + String(para).split("/").pop() + "”" : "“" + nome(e) + "” voltou para o lugar" + (r.velho ? ". O de hoje ficou como “" + String(r.velho).split("/").pop() + "”" : "") })
    }
    Item {
        width: parent.width; height: 28
        Row { spacing: 5
            Text { text: "Cópia"; font { family: Tema.fonte; pixelSize: 13; weight: f.caminho.length ? 500 : 650 } color: f.caminho.length ? (Tema.escuro ? Qt.lighter(Tema.destaque, 1.2) : Tema.destaque) : Tema.tx; Toque { anchors { fill: parent; margins: -4 } enabled: f.caminho.length > 0; nome: "Começo da cópia"; cursorShape: Qt.PointingHandCursor; onClicked: f.entrar(-1) } }
            Repeater { model: f.caminho
                delegate: Row { id: mi; required property var modelData; required property int index; spacing: 5; visible: index > f.caminho.length - 4
                    Text { text: "›"; font { family: Tema.fonte; pixelSize: 13 } color: Tema.tx3 }
                    Text { width: Math.min(implicitWidth, 170); elide: Text.ElideRight; text: mi.modelData.nome; font { family: Tema.fonte; pixelSize: 13; weight: mi.index === f.caminho.length - 1 ? 650 : 500 } color: mi.index === f.caminho.length - 1 ? Tema.tx : (Tema.escuro ? Qt.lighter(Tema.destaque, 1.2) : Tema.destaque); Toque { anchors { fill: parent; margins: -4 } enabled: mi.index < f.caminho.length - 1; nome: mi.modelData.nome; cursorShape: Qt.PointingHandCursor; onClicked: f.entrar(mi.index) } } } }
        }
    }
    Rectangle {
        width: parent.width; height: 320; radius: 12; color: Tema.escuro ? Qt.rgba(1, 1, 1, .04) : "#F7F7F9"; border { width: 1; color: Tema.contorno } clip: true
        ListView {
            id: lista
            anchors { fill: parent; margins: 5 } model: f.itens; clip: true; boundsBehavior: Flickable.StopAtBounds; activeFocusOnTab: true; currentIndex: -1
            onCurrentIndexChanged: if (activeFocus && currentIndex >= 0) f.escolhido = f.itens[currentIndex]
            Keys.onReturnPressed: if (f.escolhido && f.escolhido.pasta) f.entrar(0, f.escolhido)
            delegate: Rectangle {
                id: it
                required property var modelData
                required property int index
                readonly property bool sim: f.escolhido && f.escolhido.caminho === modelData.caminho
                width: ListView.view.width; height: 36; radius: 8; color: sim ? Tema.destaque : ma.containsMouse ? Tema.passar : "transparent"
                Image { x: 8; anchors.verticalCenter: parent.verticalCenter; width: 24; height: 24; sourceSize: Qt.size(48, 48); source: "image://icone/" + (it.modelData.pasta ? "folder" : /-appletsrc$/.test(it.modelData.nome) ? "user-desktop" : Geral.iconeDoArquivo(it.modelData.nome)) }
                Text { x: 40; width: parent.width - x - 250; anchors.verticalCenter: parent.verticalCenter; elide: Text.ElideMiddle; textFormat: Text.PlainText; text: f.nome(it.modelData); font { family: Tema.fonte; pixelSize: 13; weight: 500 } color: it.sim ? "#FFFFFF" : Tema.tx }
                Text { anchors { right: tm.left; rightMargin: 12; verticalCenter: parent.verticalCenter } visible: !!it.modelData.quando; text: Qt.formatDateTime(new Date(it.modelData.quando || 0), "dd/MM/yyyy HH:mm"); font { family: Tema.fonte; pixelSize: 12; features: { "tnum": 1 } } color: it.sim ? "#FFFFFF" : Tema.tx2 }
                Text { id: tm; anchors { right: parent.right; rightMargin: 12; verticalCenter: parent.verticalCenter } width: 64; horizontalAlignment: Text.AlignRight; text: it.modelData.pasta || it.modelData.tamanho === undefined ? "" : f.dados.tam(it.modelData.tamanho); font { family: Tema.fonte; pixelSize: 12 } color: it.sim ? "#FFFFFF" : Tema.tx2 }
                MouseArea { id: ma; anchors.fill: parent; hoverEnabled: true; onClicked: { lista.currentIndex = it.index; f.escolhido = it.modelData; f.disse = "" } onDoubleClicked: if (it.modelData.pasta) f.entrar(0, it.modelData) }
                Accessible.role: Accessible.ListItem; Accessible.name: f.nome(modelData)
            }
        }
        Text { anchors.centerIn: parent; width: parent.width - 60; horizontalAlignment: Text.AlignHCenter; wrapMode: Text.Wrap; visible: f.lendo || f.itens.length === 0; text: f.lendo ? "Lendo a cópia…" : f.erro || "Pasta vazia"; font { family: Tema.fonte; pixelSize: 13 } color: Tema.tx2 }
    }
    Text { width: parent.width; topPadding: 10; wrapMode: Text.Wrap; text: f.tudo ? "Todas as pastas da cópia voltam para o lugar, como estavam. As de hoje não se perdem: mudam de nome" : f.disse || (f.itens.length ? f.erro : "") || (f.escolhido ? (f.escolhido.pasta ? "Dois cliques abrem a pasta. Os botões trazem ela inteira" : "O arquivo de hoje não se perde: ele muda de nome") : "Escolha um arquivo ou uma pasta para trazer de volta"); font { family: Tema.fonte; pixelSize: 12 } color: f.erro && f.itens.length && !f.disse ? (Tema.escuro ? "#FF6B5E" : "#C4271B") : Tema.tx2 }
    esquerda: [ Botao { visible: !f.escolhido && f.caminho.length === 0 && f.itens.length > 0; texto: f.tudo ? "Não voltar" : "Voltar tudo…"; ativo: !f.ocupada; onClicado: f.tudo = !f.tudo },
      Botao { visible: !!f.escolhido || f.caminho.length > 0; texto: "Pôr em outro lugar…"; ativo: !!f.escolhido && !f.ocupada; onClicado: AbrirSalvar.abrir({ titulo: "Onde pôr?", botao: "Pôr aqui", pasta: true, em: "casa" }, (l) => f.trazer(decodeURIComponent(String(l[0]).replace(/^file:\/\//, "")))) } ]
    botoes: [ Acao { altura: 34; texto: "Fechar"; secundario: true; ativo: !f.ocupada; onClicado: f.fechar() }, Acao { altura: 34; texto: f.ocupada ? "Trazendo…" : f.tudo ? "Voltar tudo" : "Voltar para o lugar"; ativo: (f.tudo || !!f.escolhido) && !f.ocupada; onClicado: f.tudo ? f.trazerTudo() : f.trazer("") } ]
}
