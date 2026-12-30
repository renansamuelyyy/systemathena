import QtQuick

// Apagar com segurança (desenho "Athena OS · Segurança", pranchas 4 a 8): escolher o modo → confirmar (APAGAR + senha)
// → apagando → pronto (com o relatório). O disco do sistema mostra como apagar ligando pelo pendrive.
Item {
    id: f
    property var disco: null
    property string passo: "metodo"        // metodo · confirmar · progresso · pronto · sistema
    property var cap: ({})
    property string metodo: ""
    property bool conferir: true
    property bool relatorio: true
    property string etapa: "preparar"
    property int porcento: 0
    property var resultado: ({})
    property string erro: ""
    property bool entendi: false
    readonly property bool aberta: passo !== "" && visivel
    property bool visivel: false
    readonly property bool veu: true          // (Moldura: os botões da janela ficam por cima)
    function podeSair() { return passo !== "progresso" }
    readonly property string nomeDisco: disco ? disco.nome : ""
    signal formatar()

    function abrir(d) {
        disco = d; erro = ""; entendi = false; confirma.texto = ""; senha.texto = ""
        if (d.sistema) { passo = "sistema"; visivel = true; return }
        cap = Apagamento.capacidades(d.dispositivo)
        const m = cap.metodos || []
        metodo = m.length ? m[0].id : "sobrescrever"
        passo = "metodo"; visivel = true
    }
    // SOMENTE TESTE: a folha parada num passo, para fotografar
    function demo(d, p) {
        abrir(d)
        if (p === "sistema" || p === "metodo") return
        confirma.texto = "APAGAR"; senha.texto = "senha-de-teste"
        if (p === "progresso") { etapa = "apagar"; porcento = 62; inicioMs = Date.now() - 6 * 60000 }
        if (p === "pronto") resultado = { resultado: "apagado", nomeMetodo: ((cap.metodos || [])[0] || { nome: "" }).nome, conferido: true, amostras: 4096, amostrasCertas: 4096,
                                          segundos: 372, padrao: "NIST SP 800-88 Rev. 2", pdf: "/tmp/relatorio-teste.pdf" }
        passo = p
        if (p === "confirmar") senha.focar()
    }
    function fechar() { if (passo !== "progresso") visivel = false }
    function aceita(nome) { return !!(cap.aceita && cap.aceita[nome]) }
    function descricao(id) {
        if (id === "ata-avancado") return "O próprio SSD apaga todas as células, até as de reserva que o sistema nunca enxerga. Nem laboratório recupera."
        if (id === "ata-normal") return "O próprio disco apaga a área de dados dele inteira."
        if (id === "nvme-sanitize-cripto" || id === "nvme-formatar-cripto") return "O SSD troca a chave interna dele: tudo o que estava gravado vira ruído em segundos."
        if (id === "nvme-sanitize-blocos") return "O SSD apaga todos os blocos, até os de reserva. Nem laboratório recupera."
        if (id === "nvme-sanitize-sobrescrever") return "O SSD escreve por cima de todas as células, até as de reserva."
        if (id === "nvme-formatar") return "O SSD apaga os dados do espaço de nomes inteiro."
        return "Escreve dados aleatórios no disco inteiro. Mais lento; serve para qualquer disco, até os que não aceitam os outros."
    }
    function tempoRestante() {
        if (f.porcento <= 2 || !f.inicioMs) return "calculando o tempo"
        const passou = (Date.now() - f.inicioMs) / 1000, falta = passou * (100 - f.porcento) / f.porcento
        if (falta < 60) return "falta menos de 1 minuto"
        const min = Math.round(falta / 60)
        return min < 60 ? "faltam uns " + min + " minutos" : "faltam umas " + Math.round(min / 60) + " horas"
    }
    property double inicioMs: 0

    Connections {
        target: Apagamento
        function onComecou(r) {
            if (r === "") { f.passo = "progresso"; f.etapa = "preparar"; f.porcento = 0; f.inicioMs = Date.now(); return }
            f.erro = r === "senha" ? "Senha errada." : r.replace(/^erro: /, "")
            if (r === "senha") { senha.texto = ""; senha.focar() }
        }
        function onProgresso(etapa, pct) {
            if (etapa === "apagar" && f.etapa !== "apagar") f.inicioMs = Date.now()
            f.etapa = etapa; f.porcento = pct
        }
        function onTerminou(ok, r) { f.resultado = r; f.passo = "pronto" }
    }

    anchors.fill: parent
    visible: opacity > 0
    opacity: f.visivel ? 1 : 0
    Behavior on opacity { NumberAnimation { duration: Tema.duracao; easing.type: Easing.OutCubic } }
    Rectangle {
        anchors.fill: parent
        radius: Tema.raioJanela
        color: Tema.escurecer
        MouseArea { anchors.fill: parent; acceptedButtons: Qt.AllButtons; onClicked: f.fechar(); onWheel: (w) => {} }
    }

    // ── peças ──
    component Botao: Rectangle {
        id: b
        property string texto
        property string tipo: "sec"        // sec · pri · perigo
        property bool ativo: true
        signal clicado()
        width: t.implicitWidth + 28; height: 28; radius: 7
        color: tipo === "pri" ? Qt.rgba(Tema.destaque.r, Tema.destaque.g, Tema.destaque.b, ativo ? 1 : .45) : tipo === "perigo" ? Qt.rgba(1, .231, .188, ativo ? 1 : .45) : Tema.seg
        Text { id: t; anchors.centerIn: parent; text: b.texto; font { family: Tema.fonte; pixelSize: 13; weight: 500 } color: b.tipo === "sec" ? Tema.tx : Qt.rgba(1, 1, 1, b.ativo ? 1 : .85) }
        Rectangle { anchors.fill: parent; radius: 7; color: "#000"; opacity: ma.pressed ? .12 : ma.containsMouse && b.ativo ? .05 : 0 }
        Toque { id: ma; anchors.fill: parent; hoverEnabled: true; enabled: b.ativo; cursorShape: Qt.PointingHandCursor; onClicked: b.clicado() }
    }
    component Radio: Item {
        property bool ligado
        width: 18; height: 18
        Rectangle { anchors.centerIn: parent; visible: !parent.ligado; width: 16; height: 16; radius: 8; color: "transparent"; border { width: 1.5; color: Tema.tx3 } }
        Rectangle { anchors.fill: parent; visible: parent.ligado; radius: 9; color: Tema.destaque
            Rectangle { anchors.centerIn: parent; width: 7; height: 7; radius: 3.5; color: "#fff" } }
    }
    component Icone: Rectangle {
        property string simbolo
        width: 44; height: 44; radius: 12
        Simbolo { anchors.centerIn: parent; nome: parent.simbolo; tamanho: 26; cor: "#fff" }
    }
    component Opcao: Rectangle {
        id: o
        property string id_: ""
        property string nome
        property string sub
        property bool recomendado
        readonly property bool ligado: f.metodo === id_
        width: parent.width; height: col.implicitHeight + 24; radius: 12
        color: Tema.card
        border { width: o.ligado ? 2 : 1; color: o.ligado ? Tema.destaque : Tema.contorno }
        Radio { x: 14; y: 13; ligado: o.ligado }
        Column {
            id: col
            x: 44; y: 12; width: parent.width - 44 - 14; spacing: 3
            Row {
                spacing: 8
                Text { text: o.nome; font { family: Tema.fonte; pixelSize: 13; weight: 600 } color: Tema.tx }
                Rectangle {
                    visible: o.recomendado; height: 18; width: rt.implicitWidth + 12; radius: 5; anchors.verticalCenter: parent.verticalCenter
                    color: Qt.rgba(52 / 255, 199 / 255, 89 / 255, .16)
                    Texto { id: rt; anchors.centerIn: parent; text: "RECOMENDADO"; tamanho: 10.5; peso: 600; cor: Tema.escuro ? "#30D158" : "#248A3D" }
                }
            }
            Texto { width: parent.width; text: o.sub; tamanho: 12; cor: Tema.tx2; wrapMode: Text.Wrap }
        }
        Toque { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: f.metodo = o.id_ }
    }
    component LinhaDupla: Item {
        id: ld
        property string titulo
        property string sub
        property bool ultima
        default property alias direita: dd.data
        width: parent.width; height: Math.max(60, tx.implicitHeight + 22)
        Column {
            id: tx
            anchors { left: parent.left; leftMargin: 16; right: dd.left; rightMargin: 12; verticalCenter: parent.verticalCenter }
            spacing: 2
            Text { text: ld.titulo; font { family: Tema.fonte; pixelSize: 13; weight: 500 } color: Tema.tx }
            Texto { width: parent.width; text: ld.sub; tamanho: 11.5; cor: Tema.tx2; wrapMode: Text.Wrap }
        }
        Row { id: dd; anchors { right: parent.right; rightMargin: 16; verticalCenter: parent.verticalCenter } spacing: 8 }
        Rectangle { visible: !ld.ultima; anchors { left: parent.left; right: parent.right; bottom: parent.bottom } height: 1; color: Tema.linha6 }
    }
    component Passo: Row {
        property string nome
        property string estado: ""          // feito · agora · ""
        spacing: 8
        Item {
            width: 20; height: 20; anchors.verticalCenter: parent.verticalCenter
            Rectangle { anchors.fill: parent; radius: 10; visible: parent.parent.estado === "feito"; color: "#34C759"
                Simbolo { anchors.centerIn: parent; nome: "check"; tamanho: 13; cor: "#fff" } }
            Rectangle { anchors.fill: parent; radius: 10; visible: parent.parent.estado === "agora"; color: "transparent"; border { width: 2; color: Tema.destaque }
                Rectangle { anchors.centerIn: parent; width: 8; height: 8; radius: 4; color: Tema.destaque } }
            Rectangle { anchors.fill: parent; radius: 10; visible: parent.parent.estado === ""; color: "transparent"; border { width: 1.5; color: Tema.tx3 } }
        }
        Text { anchors.verticalCenter: parent.verticalCenter; text: parent.nome; font { family: Tema.fonte; pixelSize: 13; weight: parent.estado === "agora" ? 600 : 500 } color: parent.estado === "" ? Tema.tx3 : parent.estado === "feito" ? Tema.tx2 : Tema.tx }
    }
    component Traco: Rectangle { width: 30; height: 1.5; color: Tema.contorno; anchors.verticalCenter: parent ? parent.verticalCenter : undefined }

    Rectangle {
        id: cartao
        anchors.centerIn: parent
        width: f.passo === "metodo" ? 560 : f.passo === "progresso" ? 520 : f.passo === "pronto" ? 500 : f.passo === "sistema" ? 480 : 460
        height: conteudo.implicitHeight + 48
        radius: 16
        color: Tema.escuro ? "#2A2C35" : Tema.card
        border { width: 1; color: Tema.contorno }
        scale: f.visivel ? 1 : .96
        Behavior on scale { NumberAnimation { duration: Tema.duracao; easing.type: Easing.OutCubic } }
        MouseArea { anchors.fill: parent }
        Column {
            id: conteudo
            x: 24; y: 24; width: parent.width - 48; spacing: 14

            // ── 4 · escolher o modo ──
            Column {
                visible: f.passo === "metodo"; width: parent.width; spacing: 14
                Text { text: "Apagar com segurança · " + f.nomeDisco; font { family: Tema.fonte; pixelSize: 15; weight: 600 } color: Tema.tx }
                Texto { width: parent.width; wrapMode: Text.Wrap; tamanho: 12.5; cor: Tema.tx2; text: "Deixa o disco impossível de recuperar, no padrão NIST SP 800-88 Rev. 2. Escolha como:" }
                Rectangle {
                    width: parent.width; height: 32; radius: 9; color: Tema.seg
                    Texto { x: 12; anchors.verticalCenter: parent.verticalCenter; text: "Este disco aceita"; tamanho: 12; peso: 500; cor: Tema.tx2 }
                    Row {
                        anchors { right: parent.right; rightMargin: 12; verticalCenter: parent.verticalCenter }
                        spacing: 14
                        Repeater {
                            model: (f.cap.tipo === "nvme")
                                   ? [{ t: "Sanitize", ok: f.aceita("sanitizeBlocos") || f.aceita("sanitizeCriptografico") }, { t: "Criptográfico", ok: f.aceita("sanitizeCriptografico") || f.aceita("formatarCriptografico") }, { t: "Format NVM", ok: f.aceita("formatar") }]
                                   : [{ t: "Secure Erase avançado", ok: f.aceita("ataAvancado") }, { t: "Criptográfico", ok: false }, { t: "Sanitize", ok: false }]
                            delegate: Row {
                                required property var modelData
                                spacing: 4
                                Simbolo { anchors.verticalCenter: parent.verticalCenter; nome: modelData.ok ? "check" : "fechar"; tamanho: 12; cor: modelData.ok ? "#34C759" : Tema.tx3 }
                                Texto { text: modelData.t; tamanho: 12; peso: 500; cor: modelData.ok ? Tema.tx : Tema.tx3 }
                            }
                        }
                    }
                }
                Repeater {
                    model: f.cap.metodos || []
                    delegate: Opcao {
                        required property var modelData
                        required property int index
                        id_: modelData.id; nome: modelData.nome; sub: f.descricao(modelData.id)
                        recomendado: index === 0 && modelData.categoria === "Purgar"
                    }
                }
                Rectangle {
                    width: parent.width; height: cfg.implicitHeight; radius: 14; color: Tema.card; border { width: 1; color: Tema.contorno }
                    Column {
                        id: cfg; width: parent.width
                        LinhaDupla { titulo: "Conferir depois"; sub: "Lê pedaços espalhados pelo disco inteiro e confirma que não sobrou nada"
                            Chave { ligada: f.conferir; onAlternada: (l) => f.conferir = l } }
                        LinhaDupla { titulo: "Gerar relatório (PDF)"; sub: "Disco, número de série, método, data, conferência — como pede o NIST"; ultima: true
                            Chave { ligada: f.relatorio; onAlternada: (l) => f.relatorio = l } }
                    }
                }
                Item { width: parent.width; height: 28
                    Row { anchors.right: parent.right; spacing: 8
                        Botao { texto: "Cancelar"; onClicado: f.fechar() }
                        Botao { texto: "Continuar…"; tipo: "pri"; onClicado: { f.erro = ""; f.passo = "confirmar"; senha.focar() } } } }
            }

            // ── 5 · confirmar ──
            Column {
                visible: f.passo === "confirmar"; width: parent.width; spacing: 14
                Icone { simbolo: "alerta"; color: "#FF3B30" }
                Text { text: "Apagar tudo do " + f.nomeDisco + "?"; font { family: Tema.fonte; pixelSize: 17; weight: 650 } color: Tema.tx }
                Texto { width: parent.width; wrapMode: Text.Wrap; tamanho: 12.5; cor: Tema.tx2
                    text: "Tudo o que está nele some para sempre. Não tem como desfazer — nem com o código de recuperação dos cofres, nem com programa de recuperação." }
                Column {
                    width: parent.width; spacing: 6
                    Texto { text: "Para confirmar, digite APAGAR"; tamanho: 12; peso: 500; cor: Tema.tx2 }
                    Campo { id: confirma; width: parent.width; dica: "" }
                }
                Column {
                    width: parent.width; spacing: 6
                    Texto { text: "Sua senha"; tamanho: 12; peso: 500; cor: Tema.tx2 }
                    Campo { id: senha; width: parent.width; segredo: true; onConfirmado: if (botaoApagar.ativo) botaoApagar.clicado() }
                }
                Texto { visible: f.erro !== ""; width: parent.width; wrapMode: Text.Wrap; text: f.erro; tamanho: 12.5; cor: "#FF3B30" }
                Item { width: parent.width; height: 28
                    Row { anchors.right: parent.right; spacing: 8
                        Botao { texto: "Voltar"; onClicado: { f.passo = "metodo"; senha.texto = "" } }
                        Botao {
                            id: botaoApagar
                            texto: "Apagar para sempre"; tipo: "perigo"
                            ativo: confirma.texto.trim().toUpperCase() === "APAGAR" && senha.texto.length > 0 && !Apagamento.trabalhando
                            onClicado: { f.erro = ""; Apagamento.comecar(f.disco.dispositivo, f.metodo, f.conferir, f.relatorio, senha.texto); senha.texto = "" }
                        } } }
            }

            // ── 6 · apagando ──
            Column {
                visible: f.passo === "progresso"; width: parent.width; spacing: 14
                Text { text: "Apagando o " + f.nomeDisco + "…"; font { family: Tema.fonte; pixelSize: 17; weight: 650 } color: Tema.tx }
                Row {
                    spacing: 10
                    readonly property var ordem: ["preparar", "apagar", "conferir", "relatorio"]
                    readonly property int i: Math.max(0, ordem.indexOf(f.etapa === "liberar" ? "preparar" : f.etapa))
                    Passo { nome: "Preparar"; estado: parent.i > 0 ? "feito" : "agora" }
                    Traco {}
                    Passo { nome: "Apagar"; estado: parent.i > 1 ? "feito" : parent.i === 1 ? "agora" : "" }
                    Traco {}
                    Passo { nome: "Conferir"; estado: parent.i > 2 ? "feito" : parent.i === 2 ? "agora" : "" }
                    Traco {}
                    Passo { nome: "Relatório"; estado: parent.i === 3 ? "agora" : "" }
                }
                Column {
                    width: parent.width; spacing: 8
                    Row {
                        spacing: 8
                        Text { text: f.porcento + "%"; font { family: Tema.fonte; pixelSize: 30; weight: 700 } color: Tema.tx }
                        Texto { anchors.bottom: parent.bottom; anchors.bottomMargin: 7; tamanho: 13; cor: Tema.tx2
                            text: f.etapa === "liberar" ? "O PC dorme alguns segundos para liberar o disco"
                                : f.etapa === "conferir" ? "Conferindo o disco inteiro" : f.etapa === "preparar" ? "Preparando"
                                : ((f.cap.metodos || []).find(m => m.id === f.metodo) || { nome: "" }).nome.replace(/^[^·]*· /, "") + " · " + f.tempoRestante() }
                    }
                    Rectangle {
                        width: parent.width; height: 8; radius: 4; color: Tema.seg
                        Rectangle { width: parent.width * f.porcento / 100; height: 8; radius: 4; color: Tema.destaque
                            Behavior on width { NumberAnimation { duration: 400; easing.type: Easing.OutCubic } } }
                    }
                }
                Rectangle {
                    width: parent.width; height: av.implicitHeight + 20; radius: 10; color: Qt.rgba(1, 149 / 255, 0, .12)
                    Simbolo { x: 12; y: 11; nome: "alerta"; tamanho: 16; cor: "#FF9500" }
                    Column {
                        id: av; x: 38; y: 10; width: parent.width - 50; spacing: 2
                        Texto { text: "Não desligue nem desconecte o computador"; tamanho: 12.5; peso: 600; cor: Tema.tx }
                        Texto { width: parent.width; wrapMode: Text.Wrap; tamanho: 12; cor: Tema.tx2
                            text: f.metodo === "sobrescrever" ? "Se a energia cair, é só começar de novo por aqui: o disco já não tem o que tinha no pedaço apagado."
                                : "Depois de começar, o próprio SSD não deixa interromper. Se a energia cair, o disco fica travado até você começar de novo por aqui." }
                    }
                }
            }

            // ── 7 · pronto ──
            Column {
                visible: f.passo === "pronto"; width: parent.width; spacing: 14
                readonly property bool ok: f.resultado.resultado === "apagado"
                Icone { simbolo: parent.ok ? "check" : "alerta"; color: parent.ok ? "#34C759" : "#FF3B30" }
                Text { text: parent.ok ? f.nomeDisco + " apagado" : "Não deu para apagar o " + f.nomeDisco; font { family: Tema.fonte; pixelSize: 17; weight: 650 } color: Tema.tx }
                Texto { width: parent.width; wrapMode: Text.Wrap; tamanho: 12.5; cor: Tema.tx2
                    text: parent.ok ? "Não sobrou nada para recuperar." + (f.resultado.pdf ? " O relatório fica em Documentos › Relatórios de apagamento." : "")
                                    : (f.resultado.erro || "") }
                Rectangle {
                    width: parent.width; height: info.implicitHeight; radius: 14; color: Tema.card; border { width: 1; color: Tema.contorno }
                    Column {
                        id: info; width: parent.width
                        Linha { titulo: "Método"; valor: f.resultado.nomeMetodo || "" }
                        Linha { titulo: "Conferência"; valor: f.resultado.conferido ? Number(f.resultado.amostras || 0).toLocaleString(Qt.locale("pt_BR"), "f", 0) + " pedaços lidos · " + (f.resultado.amostrasCertas === f.resultado.amostras ? "todos vazios" : (f.resultado.amostras - f.resultado.amostrasCertas) + " sem apagar") : "não pedida" }
                        Linha { titulo: "Duração"; valor: Math.floor((f.resultado.segundos || 0) / 60) + " min " + Math.round((f.resultado.segundos || 0) % 60) + " s" }
                        Linha { titulo: "Padrão"; valor: f.resultado.padrao || "NIST SP 800-88 Rev. 2"; ultima: true }
                    }
                }
                Item { width: parent.width; height: 28
                    Botao { visible: !!f.resultado.pdf; texto: "Abrir relatório (PDF)"; onClicado: Apagamento.abrirRelatorio(f.resultado.pdf) }
                    Row { anchors.right: parent.right; spacing: 8
                        Botao { visible: parent.parent.parent.ok; texto: "Formatar para usar…"; onClicado: { f.visivel = false; f.formatar() } }
                        Botao { texto: "Fechar"; tipo: "pri"; onClicado: f.visivel = false } } }
            }

            // ── 8 · disco do sistema ──
            Column {
                visible: f.passo === "sistema"; width: parent.width; spacing: 14
                Icone { simbolo: "disco"; color: "#8E8E93" }
                Text { text: "Este é o disco da Athena"; font { family: Tema.fonte; pixelSize: 17; weight: 650 } color: Tema.tx }
                Texto { width: parent.width; wrapMode: Text.Wrap; tamanho: 12.5; cor: Tema.tx2
                    text: "Não dá para apagar o disco em que a Athena está rodando. Ela precisa ligar pelo pendrive para apagar este disco por inteiro — sistema, apps, arquivos e cofres." }
                Column {
                    width: parent.width; spacing: 12
                    Repeater {
                        model: [{ a: "Conecte o pendrive da Athena", b: "O pendrive de instalação da Athena" },
                                { a: "Reinicie por ele", b: "A Athena reinicia sozinha quando você tocar em Preparar" },
                                { a: "Confirme lá com a sua senha", b: "O apagamento começa e, no fim, o relatório vai para o pendrive" }]
                        delegate: Row {
                            required property var modelData
                            required property int index
                            spacing: 10
                            Rectangle { width: 22; height: 22; radius: 11; color: Tema.seg
                                Texto { anchors.centerIn: parent; text: index + 1; tamanho: 12; peso: 600 } }
                            Column { spacing: 2
                                Texto { text: modelData.a; tamanho: 13; peso: 600 }
                                Texto { text: modelData.b; tamanho: 12; cor: Tema.tx2 } }
                        }
                    }
                }
                Row {
                    spacing: 8
                    Rectangle { width: 16; height: 16; radius: 4; anchors.verticalCenter: parent.verticalCenter
                        color: f.entendi ? Tema.destaque : "transparent"; border { width: f.entendi ? 0 : 1.5; color: Tema.tx3 }
                        Simbolo { anchors.centerIn: parent; visible: f.entendi; nome: "check"; tamanho: 11; cor: "#fff" }
                        Toque { anchors.fill: parent; anchors.margins: -4; cursorShape: Qt.PointingHandCursor; onClicked: f.entendi = !f.entendi } }
                    Texto { text: "Entendi que tudo neste disco vai sumir, inclusive a própria Athena"; tamanho: 12.5
                        Toque { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: f.entendi = !f.entendi } }
                }
                Texto { visible: f.erro !== ""; width: parent.width; wrapMode: Text.Wrap; text: f.erro; tamanho: 12.5; cor: "#FF3B30" }
                Item { width: parent.width; height: 28
                    Row { anchors.right: parent.right; spacing: 8
                        Botao { texto: "Cancelar"; onClicado: f.fechar() }
                        Botao { texto: "Preparar e reiniciar…"; tipo: "pri"; ativo: f.entendi
                            onClicado: f.erro = "O pendrive da Athena ainda não existe: este caminho fica pronto junto com o instalador (ISO)." } } }
            }
        }
    }
}
