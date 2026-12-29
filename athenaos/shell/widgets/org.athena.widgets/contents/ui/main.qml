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
            else if (id === "tirar" && l) { const r = raiz.cartoes.filter((n) => n !== l.modelData); Plasmoid.configuration.cartoes = r.length ? r : ["nenhum"] }
            else if (id === "hora") Plasmoid.configuration.relogio = ""
            else rodar.connectSource(id === "compromisso" ? "athena-calendario --novo" : id === "mensagens" ? "athena-mensagens" : "athena-configuracoes --pagina widgets")
        }
    }

    fullRepresentation: Item {
        id: cheio
        Layout.minimumWidth: 160; Layout.minimumHeight: 160
        Layout.preferredWidth: 400; Layout.preferredHeight: 620

        // O Plasma guarda o widget numa caixa e encaixa a caixa numa grade dele. Aqui a caixa segue os cartões: cresce, diminui e muda de
        // lado sem ser refeita (refazer deixava o lugar antigo ocupado, e o bloco ia parar no meio da tela ou fora dela).
        readonly property bool direita: Plasmoid.configuration.alvoX > Screen.width / 2
        readonly property real larguraToda: raiz.posicoes.reduce((m, p) => Math.max(m, p.x + p.w), 158)
        readonly property real alturaToda: raiz.posicoes.reduce((m, p) => Math.max(m, p.y + 158), 158)
        readonly property real cantoX: direita ? Screen.width - 24 - (larguraToda > 340 ? larguraToda : 332) : 24
        readonly property real cantoY: 50
        function caixa() { let i = cheio.parent; for (let n = 0; i && n < 12; ++n, i = i.parent) if (i.layout && i.applet !== undefined && i.layout.positionItem) return i; return null }
        property var dela: null            // a caixa
        property point base                // onde começa o lugar das caixas, na tela
        function encaixar() {
            const c = caixa(); if (!c) return
            base = c.parent.mapToItem(null, 0, 0); dela = c
            const x = Math.max(0, cantoX - 20 - base.x), y = Math.max(0, cantoY - 46 - base.y), w = Math.min(c.parent.width - x, larguraToda + 44), h = Math.min(c.parent.height - y, alturaToda + 78)
            if (Math.abs(c.x - x) < 17 && Math.abs(c.y - y) < 17 && Math.abs(c.width - w) < 17 && Math.abs(c.height - h) < 17) return
            c.layout.releaseSpace(c); c.x = x; c.y = y; c.width = w; c.height = h; assenta.restart()
        }
        // a caixa vai para o lugar numa animação do Plasma (os cartões não acompanham: ficam presos ao canto); só depois dela o lugar é guardado
        Timer { id: assenta; interval: 500; onTriggered: { const c = cheio.dela; if (!c) return; c.layout.positionItem(c); c.layout.save() } }
        readonly property string medida: [cantoX, larguraToda, alturaToda].join()
        onMedidaChanged: encaixa.restart()
        Timer { id: encaixa; interval: 60; onTriggered: { cheio.encaixar(); confere.restart() } }
        Timer { id: confere; interval: 900; running: true; onTriggered: cheio.encaixar() }
        // ao entrar, a área de trabalho ainda está se arrumando: a barra chega e empurra tudo depois da primeira medida.
        // Mede de novo sempre que o lugar das caixas muda, e mais algumas vezes no começo, que num PC lento demora
        Connections { target: cheio.dela ? cheio.dela.parent : null; function onXChanged() { encaixa.restart() } function onYChanged() { encaixa.restart() } function onWidthChanged() { encaixa.restart() } function onHeightChanged() { encaixa.restart() } }
        Connections { target: cheio.dela && cheio.dela.parent ? cheio.dela.parent.parent : null; function onXChanged() { encaixa.restart() } function onYChanged() { encaixa.restart() } function onWidthChanged() { encaixa.restart() } function onHeightChanged() { encaixa.restart() } }
        Timer { property int vez: 0; interval: 4000 * (vez + 1); running: vez < 5; repeat: true; onTriggered: { ++vez; cheio.encaixar() } }

        Item {
            x: cheio.dela ? Math.round(cheio.cantoX - cheio.base.x - cheio.dela.x) : Math.max(0, Plasmoid.configuration.dx)
            y: cheio.dela ? Math.round(cheio.cantoY - cheio.base.y - cheio.dela.y) : Math.max(0, Plasmoid.configuration.dy)
            Repeater {
                model: Object.keys(Grade.todos)           // um lugar para cada tipo: mexer num cartão não monta os outros de novo
                delegate: Loader {
                    id: lugarDoCartao
                    required property string modelData
                    readonly property var lugar: raiz.posicoes.find((p) => p.nome === modelData) || null
                    property var ultimo: ({ x: 0, y: 0, w: 158 })
                    onLugarChanged: if (lugar) ultimo = lugar
                    active: !!lugar; visible: active
                    x: ultimo.x; y: ultimo.y; width: ultimo.w; height: 158
                    Behavior on x { enabled: lugarDoCartao.status === Loader.Ready; NumberAnimation { duration: 200; easing.type: Easing.OutCubic } }
                    Behavior on y { enabled: lugarDoCartao.status === Loader.Ready; NumberAnimation { duration: 200; easing.type: Easing.OutCubic } }
                    Component.onCompleted: setSource(Grade.todos[modelData].arquivo, { conf: Plasmoid.configuration })
                    MouseArea {
                        anchors.fill: parent; acceptedButtons: Qt.RightButton; z: 10
                        onClicked: (e) => {
                            raiz.clicado = lugarDoCartao; const n = lugarDoCartao.modelData, dela = raiz.proprias[n]
                            menuCartao.abrirEm(lugarDoCartao, e.x, e.y, (dela ? [dela] : []).concat(n === "relogio" && Plasmoid.configuration.relogio ? [{ id: "hora", texto: "Hora daqui", desenho: "reinicia" }] : [])
                                               .concat([{ id: "tirar", texto: "Tirar este widget", desenho: "tirar" }, "-", { id: "widgets", texto: "Widgets…", desenho: "cartoes" }]))
                        }
                    }
                }
            }
        }
    }
}
