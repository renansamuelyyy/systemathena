import QtQuick
import QtQuick.Shapes
import org.kde.plasma.plasma5support as P5Support
import org.kde.bluezqt as BluezQt

// Baterias (desenho): anéis de 54 px (computador em verde, aparelhos Bluetooth no acento), % grande e legenda.
Item {
    id: raiz
    property var conf
    P5Support.DataSource { id: abrir; engine: "executable"; onNewData: (fonte) => disconnectSource(fonte) }

    P5Support.DataSource { id: energia; engine: "powermanagement"; connectedSources: ["Battery", "AC Adapter"] }
    readonly property bool temBateria: energia.data["Battery"] ? energia.data["Battery"]["Has Battery"] === true : false
    readonly property int pct: energia.data["Battery"] ? (energia.data["Battery"]["Percent"] || 0) : 0

    // aparelhos Bluetooth conectados que informam bateria (fones, mouses, teclados)
    readonly property var aparelhos: {
        let l = []
        const ds = BluezQt.Manager.connectedDevices || []
        for (let i = 0; i < ds.length; i++) {
            const d = ds[i]
            if (d && d.battery && d.battery.percentage >= 0) l.push({ nome: d.name, pct: d.battery.percentage, tipo: d.type })
        }
        return l
    }
    readonly property string icNotebook: "M16.5 19h15v9h-15zM14.5 29.5h19"
    readonly property string icFone: "M18 27v-3a6 6 0 0 1 12 0v3M17 25.5h3v5h-3zM28 25.5h3v5h-3z"
    readonly property string icTomada: "M20.5 15.5v5M27.5 15.5v5M18 20.5h12v3a6 6 0 0 1-12 0zM24 29.5v4"
    readonly property var aneis: {
        let a = [{ pct: temBateria ? pct : 100, cor: "#34C77B", ic: temBateria ? icNotebook : icTomada }]
        for (let i = 0; i < aparelhos.length && a.length < 2; i++) a.push({ pct: aparelhos[i].pct, cor: "#3478F6", ic: icFone })
        return a
    }

    Cartao {
        anchors.fill: parent
        id: c
        cor1: "#2A2D35"; cor2: "#1B1D23"

        Row {
            spacing: 12
            Repeater {
                model: raiz.aneis
                delegate: Item {
                    required property var modelData
                    width: 54; height: 54
                    Shape {
                        width: 48; height: 48
                        preferredRendererType: Shape.CurveRenderer
                        transform: Scale { xScale: 54 / 48; yScale: 54 / 48 }
                        ShapePath { fillColor: "transparent"; strokeColor: Qt.rgba(1, 1, 1, 0.12); strokeWidth: 5
                            PathAngleArc { centerX: 24; centerY: 24; radiusX: 20; radiusY: 20; startAngle: 0; sweepAngle: 360 } }
                        ShapePath { fillColor: "transparent"; strokeColor: modelData.cor; strokeWidth: 5; capStyle: ShapePath.RoundCap
                            PathAngleArc { centerX: 24; centerY: 24; radiusX: 20; radiusY: 20; startAngle: -90; sweepAngle: 360 * modelData.pct / 100 } }
                        ShapePath { fillColor: "transparent"; strokeColor: "white"; strokeWidth: 1.7; capStyle: ShapePath.RoundCap; joinStyle: ShapePath.RoundJoin
                            PathSvg { path: modelData.ic } }
                    }
                }
            }
        }
        Text {
            y: 54 + 14
            text: raiz.temBateria ? raiz.pct + "%" : "Na tomada"
            color: "#F3F4F7"
            font.family: "Inter"; font.pixelSize: raiz.temBateria ? 28 : 22; font.weight: 600
            font.features: { "tnum": 1, "cv11": 1 }
        }
        // a porcentagem do fone nunca é cortada: quem encolhe é o nome dele
        Row {
            y: 54 + 14 + 34; width: parent.width; spacing: 4
            readonly property color cor: Qt.rgba(243 / 255, 244 / 255, 247 / 255, 0.74)
            readonly property var ap: raiz.aparelhos.length ? raiz.aparelhos[0] : null
            Text { width: parent.ap ? Math.min(medeNome.advanceWidth + 1, parent.width - pctFone.implicitWidth - 4) : parent.width; elide: Text.ElideRight; text: parent.ap ? parent.ap.nome : raiz.temBateria ? "Notebook" : "Sem bateria"; color: parent.cor; font.family: "Inter"; font.pixelSize: 12 }
            TextMetrics { id: medeNome; font.family: "Inter"; font.pixelSize: 12; text: raiz.aparelhos.length ? raiz.aparelhos[0].nome : "" }
            Text { id: pctFone; visible: !!parent.ap; text: parent.ap ? parent.ap.pct + "%" : ""; color: "#F3F4F7"; font.family: "Inter"; font.pixelSize: 12; font.weight: 600 }
        }
        MouseArea { anchors { fill: parent; margins: -14 } cursorShape: Qt.PointingHandCursor; Accessible.role: Accessible.Button; Accessible.name: "Abrir os ajustes de energia"; onClicked: abrir.connectSource("athena-configuracoes --pagina energia") }
    }
}
