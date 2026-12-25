# A bateria como num notebook: aparece na barra, enche e esvazia com a carga, fica vermelha, mostra o raio na tomada; Central, cartão, bloqueio e Energia
def carga(pct, tomada=False, s=3):   # muda a carga pelo lado de fora (bytes livres do relógio da máquina virtual) e manda o sistema reler
    for r, v in ((0x50, pct), (0x51, 1 if tomada else 0)):
        qmp("human-monitor-command", **{"command-line": f"o /b 0x70 {r}"}); qmp("human-monitor-command", **{"command-line": f"o /b 0x71 {v}"})
    sh("sleep 1.2; echo | sudo -S -p '' udevadm trigger --action=change --subsystem-match=power_supply"); espera(s)
def lida(): return sh("cat /sys/class/power_supply/*/type /sys/class/power_supply/*/capacity /sys/class/power_supply/*/status /sys/class/power_supply/*/online 2>/dev/null | tr '\\n' ' '; upower -i $(upower -e | grep -i bat | head -1) | grep -E 'percentage|state' | tr -s ' ' | tr '\\n' ' '")[1]
def item(n):
    l = sh("journalctl --user -b --no-pager -o cat | grep -a 'athena-barra: itens' | tail -1")[1]; m = re.search(n + r"=(-?\d+)", l); return int(m[1]) if m else -1
carga(76); preparar(); ok("1 received" in sh("ping -c1 -W3 10.0.2.2")[1], "o ping funciona no Terminal"); diz(sh("ls /usr/share/alsa/ucm2 | wc -l; espeak-ng --version 2>/dev/null; sysctl net.ipv4.ping_group_range; ls /usr/share/qt6/translations 2>/dev/null | grep -c pt_BR")[1]); diz(lida()); ok(item("bateria") > 0, f"a bateria aparece na barra (x={item('bateria')})"); foto("01-na-barra")
for p, t in ((100, False), (76, False), (50, False), (21, False), (20, False), (12, False), (12, True), (60, True), (100, True)):
    carga(p, t); r = lida(); diz(p, "na tomada" if t else "na bateria", "→", r); ok(f"{p}%" in r, f"o sistema lê {p}%"); foto(f"02-{p}-{'tomada' if t else 'bateria'}")
carga(76); clique(item("central"), 15); espera(2.5); foto("03-central"); tecla("esc"); espera(.8)
clique(item("bateria"), 15); espera(7); foto("04-clique-abre-energia"); ok(any("onfigura" in j for j in janelas()), "clicar na bateria abre a página Energia"); fechar_tudo()
carga(9, s=6); foto("05-aviso-de-bateria-fraca"); espera(3); foto("05b-aviso"); carga(76, True, 5); foto("06-voltou-para-a-tomada")
carga(64); sh("loginctl lock-session || busctl --user call org.freedesktop.ScreenSaver /ScreenSaver org.freedesktop.ScreenSaver Lock"); espera(6); acorda(); espera(1.5); foto("07-bloqueio-64"); carga(15); espera(2); acorda(); foto("08-bloqueio-15"); carga(40, True); espera(2); acorda(); foto("09-bloqueio-tomada")
tecla("ret"); espera(1); tecla("ret"); espera(4); foto("10-destrancou"); ok(sh("busctl --user call org.freedesktop.ScreenSaver /ScreenSaver org.freedesktop.ScreenSaver GetActive")[1].endswith("false"), "destranca normalmente")
diz(sh("journalctl --user -b --no-pager -o cat | grep -aE 'org.athena.*(rror|Unable|undefined)' | sort | uniq -c | head")[1])
