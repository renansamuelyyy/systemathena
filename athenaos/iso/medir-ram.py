#!/usr/bin/env python3
# De quem é a memória (SOMENTE TESTE; roda como root): cada processo pela parte que é só dele + a parte dele no que é dividido
import collections, glob, os, re, sys
def le(p):
    try: return open(p, errors="replace").read()
    except OSError: return ""
m = {l.split(":")[0]: int(l.split()[1]) / 1024 for l in le("/proc/meminfo").splitlines() if len(l.split()) > 1}
print("usada %d | livre de verdade %d | AnonPages %d Shmem %d Slab %d (fixa %d) KernelStack %d PageTables %d Percpu %d Vmalloc %d Mapped %d Swap usada %d" % (
    m["MemTotal"] - m["MemAvailable"], m["MemAvailable"], m["AnonPages"], m["Shmem"], m["Slab"], m["SUnreclaim"], m["KernelStack"], m["PageTables"], m["Percpu"], m["VmallocUsed"], m["Mapped"], m["SwapTotal"] - m["SwapFree"]))
soma = m["MemFree"] + m["Buffers"] + m["Cached"] + m["AnonPages"] + m["Slab"] + m["KernelStack"] + m["PageTables"] + m["Percpu"]
print("total %d, sem dono %d" % (m["MemTotal"], m["MemTotal"] - soma))
tot = collections.Counter(); linhas = []
for d in glob.glob("/proc/[0-9]*"):
    r = le(d + "/smaps_rollup")
    if not r: continue
    v = {k: int(x) / 1024 for k, x in re.findall(r"^(\w+):\s+(\d+) kB", r, re.M)}
    c = le(d + "/cmdline").replace("\0", " ").strip()[:90] or le(d + "/comm").strip()
    linhas.append((v.get("Pss_Anon", 0) + v.get("Pss_Shmem", 0), v.get("Pss_Anon", 0), v.get("Pss_Shmem", 0), v.get("Pss_File", 0), v.get("SwapPss", 0), d[6:], c))
linhas.sort(reverse=True)
print("%7s %6s %6s %7s %5s" % ("própria", "anon", "shmem", "arquivo", "swap"))
for l in linhas[:int(sys.argv[1]) if len(sys.argv) > 1 else 45]: print("%7.1f %6.1f %6.1f %7.1f %5.1f %s %s" % l)
print("soma própria %.0f arquivos %.0f, %d processos" % (sum(l[0] for l in linhas), sum(l[3] for l in linhas), len(linhas)))
if len(sys.argv) > 2:
    for nome in sys.argv[2:]:
        for l in linhas:
            if l[6].split(" ")[0].split("/")[-1] != nome: continue
            g = collections.Counter(); n = "?"
            huge = 0
            for x in le("/proc/%s/smaps" % l[5]).splitlines():
                if x.startswith("AnonHugePages:"): huge += int(x.split()[1]) / 1024
                h = re.match(r"^[0-9a-f]+-[0-9a-f]+ (\S+) \S+ \S+ \d+\s*(.*)", x)
                if h:
                    n = h[2] or "[anônima]"; tam = 0
                    if h[1].startswith("rwxp") or "x" in h[1] and not h[2]: n = "[jit]"
                elif x.startswith("Anonymous:"): g[re.sub(r"[0-9a-f]{8,}|\d+$", "", n)] += int(x.split()[1]) / 1024
            print("--", nome, l[5], "páginas de 2 MB: %d MB" % huge); [print("   %6.1f %s" % (b, a[:110])) for a, b in g.most_common(14)]
