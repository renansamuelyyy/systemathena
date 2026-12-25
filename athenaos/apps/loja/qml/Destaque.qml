import QtQuick
import QtQuick.Effects

// O app do dia, com foto (1084 × 338, cantos 24)
Item {
    id: d
    property var jan
    property var hoje: ({})                // { id, foto, olho, texto }
    readonly property var app: { Catalogo.versao; return hoje.id ? Catalogo.linha(hoje.id) : ({}) }
    readonly property var e: { Motor.pulso; Motor.mudancas; return Motor.estado(hoje.id || "") }
    property var olhado: ({})
    height: 338
    Connections { target: Motor; function onOlhou(id, o) { if (id === d.hoje.id) d.olhado = o } }
    onHojeChanged: { olhado = ({}); if (hoje.id) Motor.olhar(hoje.id) }
    Component.onCompleted: if (hoje.id) Motor.olhar(hoje.id)
    Item {
        id: foto
        anchors.fill: parent; layer.enabled: true
        layer.effect: MultiEffect { maskEnabled: true; maskSource: molde; maskThresholdMin: .5; maskSpreadAtMin: 1 }
        Rectangle { anchors.fill: parent; color: "#101426" }
        Image { anchors.fill: parent; source: d.hoje.foto ? "qrc:/qt/qml/Athena/Loja/icones/" + d.hoje.foto + ".jpg" : ""; fillMode: Image.PreserveAspectCrop; asynchronous: true; sourceSize.width: Math.min(1700, Math.max(1084, d.width)) }
        Rectangle { anchors.fill: parent; gradient: Gradient { orientation: Gradient.Horizontal; GradientStop { position: 0; color: Qt.rgba(10/255, 10/255, 30/255, .82) } GradientStop { position: .7; color: Qt.rgba(10/255, 10/255, 30/255, .1) } GradientStop { position: 1; color: Qt.rgba(10/255, 10/255, 30/255, .1) } } }
    }
    Rectangle { id: molde; anchors.fill: parent; radius: 24; visible: false; layer.enabled: true; layer.smooth: true }
    MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: d.jan.ir("app:" + d.hoje.id) }
    Column {
        x: 40; y: 40; width: Math.min(520, parent.width - 80)
        Texto { text: d.hoje.olho || ""; tamanho: 14; peso: 500; cor: Qt.rgba(1, 1, 1, .88) }
        Item { width: 1; height: 10 }
        Text { width: parent.width; text: d.app.nome || ""; font { family: Tema.fonte; pixelSize: 48; weight: 700; letterSpacing: -1.7 } lineHeight: 50; lineHeightMode: Text.FixedHeight; color: "#FFFFFF"; elide: Text.ElideRight }
        Item { width: 1; height: 12 }
        Texto { width: parent.width; text: d.hoje.texto || ""; tamanho: 16; alturaLinha: 25; wrapMode: Text.WordWrap; cor: Qt.rgba(1, 1, 1, .92) }
        Item { width: 1; height: 26 }
        Row {
            spacing: 16
            BotaoLoja { app: d.hoje.id || ""; destaque: true; onPediu: d.jan.ir("app:" + d.hoje.id) }
            Texto { anchors.verticalCenter: parent.verticalCenter; tamanho: 13.5; cor: d.e.erro ? "#FFC2BA" : Qt.rgba(1, 1, 1, .88); text: d.e.erro ? d.e.erro : d.e.estado === "baixando" && d.e.total > 0 ? Formato.memoria(d.e.baixado) + " de " + Formato.memoria(d.e.total) : d.e.instalado ? "Já está no seu computador" : d.olhado.baixa ? "Grátis, " + Formato.memoria(d.olhado.baixa) : "Grátis" }
        }
    }
}
