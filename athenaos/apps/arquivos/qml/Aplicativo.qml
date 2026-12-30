import QtQml
import QtQuick

// Raiz do app: cada pedido (ícone da doca, "mostrar na pasta", Ctrl+N) abre uma janela nova.
// O app termina quando a última janela fecha.
QtObject {
    id: app
    property var janelas: []

    property Binding temaEscuro: Binding { target: Tema; property: "escuro"; value: Sistema.escuro }
    property Binding temaDestaque: Binding { target: Tema; property: "destaque"; value: Sistema.destaque }

    property Component modelo: Component { JanelaArquivos {} }

    function abrir(url, selecionar, especial) {
        const j = modelo.createObject(null, { inicial: url, selecionarInicial: selecionar || [], especialInicial: Number(especial) || 0 })
        if (!j) return
        janelas.push(j)
        j.closing.connect((e) => {
            if (!e.accepted) return            // (uma folha com algo escrito segurou a janela)
            janelas = janelas.filter(x => x !== j)
            Qt.callLater(() => j.destroy())
        })
        j.novaJanelaPedida.connect((u) => app.abrir(u, []))
        j.show()
        j.raise()
        j.requestActivate()
    }

    // Informações de um item ou de vários; pedir de novo o que já está aberto só traz a janela para a frente
    property Component modeloInfo: Component { Informacoes {} }
    property var infos: []
    function informar(urls) {
        const k = urls.map(String).sort().join("\n"), ja = infos.find(j => j.chave === k)
        if (ja) { ja.janela.show(); ja.janela.raise(); ja.janela.requestActivate(); return }
        const j = modeloInfo.createObject(null, { itens: urls })
        if (!j) return
        infos.push({ chave: k, janela: j })
        j.closing.connect(() => { infos = infos.filter(x => x.janela !== j); Qt.callLater(() => j.destroy()) })
        j.show(); j.raise(); j.requestActivate()
    }

    property Connections pedidos: Connections {
        target: Sistema
        function onNovaJanela(url, selecionar, especial) { app.abrir(url, selecionar, especial) }
        function onInformacoes(urls) { app.informar(urls) }
    }
}
