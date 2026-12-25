import QtQuick

// Rodinha do mouse e dois dedos no touchpad para um Flickable parado (interactive: false): a rodinha anda macio, o touchpad vai junto do dedo.
// Com Ctrl, avisa (zoom); com Shift, anda para o lado.
WheelHandler {
    id: r
    property Flickable alvo
    property real passo: .9
    signal comCtrl(int passos, point onde)
    property real sobra: 0
    acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
    function para(y, x) { alvo.contentY = Math.max(0, Math.min(Math.max(0, alvo.contentHeight - alvo.height), y)); if (alvo.contentWidth > alvo.width) alvo.contentX = Math.max(0, Math.min(alvo.contentWidth - alvo.width, x)) }
    property NumberAnimation anda: NumberAnimation { target: r.alvo; property: "contentY"; duration: 130; easing.type: Easing.OutCubic }
    property real destino: 0
    onWheel: (e) => {
        if (e.modifiers & Qt.ControlModifier) { sobra += e.angleDelta.y; const n = Math.trunc(sobra / 120); if (n) { sobra -= n * 120; comCtrl(n, Qt.point(e.x, e.y)) } return }
        const px = e.pixelDelta.x || e.pixelDelta.y, dx = px ? e.pixelDelta.x : e.angleDelta.x * passo, dy = px ? e.pixelDelta.y : e.angleDelta.y * passo, lado = e.modifiers & Qt.ShiftModifier
        if (px || lado || Math.abs(dy) < 1) { anda.stop(); para(alvo.contentY - (lado ? 0 : dy), alvo.contentX - (lado ? dy : dx)); return }
        destino = Math.max(0, Math.min(Math.max(0, alvo.contentHeight - alvo.height), (anda.running ? destino : alvo.contentY) - dy)); anda.stop(); anda.from = alvo.contentY; anda.to = destino; anda.start()
    }
}
