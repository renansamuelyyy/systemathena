/* athena-colar: aperta Ctrl+V no app que está na frente (para o Meta+V e o Meta+. colarem onde o cursor estava).
 * Com "s" no segundo argumento aperta Ctrl+S (o "Salvar agora" da tela de desligar).
 * Usa o protocolo org_kde_kwin_fake_input do KWin, que só atende programas autorizados pelo próprio .desktop
 * (X-KDE-Wayland-Interfaces=org_kde_kwin_fake_input). Não lê nada: só manda as duas teclas. */
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <unistd.h>
#include <linux/input-event-codes.h>
#include <wayland-client.h>
#include "fake-input-client-protocol.h"

static struct org_kde_kwin_fake_input *fi;

static void global(void *d, struct wl_registry *r, uint32_t nome, const char *iface, uint32_t ver)
{
    (void)d;
    if (strcmp(iface, org_kde_kwin_fake_input_interface.name) == 0)
        fi = wl_registry_bind(r, nome, &org_kde_kwin_fake_input_interface, ver < 4 ? ver : 4);
}
static void global_remove(void *d, struct wl_registry *r, uint32_t n) { (void)d; (void)r; (void)n; }
static const struct wl_registry_listener ouvir = { global, global_remove };

int main(int argc, char **argv)
{
    int atraso_ms = argc > 1 ? atoi(argv[1]) : 120;
    const int tecla = argc > 2 && argv[2][0] == 's' ? KEY_S : KEY_V;
    alarm(3);                                          /* nunca fica preso: em 3 s sai de qualquer jeito */   /* tempo para o app de trás voltar a ter o foco */
    struct wl_display *tela = wl_display_connect(NULL);
    if (!tela) { fprintf(stderr, "athena-colar: sem Wayland\n"); return 1; }
    struct wl_registry *reg = wl_display_get_registry(tela);
    wl_registry_add_listener(reg, &ouvir, NULL);
    wl_display_roundtrip(tela);
    if (!fi) { fprintf(stderr, "athena-colar: o KWin não ofereceu o fake_input\n"); return 2; }
    org_kde_kwin_fake_input_authenticate(fi, "Athena", "Colar o que foi escolhido");
    wl_display_roundtrip(tela);
    usleep(atraso_ms * 1000);
    org_kde_kwin_fake_input_keyboard_key(fi, KEY_LEFTCTRL, 1);
    org_kde_kwin_fake_input_keyboard_key(fi, tecla, 1);
    wl_display_roundtrip(tela);
    usleep(20000);
    org_kde_kwin_fake_input_keyboard_key(fi, tecla, 0);
    org_kde_kwin_fake_input_keyboard_key(fi, KEY_LEFTCTRL, 0);
    wl_display_roundtrip(tela);
    wl_display_disconnect(tela);
    fprintf(stderr, "athena-colar: Ctrl+%c enviado\n", tecla == KEY_S ? 'S' : 'V');
    return 0;
}
