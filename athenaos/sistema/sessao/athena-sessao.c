/* athena-sessao: o "gerente da sessão" da Athena, no lugar do ksmserver do KDE.
 * O ksmserver (42 MB) existe para apps X11 antigos e, por ser X11, obrigava o Xwayland (mais 25 MB) a ficar ligado o
 * tempo todo. Aqui: 1 MB, sem X11. O Xwayland só liga quando um app que precisa dele é aberto.
 * Atende org.kde.ksmserver /KSMServer (quem chama é o plasma-shutdown ao sair, reiniciar e desligar):
 *   closeSession → se há janelas de apps X11 abertas, pede para fecharem (o app pergunta se quer salvar) e espera;
 *                  as janelas Wayland são fechadas logo depois pelo próprio KWin. */
#include <errno.h>
#include <signal.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/wait.h>
#include <systemd/sd-bus.h>
#include <systemd/sd-daemon.h>
#include <systemd/sd-event.h>
#include <unistd.h>

static int saindo = 0;
static sd_bus_message *espera = NULL;      /* closeSession em andamento */

static int nada(sd_bus_message *m, void *d, sd_bus_error *e) { (void)d; (void)e; return sd_bus_reply_method_return(m, ""); }
static int saindo_(sd_bus_message *m, void *d, sd_bus_error *e) { (void)d; (void)e; return sd_bus_reply_method_return(m, "b", saindo); }
static int lista(sd_bus_message *m, void *d, sd_bus_error *e) { (void)d; (void)e; return sd_bus_reply_method_return(m, "as", 0); }
static int atual(sd_bus_message *m, void *d, sd_bus_error *e) { (void)d; (void)e; return sd_bus_reply_method_return(m, "s", ""); }
static int voltou(sd_bus_message *m, void *d, sd_bus_error *e) { (void)d; (void)e; saindo = 0; return sd_bus_reply_method_return(m, ""); }

static int fechou(sd_event_source *s, const siginfo_t *si, void *d)
{
    (void)d;
    const int sim = !(si->si_code == CLD_EXITED && si->si_status == 1);   /* 1 = a pessoa cancelou */
    if (!sim) saindo = 0;
    if (espera) { sd_bus_reply_method_return(espera, "b", sim); espera = sd_bus_message_unref(espera); }
    sd_event_source_unref(s);
    return 0;
}

/* o cofre dos logins dos apps só grava 5 s depois de mudar: aqui ele fecha (e grava) antes de a sessão sair. Se não está aberto, não o liga */
static void gravar_cofre(sd_bus *b)
{
    sd_bus_message *m = NULL;
    if (sd_bus_message_new_method_call(b, &m, "org.kde.kwalletd6", "/modules/kwalletd6", "org.kde.KWallet", "closeAllWallets") >= 0) {
        sd_bus_message_set_auto_start(m, 0); sd_bus_message_set_expect_reply(m, 0); sd_bus_send(b, m, NULL); sd_bus_flush(b);
    }
    sd_bus_message_unref(m);
}

static int fechar(sd_bus_message *m, void *d, sd_bus_error *e)
{
    (void)e;
    if (espera) return sd_bus_reply_method_errorf(m, SD_BUS_ERROR_FAILED, "já está saindo");
    saindo = 1; gravar_cofre(sd_bus_message_get_bus(m));
    if (system("pgrep -x -U \"$(id -u)\" Xwayland >/dev/null 2>&1") != 0) return sd_bus_reply_method_return(m, "b", 1);
    const pid_t p = fork();
    if (p == 0) {
        sigset_t v; sigemptyset(&v); sigprocmask(SIG_SETMASK, &v, NULL);
        execl("/usr/libexec/athena/athena-fechar-x11", "athena-fechar-x11", (char *)NULL);
        _exit(0);
    }
    if (p < 0) return sd_bus_reply_method_return(m, "b", 1);
    espera = sd_bus_message_ref(m);
    sd_event_source *s = NULL;
    if (sd_event_add_child((sd_event *)d, &s, p, WEXITED, fechou, NULL) < 0) { espera = sd_bus_message_unref(espera); return sd_bus_reply_method_return(m, "b", 1); }
    return 1;
}

static const sd_bus_vtable tabela[] = {
    SD_BUS_VTABLE_START(0),
    SD_BUS_METHOD("isShuttingDown", "", "b", saindo_, SD_BUS_VTABLE_UNPRIVILEGED),
    SD_BUS_METHOD("sessionList", "", "as", lista, SD_BUS_VTABLE_UNPRIVILEGED),
    SD_BUS_METHOD("currentSession", "", "s", atual, SD_BUS_VTABLE_UNPRIVILEGED),
    SD_BUS_METHOD("saveCurrentSession", "", "", nada, SD_BUS_VTABLE_UNPRIVILEGED),
    SD_BUS_METHOD("saveCurrentSessionAs", "s", "", nada, SD_BUS_VTABLE_UNPRIVILEGED),
    SD_BUS_METHOD("saveSubSession", "sasas", "", nada, SD_BUS_VTABLE_UNPRIVILEGED),
    SD_BUS_METHOD("restoreSubSession", "s", "", nada, SD_BUS_VTABLE_UNPRIVILEGED),
    SD_BUS_METHOD("openSwitchUserDialog", "", "", nada, SD_BUS_VTABLE_UNPRIVILEGED),
    SD_BUS_METHOD("restoreSession", "", "", nada, SD_BUS_VTABLE_UNPRIVILEGED),
    SD_BUS_METHOD("closeSession", "", "b", fechar, SD_BUS_VTABLE_UNPRIVILEGED),
    SD_BUS_METHOD("resetLogout", "", "", voltou, SD_BUS_VTABLE_UNPRIVILEGED),
    SD_BUS_SIGNAL("subSessionClosed", "", 0),
    SD_BUS_SIGNAL("subSessionCloseCanceled", "", 0),
    SD_BUS_SIGNAL("subSessionOpened", "", 0),
    SD_BUS_VTABLE_END};

int main(void)
{
    sd_event *ev = NULL; sd_bus *b = NULL; int r;
    sigset_t v; sigemptyset(&v); sigaddset(&v, SIGCHLD); sigaddset(&v, SIGTERM); sigaddset(&v, SIGINT); sigprocmask(SIG_BLOCK, &v, NULL);
    if ((r = sd_event_default(&ev)) < 0 || (r = sd_bus_open_user(&b)) < 0
        || (r = sd_event_add_signal(ev, NULL, SIGTERM, NULL, NULL)) < 0 || (r = sd_event_add_signal(ev, NULL, SIGINT, NULL, NULL)) < 0
        || (r = sd_bus_add_object_vtable(b, NULL, "/KSMServer", "org.kde.KSMServerInterface", tabela, ev)) < 0
        || (r = sd_bus_attach_event(b, ev, SD_EVENT_PRIORITY_NORMAL)) < 0
        || (r = sd_bus_request_name(b, "org.kde.ksmserver", 0)) < 0) {
        fprintf(stderr, "athena-sessao: %s\n", strerror(-r));
        return 1;
    }
    sd_notify(0, "READY=1");
    r = sd_event_loop(ev);
    sd_bus_flush_close_unref(b); sd_event_unref(ev);
    return r < 0;
}
