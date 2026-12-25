import QtQuick
import QtQml

// Uma janela para cada PDF, todas no mesmo programa (gasta bem menos memória que abrir o leitor várias vezes)
QtObject {
    id: raiz
    property Instantiator janelas: Instantiator { model: Leitor.janelas; delegate: JanelaLeitor { required property var documento; doc: documento } }
    property Connections c: Connections { target: Unica; function onPediu(p) { if (p.length) Leitor.abrir(p); else if (raiz.janelas.count) Unica.trazer(raiz.janelas.objectAt(raiz.janelas.count - 1)); else Leitor.vazia() } }
}
