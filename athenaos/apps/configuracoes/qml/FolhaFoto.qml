import QtQuick
import QtQuick.Effects

// "Ajustar a foto" (desenho Foto da conta, tela 2): por cima da janela toda, véu de 18% e um painel de 400 px
// com o recorte em círculo (arrastar move, a barra aproxima), Cancelar e Usar esta foto.
Item {
    id: f
    anchors.fill: parent
    z: 40
    property url arquivo: Tema.fotoParaAjustar
    visible: opacity > 0
    opacity: arquivo.toString() !== "" ? 1 : 0
    Behavior on opacity { NumberAnimation { duration: Tema.duracao; easing.type: Easing.OutCubic } }
    function fechar() { Tema.fotoParaAjustar = "" }

    // véu (rgba(0,0,0,.18)) com os cantos da janela; segura os cliques de baixo
    Rectangle { anchors.fill: parent; radius: Tema.raioJanela; color: Qt.rgba(0, 0, 0, .18) }
    MouseArea { anchors.fill: parent; hoverEnabled: true; onWheel: (w) => w.accepted = true }
    Keys.onEscapePressed: f.fechar()
    focus: visible

    // painel: 400 de largura, 22/24/20 de margem; sombra 0 20px 50px rgba(0,0,0,.25)
    Rectangle {
        id: painel
        // desenho: 330, 128 na janela de 1060 × 700 (centrado na largura, um pouco acima do meio)
        x: Math.round((f.width - width) / 2); y: Math.round((f.height - height) / 2) - 16
        width: 400; height: col.implicitHeight + 22 + 20
        radius: 18
        color: Tema.card
        scale: f.opacity < 1 ? .97 : 1
        Behavior on scale { NumberAnimation { duration: 200; easing.type: Easing.OutCubic } }
        layer.enabled: true
        layer.effect: MultiEffect { shadowEnabled: true; shadowColor: Qt.rgba(0, 0, 0, .25); shadowVerticalOffset: 20; shadowBlur: 1; blurMax: 50; autoPaddingEnabled: true }
        Rectangle { anchors.fill: parent; radius: 18; color: "transparent"; border { width: 1; color: Tema.contorno } }

        Column {
            id: col
            x: 24; y: 22
            width: parent.width - 48
            spacing: 14
            Column {
                width: parent.width
                spacing: 4
                Text {
                    width: parent.width; horizontalAlignment: Text.AlignHCenter
                    text: "Ajustar a foto"
                    font { family: Tema.fonte; pixelSize: 15; weight: 700 }
                    color: Tema.tx
                }
                Texto {
                    width: parent.width; horizontalAlignment: Text.AlignHCenter
                    text: "Arraste para mover · use a barra para aproximar"
                    tamanho: 12.5; cor: Tema.tx2
                }
            }

            // recorte: 352 × 240, cantos 12; círculo de 220 px no meio, fora dele escurece 45%
            Item {
                id: recorte
                width: 352; height: 240
                readonly property real circulo: 220
                // escala: barra 0 → a foto cobre só o círculo; 0,38 → cobre o recorte (começa aqui); 1 → 3× isso
                property real valor: .38
                readonly property real iw: Math.max(1, foto.implicitWidth)
                readonly property real ih: Math.max(1, foto.implicitHeight)
                readonly property real sCirculo: Math.max(circulo / iw, circulo / ih)
                readonly property real sRecorte: Math.max(width / iw, height / ih)
                readonly property real escala: valor <= .38 ? sCirculo + (sRecorte - sCirculo) * (valor / .38)
                                                            : sRecorte * (1 + 2 * (valor - .38) / .62)
                readonly property real lw: iw * escala
                readonly property real lh: ih * escala
                property real ox: 0
                property real oy: 0
                function prender() {
                    const mx = Math.max(0, (lw - circulo) / 2), my = Math.max(0, (lh - circulo) / 2)
                    ox = Math.max(-mx, Math.min(mx, ox)); oy = Math.max(-my, Math.min(my, oy))
                }
                onEscalaChanged: prender()

                Item {
                    id: quadro
                    anchors.fill: parent
                    visible: false
                    layer.enabled: true
                    Rectangle { anchors.fill: parent; color: Tema.demoFundo }
                    Image {
                        id: foto
                        source: f.arquivo
                        asynchronous: true
                        autoTransform: true
                        sourceSize: Qt.size(1600, 1600)
                        width: recorte.lw; height: recorte.lh
                        x: (recorte.width - width) / 2 + recorte.ox
                        y: (recorte.height - height) / 2 + recorte.oy
                        smooth: true; mipmap: true
                        onStatusChanged: if (status === Image.Ready) { recorte.valor = .38; recorte.ox = 0; recorte.oy = 0 }
                    }
                    // fora do círculo escurece (como box-shadow 0 0 0 400px rgba(0,0,0,.45))
                    Rectangle { anchors.fill: parent; color: Qt.rgba(0, 0, 0, .45); layer.enabled: true
                        layer.effect: MultiEffect { maskEnabled: true; maskInverted: true; maskSource: furo; maskThresholdMin: .5; maskSpreadAtMin: 1 } }
                    // anel branco (inset 0 0 0 2px rgba(255,255,255,.9))
                    Rectangle {
                        width: recorte.circulo; height: width; radius: width / 2
                        x: (recorte.width - width) / 2; y: (recorte.height - height) / 2
                        color: "transparent"; border { width: 2; color: Qt.rgba(1, 1, 1, .9) }
                    }
                }
                Item {
                    id: furo
                    anchors.fill: parent; visible: false; layer.enabled: true
                    Rectangle {
                        width: recorte.circulo; height: width; radius: width / 2
                        x: (recorte.width - width) / 2; y: (recorte.height - height) / 2
                    }
                }
                Rectangle { id: cantos; anchors.fill: parent; radius: 12; visible: false; layer.enabled: true }
                MultiEffect { anchors.fill: parent; source: quadro; maskEnabled: true; maskSource: cantos; maskThresholdMin: .5; maskSpreadAtMin: 1 }

                MouseArea {
                    anchors.fill: parent
                    cursorShape: pressed ? Qt.ClosedHandCursor : Qt.OpenHandCursor
                    property real px: 0
                    property real py: 0
                    onPressed: (m) => { px = m.x; py = m.y }
                    onPositionChanged: (m) => { recorte.ox += m.x - px; recorte.oy += m.y - py; px = m.x; py = m.y; recorte.prender() }
                    onWheel: (w) => { recorte.valor = Math.max(0, Math.min(1, recorte.valor + w.angleDelta.y / 1200)) }
                }
            }

            // barra de aproximar: 260 px; foto pequena · trilho · foto grande
            Row {
                anchors.horizontalCenter: parent.horizontalCenter
                width: 260; height: 22
                spacing: 10
                Simbolo { nome: "foto-pequena"; tamanho: 12; cor: Tema.tx2; anchors.verticalCenter: parent.verticalCenter }
                Item {
                    id: barra
                    width: 260 - 12 - 18 - 20; height: 22
                    Rectangle { y: 9; width: parent.width; height: 4; radius: 2; color: Tema.chaveOff }
                    Rectangle { y: 9; width: parent.width * recorte.valor; height: 4; radius: 2; color: Tema.destaque }
                    Rectangle {
                        id: botao
                        x: barra.width * recorte.valor - 10; y: 1
                        width: 20; height: 20; radius: 10
                        color: "#FFFFFF"
                        border { width: 1; color: Qt.rgba(0, 0, 0, .12) }
                        // 0 1px 3px rgba(0,0,0,.15)
                        layer.enabled: true
                        layer.effect: MultiEffect { shadowEnabled: true; shadowColor: Qt.rgba(0, 0, 0, .15); shadowVerticalOffset: 1; shadowBlur: .3; blurMax: 3; autoPaddingEnabled: true }
                    }
                    MouseArea {
                        anchors.fill: parent; anchors.margins: -6
                        function por(x) { recorte.valor = Math.max(0, Math.min(1, (x - 6) / barra.width)) }
                        onPressed: (m) => por(m.x)
                        onPositionChanged: (m) => { if (pressed) por(m.x) }
                    }
                }
                Simbolo { nome: "foto-grande"; tamanho: 18; cor: Tema.tx2; anchors.verticalCenter: parent.verticalCenter }
            }

            Item {
                width: parent.width; height: 26 + 4
                Row {
                    anchors { right: parent.right; bottom: parent.bottom }
                    spacing: 8
                    Acao { texto: "Cancelar"; secundario: true; onClicado: f.fechar() }
                    Acao {
                        texto: "Usar esta foto"
                        ativo: foto.status === Image.Ready
                        onClicado: {
                            Ajustes.salvarFoto(f.arquivo, .5 - recorte.ox / recorte.lw, .5 - recorte.oy / recorte.lh, recorte.circulo / recorte.lw)
                            f.fechar()
                        }
                    }
                }
            }
        }
    }
}
