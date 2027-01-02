import QtQuick

// Uma foto (ou um título de dia) do mosaico
Item {
    id: p
    required property int tipo
    required property real px
    required property real py
    required property real pw
    required property real ph
    required property int fid
    required property string titulo
    required property string sub
    required property var mini
    required property var video
    required property var duracao
    required property var favorita
    required property var escolhida
    required property var nome
    property bool escolhendo: false      // já há alguma escolhida: o clique escolhe
    property bool focada: false
    property int raio: 8
    signal abrir(int id)
    signal escolher(int id, int teclas)
    signal menu(int id, real x, real y)
    signal arrastar(int id)
    x: px; y: py; width: pw; height: ph
    Accessible.role: tipo ? Accessible.Heading : Accessible.Graphic
    Accessible.name: tipo ? titulo + ", " + sub : (nome || "")

    Row {
        visible: p.tipo === 1
        width: parent.width
        spacing: 10
        Text { id: tt; text: p.titulo; font { family: Tema.fonte; pixelSize: p.width < 230 ? 20 : 25; weight: 700; letterSpacing: -.5 } color: Tema.tx; anchors.bottom: parent.bottom }
        Text { text: p.sub; font { family: Tema.fonte; pixelSize: 13 } color: Tema.tx62; anchors { bottom: parent.bottom; bottomMargin: 3 } visible: tt.width + 10 + implicitWidth <= p.width + 14 }
        height: 33
    }
    Loader {
        anchors.fill: parent
        active: p.tipo === 0
        sourceComponent: Item {
            FotoRedonda { anchors.fill: parent; endereco: p.mini || ""; raio: p.raio }
            // sombra leve no alto quando o mouse passa: o círculo de escolher aparece em qualquer foto
            Rectangle {
                anchors { left: parent.left; right: parent.right; top: parent.top }
                height: Math.min(64, parent.height); radius: p.raio
                opacity: (ma.containsMouse || p.escolhendo) && !p.escolhida ? 1 : 0
                Behavior on opacity { NumberAnimation { duration: 120 } }
                gradient: Gradient { GradientStop { position: 0; color: Qt.rgba(0, 0, 0, .34) } GradientStop { position: 1; color: "transparent" } }
            }
            Simbolo { visible: !!p.favorita; x: 11; y: parent.height - 28; nome: "coracaocheio"; tamanho: 18; cor: "#FFFFFF" }
            Rectangle {
                visible: !!p.video && p.pw > 66
                anchors { left: parent.left; leftMargin: 9; top: parent.top; topMargin: 9 }
                height: 20; width: li.width + 15; radius: 7
                color: Qt.rgba(0, 0, 0, .58)
                Row {
                    id: li
                    x: 6; anchors.verticalCenter: parent.verticalCenter; spacing: 3
                    Simbolo { nome: "play"; tamanho: 11; cor: "#FFFFFF"; anchors.verticalCenter: parent.verticalCenter }
                    Texto { text: Formato.duracao(p.duracao || 0); tamanho: 11.5; peso: 600; cor: "#FFFFFF"; anchors.verticalCenter: parent.verticalCenter }
                }
            }
            Rectangle { visible: !!p.escolhida || p.focada; anchors.fill: parent; anchors.margins: -3; radius: p.raio + 3; color: "transparent"; border { width: 3; color: p.escolhida ? Tema.destaque : Tema.tx } }
            MouseArea {
                id: ma
                anchors.fill: parent
                hoverEnabled: true
                preventStealing: !Uso.dedo
                acceptedButtons: Qt.LeftButton | Qt.RightButton
                property real ax: 0; property real ay: 0; property bool foi: false
                onPressed: (e) => { ax = e.x; ay = e.y; foi = false }
                onPositionChanged: (e) => { if (pressedButtons & Qt.LeftButton && !Uso.dedo && !foi && Math.abs(e.x - ax) + Math.abs(e.y - ay) > 12) { foi = true; p.arrastar(p.fid) } }
                onClicked: (e) => {
                    if (foi) return
                    if (e.button === Qt.RightButton) p.menu(p.fid, e.x, e.y)
                    else if (e.modifiers & (Qt.ControlModifier | Qt.ShiftModifier) || p.escolhendo) p.escolher(p.fid, e.modifiers)
                    else p.abrir(p.fid)
                }
            }
            Rectangle {
                visible: opacity > 0
                opacity: p.escolhida || ma.containsMouse || mc.containsMouse || p.escolhendo ? 1 : 0
                Behavior on opacity { NumberAnimation { duration: 120 } }
                anchors { right: parent.right; rightMargin: 9; top: parent.top; topMargin: 9 }
                width: 24; height: 24; radius: 12
                color: p.escolhida ? Tema.destaque : Qt.rgba(0, 0, 0, .18)
                border { width: 2; color: "#FFFFFF" }
                Simbolo { visible: !!p.escolhida; anchors.centerIn: parent; nome: "certo"; tamanho: 13; cor: "#FFFFFF" }
                MouseArea { id: mc; anchors.fill: parent; anchors.margins: -7; hoverEnabled: true; preventStealing: true; onClicked: (e) => p.escolher(p.fid, e.modifiers | Qt.ControlModifier) }
            }
        }
    }
}
