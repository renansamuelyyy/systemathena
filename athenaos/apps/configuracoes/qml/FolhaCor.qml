import QtQuick
import QtQuick.Effects

// Escolher qualquer cor de destaque, por cima da janela (o mesmo painel de "Ajustar a foto"): o quadro de tons, a barra de cores e o código
Item {
    id: f
    anchors.fill: parent
    z: 40
    visible: opacity > 0
    opacity: Tema.escolhendoCor ? 1 : 0
    Behavior on opacity { NumberAnimation { duration: Tema.duracao; easing.type: Easing.OutCubic } }
    property real matiz: 0
    property real vivo: 1
    property real claro: 1
    readonly property color cor: Qt.hsva(matiz, vivo, claro, 1)
    function de(c) { if (c.hsvHue >= 0) matiz = c.hsvHue; vivo = c.hsvSaturation; claro = c.hsvValue }
    function fechar() { Tema.escolhendoCor = false }
    function usar() { Ajustes.definirDestaque(cor); fechar() }
    readonly property bool aberta: Tema.escolhendoCor
    onAbertaChanged: if (aberta) { de(Ajustes.destaque); cod.text = String(cor).toUpperCase(); forceActiveFocus() }
    onCorChanged: if (!cod.activeFocus) cod.text = String(cor).toUpperCase()

    Rectangle { anchors.fill: parent; radius: Tema.raioJanela; color: Qt.rgba(0, 0, 0, .18) }
    MouseArea { anchors.fill: parent; hoverEnabled: true; onWheel: (w) => w.accepted = true }
    Keys.onEscapePressed: f.fechar()
    Keys.onReturnPressed: f.usar()

    Rectangle {
        x: Math.round((f.width - width) / 2); y: Math.round((f.height - height) / 2) - 16
        width: 340; height: col.implicitHeight + 42
        radius: 18; color: Tema.card
        scale: f.opacity < 1 ? .97 : 1
        Behavior on scale { NumberAnimation { duration: 200; easing.type: Easing.OutCubic } }
        layer.enabled: true
        layer.effect: MultiEffect { shadowEnabled: true; shadowColor: Qt.rgba(0, 0, 0, .25); shadowVerticalOffset: 20; shadowBlur: 1; blurMax: 50; autoPaddingEnabled: true }
        Rectangle { anchors.fill: parent; radius: 18; color: "transparent"; border { width: 1; color: Tema.contorno } }
        Column {
            id: col
            x: 24; y: 22; width: parent.width - 48; spacing: 14
            Text { width: parent.width; horizontalAlignment: Text.AlignHCenter; text: "Cor de destaque"; font { family: Tema.fonte; pixelSize: 15; weight: 700 } color: Tema.tx }
            Item {
                id: quadro
                width: parent.width; height: 170
                Rectangle { anchors.fill: parent; radius: 12; gradient: Gradient { orientation: Gradient.Horizontal; GradientStop { position: 0; color: "#FFFFFF" } GradientStop { position: 1; color: Qt.hsva(f.matiz, 1, 1, 1) } } }
                Rectangle { anchors.fill: parent; radius: 12; gradient: Gradient { GradientStop { position: 0; color: "transparent" } GradientStop { position: 1; color: "#000000" } } }
                Rectangle { x: f.vivo * quadro.width - 9; y: (1 - f.claro) * quadro.height - 9; width: 18; height: 18; radius: 9; color: f.cor; border { width: 2.5; color: "#FFFFFF" } Rectangle { anchors { fill: parent; margins: -1 } radius: 10; color: "transparent"; border { width: 1; color: Qt.rgba(0, 0, 0, .25) } } }
                MouseArea {
                    anchors.fill: parent
                    function ir(m) { f.vivo = Math.max(0, Math.min(1, m.x / width)); f.claro = 1 - Math.max(0, Math.min(1, m.y / height)) }
                    onPressed: (m) => { f.forceActiveFocus(); ir(m) } onPositionChanged: (m) => ir(m)
                }
            }
            Item {
                width: parent.width; height: 18
                Rectangle {
                    anchors.fill: parent; radius: 9
                    gradient: Gradient {
                        orientation: Gradient.Horizontal
                        GradientStop { position: 0; color: "#FF0000" } GradientStop { position: .1667; color: "#FFFF00" } GradientStop { position: .3333; color: "#00FF00" } GradientStop { position: .5; color: "#00FFFF" }
                        GradientStop { position: .6667; color: "#0000FF" } GradientStop { position: .8333; color: "#FF00FF" } GradientStop { position: 1; color: "#FF0000" }
                    }
                }
                Rectangle { x: f.matiz * (parent.width - 18) - 1; y: -1; width: 20; height: 20; radius: 10; color: Qt.hsva(f.matiz, 1, 1, 1); border { width: 2.5; color: "#FFFFFF" } Rectangle { anchors { fill: parent; margins: -1 } radius: 11; color: "transparent"; border { width: 1; color: Qt.rgba(0, 0, 0, .25) } } }
                MouseArea { anchors.fill: parent; function ir(m) { f.matiz = Math.max(0, Math.min(.9999, (m.x - 9) / (width - 18))) } onPressed: (m) => { f.forceActiveFocus(); ir(m) } onPositionChanged: (m) => ir(m) }
            }
            Row {
                width: parent.width; spacing: 10
                Rectangle { width: 30; height: 30; radius: 15; color: f.cor; border { width: 1; color: Qt.rgba(0, 0, 0, .1) } }
                Rectangle {
                    width: 104; height: 30; radius: 8; color: Tema.seg
                    border { width: cod.activeFocus ? 1.5 : 0; color: Tema.destaque }
                    TextInput { activeFocusOnTab: true
                        id: cod
                        anchors { fill: parent; leftMargin: 10; rightMargin: 10 } verticalAlignment: TextInput.AlignVCenter; selectByMouse: true; clip: true
                        font { family: Tema.fonte; pixelSize: 13 } color: Tema.tx; maximumLength: 7
                        Accessible.name: "Código da cor"
                        validator: RegularExpressionValidator { regularExpression: /#?[0-9A-Fa-f]{0,6}/ }
                        onTextEdited: { const t = text.replace("#", ""); if (t.length === 6) f.de(Qt.color("#" + t)) }
                        onAccepted: f.usar()
                    }
                }
            }
            Row {
                anchors.right: parent.right; spacing: 8
                Acao { texto: "Cancelar"; secundario: true; onClicado: f.fechar() }
                Acao { texto: "Usar esta cor"; onClicado: f.usar() }
            }
        }
    }
}
