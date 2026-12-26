// SOMENTE TESTE: mede quanto tempo a tela e a barra ficam sem responder. Pergunta algo simples ao kwin (que move o mouse e desenha)
// e ao plasmashell (barra e doca) umas 8 vezes por segundo, e anota cada demora. Fica preso na memória para não travar junto.
//   travadas <segundos> <arquivo>
#define _GNU_SOURCE
#include <pthread.h>
#include <stdatomic.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/mman.h>
#include <systemd/sd-bus.h>
#include <time.h>
#include <unistd.h>
static double agora(void) { struct timespec t; clock_gettime(CLOCK_MONOTONIC, &t); return t.tv_sec + t.tv_nsec / 1e9; }
static double t0; static int dur; static FILE *f; static pthread_mutex_t m = PTHREAD_MUTEX_INITIALIZER;
struct alvo { const char *nome, *serv, *cam, *iface, *met, *arg; double v[20000]; int n; };
static struct alvo A[2] = {{"tela", "org.kde.KWin", "/KWin", "org.kde.KWin", "activeOutputName", NULL},
                           {"barra", "org.kde.plasmashell", "/PlasmaShell", "org.kde.PlasmaShell", "evaluateScript", "1"}};
static void *medir(void *p)
{
    struct alvo *a = p; sd_bus *b = NULL; if (sd_bus_open_user(&b) < 0) return NULL;
    sd_bus_set_method_call_timeout(b, 120000000);
    while (agora() - t0 < dur) {
        const double i = agora(); sd_bus_error e = SD_BUS_ERROR_NULL; sd_bus_message *r = NULL;
        a->arg ? sd_bus_call_method(b, a->serv, a->cam, a->iface, a->met, &e, &r, "s", a->arg) : sd_bus_call_method(b, a->serv, a->cam, a->iface, a->met, &e, &r, "");
        const double d = agora() - i; sd_bus_message_unref(r); sd_bus_error_free(&e);
        if (a->n < 20000) a->v[a->n++] = d;
        if (d > .4) { pthread_mutex_lock(&m); fprintf(f, "%6.1f s  %s parada %.1f s\n", i - t0, a->nome, d); fflush(f); pthread_mutex_unlock(&m); }
        if (d < .12) usleep((.12 - d) * 1e6);
    }
    return NULL;
}
static void num(const char *arq, const char *ch, char *o) { FILE *g = fopen(arq, "r"); char l[256]; *o = 0; while (g && fgets(l, 256, g)) if (strstr(l, ch) == l) { strncpy(o, l + strlen(ch), 40); o[strcspn(o, "\n")] = 0; break; } if (g) fclose(g); }
static int cmp(const void *x, const void *y) { double a = *(double *)x, b = *(double *)y; return a < b ? -1 : a > b; }
int main(int c, char **v)
{
    if (c < 3) return 1;
    dur = atoi(v[1]); f = fopen(v[2], "w"); t0 = agora();
    pthread_attr_t at; pthread_attr_init(&at); pthread_attr_setstacksize(&at, 262144);
    pthread_t t[2]; for (int i = 0; i < 2; i++) if (pthread_create(&t[i], &at, medir, &A[i])) { fprintf(f, "FALHA: sem linha para medir\n"); fclose(f); return 1; }
    mlockall(MCL_CURRENT);      // cabe no limite da pessoa comum (8 MB)
    for (int s = 0; agora() - t0 < dur; s++) {
        char me[64], di[64], wb[64], sw[64], io[64], mm[64]; num("/proc/meminfo", "MemAvailable:", me); num("/proc/meminfo", "Dirty:", di); num("/proc/meminfo", "Writeback:", wb); num("/proc/meminfo", "SwapFree:", sw);
        num("/proc/pressure/io", "full avg10=", io); num("/proc/pressure/memory", "full avg10=", mm);
        if (s % 5 == 0) { pthread_mutex_lock(&m); fprintf(f, "%6.1f s  livre %d MB  sujo %d MB  gravando %d MB  troca livre %d MB  fila do disco %.4s%%  aperto de memoria %.4s%%\n", agora() - t0, atoi(me) / 1024, atoi(di) / 1024, atoi(wb) / 1024, atoi(sw) / 1024, io, mm); fflush(f); pthread_mutex_unlock(&m); }
        sleep(1);
    }
    for (int i = 0; i < 2; i++) { pthread_join(t[i], NULL); struct alvo *a = &A[i]; double p = 0, tr = 0; int k = 0; for (int j = 0; j < a->n; j++) { if (a->v[j] > .4) { tr += a->v[j]; k++; } if (a->v[j] > p) p = a->v[j]; }
        qsort(a->v, a->n, sizeof(double), cmp); fprintf(f, "RESUMO %s: %d perguntas, metade em ate %.0f ms, 95%% em ate %.0f ms, pior %.1f s, %d travadas, %.1f s parada no total\n", a->nome, a->n, a->v[a->n / 2] * 1e3, a->v[(int)(a->n * .95)] * 1e3, p, k, tr); }
    fclose(f); return 0;
}
