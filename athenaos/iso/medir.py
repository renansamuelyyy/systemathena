# quanto cada app usa de memória aberto e parado, medido na Athena (a conta "Leve / Médio / Pesado" da Loja). QUAL vem do roteiro
preparar(); lista = [l.split()[1:] for l in open("/w/athenaos/iso/medir-apps.txt") if l.startswith(QUAL + " ")][0]
diz(sh("df -m / | tail -1; free -m | tail -2")[1])
CONTA = "s=0; for p in $(grep -l 'app-flatpak-%s-' /proc/[0-9]*/cgroup 2>/dev/null | cut -d/ -f3); do v=$(sudo -n awk '/^Pss:/{print $2}' /proc/$p/smaps_rollup 2>/dev/null || awk '/^Pss:/{print $2}' /proc/$p/smaps_rollup 2>/dev/null); s=$((s + ${v:-0})); done; echo $((s / 1024))"
for a in lista:
    c, r = sh(f"systemd-run --user --collect --wait --quiet -p StandardOutput=file:/tmp/i.txt -p StandardError=file:/tmp/i.txt flatpak install -y --noninteractive flathub {a}; tail -2 /tmp/i.txt; df -m / | tail -1", 600)
    if a not in sh("flatpak list --app --columns=application")[1].split(): diz("NAO-INSTALOU", a, r[-300:]); continue
    sessao(f"flatpak run {a}"); espera(35); foto(f"m-{a}"); m = [sh(CONTA % a, 60)[1].strip().splitlines()[-1:] for _ in (1, 2)]; js = [j for j in janelas()]
    diz("MEDIDA", a, m[-1][0] if m[-1] else 0, "janelas:", js[:3]); sh(f"flatpak kill {a}; sleep 1"); fechar_tudo(); sh(f"flatpak uninstall -y --noninteractive {a}; [ $(df -m --output=avail / | tail -1) -gt 2200 ] || flatpak uninstall -y --noninteractive --unused; true", 200)
