import QtQuick

// Novo cofre: 1. tipo (comum ou forte) · 2. senha, chaves físicas, chip do PC e tamanho · 3. código de recuperação
Folha {
    id: f
    property int passo: 0
    property bool forte: false           // o comum serve para quase todo mundo; o forte depende de uma chave física
    property string erro: ""
    property string codigo: ""
    property int tamanhoGB: 20
    readonly property var tamanhos: [5, 20, 100]
    signal escolheuComum()
    largura: passo === 2 ? 560 : 640
    function abrir() {
        passo = 0; forte = false; erro = ""; codigo = ""; tamanhoGB = 20
        nome.texto = ""; s1.texto = ""; s2.texto = ""; outro.texto = ""
        chaves.limpar(); chip.ligada = Fortes.temChip; cod.limpar()
        aberta = true
    }
    // SOMENTE TESTE (fotos): preenche com exemplos e vai direto ao passo
    function demo(p) {
        nome.texto = "Contratos"; s1.texto = "Exemplo-de-senha-forte-2026"; s2.texto = s1.texto
        if (Fortes.discos.length) chaves.escolhidas = [{ tipo: "pendrive", raiz: Fortes.discos[0].raiz, nome: Fortes.discos[0].nome }]
        if (p >= 2) { codigo = Fortes.codigoNovo(); cod.limpar() }
        passo = p
    }
    function proximo() {
        erro = ""
        if (passo === 0) { if (!forte) { aberta = false; f.escolheuComum(); return } passo = 1; nome.focar(); return }
        if (passo === 1) {
            if (!nome.texto.trim()) { erro = "Dê um nome para o cofre."; return }
            if (Fortes.forca(s1.texto) < 2) { erro = "Use uma senha mais forte: pelo menos 10 caracteres, misturando letras e números."; return }
            if (s1.texto !== s2.texto) { erro = "As duas senhas não são iguais."; return }
            if (chaves.escolhidas.length === 0) { erro = "Cadastre pelo menos uma chave física (pendrive ou chave de segurança)."; return }
            if (seg.atual === 3 && !(parseInt(outro.texto) >= 1)) { erro = "Diga o tamanho do cofre em GB."; return }
            tamanhoGB = seg.atual === 3 ? parseInt(outro.texto) : tamanhos[seg.atual]
            codigo = Fortes.codigoNovo(); cod.limpar(); passo = 2; return
        }
        Fortes.criar(nome.texto, s1.texto, tamanhoGB, chip.ligada && Fortes.temChip, chaves.escolhidas, codigo)
    }
    onFora: if (!Fortes.ocupado) aberta = false
    Connections {
        target: Fortes
        function onResultado(acao, ok, dado) {
            if (acao !== "criar" || !f.aberta) return
            if (ok) { f.aberta = false; s1.texto = ""; s2.texto = ""; f.codigo = "" } else f.erro = dado
        }
    }

    Passos { anchors.horizontalCenter: parent.horizontalCenter; atual: f.passo }
    Item { width: 1; height: 2 }

    // ── 1. tipo
    Column {
        visible: f.passo === 0
        width: parent.width
        spacing: 16
        Text { anchors.horizontalCenter: parent.horizontalCenter; text: "Que tipo de cofre?"; font { family: Tema.fonte; pixelSize: 18; weight: 700 } color: Tema.tx }
        Row {
            width: parent.width
            spacing: 12
            Repeater {
                model: [{ forte: false, nome: "Cofre comum", desc: "Abre só com a senha", cor: "#34C759",
                          pontos: ["Arquivos embaralhados no disco", "Tranca sozinho quando o PC fica parado", "Bom para o dia a dia"] },
                        { forte: true, nome: "Cofre forte", desc: "Senha + chave física", cor: "#5E5CE6",
                          pontos: ["Precisa da senha e da chave física", "Só abre neste computador", "Esconde quantos arquivos existem",
                                   "Código de recuperação no papel", "Cofre escondido e senha de pânico"] }]
                delegate: Rectangle {
                    required property var modelData
                    readonly property bool sel: f.forte === modelData.forte
                    width: (parent.width - 12) / 2
                    height: 220
                    radius: 14
                    color: Tema.card
                    border { width: sel ? 2 : 1; color: sel ? "#3478F6" : Tema.chaveOff }
                    Column {
                        x: 16; y: 16; width: parent.width - 32
                        spacing: 12
                        Row {
                            width: parent.width
                            spacing: 10
                            Loader {
                                sourceComponent: modelData.forte ? cEscudo : cCad
                                Component { id: cEscudo; Escudo { lado: 36 } }
                                Component { id: cCad; Quadradinho { simbolo: "cad"; color: "#34C759"; lado: 36; proporcao: .62 } }
                            }
                            Column {
                                width: parent.width - 36 - 10 - 26
                                anchors.verticalCenter: parent.verticalCenter
                                spacing: 2
                                Text { text: modelData.nome; font { family: Tema.fonte; pixelSize: 14; weight: 600 } color: Tema.tx }
                                Text { text: modelData.desc; font { family: Tema.fonte; pixelSize: 12 } color: Tema.tx2 }
                            }
                            Rectangle {
                                anchors.verticalCenter: parent.verticalCenter
                                width: 16; height: 16; radius: 8
                                color: sel ? "#3478F6" : "transparent"
                                border { width: sel ? 0 : 1.5; color: Tema.chaveOff }
                                Rectangle { visible: sel; anchors.centerIn: parent; width: 6; height: 6; radius: 3; color: "#FFFFFF" }
                            }
                        }
                        Column {
                            spacing: 7
                            Repeater { model: modelData.pontos; delegate: Ponto { required property var modelData; text: modelData } }
                        }
                    }
                    MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: f.forte = modelData.forte; onDoubleClicked: { f.forte = modelData.forte; f.proximo() } }
                }
            }
        }
    }

    // ── 2. senha e chaves
    Column {
        visible: f.passo === 1
        width: parent.width
        spacing: 14
        Column {
            width: parent.width; spacing: 6
            Texto { text: "NOME"; tamanho: 11; peso: 600; cor: Tema.tx3; leftPadding: 2 }
            Campo { id: nome; width: parent.width; dica: "Nome do cofre"; onConfirmado: s1.focar() }
        }
        Column {
            width: parent.width; spacing: 6
            Texto { text: "SENHA"; tamanho: 11; peso: 600; cor: Tema.tx3; leftPadding: 2 }
            Row {
                width: parent.width; spacing: 10
                Campo { id: s1; width: (parent.width - 10) / 2; segredo: true; dica: "Senha"; onConfirmado: s2.focar() }
                Campo { id: s2; width: (parent.width - 10) / 2; segredo: true; dica: "Repita a senha"; onConfirmado: f.proximo() }
            }
            Row {
                visible: s1.texto !== ""
                width: parent.width; spacing: 8
                readonly property int forca: Fortes.forca(s1.texto)
                readonly property var cores: ["#FF3B30", "#FF9500", "#FFCC00", "#34C759", "#34C759"]
                readonly property var nomes: ["Fraca demais", "Fraca", "Razoável", "Forte", "Forte · levaria séculos para adivinhar"]
                Rectangle {
                    anchors.verticalCenter: parent.verticalCenter
                    width: parent.width - fTxt.implicitWidth - 8; height: 4; radius: 2; color: Tema.chaveOff
                    Rectangle { width: parent.width * (parent.parent.forca + 1) / 5; height: 4; radius: 2; color: parent.parent.cores[parent.parent.forca] }
                }
                Texto { id: fTxt; text: parent.nomes[parent.forca]; tamanho: 11.5; peso: 500; cor: parent.cores[parent.forca] }
            }
        }
        Column {
            width: parent.width; spacing: 6
            Texto { text: "CHAVES FÍSICAS · CONECTE OU ENCOSTE PARA CADASTRAR"; tamanho: 11; peso: 600; cor: Tema.tx3; leftPadding: 2 }
            EscolherChaves { id: chaves }
        }
        Cartao {
            Item {
                width: parent.width; height: 52
                visible: Fortes.temChip
                Rectangle { id: icChip; x: 14; anchors.verticalCenter: parent.verticalCenter; width: 26; height: 26; radius: 7; color: "#FF9500"
                    Simbolo { anchors.centerIn: parent; nome: "chip"; tamanho: 16; cor: "#FFFFFF" } }
                Column {
                    anchors { left: icChip.right; leftMargin: 10; right: chip.left; rightMargin: 10; verticalCenter: parent.verticalCenter }
                    spacing: 1
                    Text { text: "Só abre neste computador"; font { family: Tema.fonte; pixelSize: 13; weight: 500 } color: Tema.tx }
                    Texto { width: parent.width; elide: Text.ElideRight; text: "usa o chip de segurança do PC: uma cópia do disco não abre em outro aparelho"; tamanho: 11.5; cor: Tema.tx3 }
                }
                Chave { id: chip; anchors { right: parent.right; rightMargin: 14; verticalCenter: parent.verticalCenter } onAlternada: (l) => ligada = l }
                Rectangle { anchors { left: parent.left; right: parent.right; bottom: parent.bottom } height: 1; color: Tema.linha }
            }
            Item {
                width: parent.width; height: 52
                Rectangle { id: icTam; x: 14; anchors.verticalCenter: parent.verticalCenter; width: 26; height: 26; radius: 7; color: "#32ADE6"
                    Simbolo { anchors.centerIn: parent; nome: "camadas"; tamanho: 16; cor: "#FFFFFF" } }
                Column {
                    anchors { left: icTam.right; leftMargin: 10; right: tamDir.left; rightMargin: 10; verticalCenter: parent.verticalCenter }
                    spacing: 1
                    Text { text: "Tamanho do cofre"; font { family: Tema.fonte; pixelSize: 13; weight: 500 } color: Tema.tx }
                    Texto { width: parent.width; elide: Text.ElideRight; text: "espaço fixo: ninguém sabe quantos arquivos tem"; tamanho: 11.5; cor: Tema.tx3 }
                }
                Row {
                    id: tamDir
                    anchors { right: parent.right; rightMargin: 14; verticalCenter: parent.verticalCenter }
                    spacing: 8
                    Campo { id: outro; visible: seg.atual === 3; width: 64; dica: "GB" }
                    Segmentos { id: seg; opcoes: ["5 GB", "20 GB", "100 GB", "Outro"]; atual: 1; onEscolhido: (i) => atual = i }
                }
            }
        }
    }

    // ── 3. código de recuperação
    CodigoRecuperacao { id: cod; visible: f.passo === 2; codigo: f.codigo; nomeCofre: nome.texto }

    Erro { text: f.erro }
    Texto { visible: Fortes.ocupado; text: Fortes.etapa; tamanho: 12.5; cor: Tema.tx2 }
    Botoes {
        esquerda: [Acao { visible: f.passo > 0; secundario: true; texto: "Voltar"; ativo: !Fortes.ocupado; onClicado: { f.erro = ""; f.passo-- } }]
        Acao { secundario: true; texto: "Cancelar"; ativo: !Fortes.ocupado; onClicado: f.aberta = false }
        Acao { texto: f.passo === 2 ? "Criar cofre" : "Continuar"; ativo: !Fortes.ocupado && (f.passo !== 2 || cod.confirmado); onClicado: f.proximo() }
    }
}
