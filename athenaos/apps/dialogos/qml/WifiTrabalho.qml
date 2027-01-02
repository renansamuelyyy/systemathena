import QtQuick

// "Entrar na eduroam" (desenho 19): Wi-Fi de escola ou trabalho, com usuário e senha. Quem abre é a lista do Wi-Fi da barra, a
// página Wi-Fi ou o NetworkManager, quando a rede não aceitou (apps/comum/entrar_trabalho.h)
Caixa {
    id: j
    readonly property var p: Dialogo.pedido
    property string erro: p.erro || ""
    property string metodo: p.metodo || "peap"
    property string fase2: p.fase2 || (metodo === "ttls" ? "pap" : "mschapv2")
    property string ca: p.ca || ""             // caminho do certificado da escola
    property string meu: p.meu || ""           // e do certificado da pessoa (.p12), só para TLS
    property bool mais: metodo !== "peap" || fase2 !== "mschapv2" || ca !== "" || !!p.servidor || !!p.anonimo
    readonly property var metodos: [{ id: "peap", nome: "PEAP, a mais comum" }, { id: "ttls", nome: "TTLS" }, { id: "pwd", nome: "PWD" }, { id: "tls", nome: "TLS, com certificado" }]
    readonly property var provas: metodo === "ttls" ? [{ id: "pap", nome: "PAP" }, { id: "mschapv2", nome: "MSCHAPv2" }, { id: "mschap", nome: "MSCHAP" }, { id: "chap", nome: "CHAP" }] : [{ id: "mschapv2", nome: "MSCHAPv2" }, { id: "gtc", nome: "GTC" }, { id: "md5", nome: "MD5" }]
    function nomeDe(l, id) { const a = l.find((x) => x.id === id); return a ? a.nome : id }
    function escolherMetodo(i) { metodo = metodos[i].id; fase2 = metodo === "ttls" ? "pap" : "mschapv2"; erro = "" }
    function arquivo(c) { return decodeURIComponent(String(c).split("/").pop()) }
    width: 460; altura: col.implicitHeight + 48
    minimumWidth: width; maximumWidth: width
    title: (t.text) + marca
    onCancelar: Dialogo.responder({ ok: false, fazer: "nao" })
    readonly property string tudo: JSON.stringify([usuario.texto, senha.texto, servidor.texto, anonimo.texto, metodo, fase2, ca, meu])
    property string comeco: ""              // como a janela abriu: sem mudança, um clique fora fecha
    foraFecha: tudo === comeco
    escrito: foraFecha ? "" : tudo
    ocupada: AbrirSalvar.aberta
    porDentro: menu
    function conectar() {
        if (!usuario.texto.trim()) { erro = "Digite o usuário"; return usuario.focar() }
        if (metodo === "tls" && !meu) { erro = "Escolha o seu certificado"; return }
        if (metodo !== "tls" && !senha.texto) { erro = "Digite a senha"; return senha.focar() }
        Dialogo.responder({ ok: true, usuario: usuario.texto.trim(), senha: senha.texto, metodo: metodo, fase2: metodo === "peap" || metodo === "ttls" ? fase2 : "", ca: metodo === "pwd" ? "" : ca, meu: metodo === "tls" ? meu : "", servidor: metodo === "pwd" ? "" : servidor.texto.trim(), anonimo: metodo === "peap" || metodo === "ttls" ? anonimo.texto.trim() : "" })
    }
    component Entrada: Rectangle {
        id: en
        property alias texto: ti.text
        property string dica: ""
        property string rotulo: ""
        property bool secreta: false
        property bool ver: false
        property bool ruim: false
        function focar() { ti.forceActiveFocus() }
        width: parent ? parent.width : 0; height: 34; radius: 9
        color: Tema.escuro ? "#15171D" : "#FFFFFF"
        border { width: ti.activeFocus || ruim ? 2 : 1; color: ruim ? "#D92D20" : ti.activeFocus ? Tema.destaque : Tema.escuro ? Qt.rgba(1, 1, 1, .16) : Qt.rgba(0, 0, 0, .14) }
        TextInput { id: ti
            anchors { left: parent.left; leftMargin: 11; right: parent.right; rightMargin: caps.visible ? 48 + caps.width : en.secreta ? 40 : 11; verticalCenter: parent.verticalCenter }
            clip: true; activeFocusOnTab: true; echoMode: en.secreta && !en.ver ? TextInput.Password : TextInput.Normal; passwordCharacter: "•"
            inputMethodHints: Qt.ImhNoPredictiveText | Qt.ImhNoAutoUppercase | (en.secreta ? Qt.ImhHiddenText | Qt.ImhSensitiveData : 0)
            font { family: Tema.fonte; pixelSize: 13 } color: Tema.tx; selectionColor: Tema.destaque; selectedTextColor: "#FFFFFF"
            Accessible.name: en.rotulo; onTextEdited: j.erro = ""; onAccepted: j.conectar()
            Text { visible: !ti.text; anchors.verticalCenter: parent.verticalCenter; text: en.dica; font: ti.font; color: Tema.tx50 } }
        AvisoCaps { id: caps; campo: ti; anchors { right: parent.right; rightMargin: 40; verticalCenter: parent.verticalCenter } }
        Item { visible: en.secreta; width: 26; height: 26; anchors { right: parent.right; rightMargin: 8; verticalCenter: parent.verticalCenter }
            Traco { anchors.centerIn: parent; nome: en.ver ? "olhonao" : "olho"; tamanho: 18; cor: Tema.tx62 }
            Accessible.role: Accessible.Button; Accessible.name: "Mostrar a senha"
            MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: { en.ver = !en.ver; ti.forceActiveFocus() } } }
    }
    component Ligacao: Text {
        id: li
        signal clicado()
        font { family: Tema.fonte; pixelSize: 13; weight: 600; underline: maL.containsMouse || (activeFocus && Dialogo.teclado) }
        color: Tema.escuro ? "#8DB6FF" : "#2A6AE8"; elide: Text.ElideMiddle
        activeFocusOnTab: visible; Accessible.role: Accessible.Button; Accessible.name: text; Keys.onSpacePressed: clicado(); Keys.onReturnPressed: clicado()
        MouseArea { id: maL; anchors { fill: parent; margins: -6 } hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: li.clicado() }
    }
    component Opcao: Item {
        property string rotulo
        default property alias direita: dir.data
        width: parent ? parent.width : 0; height: visible ? 30 : 0
        Text { anchors.verticalCenter: parent.verticalCenter; text: parent.rotulo; font { family: Tema.fonte; pixelSize: 13 } color: Tema.tx }
        Item { id: dir; width: 200; height: 30; anchors.right: parent.right }
    }
    component Arquivo: Item {
        id: aq
        property string caminho
        property string titulo
        property var tipos: []
        signal escolhido(string c)
        anchors.fill: parent
        Ligacao { anchors { right: tira.visible ? tira.left : parent.right; rightMargin: tira.visible ? 6 : 0; verticalCenter: parent.verticalCenter } width: Math.min(implicitWidth, 172); text: aq.caminho ? j.arquivo(aq.caminho) : "Escolher arquivo"
            onClicado: AbrirSalvar.abrir({ titulo: aq.titulo, botao: "Usar", em: "downloads", filtros: [["Certificados", aq.tipos], ["Todos os arquivos", ["*"]]] }, (l) => { const c = decodeURIComponent(String(l[0]).replace(/^file:\/\//, "")); if (Dialogo.certificado(c)) { j.erro = ""; aq.escolhido(c) } else j.erro = "“" + j.arquivo(c) + "” não é um certificado" }) }
        Item { id: tira; visible: aq.caminho !== ""; width: 22; height: 22; anchors { right: parent.right; verticalCenter: parent.verticalCenter } Accessible.role: Accessible.Button; Accessible.name: "Tirar o certificado"
            Traco { anchors.centerIn: parent; nome: "x"; tamanho: 13; grossura: 2; cor: Tema.tx62 } MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: aq.escolhido("") } }
    }
    Column {
        id: col
        width: parent.width
        Row {
            width: parent.width; spacing: 15
            Rectangle { width: 48; height: 48; radius: 13; color: "#0A84FF"; anchors.verticalCenter: parent.verticalCenter
                Image { anchors.centerIn: parent; width: 28; height: 20; sourceSize: Qt.size(56, 40); source: "image://simbolo/wifi-cheio/ffffff" } }
            Column { width: parent.width - 63; anchors.verticalCenter: parent.verticalCenter; spacing: 5
                Text { id: t; width: parent.width; wrapMode: Text.Wrap; maximumLineCount: 2; elide: Text.ElideRight; textFormat: Text.PlainText; font { family: Tema.fonte; pixelSize: 17; weight: 650 } color: Tema.tx; text: j.p.nova ? "A " + j.p.nome + " não aceitou" : "Entrar na " + j.p.nome }
                Texto { width: parent.width; wrapMode: Text.Wrap; tamanho: 13; alturaLinha: 19; cor: Tema.tx62; text: j.p.nova ? (j.p.ca || j.p.servidor || j.metodo === "tls" ? "Confira o usuário, a senha e as opções e tente de novo" : "Confira o usuário e a senha e tente de novo") : "Rede de escola ou trabalho: use a sua conta de lá" } }
        }
        Item { width: 1; height: 20 }
        Texto { text: "Usuário"; tamanho: 12.5; peso: 500; cor: Tema.tx62 }
        Item { width: 1; height: 6 }
        Entrada { id: usuario; rotulo: "Usuário"; texto: j.p.usuario || ""; ruim: j.erro === "Digite o usuário" }
        Texto { visible: usuario.ruim; topPadding: 8; width: parent.width; text: j.erro; tamanho: 12.5; cor: Tema.escuro ? "#FF8A80" : "#B42318" }
        Item { width: 1; height: 14 }
        Texto { text: senha.rotulo; tamanho: 12.5; peso: 500; cor: Tema.tx62 }
        Item { width: 1; height: 6 }
        Entrada { id: senha; rotulo: j.metodo === "tls" ? "Senha do certificado" : "Senha"; secreta: true; ruim: j.erro === "Digite a senha" }
        Texto { visible: j.erro !== "" && !usuario.ruim; topPadding: 8; width: parent.width; wrapMode: Text.Wrap; text: j.erro; tamanho: 12.5; cor: Tema.escuro ? "#FF8A80" : "#B42318" }
        Item { visible: j.mais; width: 1; height: 16 }
        Rectangle {
            visible: j.mais; width: parent.width; height: ops.implicitHeight + 28; radius: 13
            color: Tema.escuro ? Qt.rgba(1, 1, 1, .055) : Qt.rgba(0, 0, 0, .038)
            Column { id: ops; x: 16; y: 14; width: parent.width - 32; spacing: 10
                Opcao { rotulo: "Como entrar"; Escolha { width: 200; height: 30; texto: j.nomeDe(j.metodos, j.metodo); onClicado: menu.abrir(this, j.metodos, j.metodos.findIndex((x) => x.id === j.metodo), (i) => j.escolherMetodo(i)) } }
                Opcao { visible: j.metodo === "tls"; rotulo: "Seu certificado"; Arquivo { titulo: "O seu certificado"; caminho: j.meu; tipos: ["*.p12", "*.pfx"]; onEscolhido: (c) => j.meu = c } }
                Opcao { visible: j.metodo === "peap" || j.metodo === "ttls"; rotulo: "Conferir a senha com"; Escolha { width: 200; height: 30; texto: j.nomeDe(j.provas, j.fase2); onClicado: menu.abrir(this, j.provas, j.provas.findIndex((x) => x.id === j.fase2), (i) => j.fase2 = j.provas[i].id) } }
                Opcao { visible: j.metodo !== "pwd"; rotulo: "Certificado da escola"; Arquivo { titulo: "Certificado da escola ou da empresa"; caminho: j.ca; tipos: ["*.crt", "*.cer", "*.pem", "*.der"]; onEscolhido: (c) => j.ca = c } }
                Opcao { visible: j.metodo !== "pwd"; rotulo: "Nome do servidor"; Entrada { id: servidor; height: 30; rotulo: "Nome do servidor"; dica: "Opcional"; texto: j.p.servidor || "" } }
                Opcao { visible: j.metodo === "peap" || j.metodo === "ttls"; rotulo: "Usuário anônimo"; Entrada { id: anonimo; height: 30; rotulo: "Usuário anônimo"; dica: "Opcional"; texto: j.p.anonimo || "" } }
                Texto { visible: j.metodo !== "pwd" && !j.ca && !servidor.texto.trim(); width: parent.width; wrapMode: Text.Wrap; tamanho: 12.5; alturaLinha: 18; cor: Tema.tx62; text: "Com o certificado ou o nome do servidor, o computador confere se a rede é mesmo a da escola antes de entrar" }
            }
        }
        Item { width: 1; height: 20 }
        Item {
            width: parent.width; height: 34
            Ligacao { anchors.verticalCenter: parent.verticalCenter; text: j.mais ? "Menos opções" : "Mais opções"; onClicado: j.mais = !j.mais }
            Row { anchors.right: parent.right; spacing: 10
                Botao { texto: "Cancelar"; onClicado: j.cancelar() }
                Botao { texto: "Conectar"; tipo: "azul"; width: Math.ceil(implicitWidth) + 12; onClicado: j.conectar() } }
        }
    }
    Menu { id: menu }
    Component.onCompleted: { comeco = tudo; j.p.nova && j.p.usuario ? senha.focar() : usuario.focar() }
}
