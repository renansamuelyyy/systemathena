import QtQuick
import Qt.labs.platform as Plataforma
import QtQuick.Window
import QtMultimedia
import QtQuick.Effects

// Câmera (desenho "O que faltava", pranchas 1 a 3): janela escura de cantos 20, a imagem da câmera ocupando tudo,
// em cima a câmera escolhida (e o tempo, gravando) e os três botões; embaixo a miniatura da última foto, o botão
// de tirar (branco; gravando vira um quadrado vermelho), Foto | Vídeo, a contagem (desligada, 3 s, 10 s) e espelhar.
Window {
    id: jan
    // em tela pequena (ou com escala alta) a janela nasce menor, para caber entre a barra (30) e a doca (131)
    width: Math.min(1040, Math.max(minimumWidth, (Screen.width || 4000) - 40))
    height: Math.min(672, Math.max(minimumHeight, (Screen.height || 4000) - 172))
    minimumWidth: 640
    minimumHeight: Math.min(440, (Screen.height || 4000) - 172)
    visible: true
    color: "transparent"
    title: "Câmera"
    flags: Qt.Window | Qt.FramelessWindowHint

    property bool video: false
    property int contagem: 0                    // 0, 3 ou 10 segundos
    property int faltam: 0
    property bool espelhar: true
    property string ultima: Pastas.ultima()
    property int cameraIndice: 0
    readonly property bool gravando: gravador.recorderState === MediaRecorder.RecordingState
    readonly property bool temCamera: dispositivos.videoInputs.length > 0
    readonly property bool maximizada: visibility === Window.Maximized || visibility === Window.FullScreen

    function preparar() { Janela.preparar(jan, maximizada ? 0 : 20, true) }
    onVisibleChanged: if (visible) Qt.callLater(preparar)

    MediaDevices { id: dispositivos }
    CaptureSession {
        id: sessao
        camera: Camera {
            id: camera
            active: jan.temCamera
            cameraDevice: jan.temCamera ? dispositivos.videoInputs[Math.min(jan.cameraIndice, dispositivos.videoInputs.length - 1)] : dispositivos.defaultVideoInput
        }
        imageCapture: ImageCapture {
            id: foto
            onImageSaved: (id, arquivo) => { jan.ultima = arquivo; miniatura.recarregar() }
        }
        recorder: MediaRecorder {
            id: gravador
            quality: MediaRecorder.HighQuality
            mediaFormat { fileFormat: MediaFormat.MPEG4; videoCodec: MediaFormat.VideoCodec.H264; audioCodec: MediaFormat.AudioCodec.AAC }
            onRecorderStateChanged: if (recorderState === MediaRecorder.StoppedState && actualLocation.toString() !== "") {
                jan.ultima = decodeURIComponent(actualLocation.toString().replace(/^file:\/\//, "")); miniatura.recarregar()
            }
        }
        audioInput: jan.video ? entradaSom : null
        videoOutput: saida
    }
    AudioInput { id: entradaSom }

    // ── barra de cima
    Plataforma.MenuBar {
        Plataforma.Menu { title: "Arquivo"
            Plataforma.MenuItem { text: jan.video ? (jan.gravando ? "Parar de gravar" : "Gravar") : "Tirar foto"; enabled: jan.temCamera; onTriggered: jan.disparar() }
            Plataforma.MenuSeparator {}
            Plataforma.MenuItem { text: "Abrir a última"; enabled: jan.ultima !== ""; onTriggered: Pastas.abrir(jan.ultima) }
        }
        Plataforma.Menu { title: "Modo"
            Plataforma.MenuItem { text: "Foto"; shortcut: "Ctrl+1"; checkable: true; checked: !jan.video; enabled: !jan.gravando; onTriggered: jan.video = false }
            Plataforma.MenuItem { text: "Vídeo"; shortcut: "Ctrl+2"; checkable: true; checked: jan.video; enabled: !jan.gravando; onTriggered: jan.video = true }
            Plataforma.MenuSeparator {}
            Plataforma.MenuItem { text: "Sem contagem"; checkable: true; checked: jan.contagem === 0; onTriggered: jan.contagem = 0 }
            Plataforma.MenuItem { text: "Contar 3 segundos"; checkable: true; checked: jan.contagem === 3; onTriggered: jan.contagem = 3 }
            Plataforma.MenuItem { text: "Contar 10 segundos"; checkable: true; checked: jan.contagem === 10; onTriggered: jan.contagem = 10 }
            Plataforma.MenuSeparator {}
            Plataforma.MenuItem { text: "Espelhar"; checkable: true; checked: jan.espelhar; onTriggered: jan.espelhar = !jan.espelhar }
            Plataforma.MenuItem { text: "Trocar de câmera"; enabled: dispositivos.videoInputs.length > 1; onTriggered: jan.cameraIndice = (jan.cameraIndice + 1) % dispositivos.videoInputs.length }
        }
        MenuJanela { janela: jan }
    }

    function disparar() {
        if (!temCamera) return
        if (video && gravando) { gravador.stop(); return }
        if (contagem > 0 && faltam === 0) { faltam = contagem; relogio.start(); return }
        agir()
    }
    function agir() {
        if (video) { gravador.outputLocation = "file://" + Pastas.novoVideo(); gravador.record() }
        else { foto.captureToFile(Pastas.novaFoto()); clarao.opacity = .9; apagar.start() }
    }
    Timer { id: relogio; interval: 1000; repeat: true; onTriggered: { jan.faltam--; if (jan.faltam <= 0) { stop(); jan.agir() } } }

    Rectangle { id: cantos; anchors.fill: parent; radius: jan.maximizada ? 0 : 20; visible: false; layer.enabled: true }
    Rectangle {
        id: corpo
        anchors.fill: parent
        radius: jan.maximizada ? 0 : 20
        color: "#16171C"
        clip: true
        // "clip" corta em retângulo: é a máscara que faz os cantos redondos (sem ela, o escurecido de cima e de baixo sobrava nas quinas)
        layer.enabled: !jan.maximizada
        layer.smooth: true
        layer.effect: MultiEffect { maskEnabled: true; maskSource: cantos; maskThresholdMin: .5; maskSpreadAtMin: 1 }

        VideoOutput {
            id: saida
            anchors.fill: parent
            fillMode: VideoOutput.PreserveAspectCrop
            transform: Scale { origin.x: saida.width / 2; xScale: jan.espelhar ? -1 : 1 }
        }

        // sem câmera
        Column {
            visible: !jan.temCamera
            anchors.centerIn: parent
            spacing: 10
            Item {
                anchors.horizontalCenter: parent.horizontalCenter
                width: 64; height: 64
                Rectangle { anchors.fill: parent; radius: 32; color: Qt.rgba(1, 1, 1, .08) }
                Simbolo { anchors.centerIn: parent; nome: "camera"; tamanho: 30; cor: Qt.rgba(1, 1, 1, .7) }
            }
            Text { anchors.horizontalCenter: parent.horizontalCenter; text: "Nenhuma câmera encontrada"; font { family: Tema.fonte; pixelSize: 17; weight: 600 } color: "#FFFFFF" }
            Texto { anchors.horizontalCenter: parent.horizontalCenter; text: "Ligue a câmera (tecla da câmera ou na barra) ou conecte uma webcam."; tamanho: 13; cor: Qt.rgba(1, 1, 1, .6) }
        }

        // clarão da foto
        Rectangle { id: clarao; anchors.fill: parent; color: "white"; opacity: 0 }
        NumberAnimation { id: apagar; target: clarao; property: "opacity"; to: 0; duration: 260; easing.type: Easing.OutQuad }

        // contagem
        Rectangle {
            visible: jan.faltam > 0
            anchors.centerIn: parent
            anchors.verticalCenterOffset: -40
            width: 120; height: 120; radius: 60
            color: Qt.rgba(0, 0, 0, .35)
            Text { anchors.centerIn: parent; text: jan.faltam; font { family: Tema.fonte; pixelSize: 64; weight: 600 } color: "white" }
        }

        // ── em cima: câmera escolhida, o tempo gravando, os três botões
        Rectangle {
            anchors { left: parent.left; right: parent.right; top: parent.top }
            height: 52
            gradient: Gradient { GradientStop { position: 0; color: Qt.rgba(0, 0, 0, .45) } GradientStop { position: 1; color: "transparent" } }
            MouseArea { anchors.fill: parent; property real px: 0; property real py: 0; property bool indo: false
                onPressed: (e) => { px = e.x; py = e.y; indo = false }
                onPositionChanged: (e) => { if (!indo && Math.abs(e.x - px) + Math.abs(e.y - py) > 5) { indo = true; Janela.mover(jan) } }
                onDoubleClicked: jan.maximizada ? jan.showNormal() : jan.showMaximized() }
            Rectangle {
                visible: jan.temCamera
                x: 18; anchors.verticalCenter: parent.verticalCenter
                height: 28; width: escolha.implicitWidth + 24 + (dispositivos.videoInputs.length > 1 ? 18 : 0); radius: 14
                color: Qt.rgba(0, 0, 0, .35)
                Row {
                    x: 12; anchors.verticalCenter: parent.verticalCenter
                    spacing: 7
                    Simbolo { anchors.verticalCenter: parent.verticalCenter; nome: "camera"; tamanho: 15; cor: "white" }
                    Texto { id: escolha; anchors.verticalCenter: parent.verticalCenter; text: camera.cameraDevice.description || "Câmera"; tamanho: 12.5; peso: 500; cor: "white" }
                    Simbolo { visible: dispositivos.videoInputs.length > 1; anchors.verticalCenter: parent.verticalCenter; nome: "chevron"; tamanho: 11; cor: "white"; rotation: 90 }
                }
                // várias câmeras: cada clique passa para a próxima
                MouseArea { anchors.fill: parent; enabled: dispositivos.videoInputs.length > 1; cursorShape: Qt.PointingHandCursor
                            onClicked: jan.cameraIndice = (jan.cameraIndice + 1) % dispositivos.videoInputs.length }
            }
            Rectangle {
                visible: jan.gravando
                anchors.centerIn: parent
                height: 28; width: tempo.implicitWidth + 36; radius: 14
                color: "#FF3B30"
                Rectangle { x: 12; anchors.verticalCenter: parent.verticalCenter; width: 8; height: 8; radius: 4; color: "white" }
                Texto { id: tempo; x: 26; anchors.verticalCenter: parent.verticalCenter; tamanho: 13; peso: 600; cor: "white"
                        text: { const s = Math.floor(gravador.duration / 1000); return Math.floor(s / 60) + ":" + String(s % 60).padStart(2, "0") } }
            }
            Row {
                anchors { right: parent.right; rightMargin: 18; verticalCenter: parent.verticalCenter }
                spacing: 8
                Repeater {
                    model: [{ c: "#FEBC2E", a: "min" }, { c: "#28C840", a: "max" }, { c: "#FF5F57", a: "fechar" }]
                    delegate: Rectangle {
                        required property var modelData
                        width: 13; height: 13; radius: 6.5; color: jan.active ? modelData.c : "#5A5D68"
                        MouseArea { anchors.fill: parent; anchors.margins: -4
                            onClicked: modelData.a === "min" ? jan.showMinimized() : modelData.a === "max" ? (jan.maximizada ? jan.showNormal() : jan.showMaximized()) : jan.close() }
                    }
                }
            }
        }

        // ── embaixo
        Rectangle {
            anchors { left: parent.left; right: parent.right; bottom: parent.bottom }
            height: 124
            gradient: Gradient { GradientStop { position: 0; color: "transparent" } GradientStop { position: 1; color: Qt.rgba(0, 0, 0, .6) } }

            // última foto ou vídeo
            Rectangle {
                id: miniatura
                x: 40; y: 42
                width: 44; height: 44; radius: 10
                visible: jan.ultima !== ""
                color: "#2B2D36"
                border { width: 2; color: Qt.rgba(1, 1, 1, .85) }
                clip: true
                function recarregar() { img.source = ""; img.source = jan.ultima !== "" && !/\.mp4$/i.test(jan.ultima) ? "file://" + jan.ultima : "" }
                Component.onCompleted: recarregar()
                Image { id: img; anchors.fill: parent; anchors.margins: 2; fillMode: Image.PreserveAspectCrop; sourceSize: Qt.size(96, 96); asynchronous: true }
                Simbolo { visible: /\.mp4$/i.test(jan.ultima); anchors.centerIn: parent; nome: "play"; tamanho: 16; cor: "white" }
                MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: Pastas.abrir(jan.ultima) }
            }

            Column {
                anchors { horizontalCenter: parent.horizontalCenter; top: parent.top; topMargin: 14 }
                spacing: 12
                // o botão de tirar
                Rectangle {
                    anchors.horizontalCenter: parent.horizontalCenter
                    width: 68; height: 68; radius: 34
                    color: "transparent"
                    border { width: 3; color: "white" }
                    opacity: jan.temCamera ? 1 : .4
                    Rectangle {
                        anchors.centerIn: parent
                        width: jan.gravando ? 24 : 54; height: width
                        radius: jan.gravando ? 6 : 27
                        color: jan.video ? "#FF3B30" : "white"
                        scale: maF.pressed ? .9 : 1
                        Behavior on width { NumberAnimation { duration: 160; easing.type: Easing.OutCubic } }
                        Behavior on radius { NumberAnimation { duration: 160 } }
                    }
                    MouseArea { id: maF; anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: jan.disparar() }
                }
                // Foto | Vídeo
                Rectangle {
                    anchors.horizontalCenter: parent.horizontalCenter
                    width: linhaModo.implicitWidth + 4; height: 30; radius: 15
                    color: Qt.rgba(0, 0, 0, .35)
                    Row {
                        id: linhaModo
                        x: 2; y: 2
                        spacing: 2
                        Repeater {
                            model: [{ t: "Foto", v: false }, { t: "Vídeo", v: true }]
                            delegate: Rectangle {
                                required property var modelData
                                readonly property bool sel: jan.video === modelData.v
                                width: rotulo.implicitWidth + 28; height: 26; radius: 13
                                color: sel ? Qt.rgba(1, 1, 1, .92) : "transparent"
                                Texto { id: rotulo; anchors.centerIn: parent; text: modelData.t; tamanho: 13; peso: 600; cor: parent.sel ? "#1C1F26" : Qt.rgba(1, 1, 1, .85) }
                                MouseArea { anchors.fill: parent; enabled: !jan.gravando; onClicked: jan.video = modelData.v }
                            }
                        }
                    }
                }
            }

            Row {
                anchors { right: parent.right; rightMargin: 40; top: parent.top; topMargin: 38 }
                spacing: 10
                Rectangle {   // contagem: desligada → 3 s → 10 s
                    width: 40; height: 40; radius: 20
                    color: jan.contagem > 0 ? Qt.rgba(1, 214 / 255, 10 / 255, .95) : Qt.rgba(1, 1, 1, .16)
                    Texto { visible: jan.contagem > 0; anchors.centerIn: parent; text: jan.contagem + "s"; tamanho: 12.5; peso: 700; cor: "#1C1F26" }
                    Simbolo { visible: jan.contagem === 0; anchors.centerIn: parent; nome: "relogio"; tamanho: 18; cor: "white" }
                    MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: jan.contagem = jan.contagem === 0 ? 3 : jan.contagem === 3 ? 10 : 0 }
                }
                Rectangle {   // espelhar
                    width: 40; height: 40; radius: 20
                    color: jan.espelhar ? Qt.rgba(1, 1, 1, .16) : Qt.rgba(1, 1, 1, .06)
                    Simbolo { anchors.centerIn: parent; nome: "espelhar"; tamanho: 18; cor: jan.espelhar ? "white" : Qt.rgba(1, 1, 1, .5) }
                    MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: jan.espelhar = !jan.espelhar }
                }
            }
        }
    }

    Shortcut { sequences: ["Space", "Return"]; onActivated: jan.disparar() }
    Shortcut { sequence: "Escape"; onActivated: { if (jan.faltam > 0) { relogio.stop(); jan.faltam = 0 } } }
    Shortcut { sequence: StandardKey.Quit; onActivated: jan.close() }
    onClosing: if (jan.gravando) gravador.stop()
}
