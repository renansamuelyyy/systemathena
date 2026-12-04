import QtQuick
import QtQuick.Effects
import org.kde.kirigami as Kirigami
import org.kde.taskmanager as TaskManager

Window {
    id: janela
    visible: false
    color: "transparent"
    flags: Qt.FramelessWindowHint

    // tema claro/escuro vem do esquema de cores do sistema (troca ao vivo)
    readonly property bool esc: Tema.escuro
    readonly property int lado: 56      // espaço para a sombra nos lados
    readonly property int topo: 40      // e em cima
    readonly property int folga: 10     // da borda de baixo da tela

    width: caixa.width + 2 * lado
    height: topo + caixa.height + folga

    function reforma() { Forma.aplicar(janela, Qt.rect(caixa.x, caixa.y, caixa.width, caixa.height), 22) }
    onWidthChanged: reforma()
    onHeightChanged: reforma()
    Component.onCompleted: reforma()

    TaskManager.TasksModel {
        id: tarefas
        groupMode: TaskManager.TasksModel.GroupApplications
        sortMode: TaskManager.TasksModel.SortManual
        separateLaunchers: false
        launchInPlace: true
        filterByVirtualDesktop: false
        filterByScreen: false
        filterByActivity: false
        launcherList: lancadores
    }

    // sombra só por fora da caixa (como o box-shadow do desenho)
    Item {
        id: fonteSombra
        anchors.fill: parent
        visible: false
        Rectangle { x: caixa.x; y: caixa.y; width: caixa.width; height: caixa.height; radius: 22; color: "black" }
    }
    Item {
        id: furo
        anchors.fill: parent
        visible: false
        layer.enabled: true
        Rectangle { x: caixa.x; y: caixa.y; width: caixa.width; height: caixa.height; radius: 22; color: "black" }
    }
    MultiEffect {
        anchors.fill: parent
        source: fonteSombra
        shadowEnabled: true
        shadowColor: Qt.rgba(15 / 255, 20 / 255, 45 / 255, 0.22)
        shadowVerticalOffset: 14
        shadowHorizontalOffset: 0
        blurMax: 34
        shadowBlur: 1.0
        shadowScale: 1.0
        maskEnabled: true
        maskSource: furo
        maskInverted: true
        autoPaddingEnabled: false
    }

    Rectangle {
        id: caixa
        x: janela.lado
        y: janela.topo
        width: fila.width + 12
        height: 69
        radius: 22
        color: janela.esc ? Qt.rgba(30 / 255, 32 / 255, 42 / 255, 0.42) : Qt.rgba(1, 1, 1, 0.36)
        // contornos de 0,5 px do desenho: numa tela a 100% cobrem meio pixel, então viram 1 px com metade da opacidade
        // (fora: rgba(0,0,0,.1) → .05; dentro: branco .7 → .35 no claro, .14 → .07 no escuro)
        Rectangle {
            anchors.fill: parent; anchors.margins: -1; radius: 23
            color: "transparent"; border.width: 1; border.color: Qt.rgba(0, 0, 0, 0.05)
        }
        Rectangle {
            anchors.fill: parent; radius: 22
            color: "transparent"; border.width: 1
            border.color: janela.esc ? Qt.rgba(1, 1, 1, 0.07) : Qt.rgba(1, 1, 1, 0.35)
        }

        Row {
            id: fila
            x: 6
            y: 5
            spacing: 4
            Repeater {
                model: tarefas
                delegate: Item {
                    id: item
                    required property int index
                    required property var model
                    width: 54
                    height: 61
                    readonly property bool aberto: !model.IsLauncher || model.IsStartup === true

                    Item {
                        id: icone
                        width: 54; height: 54
                        readonly property string appId: item.model.AppId || ""
                        readonly property bool doTema: Apps.conhecido(appId)
                        Image {
                            anchors.fill: parent
                            visible: icone.doTema
                            source: icone.doTema ? "image://app/" + icone.appId : ""
                            sourceSize: Qt.size(54 * Screen.devicePixelRatio, 54 * Screen.devicePixelRatio)
                            smooth: true
                            asynchronous: false
                        }
                        Kirigami.Icon {
                            anchors.fill: parent
                            visible: !icone.doTema
                            source: item.model.decoration
                            roundToIconSize: false
                        }
                        layer.enabled: true
                        layer.effect: MultiEffect {
                            shadowEnabled: true
                            shadowColor: Qt.rgba(15 / 255, 20 / 255, 40 / 255, 0.22)
                            shadowVerticalOffset: 3
                            blurMax: 10
                            shadowBlur: 0.5
                        }
                    }
                    Rectangle {
                        width: 4; height: 4; radius: 2
                        x: 25; y: 57
                        color: janela.esc ? Qt.rgba(1, 1, 1, 0.8) : Qt.rgba(30 / 255, 34 / 255, 44 / 255, 0.55)
                        visible: item.aberto
                    }
                    MouseArea {
                        anchors.fill: parent
                        onClicked: tarefas.requestActivate(tarefas.makeModelIndex(item.index))
                    }
                }
            }
        }
    }
}
