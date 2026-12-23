# bloqueio ao vivo e memória parada
preparar()
# bloqueio
sh("journalctl -b -o cat --no-pager | wc -l"); tecla("meta_l-l"); espera(3); foto("10-meta-l"); espera(5); foto("11-meta-l-8s"); diz(sh("busctl --user call org.freedesktop.ScreenSaver /ScreenSaver org.freedesktop.ScreenSaver GetActive; journalctl -b -o cat --no-pager | grep -iE 'lock|greet|bloque' | tail -25; ls /usr/libexec/kscreenlocker* /usr/lib/x86_64-linux-gnu/libexec/kscreenlocker* 2>/dev/null; id; cat ~/.config/kscreenlockerrc")[1])
sh("busctl --user call org.freedesktop.ScreenSaver /ScreenSaver org.freedesktop.ScreenSaver Lock"); espera(6); foto("12-lock-dbus"); mover(600, 600); espera(1); foto("13"); tecla("ret"); espera(3); foto("14")
# memória da área de trabalho parada e depois das páginas
diz(sh("free -m | sed -n 2p; for p in $(pgrep plasmashell); do grep -E 'Rss|Pss:|Private_Dirty|Shared_Clean|Anonymous' /proc/$p/smaps_rollup; done; ps -eo rss,comm --sort=-rss | head -8")[1])
