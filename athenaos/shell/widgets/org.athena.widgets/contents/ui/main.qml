import QtQuick
import QtQuick.Layouts
import org.kde.plasma.plasmoid
import org.kde.plasma.core as PlasmaCore

// Widgets da Athena (desenho): grade de 2 colunas, cartões de 158 px, 16 px entre eles; a foto ocupa as 2 colunas.
// Quais cartões aparecem e em que ordem fica nas configurações do widget.
PlasmoidItem {
    id: raiz
    Plasmoid.backgroundHints: PlasmaCore.Types.NoBackground
    preferredRepresentation: fullRepresentation

    readonly property var cartoes: Plasmoid.configuration.cartoes.length ? Plasmoid.configuration.cartoes : ["calendario", "tempo", "lembrancas", "baterias", "lembretes"]
    readonly property var largos: ["lembrancas"]
    // posição de cada cartão na grade
    readonly property var posicoes: {
        let p = [], col = 0, lin = 0
        for (const n of cartoes) {
            const largo = largos.indexOf(n) >= 0
            if (largo && col === 1) { col = 0; lin++ }
            p.push({ nome: n, x: col * 174, y: lin * 174, w: largo ? 332 : 158 })
            if (largo || col === 1) { col = 0; lin++ } else col = 1
        }
        return p
    }

    fullRepresentation: Item {
        id: cheio
        Layout.minimumWidth: 160; Layout.minimumHeight: 160
        Layout.preferredWidth: 400; Layout.preferredHeight: 620

        // o Plasma encaixa os widgets numa grade dele; na primeira vez, guarda quanto falta para o canto do
        // desenho (24, 50). Depois disso, mover o widget no modo de edição move a grade junto.
        function ajustar() {
            if (Plasmoid.configuration.dx >= 0 && Plasmoid.configuration.dy >= 0) return
            const p = cheio.mapToItem(null, 0, 0)
            Plasmoid.configuration.dx = Math.max(0, Math.round(Plasmoid.configuration.alvoX - p.x))
            Plasmoid.configuration.dy = Math.max(0, Math.round(Plasmoid.configuration.alvoY - p.y))
        }
        Timer { interval: 800; running: true; onTriggered: cheio.ajustar() }

        Item {
            x: Math.max(0, Plasmoid.configuration.dx)
            y: Math.max(0, Plasmoid.configuration.dy)
            Repeater {
                model: raiz.posicoes
                delegate: Loader {
                    required property var modelData
                    x: modelData.x; y: modelData.y
                    width: modelData.w; height: 158
                    source: ({ calendario: "Calendario.qml", tempo: "Tempo.qml", lembrancas: "Lembrancas.qml",
                               baterias: "Baterias.qml", lembretes: "Lembretes.qml" })[modelData.nome] || ""
                }
            }
        }
    }
}
