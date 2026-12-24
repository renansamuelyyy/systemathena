import QtQuick
import org.kde.kwin

// Áreas de trabalho dinâmicas (Configurações › Multitarefa › Dinâmicas): sempre existe uma área vazia no
// fim para levar janelas; uma área que fica vazia some quando a pessoa sai dela. Só age quando algo muda.
Item {
    function ocupada(d) {
        for (const w of Workspace.stackingOrder) {
            if (!w.normalWindow || w.skipTaskbar || w.onAllDesktops) continue
            if (w.desktops.indexOf(d) >= 0) return true
        }
        return false
    }
    function ajustar() {
        const ds = Workspace.desktops
        if (ds.length === 0) return
        if (ocupada(ds[ds.length - 1])) { Workspace.createDesktop(ds.length, ""); espera.restart(); return }
        for (let i = ds.length - 2; i >= 0; --i) {
            if (!ocupada(ds[i]) && ds[i] !== Workspace.currentDesktop) { Workspace.removeDesktop(ds[i]); espera.restart(); return }
        }
    }
    Timer { id: espera; interval: 250; onTriggered: ajustar() }
    function vigiar(w) { if (w) w.desktopsChanged.connect(espera.restart) }
    Connections {
        target: Workspace
        function onWindowAdded(w) { vigiar(w); espera.restart() }
        function onWindowRemoved(w) { espera.restart() }
        function onCurrentDesktopChanged() { espera.restart() }
    }
    Component.onCompleted: { for (const w of Workspace.stackingOrder) vigiar(w); espera.restart() }
}
