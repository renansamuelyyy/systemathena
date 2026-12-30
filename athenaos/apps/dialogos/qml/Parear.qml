import QtQuick

// Parear um aparelho Bluetooth (desenho 17). Quem pergunta é o Bluetooth do sistema, pela barra (shell/barra/parear.h):
//   confere: os dois lados mostram o mesmo número?     digite: o código para digitar no teclado novo, que acende conforme se digita
//   pin: o código de um aparelho antigo                aceita: o outro lado começou e não tem código
//   conecta: aparelho já pareado que quer se conectar
SobreTudo {
    id: j
    readonly property var p: Dialogo.pedido
    readonly property string que: p.que || "confere"
    readonly property string quem: p.nome || ""
    readonly property string o: quem ? Dialogo.artigo(quem, true) : "Um aparelho"        // "O Galaxy do Renan"
    readonly property string dele: quem ? Dialogo.artigo(quem, false).replace(/^a /, "da ").replace(/^o /, "do ") : "do aparelho"
    readonly property bool dois: que !== "digite"
    readonly property string codigo: String(p.codigo || "")
    larguraCartao: 356; alturaCartao: Math.max(que === "aceita" ? 256 : que === "conecta" ? 288 : 372, topo.implicitHeight + 48 + 36 + (que === "aceita" ? 24 : que === "conecta" ? 64 : 116))
    escuro: .2
    title: t.text
    onCancelar: Dialogo.responder({ ok: false })
    function sim() {
        if (!pronta) return
        if (que === "pin") { if (!pin.text) { pin.forceActiveFocus(); return } Dialogo.responder({ ok: true, valor: pin.text }) }
        else Dialogo.responder({ ok: true, sempre: que === "conecta" && marca.marcada })
    }
    Column {
        id: topo
        width: parent.width
        Aparelho { tipo: j.p.tipo || "bt" }
        Item { width: 1; height: 16 }
        Text { id: t; width: parent.width; textFormat: Text.PlainText; wrapMode: Text.Wrap; maximumLineCount: 3; elide: Text.ElideRight; font { family: Tema.fonte; pointSize: 12.375; weight: 650 } lineHeight: 21; lineHeightMode: Text.FixedHeight; color: Tema.tx
            text: j.que === "confere" ? j.o + " mostra este código?" : j.que === "digite" ? "Digite este código " + (j.p.tipo === "teclado" || !j.quem ? "no teclado novo" : "n" + j.dele.slice(1))
                  : j.que === "pin" ? "Qual é o código " + j.dele + "?" : j.que === "aceita" ? j.o + " quer parear" : j.o + " quer se conectar" }
        Item { width: 1; height: 6 }
        Texto { width: parent.width; wrapMode: Text.Wrap; tamanho: 13.5; alturaLinha: 20; cor: Tema.tx62
            text: j.que === "confere" ? "Só confirme se os números forem os mesmos" : j.que === "digite" ? "Depois aperte Enter nele" + (j.p.acende ? ". Os números acendem conforme você digita" : "")
                  : j.que === "pin" ? (j.p.numero ? "É o número que aparece nele" : "Aparelhos antigos pedem um número para parear")
                  : j.que === "aceita" ? "Só aceite se foi você que começou, no outro aparelho" : "Ele já foi pareado com este computador" }
    }
    Item {
        anchors { left: parent.left; right: parent.right; top: topo.bottom; bottom: botoes.top }
        // os dois lados mostram este número
        Row { visible: j.que === "confere"; anchors.centerIn: parent; spacing: 16
            Accessible.role: Accessible.StaticText; Accessible.name: "Código " + j.codigo
            Repeater { model: j.que !== "confere" ? [] : j.codigo.length === 6 ? [j.codigo.slice(0, 3), j.codigo.slice(3)] : [j.codigo]
                delegate: Text { required property string modelData; text: modelData; font { family: Tema.fonte; pixelSize: 44; weight: 650; letterSpacing: 3; features: ({ "tnum": 1 }) } color: Tema.tx } } }
        // as teclas a digitar
        Row {
            id: teclas
            readonly property int n: j.codigo.length
            readonly property real lado: Math.min(42, (parent.width - 5 * (n - 1)) / Math.max(1, n))
            visible: j.que === "digite"; anchors.centerIn: parent; spacing: n > 1 ? Math.min(11.2, (parent.width - lado * n) / (n - 1)) : 0
            Accessible.role: Accessible.StaticText; Accessible.name: "Código " + j.codigo + (Dialogo.digitados > 0 ? ", " + Dialogo.digitados + " já digitados" : "")
            Repeater { model: j.que === "digite" ? teclas.n : 0
                delegate: Item {
                    id: k
                    required property int index
                    readonly property bool feito: index < Dialogo.digitados
                    width: teclas.lado; height: 46
                    Rectangle { y: 1.5; width: parent.width; height: 46; radius: 10; visible: !k.feito; color: Tema.escuro ? Qt.rgba(0, 0, 0, .35) : Qt.rgba(0, 0, 0, .12) }
                    Rectangle { width: parent.width; height: 46; radius: 10; color: k.feito ? (Tema.escuro ? "#263556" : "#E4ECFE") : Tema.escuro ? "#343742" : "#F3F4F7"
                        border { width: k.feito ? 1.5 : 1; color: k.feito ? Tema.destaque : Tema.escuro ? Qt.rgba(1, 1, 1, .1) : Qt.rgba(0, 0, 0, .09) }
                        Behavior on color { ColorAnimation { duration: 120 } }
                        Text { anchors.centerIn: parent; text: j.codigo[k.index] || ""; font { family: Tema.fonte; pixelSize: k.width < 30 ? 15 : 21; weight: 650; features: ({ "tnum": 1 }) } color: k.feito ? (Tema.escuro ? "#8DB6FF" : "#2A6AE8") : Tema.tx } }
                } }
        }
        // o código do aparelho antigo
        Column { visible: j.que === "pin"; anchors.verticalCenter: parent.verticalCenter; width: parent.width; spacing: 10
            Rectangle { width: parent.width; height: 46; radius: 11; color: Tema.escuro ? "#15171D" : "#FFFFFF"; border { width: pin.activeFocus ? 2 : 1; color: pin.activeFocus ? Tema.destaque : Tema.escuro ? Qt.rgba(1, 1, 1, .16) : Qt.rgba(0, 0, 0, .14) }
                TextInput { activeFocusOnTab: true; id: pin; anchors { fill: parent; margins: 6 } horizontalAlignment: TextInput.AlignHCenter; verticalAlignment: TextInput.AlignVCenter; clip: true; maximumLength: j.p.numero ? 6 : 16
                    text: j.p.numero ? "" : "0000"; validator: RegularExpressionValidator { regularExpression: j.p.numero ? /[0-9]*/ : /[ -~]*/ }
                    inputMethodHints: Qt.ImhNoPredictiveText | Qt.ImhNoAutoUppercase | (j.p.numero ? Qt.ImhDigitsOnly : 0)
                    font { family: Tema.fonte; pixelSize: 21; weight: 600; letterSpacing: 6 } color: Tema.tx; selectionColor: Tema.destaque; selectedTextColor: "#FFFFFF"
                    Accessible.name: "Código do aparelho"; onAccepted: j.sim() } }
            Texto { visible: !j.p.numero; width: parent.width; horizontalAlignment: Text.AlignHCenter; text: "Costuma ser 0000 ou 1234, ou vem no manual"; tamanho: 12.5; cor: Tema.tx62 } }
        Marca { id: marca; visible: j.que === "conecta"; anchors.verticalCenter: parent.verticalCenter; texto: "Deixar sempre, sem perguntar"; onClicado: marcada = !marcada }
    }
    Row { id: botoes; spacing: 10; width: parent.width; anchors.bottom: parent.bottom
        Botao { id: nao; width: j.dois ? (parent.width - 10) / 2 : parent.width; height: 36; texto: j.que === "confere" ? "Não é esse" : j.que === "aceita" ? "Recusar" : j.que === "conecta" ? "Agora não" : "Cancelar"; onClicado: if (j.pronta) j.cancelar() }
        Botao { visible: j.dois; width: (parent.width - 10) / 2; height: 36; tipo: "azul"; texto: j.que === "confere" ? "É esse" : j.que === "conecta" ? "Deixar" : "Parear"; onClicado: j.sim() } }
    Component.onCompleted: { mostrar(); if (que === "pin") { pin.forceActiveFocus(); pin.selectAll() } else nao.forceActiveFocus() }        // Enter sem querer não confirma nada
}
