import QtQuick
import QtQuick.Window

// 4. Abrir um arquivo (ou escolher uma pasta)
Caixa {
    id: j
    raio: 22; folga: 0; vidro: false
    width: Math.min(1140, Math.max(minimumWidth, Screen.width - 80)); height: Math.min(700, Math.max(minimumHeight, Screen.height - 172))
    minimumWidth: 760; minimumHeight: 460
    title: Dialogo.pedido.titulo || "Abrir"
    readonly property var p: Dialogo.pedido
    readonly property var app: Aplicativos.app(p.app || "")
    readonly property var oQue: Escolher.oQue(p.filtros && p.filtros.length ? [p.filtros[p.filtroAtual || 0]] : [], !!p.soPasta, !!p.varios)
    onCancelar: Dialogo.responder({ ok: false })
    escPreso: sel.janelinha
    porDentro: sel.menuAberto
    Seletor {
        id: sel
        anchors.fill: parent
        varios: !!j.p.varios; soPasta: !!j.p.soPasta
        filtros: j.p.filtros || []; filtroAtual: j.p.filtroAtual || 0; escolhas: j.p.escolhas || []
        aceitar: Escolher.rotulo(j.p.aceitar || "", soPasta ? "Escolher" : "Abrir"); tipo: j.oQue.tipo
        icone: j.app.icone || ""
        frase: {
            const v = j.p.varios, n = j.p.salvarVarios
            const quem = j.app.o || ""
            if (n) return quem ? quem + " quer guardar " + n + " arquivos. Escolha a pasta" : "Escolha a pasta para guardar " + n + " arquivos"
            const quer = quem ? quem + " quer " + j.oQue.frase : v ? "Escolha " + j.oQue.frase : "Escolha " + j.oQue.frase
            if (!quem || !j.app.isolado) return quer
            const ele = quem.startsWith("A ") ? "Ela" : "Ele"
            return quer + ". " + ele + (j.p.soPasta ? " só vê a pasta que você escolher" : v ? " só vê o que você escolher" : " só vê o arquivo que você escolher")
        }
        onPronto: (c) => { if (!j.p.pasta || j.p.pasta !== aqui) Dialogo.lembrar("Abrir", "pasta " + j.oQue.tipo, aqui); Dialogo.responder({ ok: true, arquivos: c, filtro: filtroAtual, escolhas: j.todas() }) }
        onCancelado: j.cancelar()
    }
    function todas() { const r = {}; for (const e of (p.escolhas || [])) r[e.id] = sel.respostas[e.id] !== undefined ? sel.respostas[e.id] : (e.inicial || (e.opcoes.length ? e.opcoes[0].id : "false")); return r }
    Component.onCompleted: sel.comecar(Escolher.inicial(p.pasta && p.pasta !== Escolher.casa() ? p.pasta : Dialogo.lembrado("Abrir", "pasta " + oQue.tipo, ""), oQue.tipo), "")
}
