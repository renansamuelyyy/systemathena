import QtQuick

// Impressoras (desenho "Bloco 4"): as de casa (documentos na fila, tinta, papel, frente e verso, cor), as que estão por perto e pelo endereço
Column {
    id: pag
    width: parent ? parent.width : 0
    property var info: null
    property string aberta: ""
    property bool escolheu: false        // a pessoa já abriu ou fechou alguma: a página não mexe mais sozinha
    property var avisos: ({})
    property var adicionando: ({})
    property var erros: ({})
    function abrir(id) { escolheu = true; aberta = aberta === id ? "" : id }
    function marcar(o, k, v) { const n = Object.assign({}, o); if (v) n[k] = v; else delete n[k]; return n }

    Timer { interval: 2000; repeat: true; triggeredOnStart: true; running: pag.visible && Impressoras.tem(); onTriggered: Impressoras.ler() }
    Timer { interval: 25000; repeat: true; triggeredOnStart: true; running: pag.visible && Impressoras.tem(); onTriggered: Impressoras.procurar() }
    Connections { target: Impressoras
        function onMudou() { if (!pag.escolheu && !pag.aberta && Impressoras.lista.length && Impressoras.lista[0].trabalhos.length) pag.aberta = Impressoras.lista[0].id }      // imprimindo: já abre na fila
        function onAdicionou(id, erro) { pag.adicionando = pag.marcar(pag.adicionando, id, false); pag.erros = pag.marcar(pag.erros, id, erro) }
        function onAviso(id, texto) { pag.avisos = pag.marcar(pag.avisos, id, texto) } }

    Item { visible: !Impressoras.tem(); width: 1; height: 22 }
    Aviso { visible: !Impressoras.tem(); icone: "lat-impressora"; cor: "#8E8E93"; titulo: "Impressão não instalada"; texto: "O serviço de impressão não está nesta versão do sistema." }

    component Tinta: Row {
        property var l: []
        spacing: 5; height: 30
        Accessible.role: Accessible.StaticText; Accessible.name: "Tinta: " + l.map((t) => t.nome + " " + t.nivel + "%").join(", ")
        Repeater { model: parent.l
            delegate: Rectangle { required property var modelData; width: 9; height: 30; radius: 3; color: Tema.escuro ? Qt.rgba(1, 1, 1, .14) : Qt.rgba(0, 0, 0, .09)
                Rectangle { anchors.bottom: parent.bottom; width: 9; height: Math.max(modelData.nivel > 0 ? 2 : 0, Math.round(30 * modelData.nivel / 100)); radius: 3; color: modelData.cor; border { width: Tema.escuro && modelData.nome === "preta" ? 1 : 0; color: Qt.rgba(1, 1, 1, .35) } } } }
    }

    Titulo { visible: Impressoras.tem(); text: "Suas impressoras" }
    Cartao {
        visible: Impressoras.tem()
        Linha { visible: Impressoras.lista.length === 0; titulo: Impressoras.leu ? "Nenhuma ainda" : "Procurando"; sub: Impressoras.leu ? "Ligue a impressora no USB ou na mesma rede deste computador, e ela aparece aqui embaixo" : ""; icone: "lat-impressora"; corIcone: "#8E8E93"; tamIcone: 34; ultima: true }
        Repeater {
            model: Impressoras.lista.length
            delegate: Column {
                id: c
                required property int index
                readonly property var m: Impressoras.lista[index] || ({ trabalhos: [], tinta: [], papeis: [] })
                readonly property bool aberto: pag.aberta === m.id
                readonly property bool fim: index === Impressoras.lista.length - 1
                width: parent.width
                Linha {
                    titulo: c.m.nome || ""; sub: pag.avisos[c.m.id] || c.m.texto || ""; icone: "lat-impressora"; tamIcone: 34; corIcone: c.m.problema || c.m.parada ? "#8E8E93" : "#0A84FF"; espaco: 12
                    ultima: c.fim && !c.aberto; clicavel: !c.m.padrao; onClicado: pag.abrir(c.m.id)
                    Tinta { visible: l.length > 0; l: c.m.tinta; anchors.verticalCenter: parent.verticalCenter }
                    Acao { visible: !!c.m.padrao; texto: c.aberto ? "Fechar" : "Ajustar"; secundario: true; anchors.verticalCenter: parent.verticalCenter; onClicado: pag.abrir(c.m.id) }
                    Acao { visible: !c.m.padrao; texto: "Usar sempre esta"; secundario: true; anchors.verticalCenter: parent.verticalCenter; onClicado: Impressoras.usarSempre(c.m.id) }
                    Simbolo { visible: !c.m.padrao; nome: "chevron"; rotation: c.aberto ? 90 : 0; tamanho: 15; cor: Tema.tx3; anchors.verticalCenter: parent.verticalCenter; Behavior on rotation { NumberAnimation { duration: Tema.duracao } } }
                }
                Column {
                    visible: c.aberto; width: parent.width
                    Repeater { model: c.aberto ? c.m.trabalhos.length : 0
                        delegate: Linha { required property int index; readonly property var j: c.m.trabalhos[index] || ({})
                            recuo: 45; iconeApp: j.icone || "text-x-generic"; tamIcone: 26; titulo: j.nome || "Documento"; espaco: 12
                            Text { text: j.texto || ""; font { family: Tema.fonte; pixelSize: 13; features: ({ tnum: 1 }) } color: Tema.tx2; anchors.verticalCenter: parent.verticalCenter }
                            Acao { texto: "Cancelar"; secundario: true; anchors.verticalCenter: parent.verticalCenter; onClicado: Impressoras.cancelar(c.m.id, j.id) } } }
                    Linha { visible: c.m.papeis.length > 0; recuo: 45; titulo: "Papel"
                        Escolha { opcoes: c.m.papeis.map((p) => p.nome); atual: c.m.papeis.findIndex((p) => p.id === c.m.papel); onEscolhido: (i) => Impressoras.opcao(c.m.id, "media", c.m.papeis[i].id) } }
                    Linha { visible: !!c.m.temDuplex; recuo: 45; titulo: "Imprimir dos dois lados"; Chave { ligada: !!c.m.duplex; onAlternada: (l) => Impressoras.opcao(c.m.id, "sides", l ? "two-sided-long-edge" : "one-sided") } }
                    Linha { visible: !!c.m.temCor; recuo: 45; titulo: "Cor"; Segmentos { opcoes: ["Colorido", "Preto e branco"]; atual: c.m.pb ? 1 : 0; onEscolhido: (i) => Impressoras.opcao(c.m.id, "print-color-mode", i === 1 ? "monochrome" : "color") } }
                    Linha { recuo: 45; ultima: c.fim
                        esquerda: [ Botao { texto: "Imprimir página de teste"; onClicado: { pag.avisos = pag.marcar(pag.avisos, c.m.id, ""); Impressoras.teste(c.m.id) } }, Botao { texto: c.m.parada ? "Continuar a fila" : "Pausar a fila"; onClicado: { pag.avisos = pag.marcar(pag.avisos, c.m.id, ""); Impressoras.pausar(c.m.id, !c.m.parada) } } ]
                        Botao { texto: "Tirar esta impressora"; perigo: true; onClicado: Tema.abrirFolha("FolhaConfirmar.qml", { titulo: "Tirar a impressora “" + c.m.nome + "”?", texto: c.m.trabalhos.length ? "O que está na fila dela não vai ser impresso" : "Dá para adicionar de novo quando quiser", botao: "Tirar", perigo: true, sim: () => { const id = c.m.id; pag.aberta = ""; Impressoras.tirar(id) } }) } }
                }
            }
        }
    }

    Cabeca { visible: Impressoras.tem(); texto: "Encontradas por perto"; acima: 22
        Text { visible: Impressoras.procurando; text: "Procurando na rede e no USB"; font { family: Tema.fonte; pixelSize: 13 } color: Tema.tx2 } }
    Cartao {
        visible: Impressoras.tem()
        Repeater { model: Impressoras.perto.length      // pelo número: a lista se renova sem trocar a linha embaixo do mouse
            delegate: Linha { required property int index; readonly property var modelData: Impressoras.perto[index] || ({ id: "", nome: "", texto: "" })
                readonly property bool indo: !!pag.adicionando[modelData.id]
                titulo: modelData.nome; sub: indo ? "Adicionando" : pag.erros[modelData.id] || modelData.texto; corSub: pag.erros[modelData.id] && !indo ? (Tema.escuro ? "#FF6B5E" : "#C4271B") : Tema.tx2; icone: "lat-impressora"; corIcone: "#8E8E93"; tamIcone: 34
                Acao { texto: "Adicionar"; ativo: !indo; onClicado: { pag.erros = pag.marcar(pag.erros, modelData.id, ""); pag.adicionando = pag.marcar(pag.adicionando, modelData.id, true); Impressoras.adicionar(modelData) } } } }
        Linha { titulo: "Adicionar pelo endereço…"; sub: "Para uma impressora de rede que não apareceu"; icone: "mais"; corIcone: "#0A84FF"; tamIcone: 34; ultima: true; clicavel: true; onClicado: Tema.abrirFolha("FolhaImpressora.qml", {})
            Simbolo { nome: "chevron"; tamanho: 15; cor: Tema.tx3; anchors.verticalCenter: parent.verticalCenter } }
    }
}
