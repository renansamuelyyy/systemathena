import QtQuick
import QtQuick.Window

// 6. Senha: por cima de tudo, com o teclado só para ela. A senha vai direto para a conferência do sistema.
Window {
    id: j
    visible: false
    color: "transparent"
    title: "Senha"
    flags: Qt.FramelessWindowHint
    readonly property var q: Senha.quem()
    readonly property var usuarios: Dialogo.pedido.nomes || []
    Binding { target: Tema; property: "escuro"; value: Aparencia.escuro }
    Binding { target: Tema; property: "destaque"; value: Aparencia.destaque }
    property bool mexeu: false             // começou a digitar de novo: o vermelho do erro sai
    readonly property string erro: mexeu ? "" : Senha.erro
    function vidro() { Dialogo.vidroEm(j, cartao.x, cartao.y, cartao.width, cartao.height, 24) }
    Component.onCompleted: { Dialogo.camada(j, "athena-senha"); visible = true; senha.forceActiveFocus(); Qt.callLater(vidro) }
    onWidthChanged: Qt.callLater(vidro)
    onHeightChanged: Qt.callLater(vidro)
    Connections { target: Senha; function onCerta() { Dialogo.responder({ ok: true }) } function onErrada() {
        if (j.fila) { const t = j.fila; j.fila = ""; Qt.callLater(Senha.responder, t); return }
        senha.forceActiveFocus(); if (senha.text) return        // (já digitando a certa: nada se apaga)
        j.mexeu = false; treme.restart() } }
    // errou e já vai digitando a certa: o campo esvazia no Enter e continua recebendo; outro Enter antes da resposta espera a vez
    property string fila: ""
    function mandar() { const t = senha.text; if (Senha.conferindo) { if (t) { fila = t; senha.text = "" } return } senha.text = ""; Senha.responder(t) }
    Rectangle { anchors.fill: parent; color: Qt.rgba(12 / 255, 14 / 255, 24 / 255, .32); opacity: 0; NumberAnimation on opacity { to: 1; duration: 160 } MouseArea { anchors.fill: parent; acceptedButtons: Qt.AllButtons; hoverEnabled: true } }
    // sombra 0 26px 70px do desenho, em degraus suaves
    Repeater { model: 42; delegate: Rectangle { required property int index; readonly property real a: index * 2 - 28; x: cartao.x - a; y: cartao.y + 20 - a; width: cartao.width + 2 * a; height: cartao.height + 2 * a; radius: Math.max(4, 24 + a); color: Qt.rgba(0, 0, 0, .0135 * Math.exp(-Math.pow((a - 12) / 27, 2))) } }
    Rectangle {
        id: cartao
        width: 400; height: col.implicitHeight + 48; radius: 24
        x: Math.round((j.width - width) / 2) + desvio; y: Math.round((j.height - height) * .4)
        property real desvio: 0
        onHeightChanged: Qt.callLater(j.vidro)
        color: Tema.escuro ? Qt.rgba(36 / 255, 38 / 255, 47 / 255, .95) : Qt.rgba(252 / 255, 252 / 255, 254 / 255, .95)
        border { width: 1; color: Tema.escuro ? Qt.rgba(1, 1, 1, .1) : Qt.rgba(0, 0, 0, .05) }
        SequentialAnimation { id: treme; loops: 2; NumberAnimation { target: cartao; property: "desvio"; to: -9; duration: 45 } NumberAnimation { target: cartao; property: "desvio"; to: 9; duration: 80 } NumberAnimation { target: cartao; property: "desvio"; to: 0; duration: 45 } }
        Column {
            id: col
            x: 24; y: 24; width: 352
            Item {
                width: 90; height: 68
                Image { x: -4; y: 1; width: 62; height: 62; sourceSize: Qt.size(124, 124); source: "image://icone/" + j.q.icone }
                Rectangle { x: 39; y: 27; width: 40; height: 40; radius: 20; color: Tema.escuro ? "#24262F" : "#FCFCFE"; Rectangle { anchors.centerIn: parent; width: 34; height: 34; radius: 17; color: Tema.escuro ? "#233558" : "#EAF1FF"; Traco { anchors.centerIn: parent; nome: "cadeado"; tamanho: 17; grossura: 1.7; cor: Tema.escuro ? "#8DB6FF" : "#2A6AE8" } } }
            }
            Item { width: 1; height: 12 }
            Cab { width: parent.width; titulo: j.q.titulo; texto: j.q.texto }
            Item { visible: !!j.q.comando; width: 1; height: 10 }
            Rectangle {   // o comando pedido, quando é um programa rodando como administrador
                visible: !!j.q.comando
                width: parent.width; height: visible ? cmd.implicitHeight + 18 : 0; radius: 10; color: Tema.escuro ? Qt.rgba(1, 1, 1, .07) : Qt.rgba(0, 0, 0, .045)
                Text { id: cmd; anchors { left: parent.left; right: parent.right; margins: 11; verticalCenter: parent.verticalCenter } text: j.q.comando; wrapMode: Text.WrapAnywhere; maximumLineCount: 3; elide: Text.ElideRight; font { family: "JetBrains Mono"; pixelSize: 12 } color: Tema.tx }
            }
            Item { width: 1; height: 16 }
            Escolha { id: quem; visible: j.usuarios.length > 1; width: parent.width; height: visible ? 36 : 0; texto: j.usuarios[at] || ""; property int at: Math.max(0, (Dialogo.pedido.usuarios || []).findIndex((u) => String(u) === String(Dialogo.pedido.eu))); onClicado: menu.abrir(quem, j.usuarios.map((n) => ({ nome: n })), at, (i) => { quem.at = i; j.fila = ""; Senha.trocarUsuario(i); senha.text = ""; senha.forceActiveFocus() }) }
            Item { visible: quem.visible; width: 1; height: 10 }
            Texto { visible: Senha.pergunta !== ""; text: Senha.pergunta; tamanho: 12.5; cor: Tema.tx62; width: parent.width; elide: Text.ElideRight }
            Rectangle {
                width: parent.width; height: 42; radius: 12
                color: Tema.escuro ? "#15171D" : "#FFFFFF"
                border { width: senha.activeFocus || j.erro ? 2 : 1; color: j.erro ? "#D92D20" : senha.activeFocus ? Tema.destaque : Tema.escuro ? Qt.rgba(1, 1, 1, .16) : Qt.rgba(0, 0, 0, .14) }
                Rectangle { id: bola; x: 13; anchors.verticalCenter: parent.verticalCenter; width: 24; height: 24; radius: 12; color: Tema.escuro ? "#33363F" : "#E7EAF1"; Traco { visible: fotoEu.status !== Image.Ready; anchors.centerIn: parent; nome: "pessoa"; tamanho: 15; cor: Tema.tx62 } FotoRedonda { id: fotoEu; anchors.fill: parent; raio: 12; caminho: Senha.foto().replace(/^file:\/\//, "") } }
                TextInput { activeFocusOnTab: true
                    id: senha
                    anchors { left: bola.right; leftMargin: 10; right: olho.left; rightMargin: 8; verticalCenter: parent.verticalCenter }
                    clip: true; focus: true
                    echoMode: olho.aberto || Senha.visivel ? TextInput.Normal : TextInput.Password
                    passwordCharacter: "•"
                    inputMethodHints: Qt.ImhHiddenText | Qt.ImhSensitiveData | Qt.ImhNoPredictiveText | Qt.ImhNoAutoUppercase
                    font { family: Tema.fonte; pixelSize: 15; weight: 500; letterSpacing: echoMode === TextInput.Password ? 1.8 : 0 } color: Tema.tx; selectionColor: Tema.destaque; selectedTextColor: "#FFFFFF"
                    onTextEdited: j.mexeu = true
                    onAccepted: j.mandar()
                    Keys.onEscapePressed: menu.visible ? menu.fechar() : j.sair()
                    Text { visible: !senha.text && !Senha.conferindo; anchors.verticalCenter: parent.verticalCenter; text: "Senha"; font { family: Tema.fonte; pixelSize: 14 } color: Tema.tx50 }
                }
                Item { id: olho; property bool aberto: false; width: 26; height: 26; anchors { right: parent.right; rightMargin: 10; verticalCenter: parent.verticalCenter } visible: senha.text !== ""; Traco { anchors.centerIn: parent; nome: olho.aberto ? "olhonao" : "olho"; tamanho: 17; cor: Tema.tx62 } MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: { olho.aberto = !olho.aberto; senha.forceActiveFocus() } } }
            }
            Texto { visible: text !== ""; topPadding: 8; width: parent.width; wrapMode: Text.Wrap; text: j.erro ? j.erro + (Senha.maiusculas ? ". O Caps Lock está ligado" : "") : Senha.maiusculas ? "O Caps Lock está ligado" : ""; tamanho: 12.5; cor: Senha.erro ? (Tema.escuro ? "#FF8A80" : "#B42318") : Tema.tx62 }
            Item { width: 1; height: 20 }
            Dois { width: parent.width; um: "Não permitir"; dois: Senha.conferindo ? "Conferindo…" : "Permitir"; doisLigado: !Senha.conferindo; onPrimeiro: j.sair(); onSegundo: j.mandar() }
        }
        Menu { id: menu }
    }
    function sair() { Dialogo.responder({ ok: false }) }
    Shortcut { sequences: ["Esc"]; onActivated: menu.visible ? menu.fechar() : j.sair() }
}
