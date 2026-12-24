import base64, gzip
AQ = os.path.dirname(os.path.realpath(ROT))
def pôr(orig, dest, x=False):
    b = base64.b64encode(gzip.compress(open(orig, "rb").read())).decode(); sh("rm -f /tmp/x.b64")
    for i in range(0, len(b), 3000): sh(f"printf %s {b[i:i+3000]} >> /tmp/x.b64")
    sh(f"base64 -d /tmp/x.b64 | gunzip > /tmp/y.bin; echo | sudo -S -p '' install -D -m {'755' if x else '644'} /tmp/y.bin {dest}")
pôr(AQ + "/medir-ram.py", "/tmp/medir-ram.py")
def root(c, l=60): return sh(f"echo | sudo -S -p '' sh -c {q(c)}", l)[1]
def usada(t):
    v = root("sync; echo 3 > /proc/sys/vm/drop_caches; sleep 1; awk '/MemTotal/{t=$2}/MemAvailable/{a=$2}/^AnonPages/{n=$2}/^Shmem:/{s=$2}/^SUnreclaim/{u=$2}/^MemFree/{f=$2}/^Cached/{c=$2} END{printf \"%d MB usada (anon %d shmem %d slab fixa %d; livre %d cache %d)\", (t-a)/1024, n/1024, s/1024, u/1024, f/1024, c/1024}' /proc/meminfo")
    diz(f"## {t}: {v}")
def quem(n=14, *nomes): diz(root(f"python3 /tmp/medir-ram.py {n} " + " ".join(nomes)))
def entrar(t, n=14, s=100):  # sai da sessão e entra de novo, com o que mudou; mede parado
    root("systemctl stop getty@tty1"); espera(4); sh("systemctl --user stop graphical-session.target plasma-workspace.target plasma-core.target; systemctl --user stop 'plasma*' 'xdg*' 'app-*' at-spi-dbus-bus.service obex.service mpris-proxy.service; pkill Xwayland; systemctl --user daemon-reload; systemctl --user reset-failed", 60); espera(3)
    root("systemctl start getty@tty1"); espera(s); foto("entrou-" + re.sub(r"\W+", "-", t)[:40]); usada(t); quem(n)
