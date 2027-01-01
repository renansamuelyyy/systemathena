import QtQuick
import QtQuick.Shapes
import org.kde.plasma.plasmoid
import org.kde.kirigami as Kirigami
import org.kde.notificationmanager as NotificationManager

// Busca (desenho "1. Busca"): caixa de 760 px a 128/900 do alto, cantos 26, vidro com blur(40) saturate(1.6); campo de 68 px,
// lista de 436 px e, à direita, o que é o resultado escolhido e o que dá para fazer com ele. Embaixo, sugestões.
Window {
    id: jan
    required property var motor             // Busca (busca.h)
    property bool esc: false
    property color acento: "#3478F6"

    visible: false
    transientParent: null
    color: "transparent"
    flags: Qt.FramelessWindowHint
    title: "Busca"

    // ações que são da barra: aparência, luz noturna e não perturbe
    NotificationManager.Settings { id: avisos; live: true }
    Connections {
        target: jan.motor
        function onPedirAcao(a) {
            if (a === "tema") Plasmoid.alternarTema()
            else if (a === "noturna") Plasmoid.alternarLuzNoturna()
            else {
                const ate = avisos.notificationsInhibitedUntil
                if (ate && !isNaN(ate.getTime()) && Date.now() < ate.getTime()) { avisos.notificationsInhibitedUntil = undefined; avisos.revokeApplicationInhibitions() }
                else { const d = new Date(); d.setFullYear(d.getFullYear() + 1); avisos.notificationsInhibitedUntil = d }
                avisos.save()
            }
        }
    }

    FontMetrics { id: _fmPx; font.family: "Inter"; font.pixelSize: 100 }
    FontMetrics { id: _fmPt; font.family: "Inter"; font.pointSize: 75 }
    readonly property real kPt: _fmPt.height > 0 ? 0.75 * _fmPx.height / _fmPt.height : 0.75

    readonly property color tx: esc ? "#F2F4F8" : "#1C1F26"
    readonly property color tx2: esc ? Qt.rgba(242 / 255, 244 / 255, 248 / 255, .78) : Qt.rgba(28 / 255, 31 / 255, 38 / 255, .8)
    readonly property color linha: esc ? Qt.rgba(1, 1, 1, .1) : Qt.rgba(28 / 255, 31 / 255, 38 / 255, .1)
    readonly property color vidro: esc ? Qt.rgba(34 / 255, 36 / 255, 46 / 255, .84) : Qt.rgba(250 / 255, 250 / 255, 253 / 255, .88)
    readonly property color cheio: Qt.darker(acento, 1.09)          // o azul dos botões do desenho (#2A6AE8 a partir de #3478F6)
    readonly property color cinza: esc ? Qt.rgba(1, 1, 1, .1) : Qt.rgba(0, 0, 0, .06)
    readonly property color passar: esc ? Qt.rgba(1, 1, 1, .06) : Qt.rgba(0, 0, 0, .04)

    // todos os resultados em fila (para as setas) e a posição de cada seção
    readonly property var secoes: motor ? motor.secoes : []
    readonly property var fila: { const r = []; for (const s of secoes) for (const i of s.itens) r.push(i); return r }
    property int escolhido: 0
    readonly property var item: fila[escolhido] || null
    readonly property var det: item && motor ? motor.detalhe(item) : null
    property bool enterPendente: false
    onSecoesChanged: {
        escolhido = 0; rolagem.contentY = 0
        if (enterPendente && fila.length) { enterPendente = false; ativar(fila[0]) }
    }

    property real t0: 0
    onFrameSwapped: if (t0) { console.log("athena-busca: aberta em", Math.round(Date.now() - t0), "ms"); t0 = 0 }
    // letras digitadas na área de trabalho enquanto a janela ainda não pegou o teclado
    // (a área de trabalho manda tudo o que já foi digitado, não só a última letra)
    function juntar(texto) { if (texto.length > campo.length && texto.startsWith(campo.text)) { campo.text = texto; campo.cursorPosition = campo.length } }
    property double abriuEm: 0         // dois cliques na lupa não abrem e fecham
    function abrir(texto) {
        t0 = abriuEm = Date.now()
        campo.text = ""
        motor.abrindo()
        Plasmoid.prepararBusca(jan)
        visible = true
        requestActivate()
        campo.forceActiveFocus()
        aparece.restart()
        if (texto) { campo.text = texto; campo.cursorPosition = campo.length }
        forma()
    }
    function fechar() { if (!visible) return; menuComp.visible = false; enterPendente = false; visible = false; motor.fechando() }
    function ativar(i) {
        if (!i) return
        if (i.tipo === "aviso") return
        if (i.tipo === "resposta") { motor.abrir(i); copiado.mostrar(); return }
        if (motor.abrir(i)) fechar()
    }
    function enter() {
        if (campo.text.replace(/\s+/g, " ").trim() === "") return
        if (motor.resultadoDe !== campo.text.replace(/\s+/g, " ").trim()) { enterPendente = true; motor.jaAgora(); return }
        ativar(item)
    }
    function andar(n) { if (fila.length) escolhido = (escolhido + n + fila.length) % fila.length; mostrarEscolhido() }
    function mostrarEscolhido() {
        let y = 0, k = 0
        for (const s of secoes) {
            y += 32
            for (let j = 0; j < s.itens.length; j++, k++, y += 44) if (k === escolhido) {
                const alto = j === 0 ? y - 32 : y
                if (alto < rolagem.contentY) rolagem.contentY = Math.max(0, alto)
                else if (y + 44 > rolagem.contentY + rolagem.height) rolagem.contentY = y + 44 - rolagem.height
                return
            }
        }
    }
    function forma() {
        if (!visible) return
        const l = [Qt.rect(caixa.x, caixa.y, caixa.width, caixa.height)]
        Plasmoid.formaBusca(jan, l[0], 26, Qt.rect(chips.x, chips.y, chips.width, chips.height), 14, chips.larguras())
    }

    Rectangle {
        id: fundo
        anchors.fill: parent
        color: Qt.rgba(12 / 255, 14 / 255, 24 / 255, .22)
        MouseArea { anchors.fill: parent; acceptedButtons: Qt.AllButtons; onPressed: if (Date.now() - jan.abriuEm > 450) jan.fechar() }
    }
    ParallelAnimation {
        id: aparece
        NumberAnimation { target: fundo; property: "opacity"; from: 0; to: 1; duration: 140 }
        NumberAnimation { targets: [caixa, chips]; property: "opacity"; from: 0; to: 1; duration: 140; easing.type: Easing.OutCubic }
    }

    // sombra do desenho (0 30px 80px)
    Kirigami.ShadowedRectangle {
        x: caixa.x; y: caixa.y; width: caixa.width; height: caixa.height; radius: 26
        opacity: caixa.opacity
        color: "transparent"
        shadow { size: 80; yOffset: 30; color: Qt.rgba(0, 0, 0, .42) }
    }

    Rectangle {
        id: caixa
        readonly property bool aberta: campo.text.trim() !== "" && jan.fila.length > 0
        width: Math.min(760, jan.width - 40)
        x: Math.round((jan.width - width) / 2)
        y: Math.round(jan.height * 128 / 900)
        height: aberta ? Math.min(545, jan.height - y - 90) : 68
        radius: 26
        color: jan.vidro
        onHeightChanged: jan.forma()
        onXChanged: jan.forma()
        onYChanged: jan.forma()
        border { width: 1; color: jan.esc ? Qt.rgba(1, 1, 1, .12) : Qt.rgba(1, 1, 1, .5) }
        MouseArea { anchors.fill: parent; acceptedButtons: Qt.AllButtons; onPressed: menuComp.visible = false }

        Traco { x: 22; y: 22; nome: "busca"; tamanho: 24; grossura: 1.7; cor: jan.tx }
        TextInput {
            id: campo
            x: 60; y: 0; height: 68
            width: caixa.width - 60 - escFecha.width - 36
            verticalAlignment: TextInput.AlignVCenter
            font { family: "Inter"; pixelSize: 24; weight: 500; letterSpacing: -.24 }
            color: jan.tx
            selectionColor: jan.acento; selectedTextColor: "#fff"
            clip: true
            focus: true
            Accessible.name: "Buscar em tudo"
            onTextChanged: { menuComp.visible = false; jan.enterPendente = false; jan.motor.procurar(text) }
            Text { anchors.fill: parent; verticalAlignment: Text.AlignVCenter; visible: !campo.text; text: "Buscar em tudo"; font: campo.font; color: jan.tx2; opacity: .75 }
            Keys.onPressed: (e) => {
                if (e.key === Qt.Key_Escape) { if (menuComp.visible) menuComp.visible = false; else jan.fechar(); e.accepted = true }
                else if (e.key === Qt.Key_Down || e.key === Qt.Key_Tab) { jan.andar(1); e.accepted = true }
                else if (e.key === Qt.Key_Up || e.key === Qt.Key_Backtab) { jan.andar(-1); e.accepted = true }
                else if (e.key === Qt.Key_Return || e.key === Qt.Key_Enter) {
                    if ((e.modifiers & Qt.ControlModifier) && jan.det && jan.det.arquivo) { jan.motor.mostrarNaPasta(jan.item.chave); jan.fechar() }
                    else jan.enter()
                    e.accepted = true
                }
            }
        }
        Text {
            id: escFecha
            anchors { right: parent.right; rightMargin: 22 }
            y: 0; height: 68; verticalAlignment: Text.AlignVCenter
            text: "Esc fecha"
            font { family: "Inter"; pointSize: 12.5 * jan.kPt; weight: 500 }
            color: jan.tx2
        }
        Rectangle { visible: caixa.aberta; x: 1; y: 68; width: parent.width - 2; height: 1; color: jan.linha }

        // ── lista ──
        Flickable {
            id: rolagem
            visible: caixa.aberta
            x: 10; y: 73
            width: Math.round(Math.min(436, caixa.width * .574)) - 20
            height: caixa.height - 73 - 10
            contentHeight: coluna.height
            clip: true
            boundsBehavior: Flickable.StopAtBounds
            Column {
                id: coluna
                width: parent.width
                Repeater {
                    model: jan.secoes
                    delegate: Column {
                        id: sec
                        required property var modelData
                        required property int index
                        readonly property int antes: { let n = 0; for (let k = 0; k < index; k++) n += (jan.secoes[k] ? jan.secoes[k].itens.length : 0); return n }
                        width: coluna.width
                        Text {
                            height: 32; topPadding: 12; leftPadding: 12
                            text: sec.modelData.titulo
                            font { family: "Inter"; pixelSize: 12; weight: 600 }
                            color: jan.tx2
                        }
                        Repeater {
                            model: sec.modelData.itens
                            delegate: Rectangle {
                                id: li
                                required property var modelData
                                required property int index
                                readonly property bool at: sec.antes + index === jan.escolhido
                                width: coluna.width; height: 44; radius: 12
                                color: at ? jan.cheio : mli.containsMouse ? jan.passar : "transparent"
                                IconeBusca { x: 12; anchors.verticalCenter: parent.verticalCenter; tamanho: 28; item: li.modelData; destaque: jan.acento; noAzul: li.at }
                                Text {
                                    x: 52; width: parent.width - 52 - lado.width - 24; height: parent.height; verticalAlignment: Text.AlignVCenter
                                    text: li.modelData.titulo; elide: Text.ElideRight; textFormat: Text.PlainText
                                    font { family: "Inter"; pointSize: 14.5 * jan.kPt; weight: 500 }
                                    color: li.at ? "#fff" : jan.tx
                                }
                                Text {
                                    id: lado
                                    anchors { right: parent.right; rightMargin: 12 }
                                    height: parent.height; verticalAlignment: Text.AlignVCenter
                                    width: Math.min(implicitWidth, 130); elide: Text.ElideRight; textFormat: Text.PlainText
                                    text: li.modelData.lado || ""
                                    font { family: "Inter"; pointSize: 12.5 * jan.kPt }
                                    color: li.at ? Qt.rgba(1, 1, 1, .82) : jan.tx2
                                }
                                MouseArea {
                                    id: mli
                                    anchors.fill: parent; hoverEnabled: true
                                    onClicked: { menuComp.visible = false; jan.escolhido = sec.antes + li.index; campo.forceActiveFocus() }
                                    onDoubleClicked: jan.ativar(li.modelData)
                                }
                            }
                        }
                    }
                }
            }
        }
        Rectangle { visible: caixa.aberta && rolagem.contentHeight > rolagem.height; x: rolagem.x + rolagem.width + 3; width: 4; radius: 2; color: jan.linha
            height: Math.max(24, rolagem.height * rolagem.height / Math.max(1, rolagem.contentHeight)); y: rolagem.y + (rolagem.height - height) * rolagem.contentY / Math.max(1, rolagem.contentHeight - rolagem.height) }

        // ── o resultado escolhido ──
        Item {
            id: lado2
            visible: caixa.aberta && !!jan.det
            x: Math.round(Math.min(436, caixa.width * .574)); y: 69
            width: caixa.width - x; height: caixa.height - 69
            Rectangle { width: 1; height: parent.height; color: jan.linha }
            readonly property var d: jan.det || ({})
            Item {
                id: quadro
                x: 20; y: 18; width: parent.width - 40; height: 172
                Kirigami.ShadowedImage {
                    anchors.fill: parent; radius: 14
                    visible: !!lado2.d.foto && status !== Image.Error
                    source: lado2.d.foto || ""
                    sourceSize: Qt.size(568, 0)
                    fillMode: Image.PreserveAspectCrop
                    asynchronous: true
                }
                Rectangle {
                    anchors.fill: parent; radius: 14; color: jan.cinza
                    visible: !lado2.d.foto && !!lado2.d.trecho
                    Text { anchors { fill: parent; margins: 14 } text: lado2.d.trecho || ""; textFormat: Text.PlainText; wrapMode: Text.Wrap; elide: Text.ElideRight; font { family: "Inter"; pointSize: 12.5 * jan.kPt } color: jan.tx2; lineHeight: 1.25 }
                }
                IconeBusca { anchors.centerIn: parent; tamanho: 104; visible: !lado2.d.foto && !lado2.d.trecho && !lado2.d.grande; item: jan.item; destaque: jan.acento }
                Rectangle {
                    anchors.fill: parent; radius: 14; color: jan.cinza
                    visible: !!lado2.d.grande
                    Text { anchors { fill: parent; margins: 16 } text: lado2.d.titulo || ""; horizontalAlignment: Text.AlignHCenter; verticalAlignment: Text.AlignVCenter; wrapMode: /^[\d.,−-]+$/.test(text) ? Text.NoWrap : Text.WordWrap; fontSizeMode: Text.Fit; minimumPixelSize: 14; elide: Text.ElideRight; font { family: "Inter"; pixelSize: text.length > 14 ? 27 : 40; weight: 600; letterSpacing: -.5 } color: jan.tx }
                }
            }
            Text {
                id: tituloDet
                x: 20; y: 204; width: parent.width - 40
                visible: !lado2.d.grande
                text: lado2.d.titulo || ""; textFormat: Text.PlainText
                wrapMode: Text.Wrap; maximumLineCount: 3; elide: Text.ElideRight
                font { family: "Inter"; pixelSize: 17; weight: 700; letterSpacing: -.17 }
                color: jan.tx
            }
            Text {
                x: 20; y: lado2.d.grande ? 204 : tituloDet.y + tituloDet.height + 4; width: parent.width - 40
                text: lado2.d.texto || ""; textFormat: Text.PlainText
                wrapMode: Text.Wrap; maximumLineCount: 4; elide: Text.ElideRight
                font { family: "Inter"; pixelSize: 13 }
                lineHeight: 1.2
                color: jan.tx2
            }
            BotaoBusca {
                id: bAbrir
                x: 20; width: parent.width - 40; height: 38
                y: parent.height - (lado2.d.arquivo ? 98 : 56)
                visible: lado2.d.botao !== ""
                texto: copiado.visivel ? "Copiado" : lado2.d.botao || "Abrir"; fundo: jan.cheio; cor: "#fff"
                onClicado: jan.ativar(jan.item)
            }
            Row {
                visible: !!lado2.d.arquivo
                x: 20; y: parent.height - 52; spacing: 8
                BotaoBusca { width: (lado2.width - 48) / 2; height: 34; texto: "Mostrar na pasta"; fundo: jan.cinza; cor: jan.tx; onClicado: { jan.motor.mostrarNaPasta(jan.item.chave); jan.fechar() } }
                BotaoBusca { id: bComp; width: (lado2.width - 48) / 2; height: 34; texto: "Compartilhar"; fundo: jan.cinza; cor: jan.tx; onClicado: menuComp.visible = !menuComp.visible }
            }
        }
        Timer { id: copiado; property bool visivel: false; interval: 1400; function mostrar() { visivel = true; restart() } onTriggered: visivel = false }

        // compartilhar
        Rectangle {
            id: menuComp
            visible: false
            width: 220; height: 4 * 32 + 12; radius: 12
            x: caixa.width - width - 20; y: caixa.height - 58 - height
            color: jan.esc ? "#2C2E38" : "#FCFCFE"
            border { width: 1; color: jan.linha }
            Column {
                x: 6; y: 6
                Repeater {
                    model: ["Copiar", "Enviar por e-mail", "Enviar para o celular", "Copiar o caminho"]
                    Rectangle {
                        required property string modelData
                        required property int index
                        width: 208; height: 32; radius: 7; color: mc.containsMouse ? jan.acento : "transparent"
                        Text { x: 12; height: parent.height; verticalAlignment: Text.AlignVCenter; text: parent.modelData; font { family: "Inter"; pixelSize: 13 } color: mc.containsMouse ? "#fff" : jan.tx }
                        MouseArea { id: mc; anchors.fill: parent; hoverEnabled: true; onClicked: { jan.motor.compartilhar(jan.item.chave, parent.index); jan.fechar() } }
                    }
                }
            }
        }
    }

    // ── sugestões ──
    Row {
        id: chips
        spacing: 10
        anchors.horizontalCenter: caixa.horizontalCenter
        y: caixa.y + caixa.height + 27
        onYChanged: jan.forma()
        onWidthChanged: jan.forma()
        function larguras() { const r = []; for (let i = 0; i < rep.count; i++) { const c = rep.itemAt(i); if (c) r.push(c.x, c.width) } return r }
        Repeater {
            id: rep
            model: jan.motor ? jan.motor.sugestoes : []
            delegate: Rectangle {
                required property string modelData
                width: Math.min(tc.implicitWidth, 240) + 28; height: 34; radius: 14
                color: mch.containsMouse ? Qt.rgba(18 / 255, 20 / 255, 30 / 255, .68) : Qt.rgba(18 / 255, 20 / 255, 30 / 255, .5)
                Text { id: tc; x: 14; renderType: Text.QtRendering; width: Math.min(implicitWidth, 240); height: parent.height; verticalAlignment: Text.AlignVCenter; elide: Text.ElideRight; text: parent.modelData; textFormat: Text.PlainText; font { family: "Inter"; pixelSize: 13; weight: 500 } color: "#fff" }
                MouseArea { id: mch; anchors.fill: parent; hoverEnabled: true; onClicked: { campo.text = parent.modelData; campo.cursorPosition = campo.length; campo.forceActiveFocus() } }
            }
        }
    }
}
