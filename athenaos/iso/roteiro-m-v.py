exec(open(os.path.dirname(os.path.realpath(ROT)) + "/m-comum.py").read())
preparar(); espera(120); foto("parado"); usada("parado"); quem(26, "plasmashell", "kwin_wayland", "kded6")
diz(root("cat /sys/kernel/mm/transparent_hugepage/enabled /proc/sys/vm/min_free_kbytes; awk '/ (min|low|high) /{a[$1]+=$2} END{for(k in a) print k, a[k]*4/1024 \" MB\"}' /proc/zoneinfo; cat /sys/kernel/debug/dri/0/gem_names /sys/kernel/debug/dri/*/virtio-gpu-host-mm /sys/kernel/debug/dri/*/framebuffer 2>/dev/null | head -40; pgrep -a Xwayland; ls /run/live/rootfs"))
diz(sh("systemctl --user --failed --no-legend; systemctl --failed --no-legend; journalctl -b -o cat | grep -a 'renderer\\|GL_RENDERER\\|OpenGL' | head")[1])
diz(sh("cat /tmp/quem-x11.txt; kcminit --list; ls /etc/xdg/autostart ~/.config/autostart /etc/xdg/plasma-workspace/env ~/.config/plasma-workspace 2>&1")[1])
if os.environ.get("KDED"):
    M = "ktimezoned freespacenotifier statusnotifierwatcher audioshortcutsservice bluedevil desktopnotifier oom-notifier plasma-session-shortcuts keyboard devicenotifications networkmanagement mprisservice appmenu".split()
    def kded(t, fora):
        sh("printf '" + "".join(f"[Module-{m}]\\nautoload=false\\n" for m in fora) + "' > ~/.config/kded6rc; systemctl --user reset-failed plasma-kded6; systemctl --user restart plasma-kded6"); espera(7)
        diz("kded", t, root("for p in $(pgrep -x kded6); do awk '/^Pss_Anon/{printf \"%.1f MB\", $2/1024}' /proc/$p/smaps_rollup; done"))
    kded("todos", []); kded("nenhum", M)
    for m in M: kded("só " + m, [x for x in M if x != m])
    sh("rm ~/.config/kded6rc; systemctl --user restart plasma-kded6")
# e com uso: abre e fecha apps, volta ao que era?
for a in ("athena-arquivos", "athena-configuracoes", "athena-terminal"): sessao(a); espera(6)
foto("com-tres-apps"); usada("com três apps"); fechar_tudo(); espera(15); usada("depois de fechar"); quem(6)
if os.environ.get("X11"):   # os apps X11 continuam funcionando, com as letras no tamanho certo?
    diz(sh("pgrep -a Xwayland; echo DISPLAY=$DISPLAY; systemctl --user show-environment | grep -i 'display\\|^path\\|xauth'")[1])
    diz(root("apt-get update -q >/dev/null 2>&1; apt-get install -y -q --no-install-recommends x11-apps 2>&1 | tail -1", 200))
    sessao("xclock"); espera(5); espera(4); foto("x11"); diz(sh("systemctl --user is-active plasma-kded6; tr '\\0' '\\n' < /proc/$(pgrep -x kded6)/environ | grep ^DISPLAY")[1]); diz(sh("pgrep -a Xwayland; systemctl --user show-environment | grep -E 'DISPLAY|XAUTH' > /tmp/e; set -a; . /tmp/e; set +a; xrdb -query | head -9")[1]); usada("com um app X11"); quem(5)
    r = sh("t=$(date +%s); timeout 60 busctl --user --timeout=60 call org.kde.ksmserver /KSMServer org.kde.KSMServerInterface closeSession; echo $(($(date +%s)-t)) s; pgrep xclock", 80); diz("fechar a sessão com app X11 aberto:", r)
