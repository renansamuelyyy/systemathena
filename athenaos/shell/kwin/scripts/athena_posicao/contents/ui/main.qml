import QtQuick
import org.kde.kwin

// Os apps da Athena abrem onde o desenho mostra: centralizados na largura e com o centro um pouco acima do
// meio da tela (no desenho de 1920 × 1080, as Configurações, Mensagens, Gráfico, Relógio e Gravador ficam em 430, 140 e o
// Arquivos em 440, 150).
// Só na primeira vez que a janela aparece; depois a pessoa leva a janela para onde quiser. Outra janela do
// mesmo app no mesmo lugar abre 26 px para baixo e para a direita (em cascata), para não esconder a primeira.
Item {
    readonly property var acima: ({ "athena-configuracoes": 50, "athena-arquivos": 54, "athena-mensagens": 50, "athena-grafico": 50,
                                    "athena-relogio": 50, "athena-gravador": 50, "athena-unidades": 50, "athena-criptografia": 50,
                                    "athena-mapas": 50, "athena-fotos": 50 })
    Connections {
        target: Workspace
        function onWindowAdded(w) {
            if (!w || !w.normalWindow) return
            const classe = String(w.resourceClass)
            if (!(classe in acima)) return
            const tela = w.output ? w.output.geometry : Workspace.virtualScreenGeometry
            const g = w.frameGeometry
            let x = Math.round(tela.x + (tela.width - g.width) / 2)
            let y = Math.round(tela.y + (tela.height - g.height) / 2 - acima[classe])
            const outras = Workspace.stackingOrder.filter(o => o !== w && String(o.resourceClass) === classe && !o.minimized)
            for (let i = 0; i < 12 && outras.some(o => Math.abs(o.frameGeometry.x - x) < 4 && Math.abs(o.frameGeometry.y - y) < 4); ++i) {
                x += 26; y += 26
            }
            w.frameGeometry = Qt.rect(x, y, g.width, g.height)
        }
    }
}
