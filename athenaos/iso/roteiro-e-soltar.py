# depois de arrastar vários ícones juntos, a área de trabalho para de responder? em que caso, e o Plasma puro também?
preparar(); D = '"$(xdg-user-dir DESKTOP)"'
def novo(): sh(f"rm -f {D}/*; for i in 1 2 3 4; do echo $i > {D}/n$i.txt; done"); espera(3)
def vivo(n):
    P = posicoes(); diz(n, P); x, y = P.get("n1.txt", (1848, 84)); clique(1000, 760); espera(.5); foto(n + "-a-clique-no-vazio"); clique(x, y); espera(.5); foto(n + "-b-clique"); tecla("f2"); espera(1); foto(n + "-c-f2"); tecla("esc")
    clique(x, y, b="right"); espera(3); foto(n + "-d-menu"); tecla("esc"); espera(.5); clique(1000, 760, b="right"); espera(1); foto(n + "-e-menu-do-fundo"); tecla("esc"); espera(.5)
novo(); vivo("0-nada"); arrastar(1848, 84, 1400, 400); espera(2); vivo("1-um-icone")
novo(); arrastar(1600, 60, 1900, 560); vivo("2-so-retangulo")
novo(); arrastar(1600, 60, 1900, 560); arrastar(1848, 188, 1200, 500, foto_no_fim="3-levando"); espera(2); vivo("3-varios"); diz(sh("journalctl --user -b --no-pager -o cat | grep -iE 'drag|drop|grab|TypeError' | tail -15")[1])
espera(20); vivo("3-varios-depois")
sh("systemctl --user restart plasma-plasmashell", 40); espera(15); vivo("4-reiniciado")
sh("echo | sudo -S -p '' mv /usr/local/share/plasma/plasmoids/org.kde.desktopcontainment /var/tmp/athena-area-fora; systemctl --user restart plasma-plasmashell", 40); espera(15); novo(); foto("5-plasma-puro"); arrastar(1600, 60, 1900, 560); foto("5-retangulo")
P = posicoes(); diz(P)
