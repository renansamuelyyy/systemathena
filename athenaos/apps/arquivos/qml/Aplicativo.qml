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
        const j = modelo.createObject(null, { inicial: url, selecionarInicial: selecionar || [], especialInicial: !!especial })
        if (!j) return
        janelas.push(j)
        j.closing.connect(() => {
            janelas = janelas.filter(x => x !== j)
            Qt.callLater(() => j.destroy())
        })
        j.novaJanelaPedida.connect((u) => app.abrir(u, []))
        j.show()
        j.raise()
        j.requestActivate()
    }

    property Connections pedidos: Connections {
        target: Sistema
        function onNovaJanela(url, selecionar, especial) { app.abrir(url, selecionar, especial) }
    }
}
