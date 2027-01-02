import QtQuick
import QtQuick.Effects

// Menu do botão direito (mesmas medidas do menu da área de trabalho): caixa de cantos 14, 6 px por dentro,
// itens de 30 px (ícone 15, 10 px, texto 13), divisórias de 10,5 px, submenus à direita.
// Item: { texto, icone, acao, apagado, sub: [..], check, cor (bolinha de etiqueta) } ou { separador: true }
Item {
    id: m
    anchors.fill: parent
    z: 1000
    visible: false
    property var itens: []
    property var subItens: []
    property real subY: 0
    // teclado: setas andam, Enter escolhe, → entra no submenu, ← volta, Esc fecha
    property int foco: -1
    property int focoSub: -1
    property Item antes: null

    function abrir(x, y, lista) {
        itens = lista
        subItens = []
        foco = -1; focoSub = -1
        if (!visible) antes = Window.activeFocusItem
        visible = true
        forceActiveFocus()
        Qt.callLater(() => {
            caixa.x = Math.max(8, Math.min(x + 2, m.width - caixa.width - 8))
            caixa.y = Math.max(8, Math.min(y + 2, m.height - caixa.height - 8))
        })
    }
    function fechar() {
        if (!visible) return
        visible = false; subItens = []; foco = -1; focoSub = -1; Uso.folhaFechou = Date.now()       // (o segundo toque de um toque duplo não passa para o que estava atrás)
        if (antes) antes.forceActiveFocus()
        antes = null
    }
    function andar(lista, de, passo) {
        for (let n = 1; n <= lista.length; ++n) {
            const i = (de < 0 ? (passo > 0 ? n - 1 : lista.length - n) : (de + passo * n + lista.length * 2) % lista.length)
            if (!lista[i].separador && !lista[i].apagado) return i
        }
        return -1
    }
    function escolher(it) {
        if (!it || it.apagado || it.separador || it.sub) return
        const a = it.acao
        fechar()
        if (a) a()
    }
    function entrarNoSub() {
        const it = itens[foco]
        if (!it || !it.sub || it.apagado) return
        subY = caixa.y + caixa.alturaDe(foco)
        subItens = it.sub
        focoSub = andar(it.sub, -1, 1)
    }
    Keys.onPressed: (e) => {
        const noSub = focoSub >= 0 && subItens.length > 0
        e.accepted = true
        if (e.key === Qt.Key_Escape) fechar()
        else if (e.key === Qt.Key_Down || e.key === Qt.Key_Up) {
            const p = e.key === Qt.Key_Down ? 1 : -1
            if (noSub) focoSub = andar(subItens, focoSub, p)
            else { subItens = []; foco = andar(itens, foco, p) }
        } else if (e.key === Qt.Key_Right) { if (!noSub) entrarNoSub() }
        else if (e.key === Qt.Key_Left) { if (noSub) { focoSub = -1; subItens = [] } }
        else if (e.key === Qt.Key_Return || e.key === Qt.Key_Enter || e.key === Qt.Key_Space) {
            if (noSub) escolher(subItens[focoSub])
            else if (foco >= 0 && itens[foco].sub) entrarNoSub()
            else if (foco >= 0) escolher(itens[foco])
        }
    }

    MouseArea {
        anchors.fill: parent
        acceptedButtons: Qt.AllButtons
        onPressed: m.fechar()
        onWheel: m.fechar()
    }

    component Caixa: Item {
        id: cx
        property var lista: []
        property bool principal: true
        width: Math.max(principal ? 220 : 190, col.implicitWidth + 12)
        height: Math.round(col.implicitHeight + 12)
        function alturaDe(i) { let h = 0; for (let n = 0; n < i; ++n) h += lista[n].separador ? 10.5 : 30; return h }

        // sombra 0 18px 50px do desenho, no próprio fundo do menu
        Rectangle {
            anchors.fill: parent; radius: 14
            color: Tema.menuFundo
            border { width: 1; color: Tema.contorno }
            layer.enabled: cx.visible
            layer.effect: MultiEffect {
                shadowEnabled: true; shadowVerticalOffset: 18; shadowBlur: 1; blurMax: 50
                shadowColor: Tema.escuro ? Qt.rgba(0, 0, 0, .45) : Qt.rgba(6 / 255, 8 / 255, 18 / 255, .3)
                autoPaddingEnabled: true
            }
        }
        MouseArea { anchors.fill: parent; hoverEnabled: true }

        Column {
            id: col
            x: 6; y: 6
            width: cx.width - 12
            Repeater {
                model: cx.lista
                delegate: Item {
                    id: it
                    required property var modelData
                    required property int index
                    width: col.width
                    height: modelData.separador ? 10.5 : 30
                    implicitWidth: modelData.separador ? 0 : texto.implicitWidth + 35 + (modelData.sub ? 34 : 16)
                    readonly property bool apagado: !!modelData.apagado
                    readonly property bool aceso: !modelData.separador && !apagado && (ma.containsMouse || (cx.principal ? m.foco : m.focoSub) === index || (!!modelData.sub && m.subItens === modelData.sub))
                    readonly property color cor: aceso ? "#FFFFFF" : Tema.tx

                    Rectangle {
                        visible: !!it.modelData.separador
                        x: 10; y: Math.round(it.y + 5) - it.y
                        width: parent.width - 20; height: 1
                        color: Tema.menuLinha
                    }
                    Rectangle {
                        visible: !it.modelData.separador
                        y: Math.round(it.y) - it.y
                        width: parent.width; height: 30
                        radius: 8
                        color: it.aceso ? Tema.destaque : "transparent"
                        opacity: it.apagado ? .4 : 1
                        Simbolo {
                            visible: !!it.modelData.icone || !!it.modelData.check
                            x: 10; y: 8
                            nome: it.modelData.check ? "check" : (it.modelData.icone || "")
                            tamanho: 15
                            cor: it.cor
                            opacity: it.modelData.check ? 1 : .85
                        }
                        Rectangle {
                            visible: !!it.modelData.cor
                            x: 12; y: 10
                            width: 10; height: 10; radius: 5
                            color: it.modelData.cor || "transparent"
                            border { width: it.aceso ? 1.5 : 0; color: "#FFFFFF" }
                        }
                        Text {
                            id: texto
                            x: 35; height: 30
                            width: parent.width - 35 - (it.modelData.sub ? 32 : 10)
                            verticalAlignment: Text.AlignVCenter
                            text: it.modelData.texto || ""
                            elide: Text.ElideRight
                            font { family: Tema.fonte; pixelSize: 13; weight: it.modelData.negrito ? 600 : 400 }
                            color: it.cor
                        }
                        Simbolo {
                            visible: !!it.modelData.sub
                            x: parent.width - 22; y: 9
                            nome: "chevron"; tamanho: 12; cor: it.cor
                        }
                    }
                    MouseArea {
                        id: ma
                        anchors.fill: parent
                        enabled: !it.modelData.separador
                        hoverEnabled: true
                        onContainsMouseChanged: if (containsMouse && !cx.principal) m.focoSub = -1
                                                else if (containsMouse) {
                            m.foco = -1; m.focoSub = -1
                            if (it.modelData.sub && !it.apagado) {
                                const p = it.mapToItem(m, 0, 0)
                                m.subY = p.y - 6
                                m.subItens = it.modelData.sub
                            } else m.subItens = []
                        }
                        onClicked: m.escolher(it.modelData)
                    }
                }
            }
        }
    }

    Caixa { id: caixa; lista: m.itens }
    Caixa {
        id: sub
        principal: false
        lista: m.subItens
        visible: m.subItens.length > 0
        x: caixa.x + caixa.width + 4 + width > m.width - 8 ? caixa.x - width - 4 : caixa.x + caixa.width + 4
        y: Math.max(8, Math.min(m.subY, m.height - height - 8))
    }

    Connections {
        target: Tema
        function onPedirMenu(janela, x, y, lista) { if (janela === m.Window.window) m.abrir(x, y, lista) }
    }
}
