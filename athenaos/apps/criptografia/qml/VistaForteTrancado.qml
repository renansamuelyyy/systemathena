import QtQuick

// Cofre forte trancado: senha + chave física (ou o código de recuperação)
Column {
    id: v
    property var cofre: null
    property bool comCodigo: false
    property string erro: ""
    property var presentes: []
    property int tentativas: -1
    spacing: 12
    function limpar() { erro = ""; senha.texto = ""; for (const c of caixas.children) if (c.texto !== undefined) c.texto = ""; comCodigo = false }
    function focar() { if (!comCodigo) senha.focar() }
    function destrancar() { if (senha.texto) { erro = ""; Fortes.destrancar(cofre.id, senha.texto); senha.texto = "" } }
    signal usouCodigo(string codigo)
    // SOMENTE TESTE (fotos): a tela do código com uma parte digitada
    function mostrarCodigoDemo() { comCodigo = true; const g = ["7KQ4", "M2XP", "9VDA", "H3"]; for (let i = 0; i < 4; i++) repetidor.itemAt(i).texto = g[i]; repetidor.itemAt(3).focar() }
    function enviarCodigo() { const c = codigoDigitado(); v.usouCodigo(c); erro = ""; Fortes.destrancarComCodigo(cofre.id, c) }
    function codigoDigitado() {
        let c = ""
        for (let i = 0; i < 6; i++) c += (i ? "-" : "") + repetidor.itemAt(i).texto.trim()
        return c
    }
    onCofreChanged: { limpar(); atualizar() }
    function atualizar() {
        if (!cofre) return
        presentes = Fortes.presentes(cofre.id)
        tentativas = Fortes.tentativas(cofre.id)
    }
    Timer { interval: 1500; repeat: true; running: v.visible && !!v.cofre; onTriggered: v.atualizar() }
    Connections {
        target: Fortes
        function onResultado(acao, ok, dado) {
            if (acao === "destrancar" && !ok) { v.erro = dado; v.atualizar(); if (!senha.texto) senha.focar() }
            if (acao === "codigo" && !ok) v.erro = dado
        }
        function onDiscosMudaram() { v.atualizar() }
    }

    Item { width: 1; height: 28 }
    Escudo { anchors.horizontalCenter: parent.horizontalCenter; lado: 96 }
    Text {
        anchors.horizontalCenter: parent.horizontalCenter
        text: v.comCodigo ? "Código de recuperação" : "Cofre forte trancado"
        font { family: Tema.fonte; pixelSize: 20; weight: 700 }
        color: Tema.tx
    }
    Text {
        anchors.horizontalCenter: parent.horizontalCenter
        text: v.comCodigo ? "Digite o código que você anotou no papel." : "Digite a senha e conecte ou encoste a chave física."
        font { family: Tema.fonte; pixelSize: 13 }
        color: Tema.tx2
    }
    Item { width: 1; height: 8 }

    // ── senha + chave
    Column {
        visible: !v.comCodigo
        anchors.horizontalCenter: parent.horizontalCenter
        width: 360
        spacing: 10
        Campo { id: senha; width: parent.width; segredo: true; dica: "Senha do cofre"; onConfirmado: v.destrancar() }
        Rectangle {
            width: parent.width; height: 40; radius: 10
            readonly property bool achou: v.presentes.length > 0
            color: achou ? Qt.rgba(52 / 255, 199 / 255, 89 / 255, .12) : Tema.seg
            Rectangle {
                id: icK
                x: 12; anchors.verticalCenter: parent.verticalCenter
                width: 24; height: 24; radius: 7
                color: parent.achou ? "#34C759" : "#8E8E93"
                Simbolo { anchors.centerIn: parent; nome: v.presentes.length && v.presentes[0].tipo === "pendrive" ? "pendrive" : "chave"; tamanho: 15; cor: "#FFFFFF" }
            }
            Text {
                anchors { left: icK.right; leftMargin: 10; verticalCenter: parent.verticalCenter }
                text: parent.achou ? v.presentes[0].nome + (v.presentes[0].tipo === "fido" ? " conectada" : " encontrado") : "Conecte ou encoste a chave física"
                font { family: Tema.fonte; pixelSize: 13; weight: 500 }
                color: parent.achou ? Tema.tx : Tema.tx2
            }
            Simbolo { visible: parent.achou; anchors { right: parent.right; rightMargin: 12; verticalCenter: parent.verticalCenter } nome: "check"; tamanho: 16; cor: "#34C759" }
        }
        Item {
            width: parent.width; height: 18
            Texto { visible: v.tentativas >= 0; text: v.tentativas === 1 ? "1 tentativa restante" : v.tentativas + " tentativas restantes"; tamanho: 12; cor: v.tentativas <= 1 ? "#FF3B30" : Tema.tx3 }
            Texto {
                anchors.right: parent.right
                text: "Usar código de recuperação"
                tamanho: 12.5; peso: 500; cor: "#3478F6"
                Toque { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: { v.erro = ""; v.comCodigo = true; repetidor.itemAt(0).focar() } }
            }
        }
        Erro { text: v.erro }
        Texto { visible: Fortes.ocupado; text: Fortes.etapa; tamanho: 12.5; cor: Tema.tx2 }
        Botoes {
            Acao { texto: "Destrancar"; ativo: !Fortes.ocupado && senha.texto !== ""; onClicado: v.destrancar() }
        }
    }

    // ── código de recuperação
    Column {
        visible: v.comCodigo
        anchors.horizontalCenter: parent.horizontalCenter
        width: 420
        spacing: 12
        Row {
            id: caixas
            anchors.horizontalCenter: parent.horizontalCenter
            spacing: 6
            Repeater {
                id: repetidor
                model: 6
                delegate: Campo {
                    required property int index
                    width: 62
                    onTextoChanged: {
                        // digitou 4 letras: pula para a próxima caixa; colar o código inteiro também funciona
                        const t = texto.replace(/[\s-]/g, "").toUpperCase()
                        if (t.length > 4 && index === 0) {
                            for (let i = 0; i < 6; i++) repetidor.itemAt(i).texto = t.substr(i * 4, 4)
                            return
                        }
                        if (t.length === 4 && index < 5) repetidor.itemAt(index + 1).focar()
                    }
                    onConfirmado: if (index === 5) v.enviarCodigo()
                }
            }
        }
        Texto {
            width: parent.width
            wrapMode: Text.Wrap
            horizontalAlignment: Text.AlignHCenter
            text: "Depois de abrir, você cria uma senha nova e cadastra as chaves de novo. O código usado deixa de valer e um novo é gerado."
            tamanho: 12; cor: Tema.tx3
        }
        Erro { text: v.erro; horizontalAlignment: Text.AlignHCenter }
        Texto { visible: Fortes.ocupado; anchors.horizontalCenter: parent.horizontalCenter; text: Fortes.etapa; tamanho: 12.5; cor: Tema.tx2 }
        Row {
            anchors.horizontalCenter: parent.horizontalCenter
            spacing: 8
            Acao { secundario: true; texto: "Voltar"; onClicado: { v.erro = ""; v.comCodigo = false; senha.focar() } }
            Acao { texto: "Abrir com o código"; ativo: !Fortes.ocupado; onClicado: v.enviarCodigo() }
        }
    }
}
