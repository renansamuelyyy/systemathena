// athena-espaco-vivo: no modo ao vivo sem guardar, tudo que a pessoa grava fica na memória do PC. O espaço livre que o sistema mostra
// seria um número fixo (85% da memória), mesmo com ela já ocupada pelos programas: uma cópia grande encheria a memória e travaria tudo.
// Aqui o espaço livre passa a ser o de verdade: o que ainda cabe sem tirar a memória do sistema. Quem baixa, copia ou descompacta recebe
// "não há espaço" em vez de o PC travar. Com SSD ou pendrive guardando, sai na hora (não há nada a fazer).
#define _GNU_SOURCE
#include <stdio.h>
#include <string.h>
#include <sys/mount.h>
#include <sys/statvfs.h>
#include <time.h>
#include <unistd.h>

#define MB 1048576LL
static const char *CAMADA = "/run/live/overlay";

static int temCamada(void)          // 1: tmpfs do modo ao vivo sem guardar
{
    char l[4096], onde[1024], tipo[64]; int achou = 0; FILE *f = fopen("/proc/self/mounts", "r"); if (!f) return 0;
    while (fgets(l, sizeof l, f)) if (sscanf(l, "%*s %1023s %63s", onde, tipo) == 2) {
        if (!strncmp(onde, "/run/live/persistence", 21)) { achou = 0; break; }
        if (!strcmp(onde, CAMADA) && !strcmp(tipo, "tmpfs")) achou = 1;
    }
    fclose(f); return achou;
}
static int memoria(long long *total, long long *livre)
{
    char l[256]; FILE *f = fopen("/proc/meminfo", "r"); if (!f) return 0; *total = *livre = 0;
    while (fgets(l, sizeof l, f) && !(*total && *livre)) { sscanf(l, "MemTotal: %lld", total); sscanf(l, "MemAvailable: %lld", livre); }
    fclose(f); *total *= 1024; *livre *= 1024; return *total > 0;
}

int main(void)
{
    if (!temCamada()) return 0;
    long long posto = -1;
    for (;;) {
        long long total, livre; struct statvfs s;
        if (!memoria(&total, &livre) || statvfs(CAMADA, &s)) return 1;
        const long long usado = (long long)(s.f_blocks - s.f_bfree) * s.f_frsize;
        // o que fica sempre para o sistema e os programas abertos: 1/7 da memória, entre 450 MB e 1 GB
        long long guarda = total / 7; if (guarda < 450 * MB) guarda = 450 * MB; if (guarda > 1024 * MB) guarda = 1024 * MB;
        long long cabe = livre - guarda; if (cabe < 0) cabe = 0;
        long long alvo = usado + cabe + 8 * MB; if (alvo > total * 85 / 100) alvo = total * 85 / 100; if (alvo < usado + 8 * MB) alvo = usado + 8 * MB;      // nunca menor que o que já está lá
        const long long dif = posto < 0 ? alvo : alvo > posto ? alvo - posto : posto - alvo;
        if (posto < 0 || dif > 24 * MB) {
            char o[64]; snprintf(o, sizeof o, "size=%lldk", alvo / 1024);
            if (!mount("tmpfs", CAMADA, "tmpfs", MS_REMOUNT | MS_NOATIME, o)) posto = alvo;
            else if (posto < 0) { perror("athena-espaco-vivo"); return 1; }
        }
        // perto do limite, olha mais vezes: uma cópia rápida enche centenas de MB por segundo
        const struct timespec p = {cabe < 700 * MB ? 0 : 1, cabe < 700 * MB ? 250000000 : 0}; nanosleep(&p, NULL);
    }
}
