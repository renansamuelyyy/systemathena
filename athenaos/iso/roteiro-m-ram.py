# de quem é a memória com o sistema parado, e quanto cada mudança devolve
import os
AQ = os.environ.get("AQUI", "/w/athenaos/iso")
import base64, gzip
def pôr(orig, dest):
    b = base64.b64encode(gzip.compress(open(orig, "rb").read())).decode()
    for i in range(0, len(b), 3000): sh(f"printf %s {b[i:i+3000]} >> /tmp/x.b64")
    sh(f"base64 -d /tmp/x.b64 | gunzip > {dest}; rm /tmp/x.b64")
pôr(AQ + "/medir-ram.py", "/tmp/medir-ram.py")
root = lambda c, l=60: sh(f"echo | sudo -S -p '' sh -c {q(c)}", l)[1]
def usada(t):
    v = root("sync; echo 3 > /proc/sys/vm/drop_caches; sleep 1; awk '/MemTotal/{t=$2}/MemAvailable/{a=$2}/^AnonPages/{n=$2}/^Shmem:/{s=$2}/^SUnreclaim/{u=$2} END{printf \"%d MB usada (anon %d shmem %d slab fixa %d)\", (t-a)/1024, n/1024, s/1024, u/1024}' /proc/meminfo")
    diz(f"## {t}: {v}")
preparar(); usada("logo depois de abrir"); foto("00-parado"); espera(150); usada("parado 3 min")
diz(root("python3 /tmp/medir-ram.py 60 plasmashell kwin_wayland"))
diz(root("df -m | grep -v ' /sys\\| /proc'; losetup -a; cat /proc/cmdline; lsmod | sort -k2 -rn | head -25; slabtop -o -s c | head -25; systemctl list-units --type=service --state=running --no-legend | awk '{print $1}' | tr '\\n' ' '"))
diz(sh("systemctl --user list-units --type=service --state=running --no-legend | awk '{print $1}' | tr '\\n' ' '; busctl --user call org.kde.kded6 /kded org.kde.kded6 loadedModules; free -m")[1])
diz(root("dmesg | grep -i 'memory:\\|reserv.*MB\\|cma\\|swiotlb\\|software IO' | head"))
# o que cada peça devolve
def menos(t, c, l=60): r = sh(c, l)[1]; espera(4); usada("sem " + t)
S = "echo | sudo -S -p '' "
menos("a medição e os avisos de teste", "pkill -f athena-medir; pkill -f athena-diag")
for s in ("usbguard-dbus usbguard", "fwupd packagekit", "polkitd", "udisks2", "bluetooth", "ModemManager", "power-profiles-daemon", "upower", "cups cups-browsed", "systemd-resolved", "NetworkManager", "wpa_supplicant", "earlyoom", "colord accounts-daemon"):
    menos(s, f"{S}systemctl stop {s} 2>&1")
for s in ("plasma-xdg-desktop-portal-kde xdg-desktop-portal xdg-document-portal xdg-permission-store", "plasma-polkit-agent", "plasma-powerdevil", "plasma-kactivitymanagerd", "plasma-gmenudbusmenuproxy plasma-xembedsniproxy", "plasma-kded6", "plasma-ksmserver", "plasma-baloorunner plasma-krunner", "plasma-ksystemstats", "pipewire pipewire-pulse wireplumber", "at-spi-dbus-bus"):
    menos(s, f"systemctl --user stop {s} 2>&1")
diz(root("python3 /tmp/medir-ram.py 22"))
# a parte do Plasma: do jeito que está, e com o alocador devolvendo o que sobra
def plasma(t, amb="", ap=None):
    sh(f"systemctl --user stop plasma-plasmashell; systemctl --user unset-environment MALLOC_ARENA_MAX MALLOC_TRIM_THRESHOLD_ MALLOC_MMAP_THRESHOLD_ QSG_RENDER_LOOP QV4_FORCE_INTERPRETER; {('systemctl --user set-environment ' + amb) if amb else 'true'}", 40)
    espera(3); usada("sem o Plasma"); sh("systemctl --user start plasma-plasmashell", 60); espera(45); usada("Plasma " + t); diz(root("python3 /tmp/medir-ram.py 3 plasmashell | tail -22"))
plasma("de novo, como é"); plasma("MALLOC_ARENA_MAX=2 e devolvendo", "MALLOC_ARENA_MAX=2 MALLOC_TRIM_THRESHOLD_=131072 MALLOC_MMAP_THRESHOLD_=131072")
plasma("com JS sem compilar", "MALLOC_ARENA_MAX=2 QV4_FORCE_INTERPRETER=1")
plasma("laço básico", "MALLOC_ARENA_MAX=2 QSG_RENDER_LOOP=basic")
foto("90-fim")
