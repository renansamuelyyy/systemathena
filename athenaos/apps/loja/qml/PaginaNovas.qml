import QtQuick

// Atualizações: o sistema e cada app, um a um ou todos
Item {
    id: p
    property var jan
    readonly property alias vista: l
    readonly property var todas: Motor.atualizacoes
    readonly property bool todasAndando: { Motor.mudancas; return todas.length > 0 && todas.every((a) => Motor.estado(a.id).estado !== "") }
    readonly property real soma: todas.reduce((s, a) => s + (a.baixa || 0), 0)
    function quando(d) { if (!d || isNaN(d.getTime())) return ""; const h = new Date(), min = Math.floor((h - d) / 60000); return min < 2 ? "Procurado agora" : min < 60 ? "Procurado há " + min + " minutos" : d.toDateString() === h.toDateString() ? "Procurado hoje às " + Qt.formatTime(d, "hh:mm") : "Procurado em " + Qt.formatDate(d, "d/MM") }
    Component.onCompleted: Motor.procurarAtualizacoes(false)
    Item {
        id: cab
        x: 28; width: parent.width - 56; height: 84
        Text { y: 2; text: "Atualizações"; font { family: Tema.fonte; pixelSize: 32; weight: 700; letterSpacing: -.9 } color: Tema.tx }
        Texto { y: 45; tamanho: 14; cor: Motor.erroAoProcurar ? (Tema.escuro ? "#FF9A8F" : "#C2341F") : Tema.tx62; text: Motor.procurando ? "Procurando…" : Motor.erroAoProcurar ? Motor.erroAoProcurar : Motor.esperandoRede ? "Esperando uma rede sem limite. Para usar esta mesmo, toque em Procurar de novo" : p.quando(Motor.procurouEm) + (p.soma > 0 ? ", " + Formato.memoria(p.soma) + " para baixar" : "") }
        Row { anchors.right: parent.right; y: 8; spacing: 10
            Pilula { texto: "Procurar de novo"; ativo: !Motor.procurando; onClicado: Motor.procurarAtualizacoes(true) }
            Pilula { visible: p.todas.length > 1; forte: true; texto: "Atualizar tudo"; ativo: !p.todasAndando; onClicado: Motor.atualizarTudo() } }
    }
    Rectangle {
        id: re
        visible: Motor.pedeReiniciar; anchors { left: parent.left; right: parent.right; leftMargin: 28; rightMargin: 28; top: cab.bottom } height: visible ? 54 : 0; radius: 16; color: Tema.escuro ? Qt.rgba(1, 1, 1, .06) : "#F1F5FE"
        Texto { x: 18; anchors.verticalCenter: parent.verticalCenter; text: "Reinicie o computador para terminar de atualizar o sistema"; tamanho: 13.5 }
        Pilula { anchors { right: parent.right; rightMargin: 12; verticalCenter: parent.verticalCenter } texto: "Reiniciar…"; onClicado: Motor.reiniciar() }
    }
    ListView {
        id: l
        anchors { left: parent.left; right: parent.right; top: re.bottom; topMargin: re.visible ? 14 : 0; bottom: parent.bottom } leftMargin: 28; bottomMargin: 20; clip: true; boundsBehavior: Flickable.StopAtBounds; model: p.todas
        delegate: Item {
            id: li
            required property var modelData
            property bool aberta: false
            readonly property var e: { Motor.pulso; Motor.mudancas; return Motor.estado(modelData.id) }
            width: l.width - 56; height: 72 + (aberta ? nv.implicitHeight + 14 : 0); clip: true
            Rectangle { width: parent.width; height: 1; color: Tema.linha6 }
            IconeApp { id: ic; visible: li.modelData.tipo !== "bases"; lado: 46; y: 13; origem: li.modelData.icone }
            Rectangle { visible: li.modelData.tipo === "bases"; x: 2; y: 15; width: 42; height: 42; radius: 11; color: Tema.escuro ? "#3A3D49" : "#E3E5EB"; Traco { anchors.centerIn: parent; nome: "engre"; tamanho: 24; cor: Tema.tx62 } }
            Column { anchors { left: ic.right; leftMargin: 14; right: tm.left; rightMargin: 16 } y: 16; spacing: 3
                Texto { width: parent.width; text: li.modelData.nome; tamanho: 14.5; peso: 600; elide: Text.ElideRight }
                Row { spacing: 10; Texto { tamanho: 13; cor: li.e.erro ? (Tema.escuro ? "#FF9A8F" : "#C2341F") : Tema.tx62; text: li.e.erro ? li.e.erro : li.modelData.sub } Texto { visible: !!li.modelData.novidades; text: li.aberta ? "Esconder" : "O que mudou"; tamanho: 13; peso: 500; cor: Tema.escuro ? "#8FB6FF" : "#1F5FD6"; MouseArea { anchors { fill: parent; margins: -5 } cursorShape: Qt.PointingHandCursor; onClicked: li.aberta = !li.aberta } } } }
            Texto { id: tm; anchors { right: bt.left; rightMargin: 24 } y: 28; text: li.modelData.baixa > 100000 ? Formato.memoria(li.modelData.baixa) : ""; tamanho: 13; cor: Tema.tx62; recursos: ({ "tnum": 1 }) }
            Item { id: bt; anchors.right: parent.right; y: 21; width: li.e.estado ? an.width : pi.width; height: 30
                Pilula { id: pi; visible: li.e.estado === ""; texto: li.e.erro ? "Tentar de novo" : "Atualizar"; azul: true; onClicado: Motor.atualizar(li.modelData.id) }
                BotaoLoja { id: an; visible: li.e.estado !== ""; anchors.right: parent.right; app: li.modelData.id } }
            Texto { id: nv; visible: li.aberta; x: 60; y: 70; width: parent.width - 180; text: li.modelData.novidades || ""; wrapMode: Text.WordWrap; tamanho: 13.5; alturaLinha: 20; cor: Tema.tx }
        }
        Rolagem { alvo: l }
    }
    Column { visible: p.todas.length === 0 && !Motor.procurando && !Motor.erroAoProcurar && !Motor.esperandoRede; anchors.centerIn: parent; anchors.verticalCenterOffset: -30; spacing: 10; Rectangle { anchors.horizontalCenter: parent.horizontalCenter; width: 64; height: 64; radius: 32; color: Tema.escuro ? Qt.rgba(.37, .82, .56, .16) : "#E4F4EA"; Traco { anchors.centerIn: parent; nome: "check"; tamanho: 32; grossura: 2; cor: Tema.escuro ? "#5FD08F" : "#1E8E4E" } } Texto { anchors.horizontalCenter: parent.horizontalCenter; text: "Tudo em dia"; tamanho: 20; peso: 700 } }
}
