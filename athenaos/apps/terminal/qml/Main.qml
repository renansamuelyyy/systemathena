import QtQuick
import QtQml

// Todas as janelas no mesmo programa
QtObject {
    id: raiz
    property ListModel lista: ListModel {}
    property Instantiator janelas: Instantiator { model: raiz.lista; delegate: JanelaTerminal { required property string pedido; required property int numero; primeiro: JSON.parse(pedido); onFoi: Qt.callLater(raiz.tirar, numero); onOutra: (p) => raiz.nova([p]) } }
    property int conta: 0
    function nova(p) { lista.append({ pedido: JSON.stringify(p), numero: ++conta }) }
    function tirar(n) { for (let i = 0; i < lista.count; ++i) if (lista.get(i).numero === n) { lista.remove(i); return } }
    property Connections c: Connections { target: Unica; function onPediu(p) { raiz.nova(p); Unica.trazer(raiz.janelas.objectAt(raiz.janelas.count - 1)) } }
    Component.onCompleted: nova(pedidoInicial)
}
