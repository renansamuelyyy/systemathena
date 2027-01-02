import QtQuick
import org.athena.vidro
import QtQuick.Effects
import QtQuick.Window
import org.kde.kscreenlocker 1.0 as ScreenLocker
import org.athena.bloqueio

// Tela de bloqueio da Athena — desenho "Avisos com ícone do app + foto padrão" (1920 × 1080): data e hora em luz
// somada ao papel, pilha de avisos com o ícone do app, pessoa embaixo (foto padrão anônima), estado no canto de cima. O papel de parede é o da própria tela de bloqueio (o "wallpaper" do kscreenlocker:
// foto ou o papel animado), que fica atrás deste item.
Item {
    id: root

    // propriedades e sinais que o kscreenlocker procura
    property bool viewVisible: false
    property bool suspendToRamSupported: false
    property bool suspendToDiskSupported: false
    signal suspendToDisk()
    signal suspendToRam()
    property string notification: ""

    implicitWidth: 1920
    implicitHeight: 1080

    readonly property Item papel: typeof wallpaper !== "undefined" ? wallpaper : null
    readonly property string nome: typeof kscreenlocker_userName !== "undefined" ? kscreenlocker_userName : ""
    // foto da pessoa, nesta ordem:
    //  1. a escolhida por ela (a foto da conta do sistema: ~/.face.icon / AccountsService, que o KDE passa aqui);
    //  2. a foto da conta online em que ela entrou (guardada pela Athena em ~/.local/share/athena/foto-conta.png);
    //  3. sem nenhuma das duas (uso local, sem conta): a foto padrão anônima.
    readonly property string fotoEscolhida: typeof kscreenlocker_userImage !== "undefined" && kscreenlocker_userImage
                                            && Sessao.existe(String(kscreenlocker_userImage).replace(/^file:\/\//, ""))
                                            ? String(kscreenlocker_userImage) : ""
    // Athena ao vivo (pendrive): a conta não tem senha, Enter já entra
    // ao vivo sem senha (no "Guardar no pendrive" a conta ao vivo pode ganhar senha: aí é como no PC instalado)
    readonly property bool aoVivo: Sessao.existe("/etc/athena/ao-vivo") && !Sessao.existe("/etc/athena/ao-vivo-com-senha")
    readonly property string fotoConta: Sessao.existe(Sessao.pastaDados + "/foto-conta.png") ? Sessao.pastaDados + "/foto-conta.png" : ""
    readonly property string foto: fotoEscolhida || fotoConta

    // ── interface: some depois de um tempo parada; volta com tecla, clique ou mouse
    property bool digitando: false
    property bool saindo: false
    property string erro: ""

    // ── a hora se lê com qualquer papel: se o meio é claro demais (a lâmpada do Poste) e um dos lados é escuro, a coluna
    // da hora e da pessoa vai para esse lado; onde ela ficar, o véu escurece só o que falta para o branco aparecer
    property real desvio: 0
    property real veuAlto: .10
    property real veuBaixo: .16
    property bool medida: !papel
    property var medidaAntes: null
    readonly property double nasceu: Date.now()
    Timer { id: outraVez; interval: 90; onTriggered: root.medirPapel() }
    function medirPapel() {
        if (!papel || width < 10) return
        const w = 440 / width, topo = 108 / height, alto = 220 / height, baixo = 1 - 190 / height, l = [], wb = 300 / width
        for (const c of [.5, .26, .74]) l.push(Qt.rect(c - w / 2, topo, w, alto), Qt.rect(c - wb / 2, baixo, wb, 150 / height))
        Sessao.medirFundo(papel, l)
    }
    // quanto de preto falta para o texto branco ter contraste de 3 (hora, grande) ou 4,5 (nome e dica)
    function veu(luz, alvo) { return luz <= alvo ? 0 : 1 - Math.pow(alvo / luz, 1 / 2.2) }
    Connections {
        target: Sessao
        function onFundoMedido(l) {
            if (l.length < 6) return
            // o papel ainda está carregando (tudo preto) ou clareando: medir de novo até parar de mudar. Medido cedo demais, ele parecia
            // escuro e a hora ficava em cima da lâmpada
            const parou = root.medidaAntes && l.every((x, i) => Math.abs(x - root.medidaAntes[i]) < .02), preto = l.every((x) => x < .003)
            root.medidaAntes = l
            if ((!parou || preto) && Date.now() - root.nasceu < 5000) { outraVez.restart(); return }
            let c = 0; const alvo = .22
            if (l[0] > alvo && root.width > root.height * 1.4) { const m = l[2] <= l[4] ? 1 : 2; if (l[m * 2] < l[0] * .6) c = m }
            root.desvio = [0, -.24, .24][c]
            root.veuAlto = Math.max(.10, root.veu(l[c * 2], alvo)); root.veuBaixo = Math.max(.16, root.veu(l[c * 2 + 1], .14))
            root.medida = true
        }
    }
    onWidthChanged: Qt.callLater(medirPapel)
    onHeightChanged: Qt.callLater(medirPapel)
    Timer { interval: 60; running: true; onTriggered: root.medirPapel() }
    Timer { interval: 1500; running: true; onTriggered: root.medida = true }        // sem resposta: fica no meio, como no desenho

    // véu do desenho: preto 10% no alto (some até 32%) e 16% embaixo (a partir de 72%); mais forte se o papel for claro
    Rectangle {
        anchors.fill: parent
        gradient: Gradient {
            GradientStop { position: 0; color: Qt.rgba(0, 0, 0, root.veuAlto) }
            GradientStop { position: root.veuAlto > .11 ? .26 : 0; color: Qt.rgba(0, 0, 0, root.veuAlto) }
            GradientStop { position: root.veuAlto > .11 ? .5 : .32; color: Qt.rgba(0, 0, 0, 0) }
            GradientStop { position: .72; color: Qt.rgba(0, 0, 0, 0) }
            GradientStop { position: root.veuBaixo > .17 ? .86 : 1; color: Qt.rgba(0, 0, 0, root.veuBaixo) }
            GradientStop { position: 1; color: Qt.rgba(0, 0, 0, root.veuBaixo) }
        }
    }

    Item {
        id: ui
        anchors.fill: parent
        opacity: root.saindo ? 0 : 1
        Behavior on opacity { NumberAnimation { duration: 200; easing.type: Easing.OutCubic } }

        Item {
        id: coluna
        x: Math.round(root.desvio * parent.width); width: parent.width; height: parent.height
        opacity: root.medida ? 1 : 0
        Behavior on opacity { NumberAnimation { duration: 140 } }
        // ── data e hora: luz somada ao papel (desenho: rgba(255,255,255,.66) com mix-blend-mode: plus-lighter)
        FontMetrics { id: mHora; font: hora.font }
        Somado {
            id: dataLuz
            visible: !!root.papel
            y: 108; width: parent.width; height: 44
            intensidade: .86
            Text {
                renderType: Text.CurveRendering
                id: data
                width: parent.width
                horizontalAlignment: Text.AlignHCenter
                text: relogio.data
                color: "white"
                font { family: "Albert Sans"; pixelSize: 32; weight: 600; letterSpacing: -.2 }
            }
        }
        Somado {
            id: horaLuz
            visible: !!root.papel
            // desenho: topo 136 px, line-height 1,05 (a linha tem 186,9 px e o texto fica centrado nela)
            y: 136; width: parent.width; height: Math.ceil(178 * 1.05) + 4
            intensidade: .8
            Text {
                renderType: Text.CurveRendering
                id: hora
                y: (178 * 1.05 - (mHora.ascent + mHora.descent)) / 2
                width: parent.width
                horizontalAlignment: Text.AlignHCenter
                text: relogio.hora
                color: "white"
                font { family: "Albert Sans"; pixelSize: 178; weight: 700; letterSpacing: -4; features: { "tnum": 1 } }
            }
        }
        // sem papel (não deveria acontecer): texto claro comum
        Text {
            renderType: Text.CurveRendering
            visible: !root.papel
            y: 142; width: parent.width; horizontalAlignment: Text.AlignHCenter
            text: relogio.hora; color: Qt.rgba(1, 1, 1, .9)
            font { family: "Albert Sans"; pixelSize: 178; weight: 700; letterSpacing: -4 }
        }

        // ── aviso que chegou com a tela bloqueada
        // (carregada sem segurar o primeiro quadro: o ícone do app vem do Kirigami, que é pesado de abrir)
        Loader {
            id: aviso
            anchors.horizontalCenter: parent.horizontalCenter
            y: 372
            asynchronous: true
            // pelo nome do arquivo: assim nem o tipo é lido antes do primeiro quadro
            Component.onCompleted: setSource("Avisos.qml", { "fundo": root.papel })
        }

        }

        // ── canto de cima: teclado, bateria e Wi-Fi
        Row {
            id: estado
            anchors { right: parent.right; rightMargin: 18; top: parent.top; topMargin: 12 }
            spacing: 18
            layer.enabled: true
            layer.effect: MultiEffect { shadowEnabled: true; shadowColor: Qt.rgba(0, 0, 0, .12); shadowVerticalOffset: 1; shadowBlur: .25; blurMax: 4 }
            Loader { asynchronous: true; source: "StatusTeclado.qml"; anchors.verticalCenter: parent.verticalCenter }
            Loader { asynchronous: true; source: "StatusBateria.qml"; anchors.verticalCenter: parent.verticalCenter }
            Loader { asynchronous: true; source: "StatusWifi.qml"; anchors.verticalCenter: parent.verticalCenter }
        }

        // ── pessoa: foto, nome e o pedido de senha
        Item {
            id: pessoa
            x: coluna.x; opacity: coluna.opacity
            width: parent.width
            y: parent.height - 184
            height: 140

            Item {
                id: fotoCaixa
                width: 62; height: 62
                anchors.horizontalCenter: parent.horizontalCenter
                // box-shadow 0 2px 10px rgba(0,0,0,.18)
                Rectangle { id: sombraFoto; anchors.fill: parent; radius: 31; color: "black"; visible: false }
                MultiEffect {
                    source: sombraFoto; anchors.fill: parent
                    autoPaddingEnabled: true; blurEnabled: true; blur: 1; blurMax: 10; opacity: .18
                    anchors.topMargin: 2; anchors.bottomMargin: -2
                }
                // sem foto escolhida: a foto padrão anônima (fundo cinza-claro e silhueta cinza, recortadas no círculo)
                Item {
                    id: anonima
                    anchors.fill: parent
                    visible: !fotoImagem.visible
                    layer.enabled: true
                    layer.effect: MultiEffect { maskEnabled: true; maskSource: mascaraFoto; maskThresholdMin: .5; maskSpreadAtMin: 1 }
                    Rectangle { anchors.fill: parent; color: "#F2F2F2" }
                    Rectangle { x: 20; y: 11; width: 22; height: 22; radius: 11; color: "#9E9E9E" }
                    Rectangle { x: 5; y: 37; width: 52; height: 52; radius: 26; color: "#9E9E9E" }
                }
                Image {
                    id: fotoImagem
                    anchors.fill: parent
                    source: root.foto ? (root.foto.indexOf("/") === 0 ? "file://" + root.foto : root.foto) : ""
                    sourceSize: Qt.size(124, 124)
                    fillMode: Image.PreserveAspectCrop
                    visible: status === Image.Ready
                    layer.enabled: true
                    layer.effect: MultiEffect { maskEnabled: true; maskSource: mascaraFoto; maskThresholdMin: .5; maskSpreadAtMin: 1 }
                }
                Rectangle { id: mascaraFoto; anchors.fill: parent; radius: 31; visible: false; layer.enabled: true }
                Rectangle { anchors.fill: parent; radius: 31; color: "transparent"; border { width: .5; color: Qt.rgba(1, 1, 1, .35) } }
            }
            Text {
                renderType: Text.CurveRendering
                id: nomeTexto
                y: 62 + 13
                width: parent.width
                horizontalAlignment: Text.AlignHCenter
                text: root.nome
                color: Qt.rgba(1, 1, 1, .95)
                font { family: "Inter"; pixelSize: 15; weight: 600 }
                layer.enabled: true
                // text-shadow 0 1px 3px rgba(0,0,0,.18)
                layer.effect: MultiEffect { shadowEnabled: true; shadowColor: Qt.rgba(0, 0, 0, .18); shadowVerticalOffset: 1; shadowBlur: .5; blurMax: 3 }
            }
            // "Digite a senha" (luz somada ao fundo, como no desenho)
            Somado {
                id: dica
                y: nomeTexto.y + 18.15 + 8 - 2
                width: parent.width; height: 24
                intensidade: .94
                opacity: root.digitando ? 0 : 1
                visible: opacity > 0
                Behavior on opacity { NumberAnimation { duration: 160; easing.type: Easing.OutCubic } }
                Text {
                    renderType: Text.CurveRendering
                    y: 2
                    width: parent.width
                    horizontalAlignment: Text.AlignHCenter
                    text: root.erro || (root.aoVivo ? "Aperte Enter para entrar" : "Digite a senha")
                    color: "white"
                    font { family: "Inter"; pixelSize: 14; weight: 600 }
                }
            }
            // campo de senha (vidro): aparece no lugar da dica quando a pessoa começa a digitar
            Fosco {
                id: campo
                fundo: root.papel
                visible: !!root.papel && opacity > 0
                opacity: root.digitando ? 1 : 0
                scale: root.digitando ? 1 : .96
                Behavior on opacity { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }
                Behavior on scale { NumberAnimation { duration: 220; easing.type: Easing.OutCubic } }
                anchors.horizontalCenter: parent.horizontalCenter
                y: nomeTexto.y + 18.15 + 10
                width: 200; height: 30
                raio: 15
                desfoque: 24; saturacao: 1.6
                // (com o recado de erro o campo escurece: branco sobre o pôr do sol do papel não se lia)
                tinta: senha.length === 0 && root.erro !== "" ? Qt.rgba(0, 0, 0, .42) : Qt.rgba(1, 1, 1, .22)
                contorno: Qt.rgba(1, 1, 1, .35)
                sombra: .10; sombraY: 4; sombraRaio: 14

                // senha errada: o aviso fica dentro do campo vazio
                Text {
                    renderType: Text.CurveRendering
                    x: 14
                    anchors.verticalCenter: parent.verticalCenter
                    visible: senha.length === 0 && root.erro !== ""
                    text: root.erro
                    color: "white"
                    font { family: "Inter"; pixelSize: 12; weight: 600 }
                }
                Row {
                    x: 14
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 5
                    Repeater {
                        model: Math.min(senha.length, 20)
                        Rectangle { width: 6; height: 6; radius: 3; color: Qt.rgba(1, 1, 1, .95) }
                    }
                }
                Rectangle {
                    id: seta
                    width: 22; height: 22; radius: 11
                    anchors { right: parent.right; rightMargin: 4; verticalCenter: parent.verticalCenter }
                    color: Qt.rgba(1, 1, 1, seta.apertada ? .38 : .28)
                    property bool apertada: false
                    Image {
                        anchors.centerIn: parent
                        source: "icones/seta.png"
                        width: 12; height: 12
                        visible: !trabalhando.visible
                    }
                    // girando enquanto o sistema confere a senha (anel claro com um ponto que gira)
                    Item {
                        id: trabalhando
                        visible: typeof authenticator !== "undefined" && (authenticator.busy || root.naFila !== "")
                        anchors.centerIn: parent
                        width: 11; height: 11
                        Rectangle { anchors.fill: parent; radius: width / 2; color: "transparent"; border { width: 1.5; color: Qt.rgba(1, 1, 1, .35) } }
                        Rectangle { width: 3; height: 3; radius: 1.5; color: "white"; x: (parent.width - width) / 2; y: 0 }
                        RotationAnimation on rotation { running: trabalhando.visible; from: 0; to: 360; duration: 800; loops: Animation.Infinite }
                    }
                    MouseArea {
                        anchors.fill: parent
                        onPressed: seta.apertada = true
                        onReleased: seta.apertada = false
                        onClicked: root.entrar()
                    }
                }
                // Caps Lock ligado: embaixo do campo
                Rectangle {
                    visible: root.caps
                    anchors { top: parent.bottom; topMargin: 8; horizontalCenter: parent.horizontalCenter }
                    width: tCaps.implicitWidth + 20; height: 22; radius: 11; color: Qt.rgba(0, 0, 0, .46)
                    Text { renderType: Text.CurveRendering; id: tCaps; anchors.centerIn: parent; text: "Caps Lock ligado"; color: "white"; font { family: "Inter"; pixelSize: 12; weight: 600 } }
                }
                // tremidinha de senha errada
                SequentialAnimation {
                    id: tremer
                    NumberAnimation { target: campo; property: "anchors.horizontalCenterOffset"; to: -10; duration: 60; easing.type: Easing.OutQuad }
                    NumberAnimation { target: campo; property: "anchors.horizontalCenterOffset"; to: 9; duration: 80; easing.type: Easing.InOutQuad }
                    NumberAnimation { target: campo; property: "anchors.horizontalCenterOffset"; to: -6; duration: 80; easing.type: Easing.InOutQuad }
                    NumberAnimation { target: campo; property: "anchors.horizontalCenterOffset"; to: 3; duration: 70; easing.type: Easing.InOutQuad }
                    NumberAnimation { target: campo; property: "anchors.horizontalCenterOffset"; to: 0; duration: 60; easing.type: Easing.OutQuad }
                }
            }
        }
    }

    // ── entrada da senha (o campo visível só desenha as bolinhas)
    TextInput { activeFocusOnTab: true
        id: senha
        width: 0; height: 0
        opacity: 0
        focus: true
        echoMode: TextInput.Password
        onTextChanged: { if (text.length > 0) { root.digitando = true; root.erro = "" } ociosa.restart() }
        Keys.onReturnPressed: root.entrar()
        Keys.onEnterPressed: root.entrar()
        Keys.onEscapePressed: { senha.text = ""; root.naFila = ""; root.digitando = false }
        Keys.onPressed: (ev) => { root.verCaps(ev); root.digitando = true; ociosa.restart(); ev.accepted = false }
    }
    // Caps Lock: quem diz é o sistema (EstadoCaps.qml, lido depois do primeiro quadro); a letra que chega confirma ("A" sem o Shift)
    property bool caps: false
    Loader { id: estadoCaps; asynchronous: true; source: "EstadoCaps.qml"; onLoaded: if (item.ligado) root.caps = true }
    Connections { target: estadoCaps.item; function onLigadoChanged() { root.caps = estadoCaps.item.ligado } }
    function verCaps(ev) {
        const t = ev.text
        if (ev.key === Qt.Key_CapsLock) { if (!estadoCaps.item) caps = !caps }
        else if (t.length === 1 && t.toUpperCase() !== t.toLowerCase()) caps = (t === t.toUpperCase()) !== Boolean(ev.modifiers & Qt.ShiftModifier)
    }
    function entrar() {
        if (typeof authenticator === "undefined") return
        // sem senha digitada só vale na Athena ao vivo (conta sem senha); no PC instalado, Enter vazio não faz nada.
        // (confere na hora: a tela de bloqueio pode ter sido aberta antes)
        if (senha.text.length === 0 && !semSenha()) return
        if (semSenha() && !root.pediu) { root.pediu = true; authenticator.startAuthenticating(); return }
        // ainda conferindo a anterior (ou recomeçando depois de um erro): o que se digita não se perde, e este Enter vale assim que der
        if (authenticator.busy || !root.pronta) { root.naFila = senha.text; senha.text = ""; return }
        const t = senha.text; senha.text = ""; root.responder(t)
    }
    // Errou e já foi digitando a certa: antes, as letras digitadas enquanto a conferência acabava sumiam, e o Enter logo depois caía no vazio
    property bool pronta: false              // o sistema está esperando uma senha
    property string naFila: ""               // a última senha confirmada com Enter antes da hora: vai assim que o sistema puder ouvir
    function responder(t) { naFila = ""; pronta = false; authenticator.respond(t) }
    function recomecarJa() { root.pediu = false; if (!root.semSenha()) authenticator.startAuthenticating() }
    // Athena ao vivo, conta sem senha: a conferência passa direto, então ela só começa quando a pessoa aperta Enter
    // (começando sozinha, a tela de bloqueio abria e fechava na mesma hora)
    property bool pediu: false
    function semSenha() { return Sessao.existe("/etc/athena/ao-vivo") && !Sessao.existe("/etc/athena/ao-vivo-com-senha") }
    Timer {
        id: ociosa
        interval: 10000
        onTriggered: if (senha.text.length === 0) root.digitando = false
    }
    MouseArea {
        id: ponteiro
        anchors.fill: parent
        z: -1
        hoverEnabled: true
        cursorShape: escondido ? Qt.BlankCursor : Qt.ArrowCursor
        property bool escondido: true
        onPositionChanged: { escondido = false; mexeu.restart() }
        onPressed: { root.digitando = true; senha.forceActiveFocus(); ociosa.restart() }
        Timer { id: mexeu; interval: 3000; onTriggered: ponteiro.escondido = true }
    }

    Connections {
        target: typeof authenticator !== "undefined" ? authenticator : null
        function onFailed(tipo) {
            if (tipo !== 0) return      // falha do leitor de digital/cartão: não é a senha
            root.pronta = false; root.erradas++
            if (!root.naFila) root.erro = "Senha incorreta"
            senha.forceActiveFocus()
            tremer.restart()
            limparErro.restart()
            recomecar.restart()
        }
        function onSucceeded() {
            // some suave (200 ms) e só então solta: a área de trabalho aparece com o papel no mesmo ponto
            // (o papel animado avisa a área de trabalho onde o vídeo está, para ela chegar no mesmo quadro)
            if (root.papel && typeof root.papel.publicarSaida === "function") root.papel.publicarSaida()
            root.saindo = true
            sair.start()
        }
        function onPromptForSecretChanged() {
            senha.forceActiveFocus(); root.pronta = true
            if (root.pediu && root.semSenha()) { const t = senha.text; senha.text = ""; root.responder(t) }
            else if (root.naFila) root.responder(root.naFila)
        }
    }
    Timer { id: limparErro; interval: 3000; onTriggered: root.erro = "" }
    // espera entre uma tentativa e outra (quem tenta adivinhar senhas não pode ir depressa): 1 s nas três primeiras, 3 s depois
    property int erradas: 0
    Timer { id: recomecar; interval: root.erradas < 4 ? 1000 : 3000; onTriggered: root.recomecarJa() }
    Timer { id: sair; interval: 200; onTriggered: Qt.quit() }

    // ── relógio (minuto certo, sem ficar acordando à toa)
    QtObject {
        id: relogio
        property string hora: ""
        property string data: ""
        readonly property var dias: ["Domingo", "Segunda-feira", "Terça-feira", "Quarta-feira", "Quinta-feira", "Sexta-feira", "Sábado"]
        readonly property var meses: ["janeiro", "fevereiro", "março", "abril", "maio", "junho", "julho", "agosto", "setembro", "outubro", "novembro", "dezembro"]
        function atualizar() {
            const d = new Date()
            // (relogio.: "hora" e "data" sozinhos seriam os textos da tela, que têm esses ids)
            relogio.hora = (Formatos.vinteQuatro ? d.getHours() : d.getHours() % 12 || 12) + ":" + String(d.getMinutes()).padStart(2, "0")
            relogio.data = relogio.dias[d.getDay()] + ", " + d.getDate() + " de " + relogio.meses[d.getMonth()]
            tique.interval = Math.max(200, 60000 - (d.getSeconds() * 1000 + d.getMilliseconds()) + 30)
            tique.restart()
        }
    }
    Timer { id: tique; onTriggered: relogio.atualizar() }

    // medida (para o teste e o PC real): quando esta tela ficou pronta e quando o primeiro quadro foi para a tela
    property bool primeiroQuadro: false
    Connections {
        target: root.Window.window
        enabled: !root.primeiroQuadro
        function onFrameSwapped() {
            root.primeiroQuadro = true
            console.info("athena-bloqueio-tempo: primeiro quadro", Math.round(Sessao.agora()))
        }
    }
    Component.onCompleted: {
        console.info("athena-bloqueio-tempo: pronta", Math.round(Sessao.agora()))
        relogio.atualizar()
        senha.forceActiveFocus()
        if (typeof authenticator !== "undefined" && !semSenha()) authenticator.startAuthenticating()
    }
}
