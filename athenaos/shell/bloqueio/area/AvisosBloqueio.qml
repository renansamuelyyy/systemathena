import QtQuick
import org.kde.notificationmanager as NotificationManager
import org.athena.bloqueio

// Serviços da área de trabalho que não pedem processo próprio:
// • histórico dos avisos para o app Mensagens (cada aviso que chega, com app, site ou celular de onde veio);
// • avisos que chegam com a tela bloqueada, para a tela de bloqueio mostrar (ela é outro programa e não recebe
//   avisos): guarda os 4 mais novos, com o ícone do app;
// • histórico das estatísticas para o app Gráfico (6 h, uma leitura a cada 5 s, na memória);
// • alarmes e timer do app Relógio.
// Com várias telas cada área de trabalho carrega este arquivo; só a primeira faz o trabalho.
Item {
    id: raiz
    readonly property bool dono: Registro.reservar(raiz)
    Component.onCompleted: console.info("athena-avisos: pronto; dono =", dono)

    Loader { active: raiz.dono; sourceComponent: Amostrador {} }
    Loader { active: raiz.dono; sourceComponent: Despertador {} }

    NotificationManager.Notifications {
        id: avisos
        showNotifications: raiz.dono
        showJobs: false
        showExpired: true
        showDismissed: true
        showAddedDuringInhibition: true
        sortMode: NotificationManager.Notifications.SortByDate
        sortOrder: Qt.DescendingOrder
        onRowsInserted: (pai, primeiro, ultimo) => {
            if (!raiz.dono) return
            for (let k = primeiro; k <= ultimo; k++) {
                const i = avisos.index(k, 0)
                const papel = (r) => avisos.data(i, r) || ""
                const bruto = {
                    "app": papel(NotificationManager.Notifications.ApplicationNameRole),
                    "entrada": papel(NotificationManager.Notifications.DesktopEntryRole),
                    "rc": papel(NotificationManager.Notifications.NotifyRcNameRole),
                    "origem": papel(NotificationManager.Notifications.OriginNameRole),
                    "icone": papel(NotificationManager.Notifications.ApplicationIconNameRole) || papel(NotificationManager.Notifications.IconNameRole),
                    "titulo": papel(NotificationManager.Notifications.SummaryRole),
                    "texto": String(papel(NotificationManager.Notifications.BodyRole)),
                    "arquivos": (avisos.data(i, NotificationManager.Notifications.UrlsRole) || []).map((u) => String(u)),
                    "urgencia": avisos.data(i, NotificationManager.Notifications.UrgencyRole)
                }
                Registro.registrar(bruto)
                const c = Registro.classificar(bruto)
                const bloqueada = Sessao.consultarBloqueio()
                console.info("athena-avisos: chegou aviso", c.nome, "/", bruto.titulo, "; bloqueada =", bloqueada)
                if (!bloqueada || !Registro.naTelaDeDescanso(c.chave)) continue
                const novo = {
                    "app": c.nome,
                    "icone": bruto.icone,
                    "titulo": c.titulo,
                    "texto": c.texto,
                    "quando": Sessao.agora()
                }
                let l = []
                try { l = JSON.parse(String(Sessao.ler("Avisos", "Lista", "[]"))) } catch (e) { l = [] }
                l = [novo].concat(l.filter(a => Sessao.agora() - Number(a.quando) < 12 * 3600000)).slice(0, 4)
                Sessao.gravar("Avisos", { "Lista": JSON.stringify(l) })
            }
        }
    }
}
