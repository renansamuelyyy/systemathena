# por que o primeiro clique direito num ícone congela a área de trabalho, e por que Meta+L não bloqueia ao vivo
preparar(); D = '"$(xdg-user-dir DESKTOP)"'
diz(sh("ls /usr/lib/x86_64-linux-gnu/qt6/plugins/kf6/kfileitemaction /usr/share/kio/servicemenus /usr/lib/x86_64-linux-gnu/qt6/plugins/kf6/purpose 2>&1")[1]); diz(sh("which dbus-monitor busctl gdb strace; ps -eo comm | grep -iE 'kdeconnect|baloo|activity'")[1])
sh(f"echo 1 > {D}/n1.txt"); espera(3)
def medir(n):
    sh(f"systemd-run --user --collect --quiet -p StandardOutput=file:/tmp/m{n}.txt busctl --user monitor --json=short"); espera(2)
    clique(1848, 84, b="right"); t = time.time(); c, r = sh("busctl --user --timeout=60 call org.kde.plasmashell /PlasmaShell org.freedesktop.DBus.Peer Ping", 70); d = time.time() - t; espera(1); foto(n); diz(n, f"a área ficou presa {d:.1f} s", c, r[-100:]); tecla("esc"); sh("pkill -f 'busctl --user monitor'")
    py = '''import json,sys
ped={};
for l in open(sys.argv[1]):
    try: m=json.loads(l)
    except ValueError: continue
    t=m.get("timestamp-realtime",0)/1e6
    if m["type"]=="method_call": ped[(m.get("sender"),m.get("cookie"))]=(t,m.get("destination"),m.get("path"),m.get("interface"),m.get("member"))
    elif m["type"] in("method_return","error"):
        k=(m.get("destination"),m.get("reply_cookie")); p=ped.pop(k,None)
        if p and t-p[0]>.4: print("%.1fs"%(t-p[0]),*p[1:],m["type"])
for p in ped.values(): print("SEM RESPOSTA",*p[1:])
'''
    sh(f"printf '%s' {q(py)} > /tmp/p.py"); diz(sh(f"python3 /tmp/p.py /tmp/m{n}.txt | sort | uniq -c | sort -rn | head -20")[1])
medir("1-primeiro"); medir("2-segundo")
sh("printf '[Show]\\nkactivitymanagerd_fileitem_linking_plugin=false\\nsharefileitemaction=false\\nkdeconnectfileitemaction=false\\ntagsfileitemaction=false\\n' > ~/.config/kservicemenurc; systemctl --user restart plasma-plasmashell", 40); espera(20); medir("3-sem-atividades-e-compartilhar")
# bloqueio
sh("journalctl -b -o cat --no-pager | wc -l"); tecla("meta_l-l"); espera(3); foto("10-meta-l"); espera(5); foto("11-meta-l-8s"); diz(sh("busctl --user call org.freedesktop.ScreenSaver /ScreenSaver org.freedesktop.ScreenSaver GetActive; journalctl -b -o cat --no-pager | grep -iE 'lock|greet|bloque' | tail -25; ls /usr/libexec/kscreenlocker* /usr/lib/x86_64-linux-gnu/libexec/kscreenlocker* 2>/dev/null; id; cat ~/.config/kscreenlockerrc")[1])
sh("busctl --user call org.freedesktop.ScreenSaver /ScreenSaver org.freedesktop.ScreenSaver Lock"); espera(6); foto("12-lock-dbus"); mover(600, 600); espera(1); foto("13"); tecla("ret"); espera(3); foto("14")
# memória da área de trabalho parada e depois das páginas
diz(sh("free -m | sed -n 2p; for p in $(pgrep plasmashell); do grep -E 'Rss|Pss:|Private_Dirty|Shared_Clean|Anonymous' /proc/$p/smaps_rollup; done; ps -eo rss,comm --sort=-rss | head -8")[1])
