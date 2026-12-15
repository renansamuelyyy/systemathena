import QtQuick
import QtQuick.Dialogs
import QtQuick.Effects

// Instalador da Athena OS — desenho "Athena OS · Instalador" (pranchas 1 a 10, claro e escuro).
// Boas-vindas → Disco → Como (ao lado do Windows ou disco inteiro) → Senha do disco → Código → Conta → Resumo → Instalando → Pronto
Moldura {
    id: jan
    title: "Instalar a Athena OS"

    // ── escolhas ──
    property string tela: "boas"
    property string inicio: "instalar"            // "instalar" | "experimentar"
    property int teclado: 0                       // 0 ABNT2, 1 US internacional
    property int fuso: 0
    readonly property var fusos: [["São Paulo (GMT−3)", "America/Sao_Paulo"], ["Recife (GMT−3)", "America/Recife"], ["Fortaleza (GMT−3)", "America/Fortaleza"],
                                  ["Belém (GMT−3)", "America/Belem"], ["Bahia (GMT−3)", "America/Bahia"], ["Cuiabá (GMT−4)", "America/Cuiaba"],
                                  ["Manaus (GMT−4)", "America/Manaus"], ["Porto Velho (GMT−4)", "America/Porto_Velho"], ["Rio Branco (GMT−5)", "America/Rio_Branco"],
                                  ["Noronha (GMT−2)", "America/Noronha"], ["Lisboa (GMT+0)", "Europe/Lisbon"]]
    property string discoSel: ""
    property string modo: "aolado"                // "aolado" | "inteiro"
    property real athenaBytes: 0
    property bool comCodigo: true
    property string codigo: ""
    property bool guardou: false
    property bool mesmaSenha: false
    property bool entrarDireto: true
    property url foto: ""

    readonly property var d: Instalador.discos.find(x => x.caminho === discoSel) || null
    readonly property bool temWindows: !!d && d.windows && !d.bitlocker
    readonly property real minWindows: d ? Math.max(d.minimoWindows, d.usado) + 8e9 : 0
    readonly property real minAthena: 60e9
    readonly property bool cabeAoLado: temWindows && d.gpt && d.livreEsp > 20e6 && d.bytesWindows - minWindows >= minAthena

    function gb(b) {
        if (b < 1e12) return Math.round(b / 1e9) + " GB"
        const t = Math.round(b / 1e11) / 10
        return Number(t).toLocaleString(Qt.locale("pt_BR"), "f", t % 1 ? 1 : 0) + " TB"
    }
    function tipoDisco(x) {
        if (x.transporte === "usb") return "USB"
        if (x.transporte === "nvme") return "SSD NVMe"
        if (x.rotacional) return "HD"
        return "SSD SATA"
    }
    function subDisco(x) {
        let s = gb(x.bytes) + " · " + tipoDisco(x)
        if (x.pendrive) return s + " · é daqui que a Athena está rodando agora"
        if (x.usado > 0) s += " · " + gb(x.usado) + " usados"
        return s
    }
    function usuarioDe(n) {
        return n.toLowerCase().normalize("NFD").replace(/[̀-ͯ]/g, "").replace(/[^a-z0-9]+/g, "").slice(0, 24)
    }
    readonly property var passos: ["Boas-vindas", "Disco", "Senha do disco", "Sua conta", "Resumo", "Instalar"]
    readonly property int passoAtual: ({ boas: 0, disco: 1, como: 1, senha: 2, codigo: 2, conta: 3, resumo: 4, instalando: 5, pronto: 5 })[tela]

    Component.onCompleted: {
        if (telaDemo) {   // SOMENTE TESTE: fotografar as telas na máquina virtual
            discoSel = "/dev/nvme0n1"; athenaBytes = 360e9
            if (telaDemo === "inteiro") { tela = "como"; modo = "inteiro" }
            else if (telaDemo === "conta") { tela = "conta"; if (fotoDemo.toString() !== "file:") foto = Instalador.prepararFoto(fotoDemo); campoNome.texto = "Renan"; campoUsuario.texto = "renan"; senhaConta.texto = "abcdefghijkl"; senhaConta2.texto = "abcdefghijkl" }
            else if (telaDemo === "senha") { tela = "senha"; senhaDisco.texto = "tres coisas da janela 42"; senhaDisco2.texto = "tres coisas da janela 42" }
            else if (telaDemo === "codigo") { tela = "codigo"; codigo = "4K7Q-M2XD-9TBW-PH3R-C8VN-J6FA-2ZEY-TQ5L"; guardou = true }
            else if (telaDemo === "resumo") { tela = "resumo"; campoNome.texto = "Renan"; campoUsuario.texto = "renan" }
            else tela = telaDemo
        } else Instalador.procurarDiscos()
    }
    Connections {
        target: Instalador
        function onDiscosMudaram() {
            if (jan.discoSel || Instalador.procurando) return
            const bom = Instalador.discos.find(x => !x.pendrive && x.windows) || Instalador.discos.find(x => !x.pendrive)
            if (bom) jan.discoSel = bom.caminho
        }
        function onAndamento() { if (Instalador.terminou && !Instalador.instalando) jan.tela = "pronto" }
    }
    onDChanged: if (d && cabeAoLado) athenaBytes = Math.max(minAthena, Math.min(d.bytesWindows - minWindows, Math.round(d.bytesWindows * 0.36)))

    // ── lateral: o passo a passo ──
    lateral: Item {
        anchors.fill: parent
        Row {
            x: 22; y: 22; spacing: 10
            Simbolo { anchors.verticalCenter: parent.verticalCenter; nome: "inst-esfera"; tamanho: 26; cor: Tema.tx }
            Column {
                anchors.verticalCenter: parent.verticalCenter; spacing: 1
                Text { text: "Instalar a Athena OS"; font { family: Tema.fonte; pixelSize: 14; weight: 650 } color: Tema.tx }
                Texto { text: "Versão 1.0"; tamanho: 11.5; cor: Tema.tx3 }
            }
        }
        Column {
            x: 14; y: 92; width: parent.width - 28; spacing: 2
            Repeater {
                model: jan.passos
                delegate: Rectangle {
                    required property string modelData
                    required property int index
                    width: parent.width; height: 36; radius: 9
                    color: index === jan.passoAtual ? Tema.selecao : "transparent"
                    Row {
                        x: 10; anchors.verticalCenter: parent.verticalCenter; spacing: 10
                        Item {
                            width: 20; height: 20
                            Rectangle { visible: index < jan.passoAtual; anchors.fill: parent; radius: 10; color: "#34C759"
                                Simbolo { anchors.centerIn: parent; nome: "inst-ok"; tamanho: 12; cor: "#fff" } }
                            Rectangle { visible: index === jan.passoAtual; anchors.fill: parent; radius: 10; color: Tema.destaque
                                Text { anchors.centerIn: parent; text: index + 1; font { family: Tema.fonte; pixelSize: 11; weight: 650 } color: "#fff" } }
                            Rectangle { visible: index > jan.passoAtual; anchors.fill: parent; radius: 10; color: "transparent"; border { width: 1.5; color: Tema.tx3 }
                                Text { anchors.centerIn: parent; text: index + 1; font { family: Tema.fonte; pixelSize: 11; weight: 600 } color: Tema.tx3 } }
                        }
                        Text { anchors.verticalCenter: parent.verticalCenter; text: modelData
                               font { family: Tema.fonte; pixelSize: 13; weight: index === jan.passoAtual ? 650 : 500 }
                               color: index < jan.passoAtual ? Tema.tx2 : index === jan.passoAtual ? Tema.tx : Tema.tx3 }
                    }
                }
            }
        }
        Column {
            x: 22; anchors.bottom: parent.bottom; anchors.bottomMargin: 20; spacing: 6
            Row { spacing: 8
                Quadradinho { lado: 22; simbolo: "inst-pendrive"; color: "#FF9500"; proporcao: 14 / 22 }
                Text { anchors.verticalCenter: parent.verticalCenter; text: "Rodando do pendrive"; font { family: Tema.fonte; pixelSize: 12; weight: 500 } color: Tema.tx2 } }
            Row { spacing: 8
                Quadradinho { lado: 22; simbolo: "inst-teclado"; color: "#8E8E93"; proporcao: 14 / 22 }
                Text { anchors.verticalCenter: parent.verticalCenter; text: jan.teclado === 0 ? "Português (Brasil) · ABNT2" : "Inglês (EUA) · internacional"
                       font { family: Tema.fonte; pixelSize: 12; weight: 500 } color: Tema.tx2 } }
        }
    }

    cabecalho: Row {
        anchors.verticalCenter: parent.verticalCenter
        spacing: 12
        Text { anchors.verticalCenter: parent.verticalCenter; text: jan.passos[jan.passoAtual]; font { family: Tema.fonte; pixelSize: 15; weight: 600 } color: Tema.tx }
        Texto {
            anchors.verticalCenter: parent.verticalCenter; tamanho: 12.5; cor: Tema.tx2
            text: (jan.tela === "como" && jan.d) ? jan.d.modelo + " · " + jan.gb(jan.d.bytes)
                : jan.tela === "senha" ? "Criptografia LUKS2 · AES-256" : jan.tela === "codigo" ? "Código de recuperação" : ""
        }
    }

    // ── corpo (40 px dos lados, 26 em cima) e rodapé de 64 px ──
    Flickable {
        id: rolar
        x: 40; y: 26; width: parent.width - 80; height: parent.height - 26 - 64
        contentHeight: telas.height + 16
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        Item {
            id: telas
            width: rolar.width
            height: Math.max(...[boas, disco, como, senha, cod, conta, resumo, instalando, pronto].filter(x => x.visible).map(x => x.implicitHeight), 0)

            // 1 · Boas-vindas
            Column {
                id: boas
                visible: jan.tela === "boas"
                width: parent.width
                Column {
                    width: parent.width; topPadding: 14; spacing: 10
                    Rectangle {
                        anchors.horizontalCenter: parent.horizontalCenter
                        width: 96; height: 96; radius: 26
                        gradient: Gradient { GradientStop { position: 0; color: "#2B2F3A" } GradientStop { position: 1; color: "#11131A" } }
                        Simbolo { anchors.centerIn: parent; nome: "inst-esfera"; tamanho: 58; cor: "#fff" }
                    }
                    Text { anchors.horizontalCenter: parent.horizontalCenter; topPadding: 8; text: "Boas-vindas à Athena OS"
                           font { family: Tema.fonte; pixelSize: 26; weight: 700; letterSpacing: -0.3 } color: Tema.tx }
                    Texto { anchors.horizontalCenter: parent.horizontalCenter; width: 520; horizontalAlignment: Text.AlignHCenter; wrapMode: Text.WordWrap
                            alturaLinha: 20; tamanho: 13.5; cor: Tema.tx2
                            text: "Instale no computador para a Athena ficar sempre com você — com o disco trancado por senha e tudo o que você guardar salvo de verdade." }
                }
                Item { width: 1; height: 26 }
                Row {
                    width: parent.width; spacing: 14
                    Repeater {
                        model: [{ id: "instalar", s: "disco", c: "#3478F6", t: "Instalar no computador", x: "Num SSD ou HD deste PC — sozinha ou ao lado do Windows. Leva uns 10 minutos." },
                                { id: "experimentar", s: "inst-pendrive", c: "#FF9500", t: "Continuar experimentando", x: "Volta para a Athena ao vivo, rodando do pendrive. Nada no computador muda." }]
                        delegate: Rectangle {
                            required property var modelData
                            readonly property bool lig: jan.inicio === modelData.id
                            width: (parent.width - 14) / 2; height: colOp.implicitHeight + 36
                            radius: 14; color: Tema.card
                            border { width: lig ? 2 : 1; color: lig ? Tema.destaque : Tema.contorno }
                            Column {
                                id: colOp
                                x: 18; y: 18; width: parent.width - 36; spacing: 10
                                Item { width: parent.width; height: 36
                                    Quadradinho { lado: 36; radius: 9; simbolo: modelData.s; color: modelData.c; proporcao: 22 / 36 }
                                    Radio { anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter; ligado: lig } }
                                Text { text: modelData.t; font { family: Tema.fonte; pixelSize: 14; weight: 650 } color: Tema.tx }
                                Texto { width: parent.width; text: modelData.x; tamanho: 12; cor: Tema.tx2; wrapMode: Text.WordWrap; alturaLinha: 17 }
                            }
                            MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: jan.inicio = modelData.id }
                        }
                    }
                }
                Item { width: 1; height: 18 }
                Cartao {
                    LinhaInst { titulo: "Idioma"; simbolo: "globo"; cor: "#30B0C7"
                        Escolha { opcoes: ["Português (Brasil)"]; atual: 0 } }
                    LinhaInst { titulo: "Teclado"; simbolo: "inst-teclado"; cor: "#8E8E93"
                        Escolha { opcoes: ["ABNT2 (Brasil)", "Inglês (EUA) · internacional"]; atual: jan.teclado; onEscolhido: (i) => jan.teclado = i } }
                    LinhaInst { titulo: "Fuso horário"; simbolo: "inst-setas"; cor: "#5E5CE6"; ultima: true
                        Escolha { opcoes: jan.fusos.map(f => f[0]); atual: jan.fuso; onEscolhido: (i) => jan.fuso = i } }
                }
            }

            // 2 · Disco: onde instalar
            Column {
                id: disco
                visible: jan.tela === "disco"
                width: parent.width
                Grande { titulo: "Onde instalar a Athena?"; texto: "Escolha o disco. Na próxima tela você decide se ela fica sozinha nele ou ao lado do Windows." }
                Column {
                    width: parent.width; spacing: 10
                    Texto { visible: Instalador.procurando; text: "Procurando os discos…"; tamanho: 13; cor: Tema.tx2 }
                    Texto { visible: !Instalador.procurando && Instalador.discos.length === 0; width: parent.width; wrapMode: Text.WordWrap
                            text: "Nenhum disco encontrado. A instalação precisa de um SSD ou HD com pelo menos 20 GB."; tamanho: 13; cor: Tema.tx2 }
                    Repeater {
                        model: Instalador.discos
                        delegate: Rectangle {
                            required property var modelData
                            readonly property bool lig: jan.discoSel === modelData.caminho
                            width: parent.width; height: 60; radius: 13
                            color: Tema.card; opacity: modelData.pendrive ? .5 : 1
                            border { width: lig ? 2 : 1; color: lig ? Tema.destaque : Tema.contorno }
                            Row {
                                x: 16; anchors.verticalCenter: parent.verticalCenter; spacing: 12
                                Item { width: 18; height: 18; anchors.verticalCenter: parent.verticalCenter
                                    Radio { visible: !modelData.pendrive; ligado: lig } }
                                Quadradinho { anchors.verticalCenter: parent.verticalCenter; lado: 34; radius: 9; proporcao: 20 / 34
                                    simbolo: modelData.pendrive || modelData.transporte === "usb" ? "inst-pendrive" : "disco"
                                    color: modelData.pendrive ? "#FF9500" : modelData.windows ? "#0A84FF" : "#5E5CE6" }
                                Column { anchors.verticalCenter: parent.verticalCenter; spacing: 2
                                    Texto { text: modelData.modelo; tamanho: 13.5; peso: 600; cor: Tema.tx }
                                    Text { text: jan.subDisco(modelData); font { family: Tema.fonte; pixelSize: 12 } color: Tema.tx2 } }
                            }
                            Selo {
                                anchors { right: parent.right; rightMargin: 16; verticalCenter: parent.verticalCenter }
                                texto: modelData.pendrive ? "Não dá para instalar nele" : modelData.bitlocker ? "Windows com BitLocker" : modelData.windows ? "Windows neste disco" : "Sem Windows"
                                color: modelData.windows && !modelData.pendrive ? Qt.rgba(10 / 255, 132 / 255, 1, .14) : Tema.seg
                                corTexto: modelData.windows && !modelData.pendrive ? (Tema.escuro ? "#64A8FF" : "#0A84FF") : modelData.pendrive ? Tema.tx3 : Tema.tx2
                            }
                            MouseArea { anchors.fill: parent; enabled: !modelData.pendrive; cursorShape: Qt.PointingHandCursor; onClicked: jan.discoSel = modelData.caminho }
                        }
                    }
                }
                Item { width: 1; height: 14 }
                Aviso { visible: !jan.d || !jan.d.rotacional; cor: "#3478F6"; titulo: "Recomendado: um SSD"
                        texto: "A Athena abre os apps em menos de 0,6 s num SSD. Num HD comum ela funciona, mas bem mais devagar." }
                Aviso { visible: !!jan.d && jan.d.rotacional; cor: "#FF9500"; titulo: "Esse disco é um HD"
                        texto: "A Athena funciona, mas bem mais devagar que num SSD." }
                Item { width: 1; height: 10; visible: !Instalador.uefi }
                Aviso { visible: !Instalador.uefi; cor: "#FF3B30"; simbolo: "alerta"; titulo: "O PC ligou o pendrive no modo antigo (BIOS)"
                        texto: "Para instalar, ligue de novo escolhendo o pendrive com \"UEFI\" no nome, no menu de partida da placa-mãe." }
            }

            // 3 · Como instalar (ao lado do Windows / disco inteiro)
            Column {
                id: como
                visible: jan.tela === "como"
                width: parent.width
                Grande {
                    titulo: jan.d ? "Como instalar no " + jan.d.modelo + "?" : ""
                    texto: jan.temWindows ? "Esse disco já tem o Windows. Escolha se a Athena fica ao lado dele ou ocupa o disco todo."
                         : jan.d && jan.d.bitlocker ? "O Windows desse disco está trancado pelo BitLocker. Para instalar ao lado, desligue o BitLocker no Windows antes."
                         : "Esse disco não tem o Windows. A Athena fica com o disco todo."
                }
                Column {
                    width: parent.width; spacing: 10
                    Rectangle {
                        readonly property bool lig: jan.modo === "aolado"
                        width: parent.width; height: colLado.implicitHeight + 28; radius: 13; color: Tema.card
                        opacity: jan.cabeAoLado ? 1 : .5
                        border { width: lig ? 2 : 1; color: lig ? Tema.destaque : Tema.contorno }
                        Radio { x: 16; y: 15; ligado: parent.lig }
                        Column {
                            id: colLado
                            x: 46; y: 14; width: parent.width - 46 - 16; spacing: 3
                            Row { spacing: 8
                                Texto { text: "Ao lado do Windows"; tamanho: 13.5; peso: 600; cor: Tema.tx }
                                Selo { visible: jan.cabeAoLado; texto: "RECOMENDADO"; color: Qt.rgba(52 / 255, 199 / 255, 89 / 255, .16); corTexto: Tema.escuro ? "#30D158" : "#248A3D" } }
                            Texto { width: parent.width; wrapMode: Text.WordWrap; tamanho: 12; cor: Tema.tx2; alturaLinha: 16
                                    text: jan.cabeAoLado ? "O Windows e os arquivos dele continuam lá. Ao ligar o PC, você escolhe Athena ou Windows."
                                        : jan.temWindows ? "Não sobra espaço: o Windows precisa de " + jan.gb(jan.minWindows) + " e a Athena de pelo menos 60 GB."
                                        : jan.d && jan.d.bitlocker ? "Indisponível: o Windows está com BitLocker." : "Indisponível: esse disco não tem o Windows." }
                            // a divisão do disco (arrastar)
                            Column {
                                visible: jan.cabeAoLado && parent.parent.lig
                                width: parent.width; topPadding: 12; spacing: 8
                                Item {
                                    id: barra
                                    width: parent.width; height: 44
                                    readonly property real total: jan.d ? jan.d.bytesWindows : 1
                                    readonly property real fw: (total - jan.athenaBytes) / total
                                    Rectangle {
                                        anchors.fill: parent; radius: 10; clip: true; color: "transparent"
                                        Rectangle { width: parent.width * barra.fw; height: parent.height
                                            gradient: Gradient { GradientStop { position: 0; color: "#3B8CFF" } GradientStop { position: 1; color: "#0A6CFF" } }
                                            Row { x: 12; anchors.verticalCenter: parent.verticalCenter; spacing: 8
                                                Simbolo { nome: "inst-windows"; tamanho: 16; cor: "#fff"; anchors.verticalCenter: parent.verticalCenter }
                                                Texto { text: "Windows · " + jan.gb(barra.total - jan.athenaBytes); tamanho: 12.5; peso: 600; cor: "#fff" } } }
                                        Rectangle { x: parent.width * barra.fw; width: parent.width - x; height: parent.height
                                            gradient: Gradient { GradientStop { position: 0; color: "#2B2F3A" } GradientStop { position: 1; color: "#14161D" } }
                                            Row { x: 12; anchors.verticalCenter: parent.verticalCenter; spacing: 8
                                                Simbolo { nome: "inst-esfera"; tamanho: 16; cor: "#fff"; anchors.verticalCenter: parent.verticalCenter }
                                                Texto { text: "Athena · " + jan.gb(jan.athenaBytes); tamanho: 12.5; peso: 600; cor: "#fff" } } }
                                    }
                                    Rectangle {
                                        id: alca
                                        x: barra.width * barra.fw - 7; y: 7; width: 14; height: 30; radius: 7; color: "#fff"
                                        Row { anchors.centerIn: parent; spacing: 2
                                            Rectangle { width: 1.5; height: 12; color: Qt.rgba(0, 0, 0, .25) }
                                            Rectangle { width: 1.5; height: 12; color: Qt.rgba(0, 0, 0, .25) } }
                                    }
                                    MouseArea {
                                        anchors.fill: parent; cursorShape: Qt.SizeHorCursor
                                        function mover(mx) {
                                            const fw = Math.max(0, Math.min(1, mx / barra.width))
                                            const a = Math.round((1 - fw) * barra.total / 1e9) * 1e9
                                            jan.athenaBytes = Math.max(jan.minAthena, Math.min(barra.total - jan.minWindows, a))
                                        }
                                        onPressed: (m) => mover(m.x)
                                        onPositionChanged: (m) => { if (pressed) mover(m.x) }
                                    }
                                    Keys.onLeftPressed: jan.athenaBytes = Math.min(barra.total - jan.minWindows, jan.athenaBytes + 10e9)
                                    Keys.onRightPressed: jan.athenaBytes = Math.max(jan.minAthena, jan.athenaBytes - 10e9)
                                }
                                Item { width: parent.width; height: 14
                                    Texto { tamanho: 11.5; cor: Tema.tx3
                                        text: "Arraste para dividir · o Windows precisa de pelo menos " + jan.gb(jan.minWindows) + (jan.d && jan.d.usado > 0 ? " (tem " + jan.gb(jan.d.usado) + " usados)" : "") }
                                    Texto { anchors.right: parent.right; tamanho: 11.5; cor: Tema.tx3; text: "Athena: mínimo 60 GB" } }
                            }
                        }
                        MouseArea { anchors.fill: parent; z: -1; enabled: jan.cabeAoLado; onClicked: jan.modo = "aolado" }
                    }
                    Rectangle {
                        readonly property bool lig: jan.modo === "inteiro"
                        width: parent.width; height: colTodo.implicitHeight + 28; radius: 13; color: Tema.card
                        border { width: lig ? 2 : 1; color: lig ? "#FF3B30" : Tema.contorno }
                        Radio { x: 16; y: 15; ligado: parent.lig; cor: "#FF3B30" }
                        Column {
                            id: colTodo
                            x: 46; y: 14; width: parent.width - 46 - 16; spacing: 3
                            Texto { text: "Usar o disco inteiro"; tamanho: 13.5; peso: 600; cor: Tema.tx }
                            Texto { width: parent.width; wrapMode: Text.WordWrap; tamanho: 12; cor: Tema.tx2; alturaLinha: 16
                                    text: jan.d ? (jan.d.windows ? "Apaga o Windows e tudo o que está no " + jan.d.modelo + ". Só a Athena fica, com o disco todo para ela."
                                                                 : "Apaga tudo o que está no " + jan.d.modelo + ". Só a Athena fica, com o disco todo para ela.") : "" }
                        }
                        MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: jan.modo = "inteiro" }
                    }
                }
                Item { width: 1; height: 14 }
                Aviso { visible: jan.modo === "inteiro"; cor: "#FF3B30"; simbolo: "lixo"; titulo: "Tudo neste disco vai sumir"
                        texto: jan.d ? (jan.d.windows ? "O Windows, os programas e " : "") + (jan.d.usado > 0 ? "os " + jan.gb(jan.d.usado) + " de arquivos" : "todos os arquivos")
                                       + ". Se tiver algo importante, copie para outro lugar antes de continuar." : "" }
                Aviso { visible: jan.modo === "aolado"; cor: "#3478F6"; titulo: "Antes de dividir, o Windows precisa estar desligado direito"
                        texto: "Desligue o Windows pelo menu Iniciar (não só fechar a tampa). A Athena confere isso sozinha antes de mexer no disco." }
            }

            // 4 · Senha do disco
            Column {
                id: senha
                visible: jan.tela === "senha"
                width: parent.width
                Grande { titulo: "Crie a senha do disco"
                         texto: "O disco da Athena fica trancado. Toda vez que o PC ligar, essa senha destranca tudo — sem ela, ninguém lê nada, nem tirando o SSD do computador." }
                Row {
                    width: parent.width; spacing: 14
                    CampoRotulo { id: senhaDisco; width: (parent.width - 14) / 2; rotulo: "Senha do disco"; segredo: true; onConfirmado: senhaDisco2.focar() }
                    CampoRotulo { id: senhaDisco2; width: (parent.width - 14) / 2; rotulo: "Repita a senha"; segredo: true; mostrar: senhaDisco.mostrar }
                }
                Item { width: 1; height: 12 }
                Forca { nivel: Instalador.forca(senhaDisco.texto) }
                Item { width: 1; height: 6 }
                Texto { width: parent.width; wrapMode: Text.WordWrap; tamanho: 12; cor: senhaDisco2.texto && senhaDisco2.texto !== senhaDisco.texto ? "#FF3B30" : Tema.tx3; alturaLinha: 16
                        text: senhaDisco2.texto && senhaDisco2.texto !== senhaDisco.texto ? "As duas senhas não são iguais."
                            : senhaDisco.texto && Instalador.forca(senhaDisco.texto) < 2 ? "Essa senha é fraca. Use pelo menos 10 letras, misturando maiúsculas, números ou várias palavras."
                            : "Dica: uma frase com 4 palavras ou mais é forte e fácil de lembrar — por exemplo, três coisas que você vê da janela e um número." }
                Item { width: 1; height: 18 }
                Cartao {
                    LinhaInst { titulo: "Criar um código de recuperação"; simbolo: "inst-doc"; cor: "#8E8E93"; ultima: true
                                sub: "Se você esquecer a senha, o código destranca o disco. Na próxima tela você imprime ou guarda no pendrive."
                        Chave { ligada: jan.comCodigo; onAlternada: (l) => jan.comCodigo = l } }
                }
                Item { width: 1; height: 12 }
                Aviso { cor: "#FF9500"; simbolo: "inst-cadeado"; titulo: jan.comCodigo ? "Sem a senha e sem o código, não tem volta" : "Sem a senha, não tem volta"
                        texto: "Nem a Athena consegue abrir. É assim que o disco fica seguro de verdade." }
            }

            // 5 · Código de recuperação
            Column {
                id: cod
                visible: jan.tela === "codigo"
                width: parent.width
                Grande { titulo: "Guarde o código de recuperação"
                         texto: "Ele destranca o disco se a senha for esquecida. Guarde longe do computador — impresso numa gaveta ou num pendrive que fique em outro lugar." }
                Rectangle {
                    width: parent.width; height: colCod.implicitHeight + 44; radius: 14; color: Tema.card; border { width: 1; color: Tema.contorno }
                    Column {
                        id: colCod
                        anchors.horizontalCenter: parent.horizontalCenter; y: 22; spacing: 14
                        Grid {
                            anchors.horizontalCenter: parent.horizontalCenter
                            columns: 4; columnSpacing: 28; rowSpacing: 14
                            Repeater {
                                model: jan.codigo.split("-")
                                delegate: Text { required property string modelData; text: modelData
                                                 font { family: "JetBrains Mono"; pixelSize: 19; weight: 600; letterSpacing: 2 } color: Tema.tx }
                            }
                        }
                        Texto { anchors.horizontalCenter: parent.horizontalCenter; tamanho: 11.5; cor: Tema.tx3
                                text: "Athena OS · " + (jan.d ? jan.d.modelo : "") + " · criado em " + new Date().toLocaleDateString(Qt.locale("pt_BR"), "dd/MM/yyyy") + " · digite com os tracinhos" }
                    }
                }
                Item { width: 1; height: 14 }
                Row {
                    spacing: 8
                    BotaoInst { texto: "Imprimir…"; onClicado: Instalador.imprimirCodigo(jan.codigo, jan.d ? jan.d.modelo : "") }
                    BotaoInst {
                        id: btSalvar
                        texto: "Salvar num pendrive…"
                        onClicado: {
                            const l = Instalador.pendrives()
                            if (l.length === 0) { recado.mostrar("Conecte um pendrive (que não seja o da Athena) e tente de novo"); return }
                            Tema.pedirMenu(btSalvar, l.map(p => p.nome), -1, (i) => {
                                recado.mostrar(Instalador.salvarCodigo(l[i].caminho, jan.codigo, jan.d ? jan.d.modelo : "")
                                               ? "Código salvo em " + l[i].nome : "Não consegui salvar em " + l[i].nome)
                            })
                        }
                    }
                    BotaoInst { texto: "Copiar"; onClicado: { Instalador.copiar(jan.codigo); recado.mostrar("Código copiado") } }
                }
                Item { width: 1; height: 18 }
                Item {
                  width: guardRow.implicitWidth; height: guardRow.implicitHeight
                  MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: jan.guardou = !jan.guardou }
                  Row {
                    id: guardRow
                    spacing: 10
                    Item { width: 18; height: 18
                        Rectangle { visible: jan.guardou; anchors.fill: parent; radius: 5; color: Tema.destaque
                            Simbolo { anchors.centerIn: parent; nome: "inst-ok"; tamanho: 12; cor: "#fff" } }
                        Rectangle { visible: !jan.guardou; anchors.centerIn: parent; width: 16; height: 16; radius: 5; color: "transparent"; border { width: 1.5; color: Tema.tx3 } } }
                    Column { spacing: 2
                        Text { text: "Guardei o código num lugar seguro"; font { family: Tema.fonte; pixelSize: 13; weight: 500 } color: Tema.tx }
                        Text { text: "Ele não fica salvo no computador nem em lugar nenhum da internet."; font { family: Tema.fonte; pixelSize: 12 } color: Tema.tx2 } }
                  }
                }
            }

            // 6 · Sua conta
            Column {
                id: conta
                visible: jan.tela === "conta"
                width: parent.width
                Grande { titulo: "Sua conta"; texto: "É com ela que você entra na Athena, desbloqueia a tela e instala apps." }
                Row {
                    width: parent.width; spacing: 28
                    Column {
                        spacing: 10
                        Item {
                            width: 92; height: 92
                            Rectangle {
                                anchors.fill: parent; radius: 46; clip: true; visible: !jan.foto.toString()
                                gradient: Gradient { GradientStop { position: 0; color: "#B8BCC6" } GradientStop { position: 1; color: "#8E929C" } }
                                Simbolo { anchors.horizontalCenter: parent.horizontalCenter; anchors.bottom: parent.bottom; nome: "inst-avatar"; tamanho: 74; cor: "#fff" }
                            }
                            Image {
                                id: imgFoto
                                anchors.fill: parent; visible: !!jan.foto.toString(); source: jan.foto; fillMode: Image.PreserveAspectCrop
                                sourceSize: Qt.size(184, 184); cache: false
                                layer.enabled: true
                                layer.effect: MultiEffect { maskEnabled: true; maskSource: mascaraFoto; maskThresholdMin: 0.5; maskSpreadAtMin: 1.0 }
                            }
                            Item { id: mascaraFoto; anchors.fill: parent; visible: false; layer.enabled: true; layer.smooth: true
                                Rectangle { anchors.fill: parent; radius: 46; color: "black" } }
                            MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: escolherFoto.open() }
                        }
                        Texto {
                            anchors.horizontalCenter: parent.horizontalCenter
                            text: "Escolher foto…"; cor: Tema.destaque; tamanho: 12.5; peso: 500
                            MouseArea { anchors.fill: parent; anchors.margins: -4; cursorShape: Qt.PointingHandCursor; onClicked: escolherFoto.open() }
                        }
                    }
                    Column {
                        width: parent.width - 92 - 28; spacing: 12   // (a coluna da foto tem 92 de largura)
                        Row { width: parent.width; spacing: 14
                            CampoRotulo { id: campoNome; width: (parent.width - 14) / 2; rotulo: "Nome"; dica: "Seu nome"
                                          onTextoChanged: if (!campoUsuario.editado) campoUsuario.texto = jan.usuarioDe(texto) }
                            CampoRotulo { id: campoUsuario; width: (parent.width - 14) / 2; rotulo: "Nome de usuário"; dica: "sem espaços"
                                          property bool editado: false
                                          onFocoChanged: if (foco) editado = true } }
                        Row { width: parent.width; spacing: 14; visible: !jan.mesmaSenha
                            CampoRotulo { id: senhaConta; width: (parent.width - 14) / 2; rotulo: "Senha da conta"; segredo: true; onConfirmado: senhaConta2.focar() }
                            CampoRotulo { id: senhaConta2; width: (parent.width - 14) / 2; rotulo: "Repita a senha"; segredo: true; mostrar: senhaConta.mostrar } }
                        Forca { visible: !jan.mesmaSenha; nivel: Instalador.forca(senhaConta.texto) }
                        Texto { visible: !!erroConta; width: parent.width; wrapMode: Text.WordWrap; tamanho: 12; cor: "#FF3B30"; text: erroConta
                                readonly property string erroConta: campoUsuario.texto && !/^[a-z_][a-z0-9_-]{0,31}$/.test(campoUsuario.texto) ? "O nome de usuário só pode ter letras minúsculas, números, - e _ (sem espaço nem acento)."
                                    : !jan.mesmaSenha && senhaConta2.texto && senhaConta2.texto !== senhaConta.texto ? "As duas senhas não são iguais." : "" }
                    }
                }
                Item { width: 1; height: 18 }
                Cartao {
                    LinhaInst { titulo: "Usar a mesma senha do disco"; sub: "Uma senha só para destrancar o disco e entrar. Mais prático; separadas é mais seguro."
                        Chave { ligada: jan.mesmaSenha; onAlternada: (l) => jan.mesmaSenha = l } }
                    LinhaInst { titulo: "Entrar direto depois de destrancar o disco"; sub: "Depois da senha do disco, a área de trabalho abre sem pedir a da conta"
                        Chave { ligada: jan.entrarDireto; onAlternada: (l) => jan.entrarDireto = l } }
                    LinhaInst { titulo: "Nome do computador"; valor: "athena-" + (campoUsuario.texto || "pc"); ultima: true }
                }
            }

            // 7 · Resumo
            Column {
                id: resumo
                visible: jan.tela === "resumo"
                width: parent.width
                Grande { titulo: "Tudo pronto para instalar"
                         texto: jan.modo === "aolado" ? "Confira. Ao tocar em Instalar, a Athena divide o disco e começa — a partir daí não dá para voltar atrás."
                                                      : "Confira. Ao tocar em Instalar, a Athena apaga o disco e começa — a partir daí não dá para voltar atrás." }
                Cartao {
                    LinhaInst { titulo: "Disco"; simbolo: "disco"; cor: "#0A84FF"; valor: jan.modo === "aolado" ? "Ao lado do Windows" : "Disco inteiro"
                                sub: jan.d ? jan.d.modelo + " · " + jan.gb(jan.d.bytes) + " · " + jan.tipoDisco(jan.d) : "" }
                    LinhaInst { titulo: "Espaço"; simbolo: "inst-lista"; cor: "#8E8E93"
                                sub: !jan.d ? "" : jan.modo === "aolado"
                                     ? "O Windows fica com " + jan.gb(jan.d.bytesWindows - jan.athenaBytes) + (jan.d.usado > 0 ? " (tem " + jan.gb(jan.d.usado) + " usados)" : "") + " · a Athena com " + jan.gb(jan.athenaBytes)
                                     : "A Athena fica com o disco todo (" + jan.gb(jan.d.bytes) + ")" }
                    LinhaInst { titulo: "Disco trancado"; simbolo: "inst-cadeado"; cor: "#5E5CE6"; valor: "LUKS2 · AES-256"
                                sub: jan.comCodigo ? "Senha do disco + código de recuperação guardado" : "Senha do disco (sem código de recuperação)" }
                    LinhaInst { titulo: "Conta"; simbolo: "inst-pessoa"; cor: "#0A84FF"
                                sub: campoNome.texto + " · " + campoUsuario.texto + (jan.entrarDireto ? " · entra direto depois de destrancar" : " · pede a senha da conta ao entrar") }
                    LinhaInst { titulo: "Ao ligar o PC"; simbolo: "inst-setas"; cor: "#34C759"
                                sub: jan.modo === "aolado" ? "Menu para escolher Athena ou Windows (Athena em 5 segundos)" : "A Athena liga direto" }
                    LinhaInst { titulo: "Idioma e teclado"; simbolo: "globo"; cor: "#30B0C7"; ultima: true
                                sub: "Português (Brasil) · " + (jan.teclado === 0 ? "ABNT2" : "Inglês (EUA) internacional") + " · " + jan.fusos[jan.fuso][0] }
                }
                Item { width: 1; height: 14 }
                Aviso { cor: "#FF9500"; titulo: "Ligue o PC na tomada (se for notebook)"
                        texto: jan.modo === "aolado" ? "Se a energia cair durante a divisão do disco, o Windows pode ficar sem ligar." : "Se a energia cair no meio, é só instalar de novo." }
            }

            // 8 · Instalando
            Column {
                id: instalando
                visible: jan.tela === "instalando"
                width: parent.width
                Column {
                    width: parent.width; topPadding: 40; spacing: 8
                    Rectangle { anchors.horizontalCenter: parent.horizontalCenter; width: 84; height: 84; radius: 24
                        gradient: Gradient { GradientStop { position: 0; color: Instalador.erro ? "#FF453A" : "#2B2F3A" } GradientStop { position: 1; color: Instalador.erro ? "#D70015" : "#11131A" } }
                        Simbolo { anchors.centerIn: parent; nome: Instalador.erro ? "alerta" : "inst-esfera"; tamanho: 50; cor: "#fff" } }
                    Text { anchors.horizontalCenter: parent.horizontalCenter; topPadding: 10; text: Instalador.erro ? "A instalação parou" : "Instalando a Athena OS…"
                           font { family: Tema.fonte; pixelSize: 22; weight: 700 } color: Tema.tx }
                    Text { anchors.horizontalCenter: parent.horizontalCenter; text: Instalador.erro ? "Nada mais foi mexido depois do passo que deu errado." : "Pode continuar usando a Athena ao vivo enquanto isso."
                           font { family: Tema.fonte; pixelSize: 13 } color: Tema.tx2 }
                }
                Column {
                    anchors.horizontalCenter: parent.horizontalCenter; width: 560; topPadding: 30; spacing: 10
                    Row { spacing: 8
                        Text { text: Instalador.pct + "%"; font { family: Tema.fonte; pixelSize: 28; weight: 700 } color: Tema.tx }
                        Text { anchors.baseline: parent.children[0].baseline; font { family: Tema.fonte; pixelSize: 13 } color: Tema.tx2
                               text: {
                                   const nomes = ["Dividindo o disco", "Trancando com a senha", "Copiando a Athena", "Criando a sua conta", "Preparando a partida"]
                                   const n = nomes[Math.max(0, Math.min(4, Instalador.passo - 1))]
                                   const passou = (relogio.agora - Instalador.inicio) / 60000
                                   const falta = Instalador.pct > 5 ? Math.max(1, Math.round(passou * (100 - Instalador.pct) / Instalador.pct)) : 0
                                   return n + (falta > 0 ? " · faltam uns " + falta + (falta === 1 ? " minuto" : " minutos") : "")
                               } } }
                    Rectangle { width: parent.width; height: 8; radius: 4; color: Tema.seg
                        Rectangle { width: parent.width * Instalador.pct / 100; height: 8; radius: 4; color: Instalador.erro ? "#FF3B30" : Tema.destaque
                            Behavior on width { NumberAnimation { duration: 300 } } } }
                }
                Column {
                    anchors.horizontalCenter: parent.horizontalCenter; width: 560; topPadding: 24; spacing: 11
                    Repeater {
                        model: ["Dividir o disco", "Trancar com a senha", "Copiar a Athena", "Criar a sua conta", "Preparar a partida"]
                        delegate: PassoLinha { required property string modelData; required property int index; nome: modelData
                            estado: Instalador.passo > index + 1 || Instalador.terminou ? "feito" : Instalador.passo === index + 1 ? "agora" : "" }
                    }
                }
                Item { width: 1; height: 16; visible: !!Instalador.erro }
                Aviso { visible: !!Instalador.erro; cor: "#FF3B30"; simbolo: "alerta"; titulo: "O que aconteceu"; texto: Instalador.erro }
                Timer { id: relogio; property real agora: Date.now(); interval: 5000; repeat: true; running: jan.tela === "instalando"; onTriggered: agora = Date.now() }
            }

            // 9 · Pronto
            Column {
                id: pronto
                visible: jan.tela === "pronto"
                width: parent.width
                Column {
                    width: parent.width; topPadding: 40; spacing: 8
                    Rectangle { anchors.horizontalCenter: parent.horizontalCenter; width: 84; height: 84; radius: 24; color: "#34C759"
                        Simbolo { anchors.centerIn: parent; nome: "inst-ok"; tamanho: 46; cor: "#fff" } }
                    Text { anchors.horizontalCenter: parent.horizontalCenter; topPadding: 10; text: "A Athena está instalada"
                           font { family: Tema.fonte; pixelSize: 24; weight: 700 } color: Tema.tx }
                    Texto { anchors.horizontalCenter: parent.horizontalCenter; tamanho: 13.5; cor: Tema.tx2
                            text: "Reinicie para começar. Quando a tela apagar, tire o pendrive." }
                }
                Column {
                    anchors.horizontalCenter: parent.horizontalCenter; width: 480; topPadding: 30; spacing: 14
                    Repeater {
                        model: jan.modo === "aolado"
                               ? [["Ao ligar, escolha Athena OS no menu", "O Windows continua lá, na segunda opção"], ["Digite a senha do disco", "A área de trabalho abre em seguida"],
                                  ["Guarde o pendrive", "Ele serve para apagar o disco com segurança e para socorro"]]
                               : [["Ao ligar, a Athena abre sozinha", "Não precisa escolher nada"], ["Digite a senha do disco", "A área de trabalho abre em seguida"],
                                  ["Guarde o pendrive", "Ele serve para apagar o disco com segurança e para socorro"]]
                        delegate: Row {
                            required property var modelData
                            required property int index
                            spacing: 12
                            Rectangle { width: 22; height: 22; radius: 11; color: Tema.seg
                                Text { anchors.centerIn: parent; text: index + 1; font { family: Tema.fonte; pixelSize: 12; weight: 600 } color: Tema.tx } }
                            Column { spacing: 2
                                Text { text: modelData[0]; font { family: Tema.fonte; pixelSize: 13; weight: 600 } color: Tema.tx }
                                Text { text: modelData[1]; font { family: Tema.fonte; pixelSize: 12 } color: Tema.tx2 } }
                        }
                    }
                }
            }
        }
    }

    // ── rodapé ──
    Rectangle {
        id: rodape
        anchors { left: parent.left; right: parent.right; bottom: parent.bottom }
        height: 64
        color: Tema.conteudo
        bottomRightRadius: jan.raio
        Rectangle { anchors { left: parent.left; right: parent.right; top: parent.top } height: 1; color: Tema.linha6 }
        Row {
            x: 28; anchors.verticalCenter: parent.verticalCenter; spacing: 8
            Texto { visible: jan.tela === "boas"; anchors.verticalCenter: parent.verticalCenter; text: "Nada é gravado no computador até a última tela."; tamanho: 12; cor: Tema.tx3 }
            Text { visible: jan.tela === "instalando" && !Instalador.erro; anchors.verticalCenter: parent.verticalCenter; text: "Não desligue o computador nem tire o pendrive."
                   font { family: Tema.fonte; pixelSize: 12; weight: 500 } color: Tema.tx2 }
            BotaoInst { visible: ["disco", "como", "senha", "codigo", "conta", "resumo"].indexOf(jan.tela) >= 0; texto: "Voltar"; onClicado: jan.voltar() }
            BotaoInst { visible: jan.tela === "pronto"; texto: "Continuar experimentando"; onClicado: Instalador.sair() }
        }
        Row {
            anchors { right: parent.right; rightMargin: 28; verticalCenter: parent.verticalCenter }
            spacing: 8
            BotaoInst { visible: jan.tela === "instalando" && !!Instalador.erro; texto: "Voltar ao resumo"; onClicado: jan.tela = "resumo" }
            BotaoInst {
                visible: jan.tela !== "instalando"
                tipo: "pri"; larguraMinima: jan.tela === "pronto" ? 130 : 110
                texto: jan.tela === "resumo" ? "Instalar" : jan.tela === "pronto" ? "Reiniciar agora" : "Continuar"
                ativo: jan.podeSeguir
                onClicado: jan.seguir()
            }
        }
    }

    FileDialog {
        id: escolherFoto
        title: "Escolha uma foto para a sua conta"
        nameFilters: ["Imagens (*.jpg *.jpeg *.png *.webp)"]
        onAccepted: {
            const u = Instalador.prepararFoto(selectedFile)
            if (u.toString()) jan.foto = u; else recado.mostrar("Essa imagem não abre")
        }
    }

    Recado { id: recado; anchors.horizontalCenter: parent.horizontalCenter; anchors.bottom: parent.bottom; anchors.bottomMargin: 80; z: 50 }

    // ── navegação ──
    readonly property bool podeSeguir: {
        switch (tela) {
        case "boas": return true
        case "disco": return !!d && !d.pendrive && Instalador.uefi
        case "como": return modo === "inteiro" || cabeAoLado
        case "senha": return senhaDisco.texto.length >= 8 && senhaDisco.texto === senhaDisco2.texto && Instalador.forca(senhaDisco.texto) >= 2
        case "codigo": return guardou
        case "conta": return campoNome.texto.trim().length > 0 && /^[a-z_][a-z0-9_-]{0,31}$/.test(campoUsuario.texto)
                             && (mesmaSenha || (senhaConta.texto.length >= 6 && senhaConta.texto === senhaConta2.texto))
        case "resumo": return !!d
        case "pronto": return true
        }
        return false
    }
    function seguir() {
        switch (tela) {
        case "boas": if (inicio === "experimentar") Instalador.sair(); else tela = "disco"; break
        case "disco": modo = cabeAoLado ? "aolado" : "inteiro"; tela = "como"; break
        case "como": tela = "senha"; break
        case "senha": if (comCodigo) { if (!codigo) codigo = Instalador.gerarCodigo(); guardou = false; tela = "codigo" } else tela = "conta"; break
        case "codigo": tela = "conta"; break
        case "conta": tela = "resumo"; break
        case "resumo":
            tela = "instalando"
            Instalador.instalar({
                disco: d.caminho, modelo: d.modelo, modo: modo, athenaBytes: modo === "aolado" ? athenaBytes : 0,
                nome: campoNome.texto.trim(), usuario: campoUsuario.texto, computador: "athena-" + campoUsuario.texto,
                entrarDireto: entrarDireto, teclado: teclado === 0 ? "br" : "us-intl", fuso: fusos[fuso][1],
                senhaDisco: senhaDisco.texto, senhaConta: mesmaSenha ? senhaDisco.texto : senhaConta.texto, codigo: comCodigo ? codigo : ""
            })
            break
        case "pronto": Instalador.reiniciar(); break
        }
    }
    function voltar() {
        const antes = { disco: "boas", como: "disco", senha: "como", codigo: "senha", conta: comCodigo ? "codigo" : "senha", resumo: "conta" }
        if (antes[tela]) tela = antes[tela]
    }
}
