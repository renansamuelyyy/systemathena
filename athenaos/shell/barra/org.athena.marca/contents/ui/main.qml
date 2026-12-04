import QtQuick
import QtQuick.Layouts
import org.kde.plasma.plasmoid
import org.kde.plasma.core as PlasmaCore
import org.kde.kirigami as Kirigami
import org.kde.taskmanager as TaskManager

// Esfera da Athena (18 px, pontos do desenho) + nome do app ativo em negrito
PlasmoidItem {
    id: raiz
    Plasmoid.backgroundHints: PlasmaCore.Types.NoBackground
    preferredRepresentation: fullRepresentation

    TaskManager.TasksModel {
        id: tarefas
        filterByVirtualDesktop: true
        filterByActivity: true
        groupMode: TaskManager.TasksModel.GroupDisabled
    }
    readonly property string nomeApp: {
        const i = tarefas.activeTask
        const n = i && i.valid ? tarefas.data(i, TaskManager.AbstractTasksModel.AppName) : ""
        return n ? n : "Athena"
    }

    fullRepresentation: RowLayout {
        spacing: 20
        Layout.minimumWidth: implicitWidth
        Layout.preferredWidth: implicitWidth
        Item { Layout.preferredWidth: 16 - 20 }   // padding de 16 px da borda (o RowLayout soma 20)
        Item {
            Layout.preferredWidth: 18; Layout.preferredHeight: 18
            Layout.alignment: Qt.AlignVCenter
            Repeater {
                model: [[1.651,10.076,0.787],[15.878,6.555,0.787],[3.357,13.124,0.930],[15.680,10.076,1.039],[6.137,3.032,1.099],[6.514,14.883,1.179],[10.746,3.032,1.230],[13.628,13.124,1.238],[10.274,14.883,1.285],[3.623,6.769,1.334],[12.839,6.769,1.577],[5.716,10.505,1.670],[8.024,6.168,1.723],[10.325,10.505,1.782]]
                Rectangle {
                    required property var modelData
                    x: modelData[0] - modelData[2]; y: modelData[1] - modelData[2]
                    width: 2 * modelData[2]; height: width; radius: width / 2
                    color: Kirigami.Theme.textColor
                    antialiasing: true
                }
            }
        }
        Text {
            text: raiz.nomeApp
            color: Kirigami.Theme.textColor
            font.family: "Inter"; font.pixelSize: 13; font.weight: 650
            Layout.alignment: Qt.AlignVCenter
        }
    }
}
