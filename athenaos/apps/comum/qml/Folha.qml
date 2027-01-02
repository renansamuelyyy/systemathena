import QtQuick
import QtQuick.Window

// Folha por cima da janela (novo alarme, renomear…): escurece o fundo e mostra um cartão no centro.
// Teclado: Esc faz o mesmo que clicar fora e Enter aperta o botão azul; os vermelhos (apagar de vez) só com o clique.
Item {
    id: f
    property bool aberta: false
    property int largura: 380
    default property alias conteudo: col.data
    signal fora()
    readonly property bool veu: true                // (a moldura deixa os botões da janela por cima)
    // Clique fora fecha. Com algo escrito, o primeiro clique só treme (um clique torto não joga nada fora) e um segundo fecha,
    // mas só depois que o tremor acabou: um clique duplo conta como um.
    // As folhas que avisam ao sair (avisaAoSair: compromisso, alarme) fecham no primeiro, e voltar() abre de novo com tudo no lugar.
    property bool avisaAoSair: false
    property string escritoAntes: ""
    property double tremeu: 0
    property string tremeuCom: ""                   // voltou a escrever depois do tremor: o aviso começa de novo
    property var mudou: () => textos(col) !== escritoAntes
    function textos(i) { let t = ""; for (let k = 0; k < i.children.length; ++k) { const c = i.children[k]; if (c.semPerda === true) continue; t += (c instanceof TextInput || c instanceof TextEdit) && !c.readOnly ? (c.text ? c.text + "\u0001" : "") : textos(c) } return t }
    signal saiuSemGuardar()
    function sair() { const m = f.mudou(), w = f.Window.window; aberta = false; if (m) { if (w && w.folhaSaiu !== undefined) w.folhaSaiu = Date.now(); saiuSemGuardar() } }        // (folhaSaiu: um X logo depois não leva o app junto, com o "Voltar")
    function voltar() { aberta = true }
    property double abriuEm: 0                       // o segundo clique de quem abriu a folha com um clique duplo não a fecha
    readonly property int firme: 450
    property var chave: () => textos(col)            // o que muda quando a pessoa continua (numa folha de desenho, os traços)
    function insistiu() { const d = Date.now() - tremeu, igual = chave() === tremeuCom; if (igual && d > 700 && d < 5000) return true; if (!igual || d >= 5000) { tremeu = Date.now(); tremeuCom = chave(); tremida.restart() } return false }
    function desistir() { if (Date.now() - abriuEm > firme && (avisaAoSair || !mudou() || insistiu())) fora() }
    // fecharam a janela com a folha aberta: pode?
    function podeSair() { if (Date.now() - abriuEm < firme) return false; if (!f.mudou()) return true; if (avisaAoSair) { sair(); return false } return insistiu() }
    enabled: aberta                                 // sumindo, não vale mais: dois cliques em "Salvar" criavam dois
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
        if (aberta) { tremeu = 0; abriuEm = Date.now(); Qt.callLater(() => escritoAntes = textos(col)); focoAntes = f.Window.activeFocusItem; Qt.callLater(() => { if (aberta && !temFoco()) forceActiveFocus() }) }
        else { Uso.folhaFechou = Date.now(); Qt.callLater(() => { if (!aberta && (temFoco() || !f.Window.activeFocusItem) && focoAntes && focoAntes.visible) focoAntes.forceActiveFocus() }) }
    }
    Keys.onEscapePressed: if (aberta) desistir()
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
        MouseArea { anchors.fill: parent; acceptedButtons: Qt.AllButtons; onClicked: f.desistir(); onWheel: (w) => {} }
    }
    Rectangle {
        id: cartao
        anchors.centerIn: parent; anchors.horizontalCenterOffset: desvio
        property real desvio: 0
        SequentialAnimation { id: tremida; loops: 2; NumberAnimation { target: cartao; property: "desvio"; to: -7; duration: 45 } NumberAnimation { target: cartao; property: "desvio"; to: 7; duration: 80 } NumberAnimation { target: cartao; property: "desvio"; to: 0; duration: 45 } }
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
