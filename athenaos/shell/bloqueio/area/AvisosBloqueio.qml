import QtQuick
import org.kde.notificationmanager as NotificationManager
import org.athena.bloqueio

// Passa para a tela de bloqueio os avisos que chegarem enquanto ela está ativa (a tela de bloqueio é outro
// programa e não recebe avisos; quem recebe é a área de trabalho). Guarda os 4 mais novos, com o ícone do app.
Item {
    Component.onCompleted: console.info("athena-avisos: pronto")
    NotificationManager.Notifications {
        id: avisos
        showNotifications: true
        showJobs: false
        showExpired: true
        showDismissed: true
        sortMode: NotificationManager.Notifications.SortByDate
        sortOrder: Qt.DescendingOrder
        onRowsInserted: (pai, primeiro, ultimo) => {
            const i = avisos.index(primeiro, 0)
            const bloqueada = Sessao.consultarBloqueio()
            console.info("athena-avisos: chegou aviso", avisos.data(i, NotificationManager.Notifications.SummaryRole), "; bloqueada =", bloqueada)
            if (!bloqueada) return
            const papel = (r) => avisos.data(i, r) || ""
            const novo = {
                "app": papel(NotificationManager.Notifications.ApplicationNameRole),
                "icone": papel(NotificationManager.Notifications.ApplicationIconNameRole) || papel(NotificationManager.Notifications.IconNameRole),
                "titulo": papel(NotificationManager.Notifications.SummaryRole),
                "texto": String(papel(NotificationManager.Notifications.BodyRole)).replace(/<[^>]*>/g, ""),
                "quando": Sessao.agora()
            }
            let l = []
            try { l = JSON.parse(String(Sessao.ler("Avisos", "Lista", "[]"))) } catch (e) { l = [] }
            l = [novo].concat(l.filter(a => Sessao.agora() - Number(a.quando) < 12 * 3600000)).slice(0, 4)
            Sessao.gravar("Avisos", { "Lista": JSON.stringify(l) })
        }
    }
}
