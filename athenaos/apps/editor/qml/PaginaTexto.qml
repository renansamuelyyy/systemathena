import QtQuick

// O texto de uma aba. Em código, números das linhas à esquerda; em texto comum, uma folha de 840 no meio.
Item {
    id: pg
    property var texto                  // Pagina (C++)
    property var jan
    property bool procurando: false     // a barra de procurar está aberta
    property string buscado: ""
    readonly property alias edicao: ed
    readonly property int tam: texto.codigo ? Math.max(9, Math.round(Editor.tamanho * .78)) : Editor.tamanho
    readonly property int lado: texto.codigo ? 0 : Editor.larga ? 44 : Math.max(26, Math.round(Math.min(width * 150 / 1140, 150) + Math.max(0, width - 1140) / 2))
    readonly property int calha: texto.codigo && Editor.numeros ? Math.ceil(fm.averageCharacterWidth * Math.max(2, String(texto.linhas).length)) + 40 : 0
    readonly property int linha: 1
    property int marcado: -1            // qual dos achados está escolhido
    signal menu(point p, int letra)     // letra: a que está embaixo do ponteiro

    function focar() { ed.forceActiveFocus() }
    function ver(r) {
        const m = pg.tam * 2
        if (r.y < rolo.contentY + m) rolo.contentY = Math.max(0, r.y - m); else if (r.y + r.height > rolo.contentY + rolo.height - m) rolo.contentY = Math.min(Math.max(0, rolo.contentHeight - rolo.height), r.y + r.height - rolo.height + m)
        if (rolo.contentWidth > rolo.width + 1) { if (r.x < rolo.contentX + calha + 20) rolo.contentX = Math.max(0, r.x - calha - 60); else if (r.x > rolo.contentX + rolo.width - 40) rolo.contentX = Math.min(rolo.contentWidth - rolo.width, r.x - rolo.width + 80) }
    }
    function irPara(de, ate) { ed.select(de, ate); const r = ed.positionToRectangle(de); if (r.y < rolo.contentY + 20 || r.y > rolo.contentY + rolo.height - 80) rolo.contentY = Math.max(0, Math.min(rolo.contentHeight - rolo.height, r.y - rolo.height / 3)); ver(r) }
    function linhaPara(n) { const p = texto.posDaLinha(n); ed.cursorPosition = p; irPara(p, p); focar() }
    function achar(voltar, daqui) {
        const i = texto.proximo(voltar ? ed.selectionStart : daqui ? ed.selectionStart : ed.selectionEnd, voltar); marcado = i
        if (i >= 0) { const a = texto.achado(i); irPara(a.de, a.ate) }
    }
    function trocarUm(por) { if (marcado < 0) { achar(false, true); return } const a = texto.achado(marcado), p = a.de + por.length; texto.trocarEste(marcado, por); ed.cursorPosition = p; achar(false, true) }

    // a palavra escolhida com dois cliques também é marcada nas outras vezes em que aparece
    property string palavra: ""
    Timer { id: jaja; interval: 160; onTriggered: { const s = ed.selectedText; pg.palavra = s.length > 1 && s.length < 60 && !/[\s\u2029]/.test(s) ? s : "" } }
    Binding { target: pg.texto; property: "procurar"; value: pg.procurando ? pg.buscado : pg.palavra }
    Connections { target: pg.texto; function onAcharMudou() { Qt.callLater(pg.pintar) } function onRiscou() { Qt.callLater(pg.pintar) } function onLido() { ed.cursorPosition = 0; rolo.contentY = 0; rolo.contentX = 0; Qt.callLater(pg.pintar) } function onContou() { Qt.callLater(pg.pintar) } function onSelecionar(de, ate) { if (de === ate) ed.cursorPosition = de; else ed.select(de, ate) } }

    property var riscos: []             // retângulos dos achados que estão na tela
    property var nums: []
    property var erros: []
    function pintar() {
        if (!visible) return
        const y0 = rolo.contentY, y1 = y0 + rolo.height, r = []
        if (texto.achados > 0) {
            const l = texto.acharEntre(ed.positionAt(0, y0 - 40), ed.positionAt(ed.width, y1 + 40))
            for (const a of l) {
                const p = ed.positionToRectangle(a.de), q = ed.positionToRectangle(a.ate), e = marcado >= 0 && procurando && texto.achado(marcado).de === a.de
                if (Math.abs(p.y - q.y) < 2) r.push([p.x, p.y, q.x - p.x, p.height, e]); else { r.push([p.x, p.y, ed.width - pg.lado - p.x, p.height, e]); r.push([ed.leftPadding, q.y, q.x - ed.leftPadding, q.height, e]) }
            }
        }
        const er = []; if (!texto.codigo && Editor.corretor) for (const a of texto.errosEntre(ed.positionAt(0, y0 - 40), ed.positionAt(ed.width, y1 + 40))) { const p = ed.positionToRectangle(a.de), q = ed.positionToRectangle(a.ate); if (Math.abs(p.y - q.y) < 2) er.push([p.x, p.y + p.height, q.x - p.x]) }
        riscos = r; erros = er; nums = calha ? texto.numeros(y0 - ed.topPadding, y1 - ed.topPadding) : []
    }
    onVisibleChanged: if (visible) Qt.callLater(pintar)
    onWidthChanged: Qt.callLater(pintar)
    onCalhaChanged: Qt.callLater(pintar)
    onMarcadoChanged: Qt.callLater(pintar)
    FontMetrics { id: fm; font: ed.font }

    Flickable {
        id: rolo
        anchors.fill: parent; clip: true; boundsBehavior: Flickable.StopAtBounds; pressDelay: 0; interactive: false
        contentWidth: ed.width; contentHeight: ed.height
        onContentYChanged: Qt.callLater(pg.pintar)
        onHeightChanged: { Qt.callLater(pg.pintar); if (ed.activeFocus) pg.ver(ed.cursorRectangle) }
        function rodar(dy, dx) { contentY = Math.max(0, Math.min(Math.max(0, contentHeight - height), contentY - dy)); if (contentWidth > width) contentX = Math.max(0, Math.min(contentWidth - width, contentX - dx)) }

        Rectangle { visible: pg.texto.codigo && ed.activeFocus && ed.selectionStart === ed.selectionEnd; x: rolo.contentX; y: ed.cursorRectangle.y - 1; width: rolo.width; height: ed.cursorRectangle.height + 2; color: Tema.escuro ? Qt.rgba(1, 1, 1, .035) : Qt.rgba(28 / 255, 31 / 255, 38 / 255, .03) }
        Repeater {
            model: pg.riscos
            delegate: Rectangle { required property var modelData; readonly property real h: Math.min(modelData[3], pg.tam * 1.32); x: modelData[0] - 2; y: modelData[1] + (modelData[3] - h) / 2 + pg.sobe; width: modelData[2] + 4; height: h; radius: 4; color: modelData[4] ? (Tema.escuro ? "#A86F00" : "#FFC53D") : Tema.escuro ? "#6B5714" : "#FFE58A" }
        }
        Repeater { model: pg.erros; delegate: Image { required property var modelData; x: modelData[0]; y: Math.round(modelData[1] - 2.5); width: Math.floor(modelData[2] / 4) * 8; height: 6; scale: .5; transformOrigin: Item.TopLeft; fillMode: Image.TileHorizontally; source: "data:image/png;base64,iVBORw0KGgoAAAANSUhEUgAAAAgAAAAGCAYAAAD+Bd/7AAAAgElEQVR4XmP4z8DAyMDAwHDMQoYThEFsmBgIMDEyMPx/bqbjrcEgcFmdQeDyc1NtH5DY//p6JpACxv/GxlxPmb/f5mVhlvrPwMDw5c/fV4x/ORWlz579DuKDVeEDTIxnz35jZmBK+/vv/10QZv7PmCx99uy3//X1jCCr4A7C5UgArV4xiFBX8GYAAAAASUVORK5CYII=" } }
        TextEdit {
            id: ed
            width: pg.texto.codigo && !Editor.quebrar ? Math.max(rolo.width, implicitWidth) : rolo.width; height: Math.max(rolo.height, implicitHeight)
            leftPadding: pg.texto.codigo ? (pg.calha || 24) : pg.lado; rightPadding: pg.texto.codigo ? 24 : pg.lado; topPadding: pg.texto.codigo ? 18 : 44; bottomPadding: 70
            textFormat: TextEdit.PlainText; wrapMode: pg.texto.codigo ? (Editor.quebrar ? TextEdit.WrapAtWordBoundaryOrAnywhere : TextEdit.NoWrap) : TextEdit.Wrap
            selectByMouse: true; persistentSelection: true; readOnly: pg.texto.soLeitura
            font { family: pg.texto.codigo || Editor.letra === "codigo" ? "JetBrains Mono" : Editor.letra === "serifa" ? "Noto Serif" : Tema.fonte; pixelSize: pg.tam; features: pg.texto.codigo ? { "calt": 0 } : {} }
            tabStopDistance: pg.texto.codigo ? fm.averageCharacterWidth * 4 : pg.tam * 2.2
            color: Tema.tx; selectionColor: Tema.escuro ? "#2F4F86" : "#C9DEFF"; selectedTextColor: Tema.tx
            cursorDelegate: Rectangle { visible: ed.cursorVisible && ed.activeFocus; width: 2; color: Tema.destaque; SequentialAnimation on opacity { running: ed.cursorVisible && ed.activeFocus; loops: Animation.Infinite; PauseAnimation { duration: 530 } PropertyAction { value: 0 } PauseAnimation { duration: 530 } PropertyAction { value: 1 } } }
            onCursorRectangleChanged: if (activeFocus) pg.ver(cursorRectangle)
            onCursorPositionChanged: { pg.texto.cursorEm(cursorPosition) }
            onSelectedTextChanged: jaja.restart()
            onImplicitHeightChanged: Qt.callLater(pg.pintar)
            onFontChanged: Qt.callLater(pg.pintar)
            Keys.onPressed: (e) => {
                if (e.key === Qt.Key_Escape) { pg.jan.escapou(); e.accepted = true; return }
                if (e.key === Qt.Key_Return || e.key === Qt.Key_Enter || e.key === Qt.Key_Tab || e.key === Qt.Key_Backtab) e.accepted = !(e.modifiers & Qt.ControlModifier) && pg.texto.tecla(e.key, e.modifiers, selectionStart, selectionEnd)
            }
            Component.onCompleted: { pg.texto.alvo = textDocument; if (pg.visible) forceActiveFocus() }
            MouseArea { anchors.fill: parent; acceptedButtons: Qt.RightButton; cursorShape: Qt.IBeamCursor; onPressed: (e) => { const p = ed.positionAt(e.x, e.y); if (p < ed.selectionStart || p > ed.selectionEnd || ed.selectionStart === ed.selectionEnd) ed.cursorPosition = p; ed.forceActiveFocus(); pg.menu(mapToItem(pg.jan.areaConteudo, e.x, e.y), ed.positionToRectangle(p).x > e.x && p > 0 ? p - 1 : p) } }
        }
        // convite numa aba vazia
        Text { visible: !ed.length && !ed.preeditText; x: ed.leftPadding + 2; y: ed.topPadding + (ed.cursorRectangle.height - height) / 2; text: pg.texto.soLeitura ? "" : "Comece a escrever"; font: ed.font; color: Tema.tx3 }

        // números das linhas (ficam parados quando o texto anda para o lado)
        Rectangle {
            visible: pg.calha > 0; x: rolo.contentX; width: pg.calha - 12; height: rolo.contentHeight; color: Tema.conteudo
            Repeater {
                model: pg.nums
                delegate: Text { required property var modelData; readonly property bool esta: modelData.n === pg.jan.linhaAtual; anchors { right: parent.right; rightMargin: 10 } y: modelData.y + ed.topPadding; height: modelData.h; verticalAlignment: Text.AlignVCenter; text: modelData.n; font { family: "JetBrains Mono"; pixelSize: Math.max(9, pg.tam - 1) } color: esta ? Tema.tx62 : Tema.tx3; renderType: Text.NativeRendering }
            }
        }
    }
    readonly property real sobe: 0
    WheelHandler { acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad; onWheel: (e) => { if (e.modifiers & Qt.ControlModifier) { Editor.tamanho += e.angleDelta.y > 0 ? 1 : -1; return } const px = e.pixelDelta.y || e.pixelDelta.x; const v = px ? e.pixelDelta : Qt.point(e.angleDelta.x * .8, e.angleDelta.y * .8); rolo.rodar(e.modifiers & Qt.ShiftModifier ? 0 : v.y, e.modifiers & Qt.ShiftModifier ? v.y : v.x) } }
    Rolagem { alvo: rolo; topo: 6; fundo: 6 }
}
