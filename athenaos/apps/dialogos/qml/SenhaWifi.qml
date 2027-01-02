import QtQuick

// "Casa da Luisa não aceitou a senha" (desenho "Senha do Wi-Fi errada"): quem pergunta é o NetworkManager, pela barra.
// Serve também para a VPN que recusou o login e para o chip que pede o PIN.
Caixa {
    id: j
    readonly property var p: Dialogo.pedido
    readonly property bool wifi: p.tipo === "wifi"
    readonly property bool chip: p.tipo === "chip"
    readonly property int minimo: p.minimo || 1
    property string erro: ""
    foraFecha: !senha.text
    escrito: senha.text
    width: 460; altura: col.implicitHeight + 48
    minimumWidth: width; maximumWidth: width
    title: (t.text) + marca
    onCancelar: Dialogo.responder({ ok: false, fazer: "nao" })
    function conectar() {
        if (senha.text.length < minimo) { erro = senha.text ? "Curta demais: são pelo menos " + minimo + " letras ou números" : "Digite a senha"; senha.forceActiveFocus(); return }
        Dialogo.responder({ ok: true, senha: senha.text })
    }
    Column {
        id: col
        width: parent.width
        Row {
            width: parent.width; spacing: 15
            Rectangle { width: 48; height: 48; radius: 13; color: j.wifi ? "#0A84FF" : "#5E5CE6"; anchors.verticalCenter: parent.verticalCenter
                // o mesmo símbolo da barra, em branco
                Image { visible: j.wifi; anchors.centerIn: parent; width: 28; height: 20; sourceSize: Qt.size(56, 40); source: "image://simbolo/wifi-cheio/ffffff" }
                Traco { visible: !j.wifi; anchors.centerIn: parent; nome: "cadeado"; tamanho: 26; grossura: 1.6; cor: "#FFFFFF" } }
            Column { width: parent.width - 63; anchors.verticalCenter: parent.verticalCenter; spacing: 5
                Text { id: t; width: parent.width; wrapMode: Text.Wrap; maximumLineCount: 3; elide: Text.ElideRight; textFormat: Text.PlainText; font { family: Tema.fonte; pixelSize: 17; weight: 650 } color: Tema.tx
                    text: j.chip ? (j.p.nova ? "O chip não aceitou o PIN" : "PIN do chip") : j.p.nova ? j.p.nome + " não aceitou a senha" : "Senha de " + j.p.nome }
                Texto { width: parent.width; wrapMode: Text.Wrap; tamanho: 13; alturaLinha: 19; cor: Tema.tx62
                    text: j.chip ? "São 4 a 8 números, dados pela operadora" : !j.p.nova ? "Para se conectar, falta a senha" : j.p.tipo === "vpn" ? "Confira a senha desta VPN" : j.p.nuncaEntrou ? "Confira e tente de novo" : "Ela pode ter sido trocada no roteador" } }
        }
        Item { width: 1; height: 20 }
        Rectangle {
            width: parent.width; height: 36; radius: 9
            color: Tema.escuro ? "#15171D" : "#FFFFFF"
            border { width: senha.activeFocus || j.erro ? 2 : 1; color: j.erro ? "#D92D20" : senha.activeFocus ? Tema.destaque : Tema.escuro ? Qt.rgba(1, 1, 1, .16) : Qt.rgba(0, 0, 0, .14) }
            TextInput { activeFocusOnTab: true; KeyNavigation.tab: sim
                id: senha
                anchors { left: parent.left; leftMargin: 13; right: olho.left; rightMargin: 8; verticalCenter: parent.verticalCenter }
                clip: true; focus: true
                echoMode: olho.aberto ? TextInput.Normal : TextInput.Password; passwordCharacter: "•"
                inputMethodHints: Qt.ImhHiddenText | Qt.ImhSensitiveData | Qt.ImhNoPredictiveText | Qt.ImhNoAutoUppercase
                font { family: Tema.fonte; pixelSize: 13 } color: Tema.tx; selectionColor: Tema.destaque; selectedTextColor: "#FFFFFF"
                Accessible.name: j.chip ? "PIN" : "Senha de " + j.p.nome
                onTextEdited: j.erro = ""
                onAccepted: j.conectar()
                Text { visible: !senha.text; anchors.verticalCenter: parent.verticalCenter; text: j.chip ? "PIN" : j.p.nova ? "Digite a senha de novo" : "Senha"; font: senha.font; color: Tema.tx50 }
            }
            Item { id: olho; property bool aberto: false; width: 26; height: 26; anchors { right: parent.right; rightMargin: 8; verticalCenter: parent.verticalCenter }
                Traco { anchors.centerIn: parent; nome: olho.aberto ? "olhonao" : "olho"; tamanho: 18; cor: Tema.tx62 }
                Accessible.role: Accessible.Button; Accessible.name: "Mostrar a senha"
                MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: { olho.aberto = !olho.aberto; senha.forceActiveFocus() } } }
        }
        Texto { visible: text !== ""; topPadding: 8; width: parent.width; wrapMode: Text.Wrap; text: j.erro || (Uso.maiusculas && senha.activeFocus ? "O Caps Lock está ligado" : ""); tamanho: 12.5; cor: Tema.escuro ? "#FF8A80" : "#B42318" }
        Item { width: 1; height: 20 }
        Item {
            width: parent.width; height: 34
            Row { anchors.right: parent.right; spacing: 10
                Botao { id: nao; texto: "Agora não"; KeyNavigation.tab: esq.visible ? esq : senha; KeyNavigation.backtab: sim; onClicado: j.cancelar() }
                Botao { id: sim; texto: "Conectar"; tipo: "azul"; KeyNavigation.tab: nao; KeyNavigation.backtab: senha; width: Math.ceil(implicitWidth) + 12; onClicado: j.conectar() } }
            Text { id: esq; visible: j.wifi; anchors.verticalCenter: parent.verticalCenter; property bool certeza: false; property double armou: 0        // (um clique duplo conta como um)
                Timer { interval: 5000; running: esq.certeza; onTriggered: esq.certeza = false }
                Connections { target: senha; function onTextEdited() { esq.certeza = false } }
                KeyNavigation.tab: senha; KeyNavigation.backtab: nao; text: certeza ? "Esquecer mesmo?" : "Esquecer esta rede"; onActiveFocusChanged: if (!activeFocus) certeza = false; font { family: Tema.fonte; pixelSize: 13; weight: 600; underline: maE.containsMouse || (activeFocus && Dialogo.teclado) } color: Tema.escuro ? "#8DB6FF" : "#2A6AE8"
                activeFocusOnTab: visible; Accessible.role: Accessible.Button; Accessible.name: text; Keys.onSpacePressed: maE.clicked(null); Keys.onReturnPressed: maE.clicked(null)
                MouseArea { id: maE; anchors { fill: parent; margins: -6 } hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: if (!esq.certeza) { esq.certeza = true; esq.armou = Date.now() } else if (Date.now() - esq.armou > 700) Dialogo.responder({ ok: false, fazer: "esquecer" }) } }
        }
    }
    Component.onCompleted: senha.forceActiveFocus()
}
