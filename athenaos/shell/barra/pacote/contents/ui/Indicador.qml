import QtQuick
import QtQuick.Effects
import org.kde.plasma.plasmoid
import org.kde.plasma.plasma5support as P5Support

// Aviso das teclas (desenho "Athena OS · Teclas de atalho"): som, brilho, mudo, touchpad, câmera, teclado e print.
// Caixa de vidro de 340 px no canto de cima à direita, 10 px abaixo da barra; some sozinha (1,5 s; o print, 5 s).
// Quem avisa é o próprio Plasma (org.kde.osdService) ou a Athena (org.athena.Barra.Indicador: câmera e print).
Window {
    id: ind
    visible: false
    color: "transparent"
    flags: Qt.FramelessWindowHint | Qt.WindowDoesNotAcceptFocus
    transientParent: null

    FontMetrics { id: _fmPx; font.family: "Inter"; font.pixelSize: 100 }
    FontMetrics { id: _fmPt; font.family: "Inter"; font.pointSize: 75 }
    readonly property real kPt: _fmPt.height > 0 ? 0.75 * _fmPx.height / _fmPt.height : 0.75

    property bool esc: false
    readonly property color tx: esc ? "#F2F4F8" : "#1C1F26"
    readonly property color tx2: esc ? Qt.rgba(242 / 255, 244 / 255, 248 / 255, .78) : Qt.rgba(28 / 255, 31 / 255, 38 / 255, .94)
    readonly property color tx3: esc ? Qt.rgba(242 / 255, 244 / 255, 248 / 255, .62) : Qt.rgba(28 / 255, 31 / 255, 38 / 255, .68)
    readonly property color vidro: esc ? Qt.rgba(44 / 255, 46 / 255, 56 / 255, 0.82) : Qt.rgba(252 / 255, 252 / 255, 254 / 255, 0.82)
    readonly property color contorno: esc ? Qt.rgba(1, 1, 1, 0.08) : Qt.rgba(0, 0, 0, 0.08)
    readonly property color trilho: esc ? Qt.rgba(1, 1, 1, 0.14) : Qt.rgba(0, 0, 0, 0.09)
    readonly property color botao: esc ? Qt.rgba(1, 1, 1, 0.12) : Qt.rgba(0, 0, 0, 0.06)
    readonly property color azul: "#3478F6"

    // margens: sombra à esquerda e embaixo; 16 px da borda direita; 10 px abaixo da barra (30 px)
    readonly property int mE: 40
    readonly property int mD: 16
    readonly property int mT: 40
    readonly property int mB: 60
    width: mE + caixa.width + mD
    height: mT + caixa.height + mB

    // o que mostrar
    property string modo: "nivel"         // "nivel" | "chave" | "print"
    property string titulo: ""
    property string sub: ""
    property real frac: 0
    property string valor: ""
    property bool apagado: false
    property string icone: "som"          // nome de um dos desenhos abaixo
    property string iconePequeno: "som0"
    property color corChave: "#8E8E93"
    property string caminhoPrint: ""
    property var gravacao: ({})          // a gravação da tela salva: caminho, segundos, bytes, miniatura
    property real ultimoSom: 0.5
    property real ultimoMic: 0.5
    property string saidaSom: "Alto-falantes"

    Component.onCompleted: Plasmoid.prepararIndicador(ind)

    // ── desenhos (traço 1.8, caixa 24×24), os mesmos do desenho aprovado ──
    readonly property var desenhos: ({
        "som0": '<path d="M4 9.5h3.2L12 5.5v13l-4.8-4H4z" fill="C" stroke="C"/>',
        "som": '<path d="M4 9.5h3.2L12 5.5v13l-4.8-4H4z" fill="C" stroke="C"/><path d="M15.5 9a4 4 0 0 1 0 6"/><path d="M18 6.5a7.5 7.5 0 0 1 0 11"/>',
        "mudo": '<path d="M4 9.5h3.2L12 5.5v13l-4.8-4H4z" fill="C" stroke="C"/><path d="M16 9.5l5 5M21 9.5l-5 5"/>',
        "sol": '<circle cx="12" cy="12" r="4" fill="C" stroke="C"/><path d="M12 2.8v2.4M12 18.8v2.4M2.8 12h2.4M18.8 12h2.4M5.5 5.5l1.7 1.7M16.8 16.8l1.7 1.7M5.5 18.5l1.7-1.7M16.8 7.2l1.7-1.7"/>',
        "solP": '<circle cx="12" cy="12" r="3" fill="C" stroke="C"/><path d="M12 5v1M12 18v1M5 12h1M18 12h1M7 7l.6.6M16.4 16.4l.6.6M7 17l.6-.6M16.4 7.6l.6-.6"/>',
        "teclaLuz": '<rect x="3" y="9" width="18" height="10" rx="2"/><path d="M7 13h1M11 13h2M16 13h1M8 16h8M12 3v2M7 4.5l1 1.5M17 4.5l-1 1.5"/>',
        "mic": '<rect x="9" y="3.5" width="6" height="11" rx="3" fill="C" stroke="C"/><path d="M6 11.5a6 6 0 0 0 12 0M12 17.5v3"/>',
        "micMudo": '<rect x="9" y="3.5" width="6" height="11" rx="3" fill="C" stroke="C"/><path d="M6 11.5a6 6 0 0 0 12 0M12 17.5v3M3 3l18 18"/>',
        "touch": '<rect x="3.5" y="5" width="17" height="14" rx="2.5"/><path d="M3.5 15h17M12 15v4"/>',
        "touchOff": '<rect x="3.5" y="5" width="17" height="14" rx="2.5"/><path d="M3.5 15h17M12 15v4"/><path d="M3 3l18 18" stroke-width="2.2"/>',
        "cam": '<rect x="3" y="7" width="12.5" height="10" rx="2"/><path d="M15.5 10.5l5-3v9l-5-3"/>',
        "camOff": '<rect x="3" y="7" width="12.5" height="10" rx="2"/><path d="M15.5 10.5l5-3v9l-5-3"/><path d="M3 3l18 18" stroke-width="2.2"/>',
        "teclado": '<rect x="2.5" y="6" width="19" height="12" rx="2"/><path d="M6.5 10h1M10 10h1M13.5 10h1M17 10h1M8 14h8"/>',
        "wifi": '<path d="M4 10a11.5 11.5 0 0 1 16 0M7 13.2a7 7 0 0 1 10 0"/><circle cx="12" cy="16.8" r="1.5" fill="C" stroke="none"/>',
        "wifiOff": '<path d="M4 10a11.5 11.5 0 0 1 16 0M7 13.2a7 7 0 0 1 10 0"/><circle cx="12" cy="16.8" r="1.5" fill="C" stroke="none"/><path d="M3 3l18 18" stroke-width="2.2"/>',
        "bt": '<path d="M7 7.5l10 9-5 4.5v-18l5 4.5-10 9"/>',
        "info": '<circle cx="12" cy="12" r="8.5"/><path d="M12 11v5.5"/><circle cx="12" cy="7.8" r="1.2" fill="C" stroke="none"/>'
    })
    function svg(nome, cor, largura) {
        const c = String(cor)
        const d = (desenhos[nome] || desenhos["info"]).split("C").join(c)
        return "data:image/svg+xml;utf8," + encodeURIComponent('<svg xmlns="http://www.w3.org/2000/svg" width="48" height="48" viewBox="0 0 24 24" fill="none" stroke="'
               + c + '" stroke-width="' + (largura || 1.8) + '" stroke-linecap="round" stroke-linejoin="round">' + d + '</svg>')
    }
    // cor sólida (sem transparência) para o desenho do SVG
    function solida(c) { return Qt.rgba(c.r, c.g, c.b, 1) }

    // ── quem chama ──
    function nivel(ic, v, maximo, texto) {
        const f = Math.max(0, Math.min(1, v / Math.max(1, maximo)))
        apagado = false; modo = "nivel"
        if (ic.indexOf("audio-volume") === 0) {
            ultimoSom = f; titulo = "Som"; sub = saidaSom; icone = "som"; iconePequeno = "som0"
            lerSaida()
        } else if (ic.indexOf("microphone") === 0) {
            ultimoMic = f; titulo = "Microfone"; sub = texto || "Entrada de som"; icone = "mic"; iconePequeno = "mic"
        } else if (ic === "input-keyboard-brightness") {
            titulo = "Luz do teclado"; sub = ""; icone = "teclaLuz"; iconePequeno = "teclaLuz"
        } else if (ic.indexOf("brightness") >= 0) {
            titulo = "Brilho"; sub = texto || "Tela do notebook"; icone = "sol"; iconePequeno = "solP"
        } else {
            titulo = texto || "Volume"; sub = ""; icone = "som"; iconePequeno = "som0"
        }
        frac = f; valor = Math.round(v) + "%"
        mostrar(1500)
    }
    function textoAviso(ic, t) {
        if (ic === "print") tC.text = "Copiar"
        if (ic === "audio-volume-muted") {
            modo = "nivel"; titulo = "Som"; sub = saidaSom; icone = "mudo"; iconePequeno = "som0"
            frac = ultimoSom; valor = "Mudo"; apagado = true; lerSaida(); mostrar(1500); return
        }
        if (ic === "microphone-sensitivity-muted") {
            modo = "nivel"; titulo = "Microfone"; sub = "Entrada de som"; icone = "micMudo"; iconePequeno = "mic"
            frac = ultimoMic; valor = "Mudo"; apagado = true; mostrar(1500); return
        }
        if (ic === "print") {
            modo = "print"; caminhoPrint = t; mostrar(5000); return
        }
        // gravar a tela (Meta+Shift+R): começou (some em 3 s) e salvou (com a miniatura e "Abrir")
        if (ic === "gravando") { modo = "gravando"; mostrar(3000); return }
        if (ic === "gravacao-salva") {
            try { gravacao = JSON.parse(t) } catch (e) { gravacao = {} }
            modo = "gravacao"; mostrar(6000); return
        }
        if (ic === "gravacao-cancelada") { modo = "chave"; icone = "info"; corChave = "#8E8E93"; titulo = "Gravação cancelada"; sub = "Nada foi salvo"; mostrar(2500); return }
        if (ic === "gravacao-erro") { modo = "chave"; icone = "info"; corChave = "#FF3B30"; titulo = "Gravação da tela"; sub = t; mostrar(5000); return }
        modo = "chave"
        const tabela = {
            "input-touchpad-off": ["touchOff", "#8E8E93", "Touchpad desligado", "Aperte F6 para ligar de novo"],
            "input-touchpad-on": ["touch", azul, "Touchpad ligado", "Aperte F6 para desligar"],
            "camera-desligada": ["camOff", "#FF3B30", "Câmera desligada", "Nenhum app consegue usar · F10 liga"],
            "camera-ligada": ["cam", "#34C759", "Câmera ligada", "Os apps podem usar de novo · F10 desliga"],
            "captura-copiada": ["info", "#34C759", "Captura copiada", t + ". Cole com Ctrl+V"],
            "captura-erro": ["info", "#FF3B30", "Captura de tela", t],
            "keyboard-layout": ["teclado", "#8E8E93", "Teclado", t],
            "network-wireless-on": ["wifi", azul, "Wi-Fi ligado", ""],
            "network-wireless-off": ["wifiOff", "#8E8E93", "Wi-Fi desligado", ""],
            "preferences-system-bluetooth": ["bt", azul, "Bluetooth ligado", ""],
            "preferences-system-bluetooth-inactive": ["bt", "#8E8E93", "Bluetooth desligado", ""]
        }
        const l = tabela[ic] || ["info", "#8E8E93", t, ""]
        icone = l[0]; corChave = l[1]; titulo = l[2]; sub = l[3]
        mostrar(1500)
    }

    // nome da saída de som em português: fone, HDMI, Bluetooth (o nome do aparelho) ou alto-falantes
    P5Support.DataSource {
        id: rodar
        engine: "executable"
        onNewData: (fonte, dados) => {
            disconnectSource(fonte)
            const saida = String(dados["stdout"] || "")
            const quebra = saida.indexOf("\n")
            if (quebra < 0) return
            const padrao = saida.slice(0, quebra).trim()
            let lista = []
            try { lista = JSON.parse(saida.slice(quebra + 1)) } catch (e) { return }
            const s = lista.find(x => x.name === padrao)
            if (!s) return
            const porta = String(s.active_port || "").toLowerCase()
            let nome = "Alto-falantes"
            if (padrao.indexOf("bluez") >= 0) nome = String(s.description || "Bluetooth")
            else if (porta.indexOf("headphone") >= 0 || porta.indexOf("headset") >= 0) nome = "Fone de ouvido"
            else if (porta.indexOf("hdmi") >= 0 || padrao.indexOf("hdmi") >= 0) nome = "TV ou monitor (HDMI)"
            else if (padrao.indexOf("usb") >= 0) nome = String(s.description || "Som USB")
            ind.saidaSom = nome
            if (ind.titulo === "Som") ind.sub = nome
        }
    }
    function lerSaida() { rodar.connectSource("sh -c 'pactl get-default-sink; pactl -f json list sinks' #" + Date.now()) }
    P5Support.DataSource { id: abrir; engine: "executable"; onNewData: (fonte) => disconnectSource(fonte) }

    // ── aparecer e sumir ──
    Timer { id: some; onTriggered: { caixa.opacity = 0; fim.restart() } }
    Timer { id: fim; interval: 220; onTriggered: ind.visible = false }
    function mostrar(ms) {
        fim.stop()
        if (!visible) { caixa.opacity = 0; caixa.desce = -6 }
        visible = true
        caixa.opacity = 1; caixa.desce = 0
        some.interval = ms; some.restart()
        Qt.callLater(reforma)
    }
    function reforma() {
        const r = Qt.rect(caixa.x, caixa.y, caixa.width, caixa.height)
        if (modo === "print" || modo === "gravacao") Plasmoid.forma(ind, r, 18, 1.6)        // o print tem botões: a caixa recebe clique
        else Plasmoid.formaSemToque(ind, r, 18)
    }

    // sombra (0 12px 36px) só por fora da caixa
    Item { id: fonteSombra; anchors.fill: parent; visible: false
        Rectangle { x: caixa.x; y: caixa.y; width: caixa.width; height: caixa.height; radius: 18; color: "black" } }
    Item { id: furo; anchors.fill: parent; visible: false; layer.enabled: true
        Rectangle { x: caixa.x; y: caixa.y; width: caixa.width; height: caixa.height; radius: 18; color: "black" } }
    MultiEffect {
        anchors.fill: parent; source: fonteSombra; opacity: caixa.opacity
        shadowEnabled: true; shadowColor: Qt.rgba(0, 0, 0, ind.esc ? 0.35 : 0.18); shadowVerticalOffset: 12
        blurMax: 36; shadowBlur: 1.0; maskEnabled: true; maskSource: furo; maskInverted: true; autoPaddingEnabled: false
    }

    Rectangle {
        id: caixa
        property real desce: 0
        x: ind.mE; y: ind.mT + desce
        width: ind.modo === "gravando" ? 380 : ind.modo === "gravacao" ? 400 : ind.modo === "print" ? 366 : 340        // (no print cabe "Copiado", com a mesma folga dos dois lados)
        height: ind.modo === "nivel" ? 82 : ind.modo === "print" ? 132 : ind.modo === "gravacao" ? 72 : 64
        radius: 18
        color: ind.vidro
        border { width: 1; color: ind.contorno }
        Behavior on opacity { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }
        Behavior on desce { NumberAnimation { duration: 220; easing.type: Easing.OutCubic } }
        onHeightChanged: Qt.callLater(ind.reforma)

        // ── som, brilho, microfone ──
        Item {
            anchors.fill: parent
            visible: ind.modo === "nivel"
            Text { x: 16; y: 14; text: ind.titulo; color: ind.tx; font { family: "Inter"; pixelSize: 13; weight: 650 } }
            Text { anchors.right: parent.right; anchors.rightMargin: 16; y: 15; width: 200; horizontalAlignment: Text.AlignRight
                   elide: Text.ElideLeft; text: ind.sub; color: ind.tx2; font { family: "Inter"; pixelSize: 12; weight: 500 } }
            Image { x: 16; y: 46; width: 18; height: 18; sourceSize: Qt.size(36, 36); source: ind.svg(ind.iconePequeno, ind.solida(ind.tx2)) }
            Rectangle {
                id: trilho
                x: 46; y: 52; width: 340 - 46 - 30 - 12 - 40 - 16 - 12; height: 6; radius: 3
                color: ind.trilho
                Rectangle {
                    width: Math.max(6, parent.width * ind.frac); height: 6; radius: 3
                    color: ind.apagado ? ind.tx3 : ind.azul
                    Behavior on width { NumberAnimation { duration: 120; easing.type: Easing.OutCubic } }
                }
                Rectangle {
                    x: parent.width * ind.frac - 8; y: -5; width: 16; height: 16; radius: 8; color: "white"
                    border { width: 0.5; color: Qt.rgba(0, 0, 0, 0.08) }
                    Behavior on x { NumberAnimation { duration: 120; easing.type: Easing.OutCubic } }
                }
            }
            Image { x: trilho.x + trilho.width + 12; y: 46; width: 18; height: 18; sourceSize: Qt.size(36, 36); source: ind.svg(ind.icone, ind.solida(ind.tx2)) }
            Text { anchors.right: parent.right; anchors.rightMargin: 16; y: 47; width: 40; horizontalAlignment: Text.AlignRight
                   text: ind.valor; color: ind.tx; font { family: "Inter"; pixelSize: 13; weight: 600; features: { "tnum": 1 } } }
        }

        // ── liga/desliga (touchpad, câmera, teclado, Wi-Fi) ──
        Item {
            anchors.fill: parent
            visible: ind.modo === "chave"
            Rectangle {
                x: 16; anchors.verticalCenter: parent.verticalCenter; width: 36; height: 36; radius: 10; color: ind.corChave
                Image { anchors.centerIn: parent; width: 22; height: 22; sourceSize: Qt.size(44, 44); source: ind.svg(ind.icone, "#ffffff", 2) }
            }
            Column {
                x: 64; anchors.verticalCenter: parent.verticalCenter; spacing: 2; width: 340 - 64 - 16
                Text { width: parent.width; elide: Text.ElideRight; text: ind.titulo; color: ind.tx; font { family: "Inter"; pixelSize: 13; weight: 650 } }
                Text { width: parent.width; elide: Text.ElideRight; visible: text !== ""; text: ind.sub; color: ind.tx2; font { family: "Inter"; pixelSize: 12 } }
            }
        }

        // ── gravando a tela ──
        Item {
            anchors.fill: parent
            visible: ind.modo === "gravando"
            Rectangle {
                x: 16; anchors.verticalCenter: parent.verticalCenter; width: 32; height: 32; radius: 16; color: "#FF3B30"
                Rectangle { anchors.centerIn: parent; width: 12; height: 12; radius: 6; color: "white" }
            }
            Column {
                x: 60; anchors.verticalCenter: parent.verticalCenter; spacing: 2; width: parent.width - 60 - 16
                Text { text: "Gravando a tela"; color: ind.tx; font { family: "Inter"; pointSize: 13.5 * ind.kPt; weight: 600 } }
                Text { width: parent.width; elide: Text.ElideRight; text: "Para parar: clique no ponto vermelho ou Windows+Shift+R"; color: ind.tx2; font { family: "Inter"; pixelSize: 12 } }
            }
        }

        // ── gravação salva ──
        Item {
            anchors.fill: parent
            visible: ind.modo === "gravacao"
            function duracao(s) { s = Math.round(s || 0); const m = Math.floor(s / 60); return m > 0 ? m + " min " + (s % 60) + " s" : s + " s" }
            function tamanho(b) { b = b || 0; return b >= 1e9 ? (b / 1e9).toFixed(1).replace(".", ",") + " GB" : b >= 1e6 ? Math.round(b / 1e6) + " MB" : Math.max(1, Math.round(b / 1e3)) + " KB" }
            MouseArea {
                anchors.fill: parent
                onClicked: { if (ind.gravacao.caminho) abrir.connectSource("athena-arquivos --selecionar '" + String(ind.gravacao.caminho).replace(/'/g, "") + "'"); some.interval = 1; some.restart() }
            }
            Rectangle {
                id: miniGrav
                x: 16; anchors.verticalCenter: parent.verticalCenter; width: 72; height: 44; radius: 8; clip: true
                color: "#2B2D36"
                Image { anchors.fill: parent; fillMode: Image.PreserveAspectCrop; asynchronous: true; cache: false
                        sourceSize: Qt.size(144, 88); source: ind.gravacao.miniatura ? "file://" + ind.gravacao.miniatura : "" }
                Rectangle {
                    anchors.centerIn: parent; width: 20; height: 20; radius: 10; color: Qt.rgba(0, 0, 0, 0.45)
                    Image { anchors.centerIn: parent; anchors.horizontalCenterOffset: 1; width: 8; height: 9; sourceSize: Qt.size(16, 18)
                            source: "data:image/svg+xml;utf8,<svg xmlns='http://www.w3.org/2000/svg' viewBox='0 0 8 9'><path d='M0 0l8 4.5L0 9z' fill='white'/></svg>" }
                }
            }
            Column {
                x: 16 + 72 + 12; anchors.verticalCenter: parent.verticalCenter; spacing: 2
                width: parent.width - x - botaoAbrir.width - 16 - 12
                Text { text: "Gravação salva"; color: ind.tx; font { family: "Inter"; pointSize: 13.5 * ind.kPt; weight: 600 } }
                Text { width: parent.width; elide: Text.ElideRight; color: ind.tx2; font { family: "Inter"; pixelSize: 12 }
                       text: "Vídeos · " + parent.parent.duracao(ind.gravacao.segundos) + " · " + parent.parent.tamanho(ind.gravacao.bytes) }
            }
            Rectangle {
                id: botaoAbrir
                anchors { right: parent.right; rightMargin: 16; verticalCenter: parent.verticalCenter }
                width: tAbrirG.implicitWidth + 24; height: 28; radius: 7
                color: maAG.pressed ? Qt.darker(ind.botao, 1.4) : ind.botao
                Text { id: tAbrirG; anchors.centerIn: parent; text: "Abrir"; color: ind.tx; font { family: "Inter"; pixelSize: 13; weight: 500 } }
                MouseArea { id: maAG; anchors.fill: parent
                    onClicked: { if (ind.gravacao.caminho) abrir.connectSource("xdg-open '" + String(ind.gravacao.caminho).replace(/'/g, "") + "'"); some.interval = 1; some.restart() } }
            }
            HoverHandler { onHoveredChanged: if (hovered) some.stop(); else some.restart() }
        }

        // ── print salvo ──
        Item {
            anchors.fill: parent
            visible: ind.modo === "print"
            Rectangle {
                x: 12; y: 12; width: 192; height: 108; radius: 8; clip: true; color: "transparent"
                border { width: 1; color: Qt.rgba(0, 0, 0, 0.1) }
                Image { anchors.fill: parent; anchors.margins: 1; fillMode: Image.PreserveAspectCrop; asynchronous: true; cache: false
                        sourceSize: Qt.size(384, 216); source: ind.caminhoPrint ? "file://" + ind.caminhoPrint : "" }
            }
            Column {
                x: 216; anchors.verticalCenter: parent.verticalCenter; spacing: 3
                Text { text: "Print salvo"; color: ind.tx; font { family: "Inter"; pixelSize: 13; weight: 650 } }
                Text { text: "Em Imagens › Prints"; color: ind.tx2; font { family: "Inter"; pixelSize: 12 } }
                Item { width: 1; height: 5 }
                Row {
                    spacing: 6
                    Rectangle {
                        width: tA.implicitWidth + 24; height: 28; radius: 8; color: maA.pressed ? Qt.darker(ind.azul, 1.15) : ind.azul
                        Text { id: tA; anchors.centerIn: parent; text: "Abrir"; color: "white"; font { family: "Inter"; pixelSize: 12; weight: 600 } }
                        MouseArea { id: maA; anchors.fill: parent; onClicked: { abrir.connectSource("xdg-open '" + ind.caminhoPrint.replace(/'/g, "") + "'"); some.interval = 1; some.restart() } }
                    }
                    Rectangle {
                        width: tC.implicitWidth + 24; height: 28; radius: 8; color: maC.pressed ? Qt.darker(ind.botao, 1.4) : ind.botao
                        Text { id: tC; anchors.centerIn: parent; text: "Copiar"; color: ind.tx; font { family: "Inter"; pixelSize: 12; weight: 600 } }
                        MouseArea { id: maC; anchors.fill: parent
                            onClicked: { abrir.connectSource("sh -c \"wl-copy --type image/png < '" + ind.caminhoPrint.replace(/'/g, "") + "'\""); tC.text = "Copiado"; some.interval = 900; some.restart() } }
                    }
                }
            }
            HoverHandler { onHoveredChanged: if (hovered) some.stop(); else some.restart() }
        }
    }

    Connections {
        target: Plasmoid
        function onIndicadorNivel(icone, valor, maximo, texto) { ind.nivel(icone, valor, maximo, texto) }
        function onIndicadorTexto(icone, texto) { ind.textoAviso(icone, texto) }
    }
}
