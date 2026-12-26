// athena-partilha: segura o que está sendo compartilhado enquanto a chamada dura. Quem chama é o athena-portal, depois de a
// pessoa escolher. Pede ao KWin um fluxo do PipeWire para cada fonte (zkde_screencast_unstable_v1) e, no controle à distância,
// repassa o mouse e o teclado (org_kde_kwin_fake_input). C puro: 1 MB na memória durante a chamada inteira.
//
//   athena-partilha <ponteiro 1|2|4> [controle] fonte…      fonte: tela:<nome>  janela:<uuid>  pedaco:x,y,w,h,escala
//   saída:   fluxo <i> <nó>   pronto   fechou <i>   erro <motivo>
//   entrada: m dx dy | a x y | b botão 0|1 | s dx dy | d eixo passos | k tecla 0|1 | y símbolo 0|1 | t v i x y | f        (fim da entrada: acaba)
#include <errno.h>
#include <fcntl.h>
#include <poll.h>
#include <signal.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/mman.h>
#include <sys/prctl.h>
#include <unistd.h>
#include <wayland-client.h>
#include <xkbcommon/xkbcommon.h>
#include "fake-input-client-protocol.h"
#include "zkde-screencast-unstable-v1-client-protocol.h"

struct saida { struct wl_output *o; char nome[64]; };
static struct saida saidas[16]; static int nsaidas;
static struct zkde_screencast_unstable_v1 *cast; static struct org_kde_kwin_fake_input *entrada; static struct wl_seat *assento;
static struct xkb_context *xc; static struct xkb_keymap *mapa;
static int faltam, vivos;

static void diz(const char *f, long a, long b) { printf(f, a, b); fflush(stdout); }
// ── fluxos
static void fechado(void *d, struct zkde_screencast_stream_unstable_v1 *s) { (void)s; diz("fechou %ld\n", (long)d, 0); if (--vivos <= 0) exit(0); }
static void criado(void *d, struct zkde_screencast_stream_unstable_v1 *s, uint32_t no) { (void)s; diz("fluxo %ld %ld\n", (long)d, (long)no); if (--faltam == 0) { puts("pronto"); fflush(stdout); } }
static void falhou(void *d, struct zkde_screencast_stream_unstable_v1 *s, const char *m) { (void)d; (void)s; printf("erro %s\n", m); fflush(stdout); exit(1); }
static const struct zkde_screencast_stream_unstable_v1_listener ouvinte = {fechado, criado, falhou};
// ── telas pelo nome
static void o_geo(void *d, struct wl_output *o, int32_t x, int32_t y, int32_t w, int32_t h, int32_t s, const char *a, const char *b, int32_t t) { (void)d; (void)o; (void)x; (void)y; (void)w; (void)h; (void)s; (void)a; (void)b; (void)t; }
static void o_modo(void *d, struct wl_output *o, uint32_t f, int32_t w, int32_t h, int32_t r) { (void)d; (void)o; (void)f; (void)w; (void)h; (void)r; }
static void o_fim(void *d, struct wl_output *o) { (void)d; (void)o; }
static void o_escala(void *d, struct wl_output *o, int32_t e) { (void)d; (void)o; (void)e; }
static void o_nome(void *d, struct wl_output *o, const char *n) { (void)o; struct saida *s = d; snprintf(s->nome, sizeof s->nome, "%s", n); }
static void o_desc(void *d, struct wl_output *o, const char *n) { (void)d; (void)o; (void)n; }
static const struct wl_output_listener ouve_tela = {o_geo, o_modo, o_fim, o_escala, o_nome, o_desc};
// ── o desenho do teclado, para achar a tecla de cada letra
static void t_mapa(void *d, struct wl_keyboard *k, uint32_t f, int32_t fd, uint32_t tam)
{
    (void)d; (void)k; char *p = f == WL_KEYBOARD_KEYMAP_FORMAT_XKB_V1 ? mmap(NULL, tam, PROT_READ, MAP_PRIVATE, fd, 0) : MAP_FAILED; close(fd); if (p == MAP_FAILED) return;
    if (!xc) xc = xkb_context_new(XKB_CONTEXT_NO_FLAGS);
    struct xkb_keymap *n = xkb_keymap_new_from_buffer(xc, p, strnlen(p, tam), XKB_KEYMAP_FORMAT_TEXT_V1, XKB_KEYMAP_COMPILE_NO_FLAGS); munmap(p, tam); if (n) { if (mapa) xkb_keymap_unref(mapa); mapa = n; }
}
static void t_entra(void *d, struct wl_keyboard *k, uint32_t s, struct wl_surface *u, struct wl_array *a) { (void)d; (void)k; (void)s; (void)u; (void)a; }
static void t_sai(void *d, struct wl_keyboard *k, uint32_t s, struct wl_surface *u) { (void)d; (void)k; (void)s; (void)u; }
static void t_tecla(void *d, struct wl_keyboard *k, uint32_t s, uint32_t t, uint32_t c, uint32_t e) { (void)d; (void)k; (void)s; (void)t; (void)c; (void)e; }
static void t_mod(void *d, struct wl_keyboard *k, uint32_t s, uint32_t a, uint32_t b, uint32_t c, uint32_t g) { (void)d; (void)k; (void)s; (void)a; (void)b; (void)c; (void)g; }
static void t_rep(void *d, struct wl_keyboard *k, int32_t r, int32_t e) { (void)d; (void)k; (void)r; (void)e; }
static const struct wl_keyboard_listener ouve_teclado = {t_mapa, t_entra, t_sai, t_tecla, t_mod, t_rep};

static uint32_t menor(uint32_t a, uint32_t b) { return a < b ? a : b; }
static void global(void *d, struct wl_registry *r, uint32_t n, const char *i, uint32_t v)
{
    (void)d;
    if (!strcmp(i, zkde_screencast_unstable_v1_interface.name)) cast = wl_registry_bind(r, n, &zkde_screencast_unstable_v1_interface, menor(v, 5));
    else if (!strcmp(i, org_kde_kwin_fake_input_interface.name)) entrada = wl_registry_bind(r, n, &org_kde_kwin_fake_input_interface, menor(v, 4));
    else if (!strcmp(i, wl_seat_interface.name) && !assento) assento = wl_registry_bind(r, n, &wl_seat_interface, menor(v, 5));
    else if (!strcmp(i, wl_output_interface.name) && nsaidas < 16) { struct saida *s = &saidas[nsaidas++]; s->o = wl_registry_bind(r, n, &wl_output_interface, menor(v, 4)); wl_output_add_listener(s->o, &ouve_tela, s); }
}
static void saiu(void *d, struct wl_registry *r, uint32_t n) { (void)d; (void)r; (void)n; }
static const struct wl_registry_listener registro = {global, saiu};

static void tecla(uint32_t c, uint32_t e) { org_kde_kwin_fake_input_keyboard_key(entrada, c, e); }
// uma letra pelo símbolo dela: acha a tecla e o andar (1: Shift, 2: AltGr, 3: os dois) no teclado em uso
static xkb_keycode_t achar(xkb_keysym_t s, int *andar)
{
    if (!mapa) return 0;
    const xkb_keycode_t a = xkb_keymap_min_keycode(mapa), b = xkb_keymap_max_keycode(mapa); xkb_keycode_t qual = 0; *andar = 99;
    for (xkb_keycode_t k = a; k <= b; ++k) for (xkb_level_index_t l = 0; l < xkb_keymap_num_levels_for_key(mapa, k, 0) && (int)l < 4; ++l) { const xkb_keysym_t *ss; const int n = xkb_keymap_key_get_syms_by_level(mapa, k, 0, l, &ss); for (int i = 0; i < n; ++i) if (ss[i] == s && (int)l < *andar) { *andar = (int)l; qual = k; } }
    return qual;
}
static int apertar(xkb_keysym_t s, uint32_t e)
{
    int m; const xkb_keycode_t k = achar(s, &m); if (!k) return 0;
    const uint32_t c = k - 8; if (e) { if (m & 1) tecla(42, 1); if (m & 2) tecla(100, 1); tecla(c, 1); } else { tecla(c, 0); if (m & 2) tecla(100, 0); if (m & 1) tecla(42, 0); }
    return 1;
}
// á, ã, ê… não têm tecla própria: sai o acento e depois a letra, como a pessoa faria
static void simbolo(xkb_keysym_t s, uint32_t e)
{
    if (s >= 0x01000000 && s <= 0x010000ff) s -= 0x01000000;
    if (apertar(s, e) || s < 0xc0 || s > 0xff) return;
    static const char base[] = "AAAAAA?CEEEEIIII?NOOOOO??UUUUY??aaaaaa?ceeeeiiii?nooooo??uuuuy?y", acento[] = "`'^~\"??'`'^\"`'^\"?~`'^~\"??`'^\"'??`'^~\"??'`'^\"`'^\"?~`'^~\"??`'^\"'?\"";
    const char l = base[s - 0xc0], a = acento[s - 0xc0]; const xkb_keysym_t morta = a == '`' ? 0xfe50 : a == '\'' ? 0xfe51 : a == '^' ? 0xfe52 : a == '~' ? 0xfe53 : a == '"' ? 0xfe57 : 0; int m;
    if (l == '?' || !morta || !achar(morta, &m)) return;
    if (e) { apertar(morta, 1); apertar(morta, 0); } apertar((xkb_keysym_t)l, e);
}
#define F(x) wl_fixed_from_double(x)
static void linha(char *l)
{
    double x, y; unsigned a, b, c; if (!entrada) return;
    switch (l[0]) {
    case 'm': if (sscanf(l + 1, "%lf %lf", &x, &y) == 2) org_kde_kwin_fake_input_pointer_motion(entrada, F(x), F(y)); break;
    case 'a': if (sscanf(l + 1, "%lf %lf", &x, &y) == 2) org_kde_kwin_fake_input_pointer_motion_absolute(entrada, F(x), F(y)); break;
    case 'b': if (sscanf(l + 1, "%u %u", &a, &b) == 2) org_kde_kwin_fake_input_button(entrada, a, b); break;
    case 's': if (sscanf(l + 1, "%lf %lf", &x, &y) == 2) { if (x != 0) org_kde_kwin_fake_input_axis(entrada, 1, F(x)); if (y != 0) org_kde_kwin_fake_input_axis(entrada, 0, F(y)); } break;
    case 'd': if (sscanf(l + 1, "%u %lf", &a, &x) == 2) org_kde_kwin_fake_input_axis(entrada, a, F(x * 15)); break;
    case 'k': if (sscanf(l + 1, "%u %u", &a, &b) == 2) tecla(a, b); break;
    case 'y': if (sscanf(l + 1, "%u %u", &a, &b) == 2) simbolo(a, b); break;
    case 't': if (sscanf(l + 1, "%u %u %lf %lf", &c, &a, &x, &y) >= 2) { if (c == 0) org_kde_kwin_fake_input_touch_down(entrada, a, F(x), F(y)); else if (c == 1) org_kde_kwin_fake_input_touch_motion(entrada, a, F(x), F(y)); else org_kde_kwin_fake_input_touch_up(entrada, a); org_kde_kwin_fake_input_touch_frame(entrada); } break;
    }
}

int main(int n, char **v)
{
    prctl(PR_SET_PDEATHSIG, SIGTERM); signal(SIGPIPE, SIG_IGN);
    struct wl_display *t = wl_display_connect(NULL); if (!t) { puts("erro sem Wayland"); return 1; }
    struct wl_registry *r = wl_display_get_registry(t); wl_registry_add_listener(r, &registro, NULL); wl_display_roundtrip(t);
    const uint32_t ponteiro = n > 1 ? (uint32_t)atoi(v[1]) : 2; int i = 2, controle = 0; if (n > 2 && !strcmp(v[2], "controle")) { controle = 1; ++i; }
    if (controle) { if (!entrada) { puts("erro o KWin não liberou o controle"); return 1; } org_kde_kwin_fake_input_authenticate(entrada, "Athena", "Controle permitido pela pessoa"); if (assento) wl_keyboard_add_listener(wl_seat_get_keyboard(assento), &ouve_teclado, NULL); }
    if (i < n && !cast) { puts("erro o KWin não liberou a tela"); return 1; }
    wl_display_roundtrip(t);
    for (long k = 0; i < n; ++i, ++k) {
        struct zkde_screencast_stream_unstable_v1 *s = NULL; const char *f = v[i];
        if (!strncmp(f, "tela:", 5)) { for (int o = 0; o < nsaidas; ++o) if (!strcmp(saidas[o].nome, f + 5)) s = zkde_screencast_unstable_v1_stream_output(cast, saidas[o].o, ponteiro); }
        else if (!strncmp(f, "janela:", 7)) s = zkde_screencast_unstable_v1_stream_window(cast, f + 7, ponteiro);
        else if (!strncmp(f, "pedaco:", 7)) { int x, y; unsigned w, h; double e = 1; if (sscanf(f + 7, "%d,%d,%u,%u,%lf", &x, &y, &w, &h, &e) >= 4) s = zkde_screencast_unstable_v1_stream_region(cast, x, y, w, h, F(e), ponteiro); }
        if (!s) { printf("erro fonte desconhecida: %s\n", f); return 1; }
        ++faltam; ++vivos; zkde_screencast_stream_unstable_v1_add_listener(s, &ouvinte, (void *)k);
    }
    if (!faltam) { puts("pronto"); fflush(stdout); }
    // o que chega do KWin e o que chega do portal
    static char b[4096]; size_t cheio = 0; fcntl(0, F_SETFL, O_NONBLOCK);
    for (;;) {
        while (wl_display_prepare_read(t) != 0) wl_display_dispatch_pending(t);
        wl_display_flush(t);
        struct pollfd p[2] = {{wl_display_get_fd(t), POLLIN, 0}, {0, POLLIN, 0}};
        if (poll(p, 2, -1) < 0 && errno != EINTR) { wl_display_cancel_read(t); break; }
        if (p[0].revents & POLLIN) { if (wl_display_read_events(t) < 0) break; } else wl_display_cancel_read(t);
        if (p[0].revents & (POLLERR | POLLHUP)) break;
        wl_display_dispatch_pending(t);
        if (p[1].revents) {
            const ssize_t l = read(0, b + cheio, sizeof b - 1 - cheio); if (l == 0 || (l < 0 && errno != EAGAIN && errno != EINTR)) break;
            if (l > 0) { cheio += (size_t)l; b[cheio] = 0; char *ini = b, *q; while ((q = strchr(ini, '\n'))) { *q = 0; linha(ini); ini = q + 1; } cheio = strlen(ini); memmove(b, ini, cheio + 1); if (cheio >= sizeof b - 1) cheio = 0; }
        }
    }
    wl_display_flush(t); wl_display_disconnect(t); return 0;
}
