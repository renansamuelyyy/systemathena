/* athena-fechar-x11: ao sair ou desligar, pede para cada janela X11 fechar (como clicar no X: o app pergunta se quer salvar)
 * e espera. Se depois de 10 s ainda houver janela aberta, um aviso pergunta: esperar, desligar assim mesmo ou cancelar.
 * Sai com 0 = pode continuar, 1 = a pessoa cancelou. */
#include <poll.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <systemd/sd-bus.h>
#include <time.h>
#include <xcb/xcb.h>

static xcb_connection_t *c; static xcb_window_t raiz; static xcb_atom_t LISTA, FECHAR, TIPO, NORMAL, DIALOGO, NOME;
static xcb_atom_t atomo(const char *n)
{
    xcb_intern_atom_reply_t *r = xcb_intern_atom_reply(c, xcb_intern_atom(c, 0, strlen(n), n), NULL);
    xcb_atom_t a = r ? r->atom : 0; free(r); return a;
}
/* janelas de verdade (as invisíveis de apoio não contam) */
static int janelas(xcb_window_t *v, int max)
{
    xcb_get_property_reply_t *r = xcb_get_property_reply(c, xcb_get_property(c, 0, raiz, LISTA, XCB_ATOM_WINDOW, 0, 1024), NULL);
    if (!r) return 0;
    xcb_window_t *w = xcb_get_property_value(r); int n = xcb_get_property_value_length(r) / 4, q = 0;
    for (int i = 0; i < n && q < max; i++) {
        xcb_get_window_attributes_reply_t *a = xcb_get_window_attributes_reply(c, xcb_get_window_attributes(c, w[i]), NULL);
        if (!a) continue;
        const int solta = a->override_redirect; free(a);
        if (solta) continue;
        xcb_get_property_reply_t *t = xcb_get_property_reply(c, xcb_get_property(c, 0, w[i], TIPO, XCB_ATOM_ATOM, 0, 8), NULL);
        int serve = 1;
        if (t && xcb_get_property_value_length(t) >= 4) { xcb_atom_t *k = xcb_get_property_value(t); serve = k[0] == NORMAL || k[0] == DIALOGO; }
        free(t);
        if (serve) v[q++] = w[i];
    }
    free(r); return q;
}
static double agora(void) { struct timespec t; clock_gettime(CLOCK_MONOTONIC, &t); return t.tv_sec + t.tv_nsec / 1e9; }

static int resposta = 0; static uint32_t aviso = 0;    /* 1 = assim mesmo, 2 = cancelar */
static int acao(sd_bus_message *m, void *d, sd_bus_error *e)
{
    (void)d; (void)e; uint32_t id; const char *a;
    if (sd_bus_message_read(m, "us", &id, &a) >= 0 && id == aviso) resposta = !strcmp(a, "sair") ? 1 : !strcmp(a, "cancelar") ? 2 : 0;
    return 0;
}
static void nome(xcb_window_t w, char *s, int n)
{
    xcb_get_property_reply_t *r = xcb_get_property_reply(c, xcb_get_property(c, 0, w, NOME, XCB_GET_PROPERTY_TYPE_ANY, 0, 64), NULL);
    int k = r ? xcb_get_property_value_length(r) : 0; if (k > n - 1) k = n - 1;
    if (k > 0) memcpy(s, xcb_get_property_value(r), k);
    s[k > 0 ? k : 0] = 0;
    free(r);
}

int main(void)
{
    int tela; c = xcb_connect(NULL, &tela);
    if (!c || xcb_connection_has_error(c)) return 0;
    raiz = xcb_setup_roots_iterator(xcb_get_setup(c)).data->root;
    LISTA = atomo("_NET_CLIENT_LIST"); FECHAR = atomo("_NET_CLOSE_WINDOW"); TIPO = atomo("_NET_WM_WINDOW_TYPE");
    NORMAL = atomo("_NET_WM_WINDOW_TYPE_NORMAL"); DIALOGO = atomo("_NET_WM_WINDOW_TYPE_DIALOG"); NOME = atomo("_NET_WM_NAME");
    xcb_window_t v[256]; int n = janelas(v, 256);
    for (int i = 0; i < n; i++) {
        xcb_client_message_event_t e = {.response_type = XCB_CLIENT_MESSAGE, .format = 32, .window = v[i], .type = FECHAR};
        e.data.data32[1] = 2;                      /* pedido de um gerente, como o botão de fechar */
        xcb_send_event(c, 0, raiz, XCB_EVENT_MASK_SUBSTRUCTURE_REDIRECT | XCB_EVENT_MASK_SUBSTRUCTURE_NOTIFY, (const char *)&e);
    }
    xcb_flush(c);
    sd_bus *b = NULL; const double ini = agora();
    while (n > 0) {
        const double t = agora() - ini;
        if (t > 10 && !aviso) {
            char quem[200] = ""; nome(v[0], quem, sizeof quem);
            char txt[400]; snprintf(txt, sizeof txt, "%s ainda está aberto. Pode haver algo para salvar.", quem[0] ? quem : "Um app");
            aviso = 1;
            if (sd_bus_open_user(&b) >= 0) {
                sd_bus_match_signal(b, NULL, NULL, "/org/freedesktop/Notifications", "org.freedesktop.Notifications", "ActionInvoked", acao, NULL);
                sd_bus_message *r = NULL;
                if (sd_bus_call_method(b, "org.freedesktop.Notifications", "/org/freedesktop/Notifications", "org.freedesktop.Notifications", "Notify", NULL, &r,
                                       "susssasa{sv}i", "Athena", 0u, "system-shutdown", "Esperando para sair", txt, 4, "sair", "Sair assim mesmo", "cancelar", "Cancelar", 1, "urgency", "y", 2, 60000) >= 0)
                    sd_bus_message_read(r, "u", &aviso);
                sd_bus_message_unref(r);
            }
        }
        if (resposta || t > 70) break;             /* 1 min sem resposta: continua (app travado não prende o PC ligado) */
        struct pollfd p = {.fd = b ? sd_bus_get_fd(b) : -1, .events = POLLIN}; poll(&p, 1, 250);
        while (b && sd_bus_process(b, NULL) > 0) {}
        if (xcb_connection_has_error(c)) break;
        n = janelas(v, 256);
    }
    if (b && aviso) { sd_bus_call_method(b, "org.freedesktop.Notifications", "/org/freedesktop/Notifications", "org.freedesktop.Notifications", "CloseNotification", NULL, NULL, "u", aviso); sd_bus_flush_close_unref(b); }
    xcb_disconnect(c);
    return resposta == 2;
}
