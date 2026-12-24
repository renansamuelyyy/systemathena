import QtQuick
import QtQuick.Window
import Qt.labs.platform as Plataforma

// 12. Calculadora (desenho): 328 × 560 a simples, 832 × 560 a científica com as contas anteriores. Sempre escura.
Moldura {
    id: jan
    title: "Calculadora"
    readonly property bool expandida: Calculo.expandida
    width: 328; height: 560
    minimumWidth: 328; maximumWidth: 328; minimumHeight: 560; maximumHeight: 560
    function medir() { const l = expandida ? 832 : 328; minimumWidth = Math.min(328, l); maximumWidth = 832; width = l; minimumWidth = l; maximumWidth = l }
    onExpandidaChanged: medir()
    Component.onCompleted: medir()
    comLateral: false; alturaCabecalho: 0; alturaBotoes: 50; cantos: 26; tamanhoFixo: true; sempreEscuro: true
    corConteudo: "#1E2028"
    onAmpliou: Calculo.expandida = !Calculo.expandida

    function apertar(t) { Calculo.tecla(t); piscar(t) }
    property string acesa: ""
    function piscar(t) { acesa = t; apaga.restart() }
    Timer { id: apaga; interval: 110; onTriggered: jan.acesa = "" }

    Plataforma.MenuBar {
        Plataforma.Menu { title: "Editar"
            Plataforma.MenuItem { text: "Copiar"; shortcut: StandardKey.Copy; onTriggered: { Calculo.copiar(); copiou.mostrar() } }
            Plataforma.MenuItem { text: "Colar"; shortcut: StandardKey.Paste; onTriggered: Calculo.colar() }
            Plataforma.MenuSeparator {}
            Plataforma.MenuItem { text: "Apagar todas as contas"; enabled: Calculo.contas.length > 0; onTriggered: Calculo.apagarTudo() }
        }
        Plataforma.Menu { title: "Ver"
            Plataforma.MenuItem { text: jan.expandida ? "Calculadora simples" : "Calculadora científica e contas"; shortcut: "Ctrl+E"; onTriggered: jan.ampliou() }
            Plataforma.MenuSeparator {}
            Plataforma.MenuItem { text: "Ângulos em graus"; checkable: true; checked: !Calculo.radianos; onTriggered: Calculo.radianos = false }
            Plataforma.MenuItem { text: "Ângulos em radianos"; checkable: true; checked: Calculo.radianos; onTriggered: Calculo.radianos = true }
        }
        Plataforma.Menu { title: "Janela"
            Plataforma.MenuItem { text: "Minimizar"; shortcut: "Ctrl+M"; onTriggered: jan.showMinimized() }
            Plataforma.MenuItem { text: "Fechar"; shortcut: StandardKey.Close; onTriggered: jan.close() }
        }
    }

    Item {
        id: raiz
        anchors.fill: parent
        focus: true
        Component.onCompleted: forceActiveFocus()
        readonly property var letras: ({ s: "sen", c: "cos", t: "tan", g: "log", l: "ln", p: "π", e: "e", r: "√", i: "1/x", "!": "x!", "^": "xʸ" })
        Keys.onPressed: (e) => {
            e.accepted = true
            const ctrl = e.modifiers & Qt.ControlModifier
            if (ctrl && e.key === Qt.Key_C) { Calculo.copiar(); copiou.mostrar(); return }
            if (ctrl && e.key === Qt.Key_V) { Calculo.colar(); return }
            if (ctrl && e.key === Qt.Key_E) { jan.ampliou(); return }
            if (ctrl && (e.key === Qt.Key_W || e.key === Qt.Key_Q)) { jan.close(); return }
            if (ctrl || e.modifiers & (Qt.AltModifier | Qt.MetaModifier)) { e.accepted = false; return }
            if (e.key === Qt.Key_Return || e.key === Qt.Key_Enter || e.text === "=") jan.apertar("=")
            else if (e.key === Qt.Key_Escape || e.key === Qt.Key_Delete) jan.apertar("AC")
            else if (e.key === Qt.Key_Backspace) jan.apertar("apaga")
            else if (/^[0-9()%+]$/.test(e.text)) jan.apertar(e.text)
            else if (e.text === "," || e.text === ".") jan.apertar(",")
            else if (e.text === "-") jan.apertar("−")
            else if (e.text === "*" || e.text === "x" || e.text === "X") jan.apertar("×")
            else if (e.text === "/" || e.text === ":") jan.apertar("÷")
            else if (letras[e.text.toLowerCase()]) jan.apertar(letras[e.text.toLowerCase()])
            else e.accepted = false
        }

        // o alto arrasta a janela (dois cliques trocam de tamanho)
        MouseArea {
            width: parent.width; height: 50
            property real px: 0; property real py: 0; property bool indo: false
            onPressed: (e) => { px = e.x; py = e.y; indo = false }
            onPositionChanged: (e) => { if (!indo && Math.abs(e.x - px) + Math.abs(e.y - py) > 5) { indo = true; Janela.mover(jan) } }
            onDoubleClicked: jan.ampliou()
        }
        Rectangle {   // botão de abrir a parte científica
            x: (jan.expandida ? 18 : 14) + 6; y: 10; width: 32; height: 30; radius: 9
            color: maLado.containsMouse ? Qt.rgba(1, 1, 1, maLado.pressed ? .16 : .08) : "transparent"
            Accessible.role: Accessible.Button; Accessible.name: jan.expandida ? "Menos funções" : "Mais funções"
            Traco { anchors.centerIn: parent; nome: "lado"; cor: Qt.rgba(1, 1, 1, .8) }
            MouseArea { id: maLado; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: jan.ampliou() }
        }

        Item {
            id: tela
            x: jan.expandida ? 18 : 14; y: 50; height: 560 - 14 - 5 * 62 - 4 * 9 - 50
            width: (jan.expandida ? 610 : 328) - x - 14
            Text {
                id: linhaGrande
                anchors { right: parent.right; rightMargin: 8; bottom: parent.bottom; bottomMargin: 14 }
                width: parent.width - 16
                height: Math.ceil(tamanho * 1.15)
                readonly property int tamanho: jan.expandida ? 64 : 60
                TextMetrics { id: medida; text: linhaGrande.text; font { family: Tema.fonte; pixelSize: 100; weight: 300; letterSpacing: -3 } }
                readonly property int cabe: Math.max(Calculo.erro ? 18 : 26, Math.min(tamanho, Math.floor(100 * width / Math.max(1, medida.advanceWidth + 4))))
                text: Calculo.grande
                horizontalAlignment: Text.AlignRight; verticalAlignment: Text.AlignVCenter
                elide: Text.ElideLeft
                font { family: Tema.fonte; pixelSize: cabe; weight: 300; letterSpacing: -.03 * cabe }
                color: "#FFFFFF"
            }
            Text {
                anchors { right: parent.right; rightMargin: 8; bottom: linhaGrande.top; bottomMargin: 4 }
                width: parent.width - 16
                text: Calculo.pequena
                horizontalAlignment: Text.AlignRight; elide: Text.ElideLeft
                font { family: Tema.fonte; pixelSize: 17 }
                color: Qt.rgba(1, 1, 1, .68)
            }
            Texto { visible: Calculo.radianos && jan.expandida; x: 8; anchors.bottom: parent.bottom; anchors.bottomMargin: 18; text: "rad"; tamanho: 13; cor: Qt.rgba(1, 1, 1, .68) }
            MouseArea {
                anchors.fill: parent; acceptedButtons: Qt.LeftButton | Qt.RightButton
                onDoubleClicked: { Calculo.copiar(); copiou.mostrar() }
                onClicked: (m) => { if (m.button === Qt.RightButton) { alvo.x = m.x; alvo.y = m.y; Tema.pedirMenu(alvo, ["Copiar", "Colar", "-", Calculo.radianos ? "Ângulos em graus" : "Ângulos em radianos"], -1, (i) => { if (i === 0) { Calculo.copiar(); copiou.mostrar() } else if (i === 1) Calculo.colar(); else if (i === 3) Calculo.radianos = !Calculo.radianos }) } }
                Item { id: alvo; width: 1; height: 1 }
            }
        }

        // ─── teclas
        Grid {
            id: funcoes
            visible: jan.expandida
            x: 18; anchors.bottom: parent.bottom; anchors.bottomMargin: 14
            columns: 3; spacing: 9
            // a linha do desenho: 578 px divididos em 3 e 4 partes, com 9 de vão
            readonly property real larg: ((578 - 9) * 3 / 7 - 18) / 3
            Repeater {
                model: [["(", "Abre parêntese"], [")", "Fecha parêntese"], ["x²", "Ao quadrado"], ["x³", "Ao cubo"], ["xʸ", "Elevado a"], ["√", "Raiz quadrada"], ["sen", "Seno"], ["cos", "Cosseno"], ["tan", "Tangente"], ["log", "Logaritmo"], ["ln", "Logaritmo natural"], ["π", "Pi"], ["e", "Número e"], ["1/x", "Inverso"], ["x!", "Fatorial"]]
                delegate: Tecla { required property var modelData; t: modelData[0]; diz: modelData[1]; tipo: "f"; width: funcoes.larg; acesa: jan.acesa === t; onApertou: jan.apertar(t) }
            }
        }
        Flow {
            id: basicas
            x: jan.expandida ? 18 + (578 - 9) * 3 / 7 + 9 : 14
            width: (jan.expandida ? (578 - 9) * 4 / 7 : 300) + .5
            anchors.bottom: parent.bottom; anchors.bottomMargin: 14
            spacing: 9
            readonly property real larg: ((jan.expandida ? (578 - 9) * 4 / 7 : 300) - 27) / 4
            Repeater {
                model: [["AC", "c", "Limpar"], ["±", "c", "Trocar o sinal"], ["%", "c", "Por cento"], ["÷", "o", "Dividir"], ["7", "n"], ["8", "n"], ["9", "n"], ["×", "o", "Vezes"], ["4", "n"], ["5", "n"], ["6", "n"], ["−", "o", "Menos"], ["1", "n"], ["2", "n"], ["3", "n"], ["+", "o", "Mais"], ["0", "n"], [",", "n", "Vírgula"], ["=", "o", "Igual"]]
                delegate: Tecla {
                    required property var modelData
                    // enquanto a conta está aberta, o AC apaga um por um (segurar limpa tudo)
                    readonly property bool apagador: modelData[0] === "AC" && Calculo.digitando
                    t: apagador ? "apaga" : modelData[0]; rotulo: modelData[0]; tipo: modelData[1]
                    traco: apagador ? "apagar" : ""
                    diz: apagador ? "Apagar" : modelData[2] || modelData[0]
                    width: modelData[0] === "0" ? basicas.larg * 2 + 9 : basicas.larg
                    acesa: jan.acesa !== "" && (jan.acesa === t || jan.acesa === modelData[0])
                    onApertou: jan.apertar(t)
                    onSegurou: if (modelData[0] === "AC") jan.apertar("AC")
                }
            }
        }

        // ─── contas anteriores
        Rectangle {
            visible: jan.expandida
            anchors { right: parent.right; top: parent.top; bottom: parent.bottom }
            width: 222; color: Qt.rgba(1, 1, 1, .045); topRightRadius: 26; bottomRightRadius: 26
            Texto { x: 18; y: (50 - height) / 2; text: "Contas"; tamanho: 13.5; peso: 600; cor: "#FFFFFF" }
            Text {
                visible: Calculo.contas.length === 0
                anchors { left: parent.left; right: parent.right; margins: 18; top: parent.top; topMargin: 62 }
                wrapMode: Text.WordWrap; text: "As contas que você fizer aparecem aqui"
                font { family: Tema.fonte; pixelSize: 13 } color: Qt.rgba(1, 1, 1, .68)
            }
            ListView {
                id: lista
                anchors { fill: parent; topMargin: 50; bottomMargin: 8 }
                clip: true; boundsBehavior: Flickable.StopAtBounds; reuseItems: true
                model: Calculo.contas
                delegate: Rectangle {
                    id: feita
                    required property var modelData
                    width: lista.width; height: 62
                    color: maFeita.containsMouse ? Qt.rgba(1, 1, 1, maFeita.pressed ? .1 : .05) : "transparent"
                    Rectangle { x: 18; width: parent.width - 36; height: 1; color: Qt.rgba(1, 1, 1, .09) }
                    Text { x: 18; y: 12; width: parent.width - 36; elide: Text.ElideRight; textFormat: Text.PlainText; text: feita.modelData.conta; font { family: Tema.fonte; pixelSize: 13 } color: Qt.rgba(1, 1, 1, .68) }
                    Text { x: 18; y: 31; width: parent.width - 36; elide: Text.ElideRight; textFormat: Text.PlainText; text: feita.modelData.resultado; font { family: Tema.fonte; pixelSize: 17; weight: 500 } color: "#FFFFFF" }
                    Item { id: canto; x: maFeita.mouseX; y: maFeita.mouseY; width: 1; height: 1 }
                    MouseArea {
                        id: maFeita
                        anchors.fill: parent; hoverEnabled: true; acceptedButtons: Qt.LeftButton | Qt.RightButton
                        onClicked: (m) => {
                            const d = feita.modelData
                            if (m.button === Qt.LeftButton) Calculo.reabrir(d.conta, d.resultado, d.valor)
                            else Tema.pedirMenu(canto, ["Copiar o resultado", "Copiar a conta", "-", "Apagar esta", "Apagar todas"], -1, (i) => { if (i === 0) { Calculo.copiarTexto(d.resultado); copiou.mostrar() } else if (i === 1) { Calculo.copiarTexto(d.conta + " = " + d.resultado); copiou.mostrar() } else if (i === 3) Calculo.apagarConta(d.i); else if (i === 4) Calculo.apagarTudo() })
                        }
                    }
                }
            }
        }
        Rectangle {   // "Copiado", por um instante
            id: copiou
            function mostrar() { opacity = 1; some.restart() }
            x: tela.x + 8; y: 62; width: tc.implicitWidth + 20; height: 26; radius: 13; color: Qt.rgba(1, 1, 1, .14); opacity: 0
            Behavior on opacity { NumberAnimation { duration: 140 } }
            Timer { id: some; interval: 1100; onTriggered: copiou.opacity = 0 }
            Text { id: tc; anchors.centerIn: parent; text: "Copiado"; font { family: Tema.fonte; pixelSize: 13; weight: 500 } color: "#FFFFFF" }
        }
    }
}
