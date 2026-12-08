import QtQuick
import org.athena.bloqueio

// Pilha de avisos que chegaram com a tela bloqueada: o mais novo em cima, até 4, 8 px entre eles.
// Quem passa os avisos para cá é a área de trabalho (AvisosBloqueio.qml), pelo athena-bloqueiorc.
Column {
    id: pilha
    required property Item fundo
    spacing: 8
    readonly property real comeco: Sessao.agora() - 2000
    property var lista: []
    property real agora: Sessao.agora()
    function ler() {
        let l = []
        try { l = JSON.parse(String(Sessao.ler("Avisos", "Lista", "[]"))) } catch (e) { l = [] }
        lista = l.filter(a => Number(a.quando) >= comeco).slice(0, 4)
    }
    Connections { target: Sessao; function onMudou(g) { if (g === "Avisos") pilha.ler() } }
    Component.onCompleted: ler()
    Timer { interval: 30000; running: pilha.lista.length > 0; repeat: true; onTriggered: pilha.agora = Sessao.agora() }

    add: Transition {
        NumberAnimation { property: "opacity"; from: 0; to: 1; duration: 260; easing.type: Easing.OutCubic }
        NumberAnimation { property: "scale"; from: .97; to: 1; duration: 320; easing.type: Easing.OutCubic }
    }
    move: Transition { NumberAnimation { property: "y"; duration: 320; easing.type: Easing.OutCubic } }

    Repeater {
        model: pilha.lista
        delegate: Aviso {
            required property var modelData
            fundo: pilha.fundo
            dados: modelData
            agora: pilha.agora
        }
    }
}
