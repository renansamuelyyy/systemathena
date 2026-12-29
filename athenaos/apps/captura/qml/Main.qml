import QtQuick
import QtQuick.Window
import QtQml.Models

// Captura (desenho 26): a tela congela e escurece; o pedaço escolhido fica claro, com alças; a barra tem o que escolher, com o que marcar,
// copiar e guardar. Uma janela por monitor, a escolha vale para um de cada vez.
Item {
    id: est
    property string modo: ["area", "janela", "tela"].indexOf(modoInicial) >= 0 ? modoInicial : "area"
    property string ferramenta: ""               // "" | seta | caneta | quadro | texto | borrao
    property color cor: "#FF3B30"
    property string tela: ""                     // o monitor da escolha
    property rect sel: Qt.rect(0, 0, 0, 0)       // dentro dele, em pixels lógicos
    property string janela: ""                   // a janela escolhida (a foto dela é só dela)
    readonly property bool tem: sel.width >= 2 && sel.height >= 2 && tela !== ""
    property bool aberta: false
    property var janelas: []
    property int contando: 0
    property string recado: ""

    Binding { target: Tema; property: "escuro"; value: Aparencia.escuro }
    Binding { target: Tema; property: "destaque"; value: Aparencia.destaque }
    Component.onCompleted: { olheiro.active = true; Captura.fotografar() }
    Connections {
        target: Captura
        function onPronta() { est.aberta = true; if (est.modo === "tela") est.escolherTela(est.tela || Qt.application.screens[0].name) }
        function onFalhou() { console.warn("athena-captura: a tela não foi fotografada"); Qt.exit(1) }
        function onJanelaPronta(uuid, deu) { if (!deu && uuid === est.janela) { est.janela = ""; est.recado = "Essa janela não deixou fotografar sozinha: vale o que aparece na tela" } }
    }
    // as janelas abertas (quem estava na frente quando a tela congelou)
    Loader { id: olheiro; active: false; source: "JanelasAbertas.qml"; onLoaded: item.achadas.connect((l) => est.janelas = l) }

    function mudarModo(m) { if (m === modo) return; modo = m; janela = ""; if (m === "tela") escolherTela(tela || Qt.application.screens[0].name); else { sel = Qt.rect(0, 0, 0, 0); Captura.limpar() } }
    function escolherTela(n) { const s = Array.from(Qt.application.screens).find((x) => x.name === n) || Qt.application.screens[0]; tela = s.name; janela = ""; sel = Qt.rect(0, 0, s.width, s.height) }
    function escolherJanela(j, s) { tela = s.name; janela = j.uuid; Captura.limpar(); sel = Qt.rect(j.x - s.virtualX, j.y - s.virtualY, j.w, j.h); Captura.fotografarJanela(j.uuid, j.w, j.h) }
    function sair() { aberta = false; Qt.exit(0) }
    function copiar() { if (!tem) { recado = "Escolha primeiro o que fotografar"; return } if (Captura.copiar(janela || tela, sel, janela !== "")) sair(); else recado = "Não consegui copiar" }
    function guardar() { if (!tem) { recado = "Escolha primeiro o que fotografar"; return } if (Captura.guardar(janela || tela, sel, janela !== "")) sair(); else recado = "Não consegui guardar" }
    // "Em 5 segundos": solta a tela, conta e congela de novo (dá tempo de abrir um menu)
    function depois(s) { aberta = false; Captura.limpar(); sel = Qt.rect(0, 0, 0, 0); janela = ""; contando = s; if (modo === "tela") modo = "area" }
    Timer { interval: 1000; repeat: true; running: est.contando > 0; onTriggered: { est.contando--; if (est.contando === 0) relampago.start() } }
    Timer { id: relampago; interval: 220; onTriggered: Captura.fotografar() }      // a contagem some antes da foto
    Timer { running: est.recado !== ""; interval: 3500; onTriggered: est.recado = "" }

    // (dentro de um Instantiator: uma janela solta dentro de um Item fica esperando a janela dele, que não existe, e nunca aparece)
    Instantiator {
        model: 1
        delegate: Window {
            id: contagem
            visible: est.contando > 0; color: "transparent"; flags: Qt.FramelessWindowHint | Qt.WindowDoesNotAcceptFocus; width: 236; height: 46; title: "Captura"
            Component.onCompleted: Camada.contagem(contagem)
            Rectangle {
                anchors.fill: parent; radius: 23; color: Qt.rgba(20 / 255, 21 / 255, 28 / 255, .92); border { width: 1; color: Qt.rgba(1, 1, 1, .16) }
                Text { x: 20; anchors.verticalCenter: parent.verticalCenter; text: "Captura em " + est.contando; color: "white"; font { family: "Inter"; pixelSize: 14; weight: 600; features: { "tnum": 1 } } }
                Text { anchors { right: parent.right; rightMargin: 20; verticalCenter: parent.verticalCenter } text: "Desistir"; color: "#A9C4FF"; font { family: "Inter"; pixelSize: 14; weight: 600 } MouseArea { anchors { fill: parent; margins: -12 } cursorShape: Qt.PointingHandCursor; onClicked: Qt.exit(0) } }
            }
        }
    }

    Instantiator {
        model: Qt.application.screens
        delegate: Window {
            id: w
            required property var modelData
            required property int index
            screen: modelData
            title: "Captura"; color: "transparent"; flags: Qt.FramelessWindowHint
            visible: est.aberta
            readonly property var dono: est
            readonly property bool minha: est.tela === modelData.name
            Component.onCompleted: Camada.cobrir(w)
            onVisibleChanged: if (visible && (index === 0 || minha)) { requestActivate(); teclas.forceActiveFocus() }
            Tela { id: teclas; anchors.fill: parent; est: w.dono; onde: w.modelData; comBarra: est.tela === "" ? w.index === 0 : w.minha }
        }
    }
}
