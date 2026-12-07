import QtQuick
import org.kde.notificationmanager as NotificationManager
import org.athena.bloqueio

// Passa para a tela de bloqueio o aviso que chegar enquanto ela está ativa (a tela de bloqueio é outro programa
// e não recebe avisos; quem recebe é a área de trabalho). Só o mais novo, e só com a sessão bloqueada.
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
            Sessao.gravar("Aviso", {
                "App": papel(NotificationManager.Notifications.ApplicationNameRole),
                "Icone": papel(NotificationManager.Notifications.ApplicationIconNameRole) || papel(NotificationManager.Notifications.IconNameRole),
                "Titulo": papel(NotificationManager.Notifications.SummaryRole),
                "Texto": String(papel(NotificationManager.Notifications.BodyRole)).replace(/<[^>]*>/g, ""),
                "Quando": Sessao.agora()
            })
        }
    }
}
