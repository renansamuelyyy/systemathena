import QtQuick

// Linha de cartão. Sem explicação: 46 px de altura. Com explicação: 14 px em cima e embaixo.
// A linha divisória é de meio pixel, na largura toda (como no desenho).
Item {
    id: l
    property string titulo
    property string sub
    property color corSub: Tema.tx2
    property string icone: ""          // quadradinho colorido à esquerda (opcional)
    property color corIcone: "#8E8E93"
    property string iconeApp: ""        // ícone de app do tema (no lugar do quadradinho)
    property int tamIcone: iconeApp ? 28 : 24   // 34: impressoras, aparelhos, redes
    property int recuo: 0               // linhas de dentro de um item aberto (45: alinhadas com o nome dele)
    property bool realcada: false       // fundo azulado (a linha que está sendo mudada ou a escolhida)
    property bool ultima: false
    property bool clicavel: false
    property int espaco: 6
    property int altura: sub ? Math.round(textos.implicitHeight + 28) : 46
    default property alias direita: dir.data
    property alias esquerda: esq.data    // no lugar do título (um botão de texto, por exemplo)
    signal clicado()
    activeFocusOnTab: clicavel
    Accessible.role: clicavel ? Accessible.Button : Accessible.StaticText; Accessible.name: titulo
    Keys.onReturnPressed: if (clicavel) clicado()
    Keys.onSpacePressed: if (clicavel) clicado()
    Rectangle { visible: l.activeFocus; z: 5; anchors { fill: parent; margins: 3 } radius: 11; color: "transparent"; border { width: 2; color: Tema.destaque } }

    width: parent ? parent.width : 0
    height: altura

    // ao passar o mouse: o fundo segue o canto do cartão na primeira e na última linha, por dentro do contorno
    property real canto: 0
    property bool alto: false
    property bool baixo: false
    function verCantos() {
        let c = parent; for (let i = 0; i < 5 && c && !(c.radius > 0); ++i) c = c.parent
        if (!c || !(c.radius > 0) || Math.abs(c.width - width) > 1) { canto = 0; return }
        const y0 = mapToItem(c, 0, 0).y; canto = c.radius - 1; alto = y0 < 1; baixo = y0 + height > c.height - 1
    }
    Rectangle {
        anchors { fill: parent; leftMargin: l.canto > 0 ? 1 : 0; rightMargin: l.canto > 0 ? 1 : 0; topMargin: l.canto > 0 && l.alto ? 1 : 0; bottomMargin: l.canto > 0 && l.baixo ? 1 : 0 }
        color: Tema.passar; visible: l.clicavel && ma.containsMouse
        topLeftRadius: l.alto ? l.canto : 0; topRightRadius: topLeftRadius; bottomLeftRadius: l.baixo ? l.canto : 0; bottomRightRadius: bottomLeftRadius
        onVisibleChanged: if (visible) l.verCantos()
    }

    Rectangle { visible: l.realcada; anchors { fill: parent; margins: 1 } color: Qt.rgba(Tema.destaque.r, Tema.destaque.g, Tema.destaque.b, Tema.escuro ? .14 : .06) }
    Rectangle {
        id: quad
        visible: l.icone !== ""
        anchors { left: parent.left; leftMargin: 16 + l.recuo; verticalCenter: parent.verticalCenter }
        width: l.tamIcone; height: l.tamIcone; radius: Math.round(l.tamIcone / 4)
        color: l.corIcone
        Simbolo { anchors.centerIn: parent; nome: l.icone; tamanho: Math.round(l.tamIcone * .63); cor: "#fff" }
    }
    Image {
        id: app
        visible: l.iconeApp !== ""
        anchors { left: parent.left; leftMargin: 14 + l.recuo; verticalCenter: parent.verticalCenter }
        width: l.tamIcone; height: l.tamIcone
        sourceSize: Qt.size(l.tamIcone * 2, l.tamIcone * 2)
        source: l.iconeApp ? "image://icone/" + l.iconeApp : ""
        asynchronous: true
    }
    Column {
        id: textos
        anchors { left: quad.visible ? quad.right : (app.visible ? app.right : parent.left); leftMargin: quad.visible || app.visible ? (l.tamIcone >= 32 ? 11 : 10) : 16 + l.recuo
                  right: dir.left; rightMargin: 16; verticalCenter: parent.verticalCenter }
        // o Qt põe a Inter ~0,7 px mais baixo que o navegador; medido no desenho: 1 px acima
        anchors.verticalCenterOffset: -1
        Text { width: parent.width; text: l.titulo; wrapMode: Text.Wrap; font { family: Tema.fonte; pixelSize: 13; weight: l.sub ? 500 : 400 } color: Tema.tx }
        Texto { width: parent.width; visible: l.sub !== ""; text: l.sub; wrapMode: Text.Wrap; tamanho: 11.5; cor: l.corSub }
    }
    Row { id: esq; anchors { left: parent.left; leftMargin: 16 + l.recuo; verticalCenter: parent.verticalCenter } spacing: 20 }
    Row {
        id: dir
        anchors { right: parent.right; rightMargin: 16; verticalCenter: parent.verticalCenter }
        spacing: l.espaco
    }
    Rectangle {
        visible: !l.ultima
        anchors { left: parent.left; right: parent.right; bottom: parent.bottom }
        height: 1
        color: Tema.linha
    }
    MouseArea { id: ma; anchors.fill: parent; enabled: l.clicavel; hoverEnabled: true; onClicked: l.clicado(); z: -1 }
}
