import QtQuick
import QtQuick.Layouts
import QtQuick.Shapes
import org.kde.plasma.plasmoid
import org.kde.plasma.core as PlasmaCore
import org.kde.plasma.plasma5support as P5Support
import org.kde.kirigami as Kirigami

// Bateria, rede, busca e central (ícones do desenho, 20 px entre eles)
PlasmoidItem {
    id: raiz
    Plasmoid.backgroundHints: PlasmaCore.Types.NoBackground
    preferredRepresentation: fullRepresentation

    P5Support.DataSource { id: energia; engine: "powermanagement"; connectedSources: ["Battery"] }
    readonly property bool temBateria: energia.data["Battery"] ? energia.data["Battery"]["Has Battery"] === true : false
    readonly property int pct: energia.data["Battery"] ? (energia.data["Battery"]["Percent"] || 0) : 0

    P5Support.DataSource {
        id: rodar; engine: "executable"
        onNewData: (fonte) => disconnectSource(fonte)
    }
    function executar(cmd) { rodar.connectSource(cmd) }

    readonly property color tx: Kirigami.Theme.textColor

    fullRepresentation: RowLayout {
        spacing: 20
        Layout.minimumWidth: implicitWidth
        Layout.preferredWidth: implicitWidth

        // bateria 22×15 (só aparece se existir bateria)
        Item {
            visible: raiz.temBateria
            Layout.preferredWidth: 22; Layout.preferredHeight: 15
            Layout.alignment: Qt.AlignVCenter
            Accessible.name: "Bateria " + raiz.pct + "%"
            Shape {
                width: 22; height: 15; scale: 1; preferredRendererType: Shape.CurveRenderer
                transform: Scale { xScale: 22 / 24; yScale: 15 / 24 }
                ShapePath { strokeColor: Qt.alpha(raiz.tx, 0.55); strokeWidth: 1.3; fillColor: "transparent"
                    PathRectangle { x: 1.5; y: 6; width: 19; height: 12; radius: 3.5 } }
                ShapePath { strokeColor: "transparent"; fillColor: raiz.tx
                    PathRectangle { x: 3.3; y: 7.8; width: Math.max(1, 15.1 * raiz.pct / 100); height: 8.4; radius: 2 } }
                ShapePath { strokeColor: Qt.alpha(raiz.tx, 0.55); strokeWidth: 1.5; capStyle: ShapePath.RoundCap; fillColor: "transparent"
                    startX: 22.2; startY: 10.2; PathLine { x: 22.2; y: 13.8 } }
            }
        }
        // rede 16×16
        Item {
            Layout.preferredWidth: 16; Layout.preferredHeight: 16
            Layout.alignment: Qt.AlignVCenter
            Accessible.name: "Rede"
            Shape {
                width: 24; height: 24; preferredRendererType: Shape.CurveRenderer
                transform: Scale { xScale: 16 / 24; yScale: 16 / 24 }
                ShapePath { strokeColor: "transparent"; fillColor: raiz.tx
                    PathSvg { path: "M12 19.5l3-3.6a4.4 4.4 0 0 0-6 0zM4.5 10.6a11 11 0 0 1 15 0l-2.1 2.5a7.8 7.8 0 0 0-10.8 0zM1.5 7a15.6 15.6 0 0 1 21 0l-2 2.4a12.5 12.5 0 0 0-17 0z" } }
            }
        }
        // busca 15×15 → abre a busca do sistema
        Item {
            Layout.preferredWidth: 15; Layout.preferredHeight: 15
            Layout.alignment: Qt.AlignVCenter
            Accessible.name: "Buscar"
            Shape {
                width: 24; height: 24; preferredRendererType: Shape.CurveRenderer
                transform: Scale { xScale: 15 / 24; yScale: 15 / 24 }
                ShapePath { strokeColor: raiz.tx; strokeWidth: 2; fillColor: "transparent"
                    PathAngleArc { centerX: 10.5; centerY: 10.5; radiusX: 6.5; radiusY: 6.5; startAngle: 0; sweepAngle: 360 } }
                ShapePath { strokeColor: raiz.tx; strokeWidth: 2.2; capStyle: ShapePath.RoundCap; fillColor: "transparent"
                    startX: 15.5; startY: 15.5; PathLine { x: 20.5; y: 20.5 } }
            }
            MouseArea { anchors.fill: parent; anchors.margins: -6; onClicked: raiz.executar("busctl --user call org.kde.krunner /App org.kde.krunner.App display") }
        }
        // central 16×16
        Item {
            Layout.preferredWidth: 16; Layout.preferredHeight: 16
            Layout.alignment: Qt.AlignVCenter
            Layout.rightMargin: 0
            Accessible.name: "Central"
            Shape {
                width: 24; height: 24; preferredRendererType: Shape.CurveRenderer
                transform: Scale { xScale: 16 / 24; yScale: 16 / 24 }
                ShapePath { strokeColor: raiz.tx; strokeWidth: 1.6; fillColor: "transparent"
                    PathRectangle { x: 2; y: 4; width: 20; height: 7; radius: 3.5 } }
                ShapePath { strokeColor: "transparent"; fillColor: raiz.tx
                    PathAngleArc { centerX: 6; centerY: 7.5; radiusX: 2; radiusY: 2; startAngle: 0; sweepAngle: 360 } }
                ShapePath { strokeColor: "transparent"; fillColor: raiz.tx
                    PathRectangle { x: 2; y: 13; width: 20; height: 7; radius: 3.5 } }
                ShapePath { strokeColor: "transparent"; fillColor: Kirigami.Theme.backgroundColor
                    PathAngleArc { centerX: 18; centerY: 16.5; radiusX: 2; radiusY: 2; startAngle: 0; sweepAngle: 360 } }
            }
        }
    }
}
