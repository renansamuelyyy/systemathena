import QtQuick
import QtQml.Models
import org.kde.taskmanager as TaskManager

// As janelas abertas nesta área de trabalho, da frente para trás (à parte: só carrega aqui)
QtObject {
    id: j
    signal achadas(var lista)
    property TaskManager.VirtualDesktopInfo areas: TaskManager.VirtualDesktopInfo {}
    property TaskManager.TasksModel modelo: TaskManager.TasksModel { groupMode: TaskManager.TasksModel.GroupDisabled; sortMode: TaskManager.TasksModel.SortLastActivated; filterByVirtualDesktop: true; virtualDesktop: j.areas.currentDesktop; filterMinimized: false; filterHidden: false; filterByScreen: false; filterByActivity: false }
    property Instantiator rep: Instantiator {
        model: j.modelo
        delegate: QtObject {
            required property var model
            readonly property bool vale: model.IsWindow === true && model.IsMinimized !== true && model.IsHidden !== true
            readonly property var d: ({ uuid: String((model.WinIdList || [""])[0]), nome: String(model.AppName || model.display || ""), x: model.Geometry ? model.Geometry.x : 0, y: model.Geometry ? model.Geometry.y : 0, w: model.Geometry ? model.Geometry.width : 0, h: model.Geometry ? model.Geometry.height : 0, ordem: Number(model.StackingOrder) })
        }
        onObjectAdded: j.junta.restart()
        onObjectRemoved: j.junta.restart()
    }
    property Timer junta: Timer { interval: 30; onTriggered: { const l = []; for (let i = 0; i < j.rep.count; ++i) { const t = j.rep.objectAt(i); if (t && t.vale && t.d.uuid && t.d.w > 0) l.push(t.d) } l.sort((a, b) => (b.ordem || 0) - (a.ordem || 0)); j.achadas(l) } }
}
