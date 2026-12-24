import QtQuick

// 6. App que parou de responder (chamado pelo KWin; se o app voltar, o próprio KWin fecha este aviso)
Caixa {
    id: j
    width: 470; altura: col.implicitHeight + 48
    minimumWidth: width; maximumWidth: width
    title: "Parou de responder"
    readonly property var p: Dialogo.pedido
    readonly property var app: { const a = Aplicativos.app(p.app || ""); return a.nome ? a : Dialogo.appDoProcesso(p.pid || 0) }
    readonly property string quem: app.o || "A janela “" + (p.janela || "sem nome") + "”"
    readonly property bool ela: quem.startsWith("A ")
    onCancelar: Dialogo.responder({ ok: false })
    property bool fechando: false
    Column {
        id: col
        width: parent.width
        Row {
            width: parent.width; spacing: 16
            Item { width: 54; height: 54; Image { x: -4; y: -4; width: 62; height: 62; sourceSize: Qt.size(124, 124); source: "image://icone/" + (j.app.icone || "application-x-executable") } }
            Cab { width: parent.width - 70; titulo: j.quem + " parou de responder"; texto: j.ela ? "Ela pode voltar sozinha. Se fechar agora, o que não foi salvo nela se perde" : "Ele pode voltar sozinho. Se fechar agora, o que não foi salvo nele se perde" }
        }
        Item { width: 1; height: 20 }
        Dois { id: bt; width: parent.width; um: j.fechando ? "Fechando…" : "Fechar mesmo assim"; dois: "Esperar"; onPrimeiro: { if (j.fechando) return; j.fechando = true; Dialogo.matar(j.p.pid) } onSegundo: Dialogo.responder({ ok: false }) }
    }
    Component.onCompleted: bt.botaoDois.forceActiveFocus()
}
