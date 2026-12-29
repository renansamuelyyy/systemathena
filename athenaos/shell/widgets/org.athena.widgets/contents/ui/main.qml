import QtQuick
import QtQuick.Layouts
import org.kde.plasma.plasmoid
import org.kde.plasma.core as PlasmaCore
import org.kde.plasma.plasma5support as P5Support
import org.athena.vidro
import "Grade.js" as Grade

// Widgets da Athena (desenho): grade de 2 colunas, cartões de 158 px, 16 px entre eles; a foto ocupa as 2 colunas.
// Quais cartões aparecem e em que ordem fica nas configurações do widget.
PlasmoidItem {
    id: raiz
    Plasmoid.backgroundHints: PlasmaCore.Types.NoBackground
    preferredRepresentation: fullRepresentation

    readonly property var cartoes: Grade.lista(Plasmoid.configuration.cartoes)
    // quantas linhas cabem entre o alto (50 px) e a doca (100 px)
    readonly property int linhas: Math.floor((Math.max(600, Screen.height) - 150 + 16) / 174)
    readonly property var posicoes: Grade.posicoes(cartoes, linhas)

    // o botão direito num cartão: só opções da Athena (o menu do Plasma tinha "Modo de edição" e "Remover")
    P5Support.DataSource { id: rodar; engine: "executable"; onNewData: (fonte) => disconnectSource(fonte) }
    property var clicado: null         // o cartão do menu
    readonly property var proprias: ({ tempo: { id: "cidade", texto: "Mudar a cidade…", desenho: "lugar" }, relogio: { id: "cidade", texto: "Mudar a cidade…", desenho: "lugar" },
                                       calendario: { id: "compromisso", texto: "Novo compromisso…", desenho: "calendario" }, avisos: { id: "mensagens", texto: "Ver todos os avisos", desenho: "sino" } })
    MenuCurto {
        id: menuCartao
        onEscolhido: (id) => {
            const l = raiz.clicado
            if (id === "cidade" && l && l.item) l.item.abrirTroca()
            else if (id === "tirar" && l) { const r = raiz.cartoes.filter((n) => n !== l.modelData.nome); Plasmoid.configuration.cartoes = r.length ? r : ["nenhum"] }
            else if (id === "hora") Plasmoid.configuration.relogio = ""
            else rodar.connectSource(id === "compromisso" ? "athena-calendario --novo" : id === "mensagens" ? "athena-mensagens" : "athena-configuracoes --pagina widgets")
        }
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
                    id: lugarDoCartao
                    Component.onCompleted: setSource(Grade.todos[modelData.nome].arquivo, { conf: Plasmoid.configuration })
                    MouseArea {
                        anchors.fill: parent; acceptedButtons: Qt.RightButton; z: 10
                        onClicked: (e) => {
                            raiz.clicado = lugarDoCartao; const n = lugarDoCartao.modelData.nome, dela = raiz.proprias[n]
                            menuCartao.abrirEm(lugarDoCartao, e.x, e.y, (dela ? [dela] : []).concat(n === "relogio" && Plasmoid.configuration.relogio ? [{ id: "hora", texto: "Hora daqui", desenho: "reinicia" }] : [])
                                               .concat([{ id: "tirar", texto: "Tirar este widget", desenho: "tirar" }, "-", { id: "widgets", texto: "Widgets…", desenho: "cartoes" }]))
                        }
                    }
                }
            }
        }
    }
}
