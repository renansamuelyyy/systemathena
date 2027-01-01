import QtQuick
import QtQuick.Effects
import QtQuick.Window
import org.kde.plasma.plasmoid
import org.kde.plasma.plasma5support as P5Support

// Painéis da barra (desenho "Athena OS · Barra e doca", pranchas 3, 4 e 5): Temperatura, Conectados (ejetar) e Teclado.
// Uma janela só, que troca de conteúdo; abre embaixo do ícone e fecha ao clicar fora.
Window {
    id: painel
    visible: false
    color: "transparent"
    flags: Qt.Popup | Qt.FramelessWindowHint
    property bool esc: false
    property string tipo: ""            // "temp" | "ejetar" | "teclado"
    property real fechadaEm: 0
    readonly property rect miolo: Qt.rect(caixa.x, caixa.y, caixa.width, caixa.height)       // clique fora daqui fecha (barra: fora.h)
    // tamanhos fracionados do desenho (px): o Qt só aceita pixel inteiro, então vão em pontos, medindo a fonte de verdade
    FontMetrics { id: _fmPx; font.family: "Inter"; font.pixelSize: 100 }
    FontMetrics { id: _fmPt; font.family: "Inter"; font.pointSize: 75 }
    readonly property real kPt: _fmPt.height > 0 ? 0.75 * _fmPx.height / _fmPt.height : 0.75
    readonly property int mE: 40         // espaço da sombra (0 16px 40px)
    readonly property int mT: 6
    readonly property int mB: 60
    readonly property int largura: tipo === "temp" ? 300 : tipo === "ejetar" ? 300 : 290
    width: mE + largura + mE
    height: mT + caixa.height + mB

    readonly property color tx: esc ? "#F2F4F8" : "#1C1F26"
    readonly property color tx2: esc ? Qt.rgba(242 / 255, 244 / 255, 248 / 255, .78) : Qt.rgba(28 / 255, 31 / 255, 38 / 255, .94)
    readonly property color tx3: esc ? Qt.rgba(242 / 255, 244 / 255, 248 / 255, .62) : Qt.rgba(28 / 255, 31 / 255, 38 / 255, .68)
    readonly property color sel: esc ? Qt.rgba(1, 1, 1, 0.08) : Qt.rgba(0, 0, 0, 0.05)
    readonly property color linha: esc ? Qt.rgba(1, 1, 1, 0.06) : Qt.rgba(28 / 255, 31 / 255, 38 / 255, 0.06)
    readonly property color trilho: esc ? Qt.rgba(1, 1, 1, 0.14) : Qt.rgba(0, 0, 0, 0.08)
    readonly property color azul: "#3478F6"
    readonly property string corSvg: String(tx).replace("#", "%23")

    readonly property var temp: Plasmoid.temperatura
    readonly property var remov: Plasmoid.removiveis
    readonly property var tecl: Plasmoid.teclado

    // centroX: meio do ícone, em pixels da janela da barra. O painel fica embaixo dele, sem passar da borda direita (8 px).
    function abrir(qual, centroX) {
        tipo = qual
        const larguraTela = transientParent ? transientParent.width : Screen.width
        let esquerda = Math.round(centroX - largura / 2)
        esquerda = Math.min(esquerda, larguraTela - 8 - largura)
        esquerda = Math.max(8, esquerda)
        x = esquerda - mE
        y = transientParent ? transientParent.height : 30
        visible = true
        requestActivate()
        console.warn("athena-barra: painel " + qual + " caixa=" + (x + mE) + "," + (y + mT) + " " + largura)
    }
    property double abertaEm: 0    // (barra: fora.h e os ícones: um clique duplo conta como um)
    onVisibleChanged: if (visible) abertaEm = Date.now(); else fechadaEm = Date.now()
    onActiveChanged: if (!active) close()
    // Esc fecha; o painel de ejetar fecha sozinho quando não sobra nada conectado
    Shortcut { sequences: [StandardKey.Cancel]; onActivated: painel.close() }
    Connections {
        target: painel.remov
        function onMudou() { if (painel.visible && painel.tipo === "ejetar" && painel.remov.lista.length === 0) painel.close() }
    }
    P5Support.DataSource { id: rodar; engine: "executable"; onNewData: (fonte) => disconnectSource(fonte) }
    function abrirApp(cmd) { close(); rodar.connectSource(cmd) }

    // sombra do desenho (0 16px 40px rgba(0,0,0,.25)) só por fora da caixa
    Item {
        id: fonteSombra
        anchors.fill: parent; visible: false
        Rectangle { x: caixa.x; y: caixa.y; width: caixa.width; height: caixa.height; radius: caixa.radius; color: "black" }
    }
    Item {
        id: furo
        anchors.fill: parent; visible: false
        layer.enabled: true
        Rectangle { x: caixa.x; y: caixa.y; width: caixa.width; height: caixa.height; radius: caixa.radius; color: "black" }
    }
    MultiEffect {
        anchors.fill: parent
        source: fonteSombra
        shadowEnabled: true
        shadowColor: Qt.rgba(0, 0, 0, 0.25)
        shadowVerticalOffset: 16
        blurMax: 40
        shadowBlur: 1.0
        maskEnabled: true
        maskSource: furo
        maskInverted: true
        autoPaddingEnabled: false
    }

    Rectangle {
        id: caixa
        x: painel.mE; y: painel.mT
        width: painel.largura
        height: conteudo.implicitHeight + 20
        radius: 14
        color: painel.esc ? Qt.rgba(44 / 255, 46 / 255, 56 / 255, 0.96) : Qt.rgba(252 / 255, 252 / 255, 254 / 255, 0.96)
        border { width: 1; color: painel.esc ? Qt.rgba(1, 1, 1, 0.08) : Qt.rgba(0, 0, 0, 0.08) }
        Loader {
            id: conteudo
            x: 10; y: 10
            width: parent.width - 20
            sourceComponent: painel.tipo === "temp" ? cTemp : painel.tipo === "ejetar" ? cEjetar : painel.tipo === "teclado" ? cTeclado : null
        }
    }

    // ── peças (dentro delas, Window.window é este painel) ──
    component Cabecalho: Text {
        leftPadding: 10; topPadding: 4; bottomPadding: 6
        color: (Window.window ? Window.window.tx3 : "transparent")
        font { family: "Inter"; pixelSize: 12; weight: 600 }
    }
    component Separador: Item {
        width: parent ? parent.width : 0; height: 13
        Rectangle { x: 4; width: parent.width - 8; y: 6; height: 1; color: (Window.window ? Window.window.linha : "transparent") }
    }
    component Link: Item {
        id: lk
        property string texto
        property color cor: (Window.window ? Window.window.tx : "transparent")
        signal clicado()
        width: parent ? parent.width : 0; height: 31
        Rectangle { anchors.fill: parent; radius: 9; color: (Window.window ? Window.window.sel : "transparent"); visible: ma.containsMouse }
        Text { x: 10; anchors.verticalCenter: parent.verticalCenter; text: lk.texto; color: lk.cor; font { family: "Inter"; pixelSize: 13; weight: 500 } }
        MouseArea { id: ma; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: lk.clicado() }
    }
    function corGraus(g) { return g >= 95 ? "#FF3B30" : g >= 85 ? "#FF9500" : "#34C759" }

    Component {
        id: cTemp
        Column {
            spacing: 2
            Cabecalho { text: "Temperatura" }
            Repeater {
                model: [
                    { nome: "Processador", sub: painel.temp ? painel.temp.nomeCpu : "", g: painel.temp ? painel.temp.cpu : -1 },
                    { nome: "Placa de vídeo", sub: painel.temp ? painel.temp.nomeGpu : "", g: painel.temp ? painel.temp.gpu : -1 }
                ]
                delegate: Item {
                    required property var modelData
                    visible: modelData.g >= 0
                    width: parent.width; height: visible ? 50 : 0
                    Text {
                        id: tNome
                        x: 10; y: 8
                        text: modelData.nome; color: painel.tx
                        font { family: "Inter"; pixelSize: 13; weight: 600 }
                    }
                    Text {
                        anchors { left: tNome.right; leftMargin: 8; baseline: tNome.baseline; right: tGraus.left; rightMargin: 8 }
                        text: modelData.sub; color: painel.tx2; elide: Text.ElideRight
                        font { family: "Inter"; pointSize: 11.5 * painel.kPt }
                    }
                    Text {
                        id: tGraus
                        anchors { right: parent.right; rightMargin: 10; baseline: tNome.baseline }
                        text: modelData.g + " °C"
                        color: modelData.g >= 85 ? painel.corGraus(modelData.g) : painel.tx
                        font { family: "Inter"; pixelSize: 15; weight: 650; features: { "tnum": 1 } }
                    }
                    Rectangle {
                        x: 10; y: 35; width: parent.width - 20; height: 6; radius: 3
                        color: painel.trilho
                        Rectangle {
                            width: parent.width * Math.max(0.02, Math.min(1, modelData.g / 100)); height: 6; radius: 3
                            color: painel.corGraus(modelData.g)
                            Behavior on width { NumberAnimation { duration: 300; easing.type: Easing.OutCubic } }
                        }
                    }
                }
            }
            Text {
                leftPadding: 10; rightPadding: 10; topPadding: 2; bottomPadding: 4
                width: parent.width; wrapMode: Text.WordWrap; lineHeight: 15; lineHeightMode: Text.FixedHeight
                readonly property int maior: painel.temp ? Math.max(painel.temp.cpu, painel.temp.gpu) : 0
                text: maior >= 95 ? "Muito quente! Veja se as ventoinhas estão girando e se a entrada de ar está livre."
                    : maior >= 85 ? "Esquentando. Acima de 95 °C o número fica vermelho."
                    : "Tudo tranquilo. Acima de 85 °C o número fica laranja; acima de 95 °C, vermelho."
                color: painel.tx2
                font { family: "Inter"; pointSize: 11.5 * painel.kPt }
            }
            Separador {}
            Link { texto: "Abrir o Gráfico…"; cor: painel.azul; onClicado: painel.abrirApp("athena-grafico") }
        }
    }

    Component {
        id: cEjetar
        Column {
            spacing: 2
            Cabecalho { text: "Conectados" }
            Repeater {
                model: painel.remov ? painel.remov.lista : []
                delegate: Item {
                    required property var modelData
                    width: parent.width; height: 42
                    Rectangle {
                        x: 10; anchors.verticalCenter: parent.verticalCenter
                        width: 28; height: 28; radius: 7
                        color: modelData.tipo === "hd" || modelData.tipo === "ssd" ? "#0A84FF" : modelData.tipo === "cartao" ? "#30B0C7" : "#FF9F0A"
                        Image {
                            anchors.centerIn: parent; width: 16; height: 16; sourceSize: Qt.size(32, 32)
                            source: "data:image/svg+xml;utf8,<svg xmlns='http://www.w3.org/2000/svg' viewBox='0 0 20 20'>"
                                    + (modelData.tipo === "pendrive"
                                       ? "<rect x='7' y='3' width='6' height='5' rx='1' fill='none' stroke='white' stroke-width='1.3'/><rect x='5.5' y='8' width='9' height='9' rx='2' fill='white'/>"
                                       : modelData.tipo === "cartao"
                                       ? "<path d='M6 3h6l3 3v10.5a.5.5 0 0 1-.5.5h-8.5a.5.5 0 0 1-.5-.5v-13z' fill='white'/>"
                                       : "<rect x='4' y='4.5' width='12' height='11' rx='2.5' fill='white'/>")
                                    + "</svg>"
                        }
                    }
                    Column {
                        x: 48; anchors.verticalCenter: parent.verticalCenter; spacing: 1
                        width: parent.width - 48 - 48
                        Text { width: parent.width; elide: Text.ElideRight; text: modelData.nome; color: painel.tx; font { family: "Inter"; pixelSize: 13; weight: 600 } }
                        Text { width: parent.width; elide: Text.ElideRight; text: modelData.sub; color: painel.tx2; font { family: "Inter"; pointSize: 11.5 * painel.kPt } }
                    }
                    Rectangle {
                        anchors { right: parent.right; rightMargin: 10; verticalCenter: parent.verticalCenter }
                        width: 28; height: 28; radius: 7
                        color: maEj.pressed ? Qt.darker(painel.sel, 1.6) : painel.sel
                        Accessible.name: "Ejetar " + modelData.nome
                        Accessible.role: Accessible.Button
                        Image {
                            anchors.centerIn: parent; width: 13; height: 13; sourceSize: Qt.size(26, 26)
                            source: "data:image/svg+xml;utf8,<svg xmlns='http://www.w3.org/2000/svg' viewBox='0 0 24 24'><path d='M12 5l7 8H5z' fill='"
                                    + painel.corSvg + "'/><rect x='5' y='16' width='14' height='2.6' rx='1' fill='" + painel.corSvg + "'/></svg>"
                        }
                        MouseArea { id: maEj; anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: painel.remov.ejetar(modelData.drive) }
                    }
                }
            }
            Text {
                visible: !!painel.remov && painel.remov.erro !== ""
                leftPadding: 10; rightPadding: 10; topPadding: 2; bottomPadding: 4
                width: parent.width; wrapMode: Text.WordWrap
                text: painel.remov ? painel.remov.erro : ""
                color: "#FF3B30"
                font { family: "Inter"; pointSize: 11.5 * painel.kPt }
            }
            Separador {}
            Link { texto: "Ejetar todos"; visible: !!painel.remov && painel.remov.lista.length > 1; height: visible ? 31 : 0; onClicado: painel.remov.ejetarTodos() }
            Link { texto: "Abrir o Unidades…"; cor: painel.azul; onClicado: painel.abrirApp("athena-unidades") }
        }
    }

    Component {
        id: cTeclado
        Column {
            spacing: 2
            Cabecalho { text: "Teclado" }
            Repeater {
                model: painel.tecl ? painel.tecl.lista : []
                delegate: Item {
                    required property var modelData
                    required property int index
                    width: parent.width; height: 31
                    Rectangle { anchors.fill: parent; radius: 9; color: painel.sel; visible: modelData.atual || maT.containsMouse }
                    Image {
                        x: 10; anchors.verticalCenter: parent.verticalCenter
                        width: 15; height: 15; sourceSize: Qt.size(30, 30)
                        visible: modelData.atual
                        source: "data:image/svg+xml;utf8,<svg xmlns='http://www.w3.org/2000/svg' viewBox='0 0 24 24'><path d='M5 12.5l4.5 4.5L19 7.5' fill='none' stroke='%233478F6' stroke-width='2.4' stroke-linecap='round' stroke-linejoin='round'/></svg>"
                    }
                    Rectangle {
                        id: sig
                        x: 35; anchors.verticalCenter: parent.verticalCenter
                        width: 24; height: 17; radius: 4
                        color: "transparent"; border { width: 1.3; color: painel.tx }
                        Text { anchors.centerIn: parent; text: modelData.sigla; color: painel.tx; font { family: "Inter"; pointSize: 8.5 * painel.kPt; weight: 750 } }
                    }
                    Text {
                        anchors { left: sig.right; leftMargin: 10; verticalCenter: parent.verticalCenter }
                        text: modelData.nome; color: painel.tx
                        font { family: "Inter"; pixelSize: 13; weight: 500 }
                    }
                    MouseArea { id: maT; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: { painel.tecl.escolher(index); painel.close() } }
                }
            }
            Text {
                leftPadding: 10; topPadding: 6; bottomPadding: 2
                text: "Trocar rápido: Windows + Espaço"; color: painel.tx2
                font { family: "Inter"; pointSize: 11.5 * painel.kPt }
            }
            Separador {}
            Link { texto: "Configurações do teclado…"; cor: painel.azul; onClicado: painel.abrirApp("athena-configuracoes --pagina teclado") }
        }
    }
}
