import QtQuick
import org.kde.taskmanager as TaskManager

// Janelas abertas com mudanças sem salvar (a tela de desligar pergunta por elas): os apps marcam o título com "*" ou "●".
// Fica aqui porque a barra já tem a lista de janelas carregada; só existe enquanto a tela de desligar estiver aberta.
Item {
    id: j
    signal achadas(var lista)
    function ver() {
        const r = []
        for (let i = 0; i < rep.count; ++i) {
            const t = rep.objectAt(i)
            if (!t || !t.janela) continue
            const m = /^\s*[*●•]\s*(.+?)(?:\s+[—–-]\s+[^—–-]+)?$/.exec(t.titulo) || /^(.+?)\s*[*●•](?:\s+[—–-]\s+.*)?$/.exec(t.titulo)
            if (m) r.push({ nome: m[1].split("/").pop().replace(/\.(txt|md|odt|docx?)$/i, ""), app: t.app, chave: t.wid, linha: i })
        }
        achadas(r)
    }
    function ativar(chave) { const k = rep.model; for (let i = 0; i < rep.count; ++i) if (rep.objectAt(i).wid === chave) { k.requestActivate(k.makeModelIndex(i)); return } }
    Timer { id: jaja; interval: 60; onTriggered: j.ver() }
    Instantiator {
        id: rep
        model: TaskManager.TasksModel { groupMode: TaskManager.TasksModel.GroupDisabled; filterByVirtualDesktop: false; filterByScreen: false; filterByActivity: false }
        delegate: QtObject {
            required property var model
            readonly property bool janela: model.IsWindow === true
            readonly property string titulo: model.display || ""
            readonly property string wid: String((model.WinIdList || [""])[0])
            readonly property string app: String(model.AppId || "").replace(/\.desktop$/, "")
            onTituloChanged: jaja.restart()
            Component.onCompleted: jaja.restart()
        }
        onObjectRemoved: jaja.restart()
    }
    Component.onCompleted: jaja.restart()
}
