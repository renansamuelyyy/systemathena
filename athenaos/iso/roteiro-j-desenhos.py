# os desenhos 21 a 27, um a um, no sistema de verdade: desligar à mão, menus, página Widgets, aviso do pendrive, relógio da barra, Este computador, captura e cópia de segurança
preparar(); exec(open(os.path.dirname(os.path.realpath(ROT)) + "/f-comum.py").read()); amostras()
def cfgw(k): return sh("busctl --user call org.kde.plasmashell /PlasmaShell org.kde.PlasmaShell evaluateScript s 'const w=desktops()[0].widgets(\"org.athena.widgets\")[0]; w.currentConfigGroup=[\"General\"]; print(w.readConfig(\"%s\"))'" % k)[1]
def segurar(x, y, s): mover(x, y); espera(.2); botao("left", True); espera(s); botao("left", False); espera(.6)
# ─── segurar o clique num widget ou no fundo não pode abrir o modo de edição do KDE
segurar(278, 300, 2); foto("01-segurar-no-widget"); segurar(1000, 500, 2); foto("02-segurar-no-fundo")
segurar(278, 500, 2); clique(225, 428); espera(.6); digitar("comprar pao"); tecla("ret"); espera(1); c = cfgw("itens"); diz(c); ok("comprar pao" in c, "depois de segurar o clique, o cartão dos lembretes continua funcionando (sem o modo de edição do KDE)")
# ─── 21: desligar à mão
clique(25, 15, "right"); espera(1.2); foto("10-marca"); tecla("esc"); espera(.6); clique(1742, 15); espera(2); foto("11-central"); tecla("esc"); espera(.6)
menu_apps(); digitar("desligar"); espera(1.5); foto("12-menu-desligar"); tecla("esc"); espera(.4); tecla("esc"); espera(1)
sh("mkdir -p ~/.local/share/athena/notas; echo ideia que nao pode sumir > ~/.local/share/athena/notas/Ideia-do-teste.md"); sh("echo oi > ~/Documentos/meu-trabalho.txt; mkdir -p ~/Imagens/ferias; cp /usr/share/wallpapers/AthenaPraia/contents/images/$(ls /usr/share/wallpapers/AthenaPraia/contents/images | head -1) ~/Imagens/ferias/")
# ─── 23: sem nada guardado, a tela de desligar avisa e não desliga sozinha
clique(25, 15, "right"); espera(1); [tecla("down", .15) for _ in range(4)]; tecla("ret"); espera(4); foto("20-desligar-avisa"); espera(32); foto("21-nao-desligou-sozinha"); tecla("esc"); espera(2); ok(sh("echo vivo")[1].strip() == "vivo", "a tela de desligar com aviso não desliga sozinha")
sessao("athena-arquivos --copiar-tudo"); espera(12); foto("22-copiar-meus-arquivos"); clique(1458, 827); espera(25); foto("23-copiado"); r = sh("find /media /run/media -maxdepth 5 -path '*Arquivos da Athena*' -name 'meu-trabalho.txt' 2>/dev/null; ls -d /media/*/*/Arquivos* 2>/dev/null")[1]; diz(r); ok("meu-trabalho.txt" in r, "Copiar meus arquivos levou os arquivos para o pendrive"); r = sh("ls -R /media/*/*/Arquivos* | head -60; cat /media/*/*/Arquivos*/Lembretes.txt")[1]; diz(r[:900]); ok("Ideia-do-teste.md" in r and "comprar pao" in r, "as notas e os lembretes foram junto"); tecla("esc"); fechar_tudo()
# ─── 22: menus da barra e dos widgets, página Widgets
clique(900, 15, "right"); espera(1.2); foto("30-menu-da-barra"); tecla("esc"); espera(.6); clique(278, 130, "right"); espera(1.2); foto("31-menu-do-widget"); tecla("esc"); espera(.6)
cfg("widgets", "32-pagina-widgets", h=700); [(clique(1413, 263), espera(2.5)) for _ in range(3)]; foto("33-tres-a-mais"); c = cfgw("cartoes"); diz(c); ok(all(n in c for n in ("relogio", "computador", "avisos")), "Pôr acrescenta o relógio, o computador e os avisos"); espera(3); foto("33b-canto"); w, h, p = quadro(); m = sorted(sum(p[(y * w + x) * 3 + c] for c in range(3)) // 3 for y in range(110, 200, 3) for x in range(32, 176, 3)); diz("canto:", m[len(m) // 2]); ok(m[len(m) // 2] > 200, "o bloco de widgets continua no canto")        # (o calendário é branco)
arrastar(810, 300, 950, 300, meio=[(860, 300), (900, 302)]); espera(2); c = cfgw("cartoes"); diz(c); ok(c.find("tempo") < c.find("calendario"), "arrastar troca de lugar")
clique(1397, 309); espera(4); foto("34-direita"); clique(1319, 309); espera(4); foto("35-esquerda"); fechar_tudo()
clique(105, 650, "right"); espera(1.2); foto("36-menu-do-relogio"); tecla("esc"); espera(.6)
cfg("'doca#O que mostrar na barra'", "37-o-que-mostrar-na-barra", h=700); mover(1000, 640); [clique(1413, y) for y in (531, 589, 647)]; espera(1); foto("38-sem-data-nem-lupa"); r = sh("grep -A2 '^.Barra' ~/.config/athenarc")[1]; diz(r); ok("data,temperatura,busca" in r, "os interruptores da barra gravam a escolha"); [clique(1413, y) for y in (531, 589, 647)]; espera(1); foto("39-com-tudo"); fechar_tudo()
# ─── 24: o relógio da barra
sh("busctl --user call org.freedesktop.Notifications /org/freedesktop/Notifications org.freedesktop.Notifications Notify 'susssasa{sv}i' Bluetooth 0 athena-bluetooth 'Foto recebida' 'foto.jpg está em Downloads' 0 1 desktop-entry s athena-bluetooth 4000"); espera(7)
clique(1835, 15); espera(2); foto("40-relogio-da-barra"); tecla("esc"); espera(1)
# ─── 25: Este computador
sessao("athena-arquivos computador:/"); espera(6); foto("50-este-computador"); fechar_tudo()
# ─── 26: captura
sessao("athena-arquivos"); espera(5); tecla("meta_l-shift-s"); espera(3); foto("60-captura"); arrastar(500, 300, 1200, 760); espera(.8); clique(795, 990); arrastar(900, 600, 700, 450); espera(.6); foto("61-captura-seta"); tecla("ctrl-s"); espera(4); foto("62-guardou")
r = sh("ls -la ~/Imagens/Prints 2>/dev/null | tail -3; identify ~/Imagens/Prints/* 2>/dev/null | tail -1")[1]; diz(r); ok(".png" in r, "a captura foi guardada em Imagens"); n = int(sh("ls ~/Imagens/Prints | wc -l")[1] or 0)
tecla("meta_l-shift-s"); espera(3); foto("62b-segunda-vez"); diz("captura pela segunda vez:", sh("pgrep -a athena-captura; journalctl --user -b -q --no-pager -o cat --since=-20s | grep -a athena-captura | grep -v libEGL | tail -5")[1]); clique(620, 990); espera(1); mover(850, 480); espera(.3); mover(900, 500); espera(1); foto("63-captura-janela"); clique(900, 500); espera(2); foto("63b-janela-escolhida"); tecla("esc"); espera(1); tecla("print"); espera(4); foto("64-tela-inteira"); ok(int(sh("ls ~/Imagens/Prints | wc -l")[1] or 0) == n + 1, "Print fotografa a tela inteira"); fechar_tudo()
# ─── 27: cópia de segurança no pendrive
diz(sh("/usr/libexec/athena/athena-copia discos")[1][:600]); cfg("copia", "70-copia-comeco", h=700); clique(1407, 379); espera(2.5); foto("71-usar"); clique(1141, 385); espera(1); foto("72-sem-senha"); clique(1124, 552); espera(3); foto("73-copiando"); espera(30); foto("74-copiou")
e = sh("/usr/libexec/athena/athena-copia estado")[1]; diz(e[:700]); ok('"versoes":[{' in e, "a primeira cópia foi feita no pendrive"); ok("active" in sh("systemctl --user is-active athena-copia.timer")[1], "a cópia de hora em hora está ligada")
sh("echo mudou > ~/Documentos/meu-trabalho.txt"); clique(1382, 252); espera(20); foto("75-segunda"); e = sh("/usr/libexec/athena/athena-copia estado")[1]; ok(e.count('"id"') == 2, "a segunda cópia guarda só o que mudou")
mover(1300, 420); clique(1394, 397); espera(5); foto("76-ver-arquivos"); tecla("esc"); espera(1)
i = re.findall(r'"id":"(\w+)"', e); diz(i); [sh(f"/usr/libexec/athena/athena-copia voltar {x} ~/Documentos/meu-trabalho.txt") for x in i]; ok("oi" in sh("cat ~/Documentos/meu-trabalho*.txt")[1], "a versão de antes voltou")
r = sh("printf praia-2026 | /usr/libexec/athena/athena-copia trancar")[1]; diz(r[:300]); espera(2); r = sh("/usr/libexec/athena/athena-copia copiar | tail -1")[1]; diz(r[:300]); ok("erro" not in r, "com a cópia trancada, ela continua copiando sozinha (a senha está no cofre)"); espera(2); foto("77-trancada"); fechar_tudo()
# ─── no escuro
sh("plasma-apply-colorscheme AthenaEscuro"); espera(3); foto("80-escuro"); clique(1835, 15); espera(2); foto("81-escuro-relogio"); tecla("esc"); espera(.6); clique(25, 15, "right"); espera(1.2); foto("82-escuro-marca"); tecla("esc"); espera(.6); cfg("widgets", "83-escuro-widgets", h=700); fechar_tudo(); cfg("copia", "84-escuro-copia", h=700); fechar_tudo()
diz(erros())
