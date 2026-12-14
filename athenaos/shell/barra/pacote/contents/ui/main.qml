import QtQuick
import QtQuick.Layouts
import QtQuick.Shapes
import org.kde.plasma.plasmoid
import org.kde.plasma.core as PlasmaCore
import org.kde.plasma.plasma5support as P5Support
import org.kde.plasma.private.appmenu as AppMenuPrivate
import org.kde.taskmanager as TaskManager
import org.kde.kirigami as Kirigami

// Barra do topo (desenho: 30 px, padding 0 16 px, 20 px entre os itens, Inter 13 px peso 500)
PlasmoidItem {
    id: raiz
    Plasmoid.backgroundHints: PlasmaCore.Types.NoBackground
    Plasmoid.constraintHints: Plasmoid.CanFillArea
    preferredRepresentation: fullRepresentation

    readonly property bool esc: Kirigami.Theme.textColor.hslLightness > 0.5
    readonly property color tx: esc ? "#F2F4F8" : "#1C1F26"
    readonly property color furo: esc ? "#1A1D26" : "#E9E8EE"

    TaskManager.TasksModel {
        id: tarefas
        filterByVirtualDesktop: true
        filterByActivity: true
        filterByScreen: false
        groupMode: TaskManager.TasksModel.GroupDisabled
    }
    readonly property string nomeApp: {
        const i = tarefas.activeTask
        const n = i && i.valid ? tarefas.data(i, TaskManager.AbstractTasksModel.AppName) : ""
        return n ? n : "Athena"
    }

    AppMenuPrivate.AppMenuModel {
        id: menuApp
        containmentStatus: Plasmoid.containment.status
        screenGeometry: raiz.screenGeometry
        onRequestActivateIndex: (i) => Plasmoid.requestActivateIndex(i)
        Component.onCompleted: Plasmoid.model = menuApp
    }

    P5Support.DataSource { id: energia; engine: "powermanagement"; connectedSources: ["Battery"] }
    readonly property bool temBateria: energia.data["Battery"] ? energia.data["Battery"]["Has Battery"] === true : false
    readonly property int pct: energia.data["Battery"] ? (energia.data["Battery"]["Percent"] || 0) : 0

    P5Support.DataSource { id: rodar; engine: "executable"; onNewData: (fonte) => disconnectSource(fonte) }

    property date agora: new Date()
    Timer {
        // acorda na virada exata do minuto (nada rodando à toa a cada segundo)
        id: relogio
        running: true; repeat: false; triggeredOnStart: true
        interval: 60000 - (new Date().getSeconds() * 1000 + new Date().getMilliseconds()) + 20
        onTriggered: { raiz.agora = new Date(); interval = 60000 - (raiz.agora.getSeconds() * 1000 + raiz.agora.getMilliseconds()) + 20; start() }
    }
    readonly property var dias: ["Dom", "Seg", "Ter", "Qua", "Qui", "Sex", "Sáb"]
    readonly property var meses: ["jan", "fev", "mar", "abr", "mai", "jun", "jul", "ago", "set", "out", "nov", "dez"]

    readonly property color acento: "#3478F6"   // acento do desenho (vai virar opção nas Configurações)

    fullRepresentation: Item {
        id: cheio
        Layout.fillWidth: true
        Layout.fillHeight: true
        Layout.minimumWidth: 200

        // a faixa ocupa a janela inteira da barra, sem depender das margens do painel
        property point origem: Qt.point(0, 0)
        function medir() {
            origem = cheio.mapToItem(null, 0, 0)
            console.log("athena-barra: origem", origem.x, origem.y, "janela", larguraJanela, "nome", nome.implicitWidth, "direita", direita.x, direita.width)
        }
        onWidthChanged: Qt.callLater(medir)
        onHeightChanged: Qt.callLater(medir)
        Component.onCompleted: Qt.callLater(medir)
        Timer { interval: 400; running: true; onTriggered: cheio.medir() }
        readonly property real larguraJanela: cheio.Window.window ? cheio.Window.window.width : width

        // avisos (notificações do sistema): sempre ativos
        Loader {
            source: "Avisos.qml"
            onLoaded: item.esc = Qt.binding(() => raiz.esc)
            onStatusChanged: if (status === Loader.Error) console.log("athena-barra: Avisos não carregou")
        }

        // painel da câmera e do microfone em uso (carregado na primeira vez)
        Loader {
            id: carregaUso
            active: false
            source: "UsoPainel.qml"
            onLoaded: {
                item.transientParent = cheio.Window.window
                item.esc = Qt.binding(() => raiz.esc)
                item.abrir(pontosUso.mapToItem(null, pontosUso.width / 2, 0).x)
            }
        }

        // Central: carregada só na primeira vez que abre (e fica pronta para as próximas)
        Loader {
            id: carregaCentral
            active: false
            source: "Central.qml"
            onLoaded: {
                item.transientParent = cheio.Window.window
                item.esc = Qt.binding(() => raiz.esc)
                item.acento = Qt.binding(() => raiz.acento)
                item.abrir(cheio.larguraJanela)
            }
            onStatusChanged: if (status === Loader.Error) console.log("athena-barra: Central não carregou")
        }

        Item {
            id: faixa
            x: -cheio.origem.x
            y: -cheio.origem.y
            width: cheio.larguraJanela
            height: 30

            Rectangle {
                anchors.fill: parent
                color: raiz.esc ? Qt.rgba(14 / 255, 16 / 255, 24 / 255, 0.28) : Qt.rgba(1, 1, 1, 0.22)
            }

            // ── esquerda: marca, app, menus ──
            Row {
                id: esquerda
                x: 16
                height: 30
                spacing: 20

                Item {
                    width: 18; height: 18
                    anchors.verticalCenter: parent.verticalCenter
                    Accessible.name: "Apps"
                    // a esfera abre o menu de apps (o mesmo da tecla Meta)
                    MouseArea {
                        anchors.fill: parent; anchors.margins: -6
                        onClicked: rodar.connectSource("busctl --user call org.kde.plasmashell /PlasmaShell org.kde.PlasmaShell activateLauncherMenu")
                    }
                    Repeater {
                        model: [[93.9,573.2,44.8],[903.3,372.9,44.8],[191.0,746.6,52.9],[892.0,573.2,59.1],[349.1,172.5,62.5],[370.6,846.7,67.1],[611.3,172.5,70.0],[775.3,746.6,70.4],[584.5,846.7,73.1],[206.1,385.1,75.9],[730.4,385.1,89.7],[325.2,597.6,95.0],[456.5,350.9,98.0],[587.4,597.6,101.4]]
                        Rectangle {
                            required property var modelData
                            readonly property real k: 18 / 1024
                            x: (modelData[0] - modelData[2]) * k; y: (modelData[1] - modelData[2]) * k
                            width: 2 * modelData[2] * k; height: width; radius: width / 2
                            color: raiz.tx
                            antialiasing: true
                        }
                    }
                }
                Text {
                    id: nome
                    width: Math.round(implicitWidth)
                    anchors.verticalCenter: parent.verticalCenter
                    text: raiz.nomeApp
                    color: raiz.tx
                    font.family: "Inter"; font.pixelSize: 13; font.weight: 650
                    renderType: Text.QtRendering
                }
                Item {
                    // cada título tem 10 px clicáveis de cada lado: o espaço visível entre eles fica 20
                    width: Math.max(0, menus.width - 20)
                    height: 30
                    Row {
                        id: menus
                        x: -10
                        height: 30
                        Component.onCompleted: Plasmoid.buttonGrid = menus
                        onWidthChanged: {
                            let t = []
                            for (let i = 0; i < repetidor.count; i++) { const b = repetidor.itemAt(i); if (b && b.visible) t.push(Math.round(b.mapToItem(null, 0, 0).x + 10) + ":" + b.rotulo) }
                            console.log("athena-barra: menus", t.join(" "))
                        }
                        Connections {
                            target: Plasmoid
                            function onRequestActivateIndex(i) {
                                const b = repetidor.itemAt(i)
                                if (b && b.visible) Plasmoid.trigger(b, i)
                            }
                        }
                        Repeater {
                            id: repetidor
                            model: menuApp.visible ? menuApp : null
                            delegate: Item {
                                id: titulo
                                required property int index
                                required property var model
                                readonly property int buttonIndex: index
                                readonly property string rotulo: texto.text
                                // a busca nos menus do KDE não está no desenho: fica de fora da barra
                                visible: texto.text !== "" && model.activeActions && model.activeActions.visible
                                         && model.activeActions.objectName !== "appmenu"
                                width: visible ? Math.round(texto.implicitWidth) + 20 : 0
                                height: 30
                                Rectangle {
                                    x: 3; width: parent.width - 6
                                    height: 22; anchors.verticalCenter: parent.verticalCenter
                                    radius: 6
                                    color: Qt.alpha(raiz.tx, 0.12)
                                    visible: Plasmoid.currentIndex === titulo.index
                                }
                                Text {
                                    id: texto
                                    x: 10
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: (titulo.model.activeMenu || "").replace(/&&/g, "\u0001").replace(/&/g, "").replace(/\u0001/g, "&")
                                    color: raiz.tx
                                    font.family: "Inter"; font.pixelSize: 13; font.weight: 500
                                    renderType: Text.QtRendering
                                }
                                MouseArea {
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    onPressed: Plasmoid.trigger(titulo, titulo.index)
                                    onContainsMouseChanged: if (containsMouse && Plasmoid.currentIndex !== -1) Plasmoid.trigger(titulo, titulo.index)
                                }
                            }
                        }
                    }
                }
            }

            // ── direita: bateria, rede, busca, central, relógio ──
            Row {
                id: direita
                x: Math.round(parent.width - 16 - width)
                height: 30
                spacing: 20

                // ícones do desenho (viewBox 24, encaixados como o SVG faz: escala uniforme e centralizado)
                Item {
                    visible: raiz.temBateria
                    width: 22; height: 15
                    anchors.verticalCenter: parent.verticalCenter
                    Accessible.name: "Bateria " + raiz.pct + "%"
                    Shape {
                        x: 3.5; width: 24; height: 24
                        preferredRendererType: Shape.CurveRenderer
                        transform: Scale { xScale: 0.625; yScale: 0.625 }
                        ShapePath { strokeColor: Qt.alpha(raiz.tx, 0.55); strokeWidth: 1.3; fillColor: "transparent"
                            PathRectangle { x: 1.5; y: 6; width: 19; height: 12; radius: 3.5 } }
                        ShapePath { strokeColor: "transparent"; fillColor: raiz.tx
                            PathRectangle { x: 3.3; y: 7.8; width: Math.max(1.5, 15.1 * raiz.pct / 100); height: 8.4; radius: 2 } }
                        ShapePath { strokeColor: Qt.alpha(raiz.tx, 0.55); strokeWidth: 1.5; capStyle: ShapePath.RoundCap; fillColor: "transparent"
                            startX: 22.2; startY: 10.2; PathLine { x: 22.2; y: 13.8 } }
                    }
                }
                // câmera (verde) e microfone (laranja) em uso
                Rectangle {
                    id: pontosUso
                    readonly property var uso: Plasmoid.uso
                    visible: !!uso && uso.ligado && (uso.camera || uso.microfone)
                    width: pontosLinha.implicitWidth + 16; height: 22; radius: 6
                    anchors.verticalCenter: parent.verticalCenter
                    color: Qt.rgba(1, 1, 1, raiz.esc ? 0.12 : 0.22)
                    Accessible.name: "Câmera ou microfone em uso"
                    Row {
                        id: pontosLinha
                        anchors.centerIn: parent
                        spacing: 6
                        Rectangle { visible: !!pontosUso.uso && pontosUso.uso.camera; width: 8; height: 8; radius: 4; color: "#34C759"; border { width: 1.5; color: Qt.rgba(1, 1, 1, 0.7) } }
                        Rectangle { visible: !!pontosUso.uso && pontosUso.uso.microfone; width: 8; height: 8; radius: 4; color: "#FF9500"; border { width: 1.5; color: Qt.rgba(1, 1, 1, 0.7) } }
                    }
                    MouseArea {
                        anchors.fill: parent; anchors.margins: -6
                        onClicked: {
                            if (!carregaUso.active) { carregaUso.active = true; return }
                            const p = carregaUso.item
                            if (!p) return
                            if (p.visible) p.close(); else if (Date.now() - p.fechadaEm > 300) p.abrir(pontosUso.mapToItem(null, pontosUso.width / 2, 0).x)
                        }
                    }
                }
                Item {
                    width: 16; height: 16
                    anchors.verticalCenter: parent.verticalCenter
                    Accessible.name: "Wi-Fi"
                    Shape {
                        width: 24; height: 24
                        preferredRendererType: Shape.CurveRenderer
                        transform: Scale { xScale: 16 / 24; yScale: 16 / 24 }
                        ShapePath { strokeColor: "transparent"; fillColor: raiz.tx
                            PathSvg { path: "M12 19.5l3-3.6a4.4 4.4 0 0 0-6 0zM4.5 10.6a11 11 0 0 1 15 0l-2.1 2.5a7.8 7.8 0 0 0-10.8 0zM1.5 7a15.6 15.6 0 0 1 21 0l-2 2.4a12.5 12.5 0 0 0-17 0z" } }
                    }
                }
                Item {
                    width: 15; height: 15
                    anchors.verticalCenter: parent.verticalCenter
                    Accessible.name: "Buscar"
                    Shape {
                        width: 24; height: 24
                        preferredRendererType: Shape.CurveRenderer
                        transform: Scale { xScale: 15 / 24; yScale: 15 / 24 }
                        ShapePath { strokeColor: raiz.tx; strokeWidth: 2; fillColor: "transparent"
                            PathAngleArc { centerX: 10.5; centerY: 10.5; radiusX: 6.5; radiusY: 6.5; startAngle: 0; sweepAngle: 360 } }
                        ShapePath { strokeColor: raiz.tx; strokeWidth: 2.2; capStyle: ShapePath.RoundCap; fillColor: "transparent"
                            startX: 15.5; startY: 15.5; PathLine { x: 20.5; y: 20.5 } }
                    }
                    MouseArea {
                        anchors.fill: parent; anchors.margins: -7
                        onClicked: rodar.connectSource("busctl --user call org.kde.krunner /App org.kde.krunner.App display")
                    }
                }
                Item {
                    width: 16; height: 16
                    anchors.verticalCenter: parent.verticalCenter
                    Accessible.name: "Central"
                    MouseArea {
                        anchors.fill: parent; anchors.margins: -7
                        onClicked: {
                            if (!carregaCentral.active) { carregaCentral.active = true; return }   // ao carregar, já abre
                            const c = carregaCentral.item
                            if (!c) return
                            if (c.visible) c.close(); else if (Date.now() - c.fechadaEm > 300) c.abrir(cheio.larguraJanela)
                        }
                    }
                    Shape {
                        width: 24; height: 24
                        preferredRendererType: Shape.CurveRenderer
                        transform: Scale { xScale: 16 / 24; yScale: 16 / 24 }
                        ShapePath { strokeColor: raiz.tx; strokeWidth: 1.6; fillColor: "transparent"
                            PathRectangle { x: 2; y: 4; width: 20; height: 7; radius: 3.5 } }
                        ShapePath { strokeColor: "transparent"; fillColor: raiz.tx
                            PathAngleArc { centerX: 6; centerY: 7.5; radiusX: 2; radiusY: 2; startAngle: 0; sweepAngle: 360 } }
                        ShapePath { strokeColor: "transparent"; fillColor: raiz.tx
                            PathRectangle { x: 2; y: 13; width: 20; height: 7; radius: 3.5 } }
                        ShapePath { strokeColor: "transparent"; fillColor: raiz.furo
                            PathAngleArc { centerX: 18; centerY: 16.5; radiusX: 2; radiusY: 2; startAngle: 0; sweepAngle: 360 } }
                    }
                }
                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    text: raiz.dias[raiz.agora.getDay()] + " " + raiz.agora.getDate() + " de " + raiz.meses[raiz.agora.getMonth()]
                          + " " + Qt.formatTime(raiz.agora, "hh:mm")
                    color: raiz.tx
                    font.family: "Inter"; font.pixelSize: 13; font.weight: 500
                    font.letterSpacing: -0.26
                    font.features: { "tnum": 1, "cv11": 1 }
                    renderType: Text.QtRendering
                }
            }
        }
    }
}
