exec(open(os.path.dirname(os.path.realpath(ROT)) + "/m-comum.py").read())
preparar(); espera(120); foto("parado"); usada("parado"); quem(26, "plasmashell", "kwin_wayland", "kded6")
diz(root("cat /sys/kernel/mm/transparent_hugepage/enabled /proc/sys/vm/min_free_kbytes; awk '/ (min|low|high) /{a[$1]+=$2} END{for(k in a) print k, a[k]*4/1024 \" MB\"}' /proc/zoneinfo; cat /sys/kernel/debug/dri/0/gem_names /sys/kernel/debug/dri/*/virtio-gpu-host-mm /sys/kernel/debug/dri/*/framebuffer 2>/dev/null | head -40; pgrep -a Xwayland; ls /run/live/rootfs"))
diz(sh("systemctl --user --failed --no-legend; systemctl --failed --no-legend; journalctl -b -o cat | grep -a 'renderer\\|GL_RENDERER\\|OpenGL' | head")[1])
if os.environ.get("KDED"):
    M = "ktimezoned freespacenotifier statusnotifierwatcher audioshortcutsservice bluedevil desktopnotifier oom-notifier plasma-session-shortcuts keyboard devicenotifications networkmanagement mprisservice appmenu".split()
    def kded(t, fora):
        sh("printf '" + "".join(f"[Module-{m}]\\nautoload=false\\n" for m in fora) + "' > ~/.config/kded6rc; systemctl --user reset-failed plasma-kded6; systemctl --user restart plasma-kded6"); espera(7)
        diz("kded", t, root("for p in $(pgrep -x kded6); do awk '/^Pss_Anon/{printf \"%.1f MB\", $2/1024}' /proc/$p/smaps_rollup; done"))
    kded("todos", []); kded("nenhum", M)
    for m in M: kded("só " + m, [x for x in M if x != m])
    sh("rm ~/.config/kded6rc; systemctl --user restart plasma-kded6")
# e com uso: abre e fecha apps, volta ao que era?
for a in ("athena-arquivos", "athena-configuracoes", "konsole"): sessao(a); espera(6)
foto("com-tres-apps"); usada("com três apps"); fechar_tudo(); espera(15); usada("depois de fechar"); quem(6)
