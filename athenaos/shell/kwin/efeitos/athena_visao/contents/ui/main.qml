import QtQuick
import org.kde.kwin as KWin
import org.kde.kirigami as Kirigami

// 3. Visão geral das janelas (Meta+W, Meta+Tab, três dedos para cima ou o canto da tela): a janela de cada app em
// tamanho menor, as áreas de trabalho no alto. Só existe na memória da placa enquanto está aberta.
KWin.SceneEffect {
    id: raiz
    property real progresso: 0          // 0 = janelas no lugar, 1 = visão geral
    property bool aberta: false
    readonly property int tempo: Kirigami.Units.longDuration > 0 ? Math.max(120, Kirigami.Units.longDuration * 1.2) : 0

    delegate: Visao { efeito: raiz; tela: KWin.SceneView.screen }

    function abrir() { aberta = true; visible = true; ir(1) }
    function fechar() { aberta = false; ir(0) }
    function alternar() { if (aberta) fechar(); else abrir() }
    function ir(p) { anima.stop(); if (tempo === 0) { progresso = p; if (p === 0) visible = false; return } anima.to = p; anima.duration = Math.max(90, tempo * Math.abs(p - progresso)); anima.start() }
    NumberAnimation { id: anima; target: raiz; property: "progresso"; easing.type: Easing.OutCubic; onFinished: if (raiz.progresso <= .001 && !raiz.aberta) raiz.visible = false }

    // digitar uma letra com a visão geral aberta leva para a Busca
    KWin.DBusCall { id: busca; service: "org.kde.krunner"; path: "/App"; dbusInterface: "org.kde.krunner.App"; method: "query" }
    // (o texto vai inteiro a cada letra e a visão só fecha quando a pessoa para de digitar: nenhuma letra se perde no caminho)
    property string digitado: ""
    function buscar(texto) { digitado += texto; busca.arguments = [digitado]; busca.call(); if (aberta) parou.restart() }
    Timer { id: parou; interval: 220; onTriggered: raiz.fechar() }
    onVisibleChanged: if (!visible) digitado = ""

    KWin.ShortcutHandler { name: "Overview"; text: "Alternar para visão geral"; sequence: "Meta+W"; onActivated: raiz.alternar() }
    KWin.ScreenEdgeHandler { edge: KWin.ScreenEdgeHandler.TopLeftEdge; mode: KWin.ScreenEdgeHandler.Pointer; enabled: raiz.configuration.Canto !== false; onActivated: raiz.alternar() }
    // três dedos: as janelas acompanham os dedos
    KWin.SwipeGestureHandler {
        id: sobe
        direction: KWin.SwipeGestureHandler.Direction.Up; fingerCount: 3
        onProgressChanged: if (!raiz.aberta && progress > 0) { anima.stop(); raiz.visible = true; raiz.progresso = Math.min(1, progress) }
        onActivated: raiz.abrir()
        onCancelled: if (!raiz.aberta) raiz.ir(0)
    }
    Component.onCompleted: console.warn("athena-visao: carregada")
}
