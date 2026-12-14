// athena-apagar: apaga de verdade. Cada arquivo é coberto com dados aleatórios (gravados no disco, não só na
// memória), ganha um nome aleatório, fica com tamanho zero e só então some. Pastas são esvaziadas assim e removidas.
//
//   athena-apagar [--progresso] CAMINHO...     apaga esses arquivos e pastas
//   athena-apagar [--progresso] --lixeira      esvazia a lixeira da pessoa (arquivos, informações e o cache dela)
//
// A verdade sobre SSDs (NIST SP 800-88): o SSD grava os dados novos em outro lugar e decide sozinho quando apaga
// o antigo, então cobrir um arquivo não garante que a célula antiga sumiu na hora. Por isso, no fim, a Athena
// também manda o SSD descartar os blocos livres (TRIM, pelo serviço do sistema), e a proteção completa de um SSD é
// o disco embaralhado (criptografia do disco inteiro) ou o Apagamento seguro do disco inteiro.
//
// Arquivo com mais de um nome (link físico): só o nome some — cobrir apagaria o conteúdo do outro nome também.
#define _GNU_SOURCE
#include <dirent.h>
#include <errno.h>
#include <fcntl.h>
#include <limits.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/random.h>
#include <sys/stat.h>
#include <sys/types.h>
#include <unistd.h>

#define BLOCO (1 << 20)

static int progresso = 0;
static unsigned long long totalBytes = 0, feitoBytes = 0;
static int falhas = 0;
static unsigned char *buf;

// gerador rápido (xoshiro256**) semeado pelo núcleo: o conteúdo não precisa ser segredo, só não pode ser o antigo
static uint64_t s[4];
static inline uint64_t rotl(uint64_t x, int k) { return (x << k) | (x >> (64 - k)); }
static uint64_t prox(void)
{
    const uint64_t r = rotl(s[1] * 5, 7) * 9, t = s[1] << 17;
    s[2] ^= s[0]; s[3] ^= s[1]; s[1] ^= s[2]; s[0] ^= s[3]; s[2] ^= t; s[3] = rotl(s[3], 45);
    return r;
}
static void encher(size_t n)
{
    for (size_t i = 0; i + 8 <= n; i += 8) { const uint64_t v = prox(); memcpy(buf + i, &v, 8); }
}

static void avisar(const char *o_que, const char *caminho)
{
    fprintf(stderr, "athena-apagar: %s: %s (%s)\n", o_que, caminho, strerror(errno));
    falhas++;
}

static void contar(const char *caminho)
{
    struct stat st;
    if (lstat(caminho, &st) != 0) return;
    if (S_ISREG(st.st_mode)) { if (st.st_nlink <= 1) totalBytes += (unsigned long long)st.st_size; return; }
    if (!S_ISDIR(st.st_mode)) return;
    DIR *d = opendir(caminho);
    if (!d) return;
    struct dirent *e;
    char filho[PATH_MAX];
    while ((e = readdir(d))) {
        if (!strcmp(e->d_name, ".") || !strcmp(e->d_name, "..")) continue;
        if (snprintf(filho, sizeof filho, "%s/%s", caminho, e->d_name) >= (int)sizeof filho) continue;
        contar(filho);
    }
    closedir(d);
}

static void mostrar(void)
{
    static int ultimo = -1;
    if (!progresso) return;
    const int pct = totalBytes ? (int)(feitoBytes * 100 / totalBytes) : 100;
    if (pct != ultimo) { printf("ATHENA_APAGAR %d\n", pct); fflush(stdout); ultimo = pct; }
}

// troca o nome por um aleatório do mesmo tamanho (o nome antigo também é informação)
static int renomear(const char *caminho, char *novo, size_t tam)
{
    const char *barra = strrchr(caminho, '/');
    const size_t pasta = barra ? (size_t)(barra - caminho + 1) : 0;
    const size_t base = strlen(caminho) - pasta;
    static const char letras[] = "abcdefghijklmnopqrstuvwxyz0123456789";
    for (int tentativa = 0; tentativa < 8; tentativa++) {
        if (pasta + (base ? base : 1) + 1 > tam) return -1;
        memcpy(novo, caminho, pasta);
        for (size_t i = 0; i < (base ? base : 1); i++) novo[pasta + i] = letras[prox() % 36];
        novo[pasta + (base ? base : 1)] = 0;
        if (renameat2(AT_FDCWD, caminho, AT_FDCWD, novo, RENAME_NOREPLACE) == 0) return 0;
        if (errno != EEXIST) break;
    }
    snprintf(novo, tam, "%s", caminho);
    return -1;
}

static void apagarArquivo(const char *caminho, const struct stat *st)
{
    if (st->st_nlink > 1) { if (unlink(caminho) != 0) avisar("não apagou", caminho); return; }
    int fd = open(caminho, O_WRONLY | O_NOFOLLOW | O_CLOEXEC);
    if (fd < 0) {
        // sem permissão de escrita (arquivo só de leitura da própria pessoa): libera e tenta de novo
        if (errno == EACCES && chmod(caminho, 0600) == 0) fd = open(caminho, O_WRONLY | O_NOFOLLOW | O_CLOEXEC);
        if (fd < 0) { avisar("não abriu", caminho); if (unlink(caminho) != 0) avisar("não apagou", caminho); return; }
    }
    off_t resta = st->st_size, pos = 0;
    while (resta > 0) {
        const size_t n = resta > BLOCO ? BLOCO : (size_t)resta;
        encher(n);
        const ssize_t w = pwrite(fd, buf, n, pos);
        if (w <= 0) { avisar("não cobriu", caminho); break; }
        pos += w; resta -= w; feitoBytes += (unsigned long long)w;
        mostrar();
    }
    if (fdatasync(fd) != 0) avisar("não gravou no disco", caminho);
    if (ftruncate(fd, 0) != 0) avisar("não zerou", caminho);
    fsync(fd);
    close(fd);
    char novo[PATH_MAX];
    renomear(caminho, novo, sizeof novo);
    if (unlink(novo) != 0) avisar("não apagou", novo);
}

static void apagar(const char *caminho)
{
    struct stat st;
    if (lstat(caminho, &st) != 0) { if (errno != ENOENT) avisar("não achou", caminho); return; }
    if (S_ISREG(st.st_mode)) { apagarArquivo(caminho, &st); return; }
    if (S_ISDIR(st.st_mode)) {
        DIR *d = opendir(caminho);
        if (!d && errno == EACCES && chmod(caminho, 0700) == 0) d = opendir(caminho);
        if (d) {
            struct dirent *e;
            char filho[PATH_MAX];
            while ((e = readdir(d))) {
                if (!strcmp(e->d_name, ".") || !strcmp(e->d_name, "..")) continue;
                if (snprintf(filho, sizeof filho, "%s/%s", caminho, e->d_name) >= (int)sizeof filho) { errno = ENAMETOOLONG; avisar("nome grande demais", e->d_name); continue; }
                apagar(filho);
            }
            closedir(d);
        } else avisar("não abriu a pasta", caminho);
        char novo[PATH_MAX];
        renomear(caminho, novo, sizeof novo);
        if (rmdir(novo) != 0) avisar("não removeu a pasta", novo);
        return;
    }
    // atalho (link), dispositivo, soquete: só o nome some
    if (unlink(caminho) != 0) avisar("não apagou", caminho);
}

// o conteúdo da pasta, mas não a pasta (a lixeira continua existindo)
static void esvaziar(const char *pasta)
{
    DIR *d = opendir(pasta);
    if (!d) return;
    struct dirent *e;
    char filho[PATH_MAX];
    while ((e = readdir(d))) {
        if (!strcmp(e->d_name, ".") || !strcmp(e->d_name, "..")) continue;
        if (snprintf(filho, sizeof filho, "%s/%s", pasta, e->d_name) >= (int)sizeof filho) continue;
        apagar(filho);
    }
    closedir(d);
}

int main(int argc, char **argv)
{
    int lixeira = 0, primeiro = 1;
    for (; primeiro < argc && argv[primeiro][0] == '-'; primeiro++) {
        if (!strcmp(argv[primeiro], "--progresso")) progresso = 1;
        else if (!strcmp(argv[primeiro], "--lixeira")) lixeira = 1;
        else if (!strcmp(argv[primeiro], "--")) { primeiro++; break; }
        else { fprintf(stderr, "uso: athena-apagar [--progresso] (--lixeira | CAMINHO...)\n"); return 2; }
    }
    if (getrandom(s, sizeof s, 0) != (ssize_t)sizeof s) { perror("getrandom"); return 1; }
    buf = aligned_alloc(4096, BLOCO);
    if (!buf) return 1;
    umask(077);

    char lix[PATH_MAX] = "";
    if (lixeira) {
        const char *dados = getenv("XDG_DATA_HOME"), *casa = getenv("HOME");
        if (dados && *dados) snprintf(lix, sizeof lix, "%s/Trash", dados);
        else if (casa && *casa) snprintf(lix, sizeof lix, "%s/.local/share/Trash", casa);
        else { fprintf(stderr, "athena-apagar: sem HOME\n"); return 2; }
        const char *partes[] = {"files", "info", "expunged"};
        char p[PATH_MAX];
        for (int i = 0; i < 3; i++) { snprintf(p, sizeof p, "%s/%s", lix, partes[i]); contar(p); }
        mostrar();
        for (int i = 0; i < 3; i++) { snprintf(p, sizeof p, "%s/%s", lix, partes[i]); esvaziar(p); }
        snprintf(p, sizeof p, "%s/directorysizes", lix);
        unlink(p);
    } else {
        if (primeiro >= argc) { fprintf(stderr, "uso: athena-apagar [--progresso] (--lixeira | CAMINHO...)\n"); return 2; }
        for (int i = primeiro; i < argc; i++) contar(argv[i]);
        mostrar();
        for (int i = primeiro; i < argc; i++) apagar(argv[i]);
    }
    feitoBytes = totalBytes;
    mostrar();
    sync();
    free(buf);
    return falhas ? 1 : 0;
}
