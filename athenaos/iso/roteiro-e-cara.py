# sem cara de KDE: títulos, menus de ajuda, atalhos, Loja; e o Calendário com o dia de verdade
preparar(); amostras(); foto("00-area")
D = int(sh("date +%d")[1]); diz("hoje:", D)
# o motion do Calendário com a data de hoje
clique(*doca(5)); [foto(f"01-motion-{k}") or espera(.12) for k in range(10)]; espera(6); foto("02-calendario"); fechar_tudo(); sh("pkill merkuro"); espera(2)
menu_apps(); foto("03-menu"); tecla("esc"); espera(1)
# virar a meia-noite: o ícone muda sozinho
sh("echo | sudo -S -p '' timedatectl set-ntp false; echo | sudo -S -p '' date -s '2026-12-24 23:59:52'"); espera(14); foto("04-virou")
ok("virou o dia" in sh("journalctl -b -o cat | grep -a 'o Calendário virou o dia' | tail -1")[1], "o ícone do Calendário vira sozinho à meia-noite")
sh("echo | sudo -S -p '' timedatectl set-ntp true")
# atalhos que abriam telas do KDE
for t, n in (("meta_l-q", "atividades"), ("meta_l-g", "grade"), ("meta_l-t", "blocos")): tecla(t); espera(2); foto("10-" + n); tecla("esc"); espera(.8)
# títulos e menus de Ajuda
for cmd, n in (("konsole", "terminal"), ("kwrite", "editor"), ("kwrite ~/A/leia.md", "editor-arquivo"), ("kcalc", "calculadora"), ("elisa", "musica"), ("okular ~/A/documento.pdf", "pdf"), ("plasma-systemmonitor", "monitor")):
    sessao(cmd); espera(7); foto("20-" + n); diz(n, janelas())
    if n in ("editor", "calculadora", "pdf"):   # o último menu da barra é o Ajuda
        x = {"editor": 612, "calculadora": 498, "pdf": 660}[n]; clique(x, 15); espera(1.5); foto("21-" + n + "-ajuda"); tecla("esc"); espera(.5)
    fechar_tudo(); espera(1)
ok("Editor de texto" in sh("gettext() { LANGUAGE=pt_BR TEXTDOMAINDIR=/usr/local/share/locale command gettext \"$@\"; }; ls /usr/local/share/locale/pt_BR/LC_MESSAGES | wc -l; grep -c 'Editor de texto' /usr/local/share/locale/pt_BR/LC_MESSAGES/kwrite.mo && echo Editor de texto")[1], "textos do editor com o nome da Athena")
r = sh("grep -rl 'Konsole\\|KWrite\\|KCalc\\|Okular' /usr/local/share/locale/pt_BR/LC_MESSAGES | head; /usr/libexec/athena/athena-textos 2>&1 | tail -1; ls /usr/lib/*/qt6/plugins/discover/")[1]; diz(r); ok("kns-backend" not in r, "Loja sem as extensões do Plasma")
sessao("athena-loja || plasma-discover"); espera(25); foto("30-loja"); fechar_tudo(); sh("pkill plasma-discover")
# a Central abre as Configurações da Athena
clique(1740, 15); espera(2); foto("40-central"); tecla("esc")
diz(sh("grep -h PRETTY /etc/os-release; cat /proc/cmdline")[1]); ok("transparent_hugepage=madvise" in sh("cat /proc/cmdline")[1], "páginas de 2 MB só para quem pede")
# sair da conta funciona sem o ksmserver: pede para fechar e volta para a área
ok("athena-sessao" in sh("systemctl --user show plasma-ksmserver -p ExecStart; pgrep -a athena-sessao")[1], "a sessão roda no gerente leve")
tecla("ctrl-alt-delete", 1); espera(3); foto("50-desligar"); tecla("esc"); espera(1.5); foto("51-cancelou")
sessao("xdg-open ~/A/leia.md"); espera(6); digitar("mudei "); espera(1); sh("busctl --user call org.kde.Shutdown /Shutdown org.kde.Shutdown logout >/dev/null 2>&1 &"); espera(5); foto("52-pergunta-se-salva"); diz(janelas()); tecla("esc"); espera(12); foto("53-continua-aqui"); diz(erros("-20min"))
