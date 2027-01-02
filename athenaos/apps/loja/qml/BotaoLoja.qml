import QtQuick
import QtQuick.Shapes

// O botão de cada app: Instalar, o andamento (com parar no meio) ou Abrir. "grande" = o da página do app e do destaque
Item {
    id: b
    property string app
    property bool destaque: false          // branco, por cima da foto
    property bool cheio: false             // azul cheio (página do app)
    readonly property var e: { Motor.pulso; Motor.mudancas; return Motor.estado(app) }
    readonly property bool andando: e.estado !== ""
    readonly property bool alto: destaque || cheio
    signal pediu()
    implicitWidth: andando && !alto ? (rotulo.visible ? rotulo.implicitWidth + 10 : 0) + 30 : pil.width
    implicitHeight: alto ? 42 : 30
    width: implicitWidth; height: implicitHeight
    function agir() { if (e.instalado) Motor.abrir(app); else Motor.instalar(app); pediu() }

    Rectangle {
        id: pil
        visible: !b.andando || b.alto
        anchors.right: parent.right
        width: b.cheio ? b.width : tx.implicitWidth + (b.alto ? 52 : 32); height: b.implicitHeight; radius: height / 2
        color: b.destaque ? "#FFFFFF" : b.cheio ? Tema.destaque : b.e.instalado ? Tema.seg : Qt.rgba(Tema.destaque.r, Tema.destaque.g, Tema.destaque.b, Tema.escuro ? .24 : .13)
        opacity: ma.pressed ? .75 : ma.containsMouse ? .88 : 1
        activeFocusOnTab: visible
        Accessible.role: Accessible.Button; Accessible.name: tx.text
        Keys.onReturnPressed: b.agir()
        Keys.onSpacePressed: b.agir()
        Rectangle { visible: pil.activeFocus; anchors { fill: parent; margins: -3 } radius: height / 2; color: "transparent"; border { width: 2; color: b.destaque ? "#FFFFFF" : Tema.destaque } }
        Texto { id: tx; anchors.centerIn: parent; text: b.andando ? b.frase() : b.e.instalado ? "Abrir" : b.e.erro ? "Tentar de novo" : "Instalar"; tamanho: b.alto ? 14 : 13; peso: 600; cor: b.destaque ? "#1C1F26" : b.cheio ? "#FFFFFF" : b.e.instalado ? Tema.tx : Tema.escuro ? "#8FB6FF" : "#1F5FD6" }
        MouseArea { id: ma; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: b.andando ? b.pediu() : b.agir(); onDoubleClicked: {} }
    }
    function frase() { return e.estado === "fila" ? "Na fila" : e.estado === "preparando" ? "Preparando" : e.estado === "instalando" ? "Instalando" : e.estado === "tirando" ? "Tirando" : e.estado === "parando" ? "Parando" : Math.round(e.parte * 100) + "%" }

    Texto { id: rotulo; visible: b.andando && !b.alto; anchors { right: anel.left; rightMargin: 10; verticalCenter: parent.verticalCenter } text: b.frase(); tamanho: 12.5; cor: Tema.tx62; recursos: ({ "tnum": 1 }) }
    Item {
        id: anel
        visible: b.andando && !b.alto
        anchors { right: parent.right; verticalCenter: parent.verticalCenter } width: 30; height: 30
        readonly property bool semConta: b.e.estado !== "baixando" || !(b.e.parte > 0)
        Shape {
            anchors.fill: parent; preferredRendererType: Shape.CurveRenderer
            ShapePath { strokeColor: Tema.escuro ? Qt.rgba(1, 1, 1, .14) : Qt.rgba(0, 0, 0, .1); strokeWidth: 3; fillColor: "transparent"; PathAngleArc { centerX: 15; centerY: 15; radiusX: 12.5; radiusY: 12.5; startAngle: 0; sweepAngle: 360 } }
            ShapePath { strokeColor: Tema.destaque; strokeWidth: 3; capStyle: ShapePath.RoundCap; fillColor: "transparent"; PathAngleArc { centerX: 15; centerY: 15; radiusX: 12.5; radiusY: 12.5; startAngle: -90; sweepAngle: anel.semConta ? 80 : Math.max(8, 360 * b.e.parte) } }
            RotationAnimation on rotation { running: anel.visible && anel.semConta; from: 0; to: 360; duration: 1100; loops: Animation.Infinite; onRunningChanged: if (!running) anel.children[0].rotation = 0 }
        }
        Rectangle { visible: !!b.e.cancela; anchors.centerIn: parent; width: 9; height: 9; radius: 2; color: Tema.destaque }
        Toque { anchors.fill: parent; enabled: !!b.e.cancela; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; Accessible.role: Accessible.Button; Accessible.name: "Parar"; onClicked: Motor.cancelar(b.app) }
    }
}
