/* athena-agente: quem o sistema chama quando um app quer fazer algo que pede senha (instalar, mudar um disco…).
 * É o agente do polkit no lugar do da KDE: fica parado esperando (menos de 1 MB) e abre a janela de senha da Athena
 * (athena-dialogo senha) só na hora. A senha nunca passa por aqui: a janela entrega direto à conferência do sistema. */
#define _GNU_SOURCE
#include <errno.h>
#include <fcntl.h>
#include <pwd.h>
#include <signal.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/wait.h>
#include <unistd.h>
#include <systemd/sd-bus.h>
#include <systemd/sd-daemon.h>
#include <systemd/sd-event.h>
#include <systemd/sd-login.h>

#define DIALOGO "/usr/libexec/athena/athena-dialogo"
#define OBJETO "/org/athena/Agente"

typedef struct Pedido {
    sd_bus_message *msg; char *cookie; char *json; pid_t pid; sd_event_source *fim; int cancelado; struct Pedido *prox;
} Pedido;

static sd_bus *bus; static sd_event *ev; static Pedido *fila; static char *sessao; static int registrado;
static void atender(void);

/* ─── JSON do pedido */
typedef struct { char *p; size_t n, cap; } Texto;
static void por(Texto *t, const char *s, size_t n)
{
    if (t->n + n + 1 > t->cap) { t->cap = (t->n + n + 1) * 2; char *q = realloc(t->p, t->cap); if (!q) abort(); t->p = q; }
    memcpy(t->p + t->n, s, n); t->n += n; t->p[t->n] = 0;
}
static void cru(Texto *t, const char *s) { por(t, s, strlen(s)); }
static void aspas(Texto *t, const char *s)
{
    cru(t, "\"");
    for (const unsigned char *c = (const unsigned char *)s; *c; ++c) {
        char e[8];
        if (*c == '"' || *c == '\\') { e[0] = '\\'; e[1] = (char)*c; por(t, e, 2); }
        else if (*c < 0x20) { snprintf(e, sizeof e, "\\u%04x", *c); por(t, e, 6); }
        else por(t, (const char *)c, 1);
    }
    cru(t, "\"");
}

static void soltar(Pedido *p) { sd_event_source_unref(p->fim); sd_bus_message_unref(p->msg); free(p->cookie); free(p->json); free(p); }

static int acabou(sd_event_source *s, const siginfo_t *si, void *d)
{
    (void)s; Pedido *p = d;
    const int certo = si->si_code == CLD_EXITED && si->si_status == 0 && !p->cancelado;
    if (certo) sd_bus_reply_method_return(p->msg, "");
    else sd_bus_reply_method_errorf(p->msg, "org.freedesktop.PolicyKit1.Error.Cancelled", "A pessoa não permitiu");
    fila = p->prox; soltar(p);
    atender();
    return 0;
}
/* abre a janela do primeiro pedido da fila (um por vez) */
static void atender(void)
{
    Pedido *p = fila;
    if (!p || p->pid) return;
    int cano[2];
    if (pipe2(cano, O_CLOEXEC) < 0) goto falhou;
    p->pid = fork();
    if (p->pid == 0) {
        sigset_t s; sigemptyset(&s); sigprocmask(SIG_SETMASK, &s, NULL);
        dup2(cano[0], 0);
        if (dup2(2, 1) < 0) _exit(127);
        execl(DIALOGO, "athena-dialogo", "senha", (char *)NULL);
        _exit(127);
    }
    close(cano[0]);
    if (p->pid < 0) { close(cano[1]); p->pid = 0; goto falhou; }
    for (size_t i = 0, n = strlen(p->json); i < n;) { ssize_t k = write(cano[1], p->json + i, n - i); if (k <= 0) { if (k < 0 && errno == EINTR) continue; break; } i += (size_t)k; }
    close(cano[1]);
    if (sd_event_add_child(ev, &p->fim, p->pid, WEXITED, acabou, p) < 0) { kill(p->pid, SIGKILL); waitpid(p->pid, NULL, 0); goto falhou; }
    return;
falhou:
    sd_bus_reply_method_errorf(p->msg, "org.freedesktop.PolicyKit1.Error.Failed", "Não deu para abrir a janela de senha");
    fila = p->prox; soltar(p); atender();
}

/* só o próprio polkit pode pedir */
static int doPolkit(sd_bus_message *m)
{
    sd_bus_creds *c = NULL; const char *dono = NULL, *quem = sd_bus_message_get_sender(m); int ok = 0;
    if (quem && sd_bus_get_name_creds(bus, "org.freedesktop.PolicyKit1", SD_BUS_CREDS_UNIQUE_NAME, &c) >= 0 && sd_bus_creds_get_unique_name(c, &dono) >= 0) ok = strcmp(dono, quem) == 0;
    sd_bus_creds_unref(c);
    return ok;
}

static int comecar(sd_bus_message *m, void *d, sd_bus_error *e)
{
    (void)d; const char *acao, *msg, *icone, *cookie; int r;
    if (!doPolkit(m)) return sd_bus_error_set(e, SD_BUS_ERROR_ACCESS_DENIED, "Só o polkit pode pedir");
    Texto t = {0}, nomes = {0}, det = {0};
    if ((r = sd_bus_message_read(m, "sss", &acao, &msg, &icone)) < 0) return r;
    if ((r = sd_bus_message_enter_container(m, 'a', "{ss}")) < 0) return r;
    const char *k, *v; int n = 0;
    while (sd_bus_message_read(m, "{ss}", &k, &v) > 0) { if (n++) cru(&det, ","); aspas(&det, k); cru(&det, ":"); aspas(&det, v); }
    sd_bus_message_exit_container(m);
    if ((r = sd_bus_message_read(m, "s", &cookie)) < 0) goto sair;
    cru(&t, "{\"acao\":"); aspas(&t, acao); cru(&t, ",\"mensagem\":"); aspas(&t, msg); cru(&t, ",\"icone\":"); aspas(&t, icone);
    cru(&t, ",\"cookie\":"); aspas(&t, cookie); cru(&t, ",\"detalhes\":{"); if (det.p) cru(&t, det.p); cru(&t, "},\"usuarios\":[");
    /* quem pode autorizar: a própria pessoa primeiro */
    uid_t us[32]; int nu = 0; const char *tipo;
    if ((r = sd_bus_message_enter_container(m, 'a', "(sa{sv})")) < 0) goto sair;
    while (sd_bus_message_enter_container(m, 'r', "sa{sv}") > 0) {
        sd_bus_message_read(m, "s", &tipo);
        sd_bus_message_enter_container(m, 'a', "{sv}");
        while (sd_bus_message_enter_container(m, 'e', "sv") > 0) {
            uint32_t u; const char *chave;
            sd_bus_message_read(m, "s", &chave);
            if (!strcmp(tipo, "unix-user") && !strcmp(chave, "uid") && sd_bus_message_read(m, "v", "u", &u) > 0) { if (nu < 32) us[nu++] = u; }
            else sd_bus_message_skip(m, "v");
            sd_bus_message_exit_container(m);
        }
        sd_bus_message_exit_container(m);
        sd_bus_message_exit_container(m);
    }
    sd_bus_message_exit_container(m);
    for (int i = 0; i < nu; ++i) if (us[i] == getuid()) { uid_t x = us[0]; us[0] = us[i]; us[i] = x; }
    for (int i = 0; i < nu; ++i) {
        char num[16]; snprintf(num, sizeof num, "%s%u", i ? "," : "", (unsigned)us[i]); cru(&t, num);
        const struct passwd *p = getpwuid(us[i]); char nome[256];
        snprintf(nome, sizeof nome, "%s", p ? (p->pw_gecos && p->pw_gecos[0] && p->pw_gecos[0] != ',' ? p->pw_gecos : p->pw_name) : num);
        nome[strcspn(nome, ",")] = 0;
        if (i) cru(&nomes, ",");
        aspas(&nomes, nome);
    }
    { char eu[64]; cru(&t, "],\"nomes\":["); if (nomes.p) cru(&t, nomes.p); snprintf(eu, sizeof eu, "],\"eu\":%u}", (unsigned)getuid()); cru(&t, eu); }
    Pedido *p = calloc(1, sizeof *p); if (!p) { r = -ENOMEM; goto sair; }
    p->msg = sd_bus_message_ref(m); p->cookie = strdup(cookie); p->json = t.p; t.p = NULL;
    Pedido **fimFila = &fila; while (*fimFila) fimFila = &(*fimFila)->prox; *fimFila = p;
    atender();
    r = 1;                                              /* a resposta vai quando a janela fechar */
sair:
    free(t.p); free(nomes.p); free(det.p);
    return r;
}
static int cancelar(sd_bus_message *m, void *d, sd_bus_error *e)
{
    (void)d; const char *cookie;
    if (!doPolkit(m)) return sd_bus_error_set(e, SD_BUS_ERROR_ACCESS_DENIED, "Só o polkit pode pedir");
    int r = sd_bus_message_read(m, "s", &cookie); if (r < 0) return r;
    for (Pedido **a = &fila; *a; a = &(*a)->prox) {
        Pedido *p = *a;
        if (strcmp(p->cookie, cookie)) continue;
        if (p->pid) { p->cancelado = 1; kill(p->pid, SIGTERM); }
        else { sd_bus_reply_method_errorf(p->msg, "org.freedesktop.PolicyKit1.Error.Cancelled", "Cancelado"); *a = p->prox; soltar(p); }
        break;
    }
    return sd_bus_reply_method_return(m, "");
}
static const sd_bus_vtable tabela[] = {
    SD_BUS_VTABLE_START(0),
    SD_BUS_METHOD("BeginAuthentication", "sssa{ss}sa(sa{sv})", "", comecar, SD_BUS_VTABLE_UNPRIVILEGED),
    SD_BUS_METHOD("CancelAuthentication", "s", "", cancelar, SD_BUS_VTABLE_UNPRIVILEGED),
    SD_BUS_VTABLE_END
};

static int registrar(void);
static int denovo(sd_event_source *s, uint64_t t, void *d) { (void)t; (void)d; sd_event_source_unref(s); if (!registrado) registrar(); return 0; }
static int registrou(sd_bus_message *m, void *d, sd_bus_error *e)
{
    (void)d; (void)e;
    const sd_bus_error *er = sd_bus_message_get_error(m);
    if (!er) { registrado = 1; sd_notify(0, "READY=1"); fprintf(stderr, "athena-agente: pronto\n"); return 0; }
    fprintf(stderr, "athena-agente: %s\n", er->message);
    sd_event_source *s; uint64_t agora; sd_event_now(ev, CLOCK_MONOTONIC, &agora);
    sd_event_add_time(ev, &s, CLOCK_MONOTONIC, agora + 3000000, 100000, denovo, NULL);
    return 0;
}
static int registrar(void)
{
    const char *l = getenv("LC_ALL"); if (!l || !*l) l = getenv("LC_MESSAGES"); if (!l || !*l) l = getenv("LANG"); if (!l || !*l) l = "pt_BR.UTF-8";
    return sd_bus_call_method_async(bus, NULL, "org.freedesktop.PolicyKit1", "/org/freedesktop/PolicyKit1/Authority", "org.freedesktop.PolicyKit1.Authority",
        "RegisterAuthenticationAgentWithOptions", registrou, NULL, "(sa{sv})ssa{sv}", "unix-session", 1, "session-id", "s", sessao, l, OBJETO, 0);
}
/* o polkit reiniciou: apresenta-se de novo */
static int trocou(sd_bus_message *m, void *d, sd_bus_error *e)
{
    (void)d; (void)e; const char *n, *a, *b;
    if (sd_bus_message_read(m, "sss", &n, &a, &b) >= 0) { registrado = 0; if (*b) registrar(); }
    return 0;
}
static int sair(sd_event_source *s, const struct signalfd_siginfo *si, void *d) { (void)s; (void)si; (void)d; for (Pedido *p = fila; p; p = p->prox) if (p->pid) kill(p->pid, SIGTERM); return sd_event_exit(ev, 0); }

int main(void)
{
    sigset_t s; sigemptyset(&s); sigaddset(&s, SIGCHLD); sigaddset(&s, SIGTERM); sigaddset(&s, SIGINT); sigprocmask(SIG_BLOCK, &s, NULL); signal(SIGPIPE, SIG_IGN);
    const char *x = getenv("XDG_SESSION_ID");
    if (x && *x) sessao = strdup(x);
    if (!sessao && sd_pid_get_session(0, &sessao) < 0 && sd_uid_get_display(getuid(), &sessao) < 0) { fprintf(stderr, "athena-agente: sem sessão gráfica\n"); return 1; }
    if (sd_event_default(&ev) < 0 || sd_bus_open_system(&bus) < 0) { fprintf(stderr, "athena-agente: sem o barramento do sistema\n"); return 1; }
    sd_event_add_signal(ev, NULL, SIGTERM, sair, NULL); sd_event_add_signal(ev, NULL, SIGINT, sair, NULL);
    sd_bus_attach_event(bus, ev, SD_EVENT_PRIORITY_NORMAL);
    sd_bus_set_exit_on_disconnect(bus, 1);
    if (sd_bus_add_object_vtable(bus, NULL, OBJETO, "org.freedesktop.PolicyKit1.AuthenticationAgent", tabela, NULL) < 0) return 1;
    sd_bus_add_match(bus, NULL, "type='signal',sender='org.freedesktop.DBus',member='NameOwnerChanged',arg0='org.freedesktop.PolicyKit1'", trocou, NULL);
    if (registrar() < 0) return 1;
    return sd_event_loop(ev) < 0;
}
