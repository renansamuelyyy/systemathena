import QtQuick
import org.kde.kwin

// Os apps da Athena abrem onde o desenho mostra: centralizados na largura e com o centro 50 px acima do meio
// da tela (no desenho de 1920 × 1080, as Configurações ficam em 430, 140). Só na primeira vez que a janela
// aparece; depois a pessoa leva a janela para onde quiser.
Item {
    readonly property var apps: ["athena-configuracoes"]
    Connections {
        target: Workspace
        function onWindowAdded(w) {
            if (!w || !w.normalWindow || apps.indexOf(String(w.resourceClass)) < 0) return
            const tela = w.output ? w.output.geometry : Workspace.virtualScreenGeometry
            const g = w.frameGeometry
            w.frameGeometry = Qt.rect(Math.round(tela.x + (tela.width - g.width) / 2),
                                      Math.round(tela.y + (tela.height - g.height) / 2 - 50), g.width, g.height)
        }
    }
}
