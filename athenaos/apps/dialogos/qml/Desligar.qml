import QtQuick
import QtQuick.Window
import QtQml.Models

// 2. Desligar, reiniciar, suspender e sair. Medidas do desenho (1440 × 900) na proporção da altura da tela.
Item {
    id: raiz
    property bool aberta: false
    property int faltam: 30
    property int at: 0
    readonly property var acoes: [{ id: "suspender", traco: "lua", nome: "Suspender", frase: "Suspende" }, { id: "reiniciar", traco: "reinicia", nome: "Reiniciar", frase: "Reinicia" }, { id: "desligar", traco: "forca", nome: "Desligar", frase: "Desliga" }, { id: "sair", traco: "sair", nome: "Sair da conta", frase: "Sai" }].filter((a) => a.id !== "suspender" || Saida.podeSuspender)
    property var semSalvar: []
    property bool salvando: false
    // no pendrive que não guarda nada, com algo a perder: a tela avisa e não desliga sozinha
    readonly property bool avisa: Saida.some !== ""
    // o Tab passa pelas ações e depois pelos outros botões da tela
    property string extra: ""
    readonly property var extras: (avisa ? ["copiar", "guardar"] : []).concat(semSalvar.length ? ["salvar"] : [], ["cancelar"])
    function andar(p) {
        faltam = 30; const n = acoes.length, i = extra ? n + extras.indexOf(extra) : at, k = (i + p + n + extras.length) % (n + extras.length)
        if (k < n) { extra = ""; at = k } else extra = extras[k - n]
    }
    function apertar() { if (!extra) fazer(at); else if (extra === "copiar") { Saida.copiarTudo(); fechar() } else if (extra === "guardar") { Saida.fazerGuardar(); fechar() } else if (extra === "salvar") salvarAgora(); else fechar() }
    component Anel: Rectangle { property bool sim; visible: sim; anchors { fill: parent; margins: -4 } radius: (parent.radius || 8) + 4; color: "transparent"; border { width: 2; color: "#FFFFFF" } }

    Connections { target: Saida; function onAbrir() { raiz.mostrar(Saida.qual === "tudo" ? "desligar" : Saida.qual) } }
    function mostrar(q) { at = Math.max(0, acoes.findIndex((a) => a.id === q)); faltam = 30; salvando = false; desiste.stop(); sairDepois.stop(); aberta = true }
    function fechar() { if (!aberta) return; aberta = false; Saida.soltar(); sairDepois.start() }
    function fazer(i) { if (!aberta) return; conta.stop(); at = i; aberta = false; Saida.fazer(acoes[i].id) }
    Timer { id: sairDepois; interval: 220; onTriggered: Qt.exit(0) }
    Timer { id: conta; interval: 1000; repeat: true; running: raiz.aberta && !raiz.avisa && !Saida.contando; onTriggered: { raiz.faltam--; if (raiz.faltam <= 0) raiz.fazer(raiz.at) } }

    // documentos com mudanças sem salvar (quem olha as janelas é a barra)
    onAbertaChanged: if (aberta) { Saida.vigiar(); Saida.contar() }
    Connections { target: Saida; function onSemSalvar(l) { raiz.semSalvar = l; if (raiz.salvando && !l.some((x) => x.chave === raiz.esperando)) raiz.voltar() } }
    property string esperando: ""
    function salvarAgora() { const d = semSalvar[0]; esperando = d.chave; salvando = true; aberta = false; Saida.ativar(d.chave); mandar.start(); desiste.restart() }
    function voltar() { mostrar(acoes[at].id) }
    Timer { id: mandar; interval: 350; onTriggered: Saida.mandarSalvar() }
    Timer { id: desiste; interval: 90000; onTriggered: Qt.exit(0) }          // a pessoa preferiu continuar trabalhando

    Instantiator {
        model: Qt.application.screens
        delegate: Window {
            id: w
            required property var modelData
            required property int index
            readonly property bool principal: index === 0
            screen: modelData
            visible: false
            color: "transparent"
            title: "Desligar"
            flags: Qt.FramelessWindowHint
            readonly property real k: Math.max(.72, Math.min(height / 900, width / 1180))
            property bool vidro: false          // com o desfoque ligado o fundo é mais claro (perguntado na hora de abrir)
            Component.onCompleted: Dialogo.camada(w, "athena-desligar")
            Connections {
                target: raiz
                function onAbertaChanged() { if (raiz.aberta) { w.vidro = Dialogo.temVidro(); w.visible = true; olhar.restart(); Dialogo.vidroEm(w, 0, 0, w.width, w.height, 0); if (w.principal) { w.requestActivate(); teclas.forceActiveFocus() } } else some.start() }
            }
            Timer { id: olhar; interval: 60; onTriggered: w.vidro = Dialogo.temVidro() }
            Timer { id: some; interval: 170; onTriggered: if (!raiz.aberta) w.visible = false }
            Item {
                id: tudo
                anchors.fill: parent
                opacity: raiz.aberta ? 1 : 0
                Behavior on opacity { NumberAnimation { duration: 160; easing.type: Easing.OutCubic } }
                Rectangle { anchors.fill: parent; color: Qt.rgba(14 / 255, 14 / 255, 26 / 255, w.vidro ? .6 : .88) }
                MouseArea { anchors.fill: parent; onClicked: raiz.fechar() }
                Item {
                    id: teclas
                    visible: w.principal
                    focus: true
                    width: w.width / w.k; height: w.height / w.k
                    scale: w.k; transformOrigin: Item.TopLeft
                    Keys.onPressed: (e) => {
                        const n = raiz.acoes.length
                        e.accepted = true
                        if (e.key === Qt.Key_Escape) raiz.fechar()
                        else if (e.key === Qt.Key_Backtab || e.key === Qt.Key_Up) raiz.andar(-1)
                        else if (e.key === Qt.Key_Tab || e.key === Qt.Key_Down) raiz.andar(1)
                        else if (e.key === Qt.Key_Left) { raiz.extra = ""; raiz.at = (raiz.at + n - 1) % n; raiz.faltam = 30 }
                        else if (e.key === Qt.Key_Right) { raiz.extra = ""; raiz.at = (raiz.at + 1) % n; raiz.faltam = 30 }
                        else if (e.key === Qt.Key_Return || e.key === Qt.Key_Enter || e.key === Qt.Key_Space) raiz.apertar()
                        else e.accepted = false
                    }
                    Item {
                        id: hora
                        anchors.horizontalCenter: parent.horizontalCenter; y: Math.max(40, 112 + (teclas.height - 900) * .3)
                        width: 400; height: 104
                        property date agora: new Date()
                        Timer { interval: 1000; running: raiz.aberta; repeat: true; triggeredOnStart: true; onTriggered: hora.agora = new Date() }
                        Text { anchors.centerIn: parent; text: Qt.formatTime(hora.agora, Aparencia.formatoHora === "HH:mm" ? "HH:mm" : "h:mm"); renderType: Text.CurveRendering; font { family: Tema.fonte; pixelSize: 104; weight: 300; letterSpacing: -4.16; features: { "tnum": 1 } } color: "#FFFFFF" }
                    }
                    Text { id: dia; anchors { horizontalCenter: parent.horizontalCenter; top: hora.bottom; topMargin: 10 } text: hora.agora.toLocaleDateString(Qt.locale("pt_BR"), "dddd, d 'de' MMMM"); renderType: Text.CurveRendering; font { family: Tema.fonte; pixelSize: 17; weight: 500 } color: Qt.rgba(1, 1, 1, .88) }
                    Row {
                        id: linha
                        anchors { horizontalCenter: parent.horizontalCenter; top: dia.bottom; topMargin: 92 }
                        spacing: 22
                        Repeater {
                            model: raiz.acoes
                            delegate: Item {
                                id: a
                                required property var modelData
                                required property int index
                                readonly property bool sim: index === raiz.at && !raiz.extra
                                width: 132; height: 118
                                Rectangle {
                                    anchors.horizontalCenter: parent.horizontalCenter
                                    width: 84; height: 84; radius: 42
                                    color: a.sim ? (a.modelData.id === "desligar" ? "#D92D20" : "#2A6AE8") : Qt.rgba(1, 1, 1, ma.containsMouse ? .26 : .17)
                                    Behavior on color { ColorAnimation { duration: 120 } }
                                    border { width: 1; color: Qt.rgba(1, 1, 1, .22) }
                                    scale: ma.pressed ? .95 : 1
                                    Behavior on scale { NumberAnimation { duration: 90 } }
                                    Traco { anchors.centerIn: parent; nome: a.modelData.traco; tamanho: 34; cor: "#FFFFFF" }
                                }
                                Text { y: 97; anchors.horizontalCenter: parent.horizontalCenter; text: a.modelData.nome; renderType: Text.CurveRendering; font { family: Tema.fonte; pixelSize: 15; weight: a.sim ? 600 : 500 } color: "#FFFFFF" }
                                MouseArea { id: ma; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: raiz.fazer(a.index) }
                                Accessible.role: Accessible.Button; Accessible.name: modelData.nome
                            }
                        }
                    }
                    // desenho 23: o que some, e as duas saídas
                    Rectangle {
                        id: quadroSome
                        visible: raiz.avisa
                        anchors { horizontalCenter: parent.horizontalCenter; top: linha.bottom; topMargin: 44 }
                        width: 700; height: 98; radius: 24
                        color: Qt.rgba(18 / 255, 18 / 255, 30 / 255, .5); border { width: 1; color: Qt.rgba(1, 171 / 255, 64 / 255, .55) }
                        MouseArea { anchors.fill: parent }
                        Rectangle { x: 20; anchors.verticalCenter: parent.verticalCenter; width: 46; height: 46; radius: 12; color: "#FF9F0A"; Traco { anchors.centerIn: parent; nome: "usb"; tamanho: 26; cor: "#FFFFFF" } }
                        Column {
                            x: 82; anchors.verticalCenter: parent.verticalCenter; width: copiar.x - x - 20; spacing: 3
                            Text { width: parent.width; wrapMode: Text.Wrap; text: "Ao desligar, o que você fez some"; renderType: Text.CurveRendering; font { family: Tema.fonte; pixelSize: 15; weight: 650 } color: "#FFFFFF" }
                            Text { width: parent.width; wrapMode: Text.Wrap; text: "Este pendrive não guarda nada: " + Saida.some; renderType: Text.CurveRendering; font { family: Tema.fonte; pixelSize: 14 } color: Qt.rgba(1, 1, 1, .88) }
                        }
                        Botao { id: copiar; tipo: "branco"; texto: "Copiar meus arquivos…"; activeFocusOnTab: false; anchors { right: parent.right; rightMargin: 20; verticalCenter: parent.verticalCenter } onClicado: { Saida.copiarTudo(); raiz.fechar() } Anel { sim: raiz.extra === "copiar" } }
                    }
                    Text {
                        id: guardar
                        visible: raiz.avisa
                        anchors { horizontalCenter: parent.horizontalCenter; top: quadroSome.bottom; topMargin: 10 }
                        text: "Fazer este pendrive guardar da próxima vez"; renderType: Text.CurveRendering; font { family: Tema.fonte; pixelSize: 14; weight: 600; underline: mg.containsMouse } color: "#A9C4FF"
                        Accessible.role: Accessible.Button; Accessible.name: text
                        MouseArea { id: mg; anchors { fill: parent; margins: -8 } hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: { Saida.fazerGuardar(); raiz.fechar() } }
                        Anel { sim: raiz.extra === "guardar"; anchors.margins: -8 }
                    }
                    Rectangle {
                        visible: raiz.semSalvar.length > 0
                        anchors { horizontalCenter: parent.horizontalCenter; top: raiz.avisa ? guardar.bottom : linha.bottom; topMargin: raiz.avisa ? 22 : 54 }
                        width: 38 + 12 + 14 + textos.width + 24 + salvar.width + 14; height: 62; radius: 20
                        color: Qt.rgba(18 / 255, 18 / 255, 30 / 255, .5)
                        MouseArea { anchors.fill: parent }
                        Image { x: 12; width: 38; height: 38; anchors.verticalCenter: parent.verticalCenter; sourceSize: Qt.size(76 * w.k, 76 * w.k); source: raiz.semSalvar.length ? "image://icone/" + (Aplicativos.app(raiz.semSalvar[0].app).icone || "text-x-generic") : "" }
                        Column {
                            id: textos
                            x: 64; anchors.verticalCenter: parent.verticalCenter
                            width: Math.max(l1.width, l2.width)
                            Text { id: l1; textFormat: Text.StyledText; width: Math.min(implicitWidth, 420); elide: Text.ElideRight; lineHeight: 19.6; lineHeightMode: Text.FixedHeight; renderType: Text.CurveRendering; font { family: Tema.fonte; pixelSize: 14 } color: Qt.rgba(1, 1, 1, .86); text: raiz.semSalvar.length ? "<b>" + raiz.semSalvar[0].nome.replace(/&/g, "&amp;").replace(/</g, "&lt;") + "</b> " + (raiz.semSalvar.length > 1 ? "e mais " + (raiz.semSalvar.length - 1) + " têm mudanças sem salvar" : "tem mudanças sem salvar") : "" }
                            Text { id: l2; lineHeight: 19.6; lineHeightMode: Text.FixedHeight; renderType: Text.CurveRendering; font { family: Tema.fonte; pixelSize: 14 } color: Qt.rgba(1, 1, 1, .86); text: "A Athena pergunta antes de fechar" }
                        }
                        Botao { id: salvar; tipo: "branco"; texto: "Salvar agora"; activeFocusOnTab: false; anchors { right: parent.right; rightMargin: 14; verticalCenter: parent.verticalCenter } onClicado: raiz.salvarAgora(); Anel { sim: raiz.extra === "salvar" } }
                    }
                    Text { id: rodape; anchors { horizontalCenter: parent.horizontalCenter; bottom: parent.bottom; bottomMargin: 52 } renderType: Text.CurveRendering; font { family: Tema.fonte; pixelSize: 14 } color: Qt.rgba(1, 1, 1, .86); text: raiz.avisa ? "Não desliga sozinho. Escolha uma opção ou cancele" : (raiz.acoes[raiz.at] || {}).frase + (raiz.faltam === 1 ? " sozinho em 1 segundo" : " sozinho em " + Math.max(0, raiz.faltam) + " segundos") }
                    Rectangle {
                        anchors { horizontalCenter: parent.horizontalCenter; bottom: rodape.top; bottomMargin: 14 }
                        width: tVolta.implicitWidth + 36; height: 34; radius: 17; color: Qt.rgba(1, 1, 1, mVolta.containsMouse ? .24 : .13); border { width: 1; color: Qt.rgba(1, 1, 1, .2) }
                        Text { id: tVolta; anchors.centerIn: parent; text: "Cancelar"; renderType: Text.CurveRendering; font { family: Tema.fonte; pixelSize: 14; weight: 600 } color: "#FFFFFF" }
                        MouseArea { id: mVolta; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: raiz.fechar() }
                        Anel { sim: raiz.extra === "cancelar" }
                        Accessible.role: Accessible.Button; Accessible.name: "Cancelar"
                    }
                }
            }
        }
    }
}
