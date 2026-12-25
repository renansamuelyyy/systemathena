import QtQuick
import QtQuick.Window

// Folha por cima da janela (novo alarme, renomear…): escurece o fundo e mostra um cartão no centro.
// Teclado: Esc fecha (como clicar fora) e Enter aperta o botão azul; os vermelhos (apagar de vez) só com o clique.
Item {
    id: f
    property bool aberta: false
    property int largura: 380
    default property alias conteudo: col.data
    signal fora()
    property bool enter: true          // false: nem o botão azul responde ao Enter
    property Item focoAntes: null
    function temFoco() { for (let i = f.Window.activeFocusItem; i; i = i.parent) if (i === f) return true; return false }
    function principal(i) {      // o botão azul que está à vista
        let achado = null
        for (let k = 0; k < i.children.length; ++k) {
            const c = i.children[k]; if (!c.visible) continue
            achado = c instanceof Acao ? (c.ativo && !c.secundario && Qt.colorEqual(c.color, Tema.destaque) ? c : achado) : principal(c) || achado
        }
        return achado
    }
    onAbertaChanged: {
        if (aberta) { focoAntes = f.Window.activeFocusItem; Qt.callLater(() => { if (aberta && !temFoco()) forceActiveFocus() }) }
        else Qt.callLater(() => { if (!aberta && (temFoco() || !f.Window.activeFocusItem) && focoAntes && focoAntes.visible) focoAntes.forceActiveFocus() })
    }
    Keys.onEscapePressed: if (aberta) fora()
    // (num campo de texto quem decide é o campo: ir para o próximo ou confirmar)
    Keys.onReturnPressed: (e) => { const no = !(f.Window.activeFocusItem instanceof TextInput), b = aberta && enter && no ? principal(col) : null; if (b) b.clicado(); else e.accepted = no }
    Keys.onEnterPressed: (e) => Keys.returnPressed(e)
    anchors.fill: parent
    visible: opacity > 0
    opacity: aberta ? 1 : 0
    Behavior on opacity { NumberAnimation { duration: Tema.duracao; easing.type: Easing.OutCubic } }
    Rectangle {
        anchors.fill: parent
        radius: Tema.raioJanela
        color: Tema.escurecer
        MouseArea { anchors.fill: parent; acceptedButtons: Qt.AllButtons; onClicked: f.fora(); onWheel: (w) => {} }
    }
    Rectangle {
        id: cartao
        anchors.centerIn: parent
        width: f.largura
        height: col.implicitHeight + 40
        radius: 16
        color: Tema.card
        border { width: 1; color: Tema.contorno }
        scale: f.aberta ? 1 : .96
        Behavior on scale { NumberAnimation { duration: Tema.duracao; easing.type: Easing.OutCubic } }
        MouseArea { anchors.fill: parent }
        Column { id: col; x: 20; y: 20; width: parent.width - 40; spacing: 12 }
    }
}
