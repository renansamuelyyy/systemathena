# Configurações: cada página, claro e escuro, tela em 125/150%, senha e bloqueio, segunda tela
preparar()
PG = "wifi rede bluetooth som notificacoes aparencia papel doca telas multitarefa acessibilidade bemestar busca privacidade contas teclado mouse energia impressoras compartilhamento apps cores sistema".split()
sessao("athena-configuracoes"); espera(6); foto("00-config"); diz(janelas()); fechar_tudo()
for i, p in enumerate(PG): sessao(f"athena-configuracoes --pagina {p}"); espera(4.5); foto(f"{i+1:02d}-{p}"); sh("pkill -f athena-configuracoes; sleep .5")
# escuro
sh("plasma-apply-colorscheme --list-schemes; grep -rn escuro /usr/bin/athena-* -l | head -3; ls /usr/bin | grep athena | tr '\\n' ' '"); clique(1740, 15); espera(2); foto("30-central"); tecla("esc")
sessao("athena-configuracoes --pagina aparencia"); espera(5); janela("onfigura", 400, 120, 1100, 760); espera(1); foto("31-aparencia"); 
for e in ("1.25", "1.5", "1.75"):
    o = sh("kscreen-doctor -o | sed 's/\\x1b\\[[0-9;]*m//g' | awk '/^Output:/{print $3; exit}'")[1].strip(); sh(f"kscreen-doctor output.{o}.scale.{e}"); espera(7); fechar_tudo(); foto(f"40-escala-{e}"); sessao("athena-arquivos"); espera(5); foto(f"41-escala-{e}-arquivos"); fechar_tudo(); ev(eixo("x", 24 * float(e), W), eixo("y", 15 * float(e), H)); botao("left", True); botao("left", False); espera(3); foto(f"42-escala-{e}-menu"); tecla("esc"); espera(1)
sh("kscreen-doctor output.1.scale.1"); escala_100(); foto("49-de-volta")
sh("loginctl lock-session; loginctl lock-session $(loginctl list-sessions --no-legend | awk '/seat0/{print $1}')"); espera(4); foto("50-bloqueada"); mover(700, 700); espera(1); foto("51-bloqueio-mexendo"); tecla("ret"); espera(3); foto("52-destrancada")
diz(sh("systemctl --failed --no-legend; systemctl --user --failed --no-legend; systemctl is-active NetworkManager bluetooth cups power-profiles-daemon earlyoom usbguard; timedatectl | head -5; locale | head -3; systemd-analyze; systemd-analyze blame | head -8")[1])
espera(100); diz("parada 2 min:", sh("free -m; ps -eo rss,comm --sort=-rss | head -22")[1])
