# área de trabalho, doca, barra do topo e central
preparar(); D = '"$(xdg-user-dir DESKTOP)"'
clique(1000, 300, b="right"); espera(1); foto("01-menu-area"); clique(1070, 326); espera(2.5); foto("02-pasta-nova"); digitar("projetos"); tecla("ret"); espera(1.5); foto("03"); ok(existe(f"{D}/projetos"), "área: pasta nova, com o nome escrito no próprio ícone")
clique(600, 300, b="right"); espera(1); clique(670, 356); espera(.8); foto("03b-novo-documento"); clique(980, 416); espera(3); foto("03c-planilha"); digitar("contas"); tecla("ret"); espera(1.5); foto("03d"); diz(sh(f"ls {D}")[1]); ok(existe(f"{D}/contas.xlsx"), "área: planilha nova pelo menu"); sh(f"rm -f {D}/contas.xlsx"); espera(1)
clique(1000, 990, b="right"); espera(1); foto("03e-menu-perto-da-doca"); [tecla("down", .15) for _ in range(3)]; foto("03f-menu-pelo-teclado"); tecla("esc"); espera(.5)
clique(1000, 300, b="right"); espera(.8); clique(1070, 305 + 6 + 30 * 5 + 21 + 10); espera(.8); foto("03g-organizar-por"); clique(1330, 305 + 6 + 30 * 5 + 21 + 10 + 60); espera(1.5); foto("03h-organizado"); ok(sh("grep -h ^sortMode= ~/.config/plasma-org.kde.plasma.desktop-appletsrc | tail -1")[1].strip() == "sortMode=1", "área: Organizar por tamanho vale")
sh(f"for i in 1 2 3 4; do echo $i > {D}/n$i.txt; done"); espera(2); foto("04-varios"); arrastar(1600, 60, 1900, 560, foto_no_fim="05-retangulo"); foto("06-escolhidos"); arrastar(1848, 188, 1200, 500, foto_no_fim="07-levando-varios"); espera(2); foto("08-soltos")
P = posicoes(); diz(P); x, y = P.get("n1.txt", (1848, 188))
clique(x, y, b="right"); espera(1.5); foto("10-menu-do-icone"); diz(sh("ps -eo rss,comm | grep -i kdeconnect; echo fim")[1]); tecla("esc"); clique(x, y); tecla("f2"); espera(1); foto("11-renomeando"); tecla("ctrl-a"); digitar("novo nome.txt"); tecla("ret"); espera(1); foto("12-renomeado"); diz(sh(f"ls {D}")[1])
P = posicoes(); clique(*P.get("n2.txt", (1848, 292))); tecla("delete"); espera(2); foto("13-apagado"); diz(sh(f"ls {D} ~/.local/share/Trash/files")[1]); tecla("ctrl-z"); espera(2); diz("desfeito:", sh(f"ls {D}")[1])
p = P.get("projetos"); n = posicoes().get("n3.txt")
if p and n: arrastar(*n, *p, foto_no_fim="14-para-a-pasta"); espera(2); ok(existe(f"{D}/projetos/n3.txt"), "área de trabalho: arrastar arquivo para dentro da pasta"); duplo(*p); espera(4); foto("15-pasta-aberta"); fechar_tudo()
clique(1000, 700, b="right"); espera(1); foto("16-menu"); tecla("esc"); espera(.5); clique(1000, 300, b="right"); espera(1); clique(1070, 305 + 6 + 30 * 7 + 42 + 10); espera(5); foto("16-item-do-menu"); diz(janelas()); fechar_tudo()
# widgets: clicar em cada um
for i, (a, b) in enumerate([(100, 120), (270, 120), (180, 300), (100, 470), (270, 470)]): clique(a, b); espera(3); foto(f"2{i}-widget"); diz(janelas()); fechar_tudo(); tecla("esc")
clique(180, 300, b="right"); espera(1); foto("26-widget-botao-direito"); tecla("esc")
# barra: cada ícone da direita e o relógio
for i, a in enumerate((1678, 1709, 1740, 1834)): clique(a, 15); espera(2); foto(f"3{i}-barra"); tecla("esc"); espera(.6); clique(1000, 640); espera(.5)
clique(76, 15); espera(1); foto("36-nome-do-app"); tecla("esc"); clique(24, 15, b="right"); espera(1); foto("37-logo-direito"); tecla("esc")
clique(1740, 15); espera(2); foto("38-central"); 
for i, (a, b) in enumerate([(1640, 90), (1800, 90), (1640, 160), (1800, 160)]): clique(a, b); espera(2); foto(f"39-central-{i}")
tecla("esc"); clique(1000, 640)
# doca: cada app abre; botão direito; botão do meio; rolagem; miniatura
for i in range(14): clique(*doca(i)); espera(7 if i in (1, 9, 10) else 5); foto(f"5{i:02d}-doca"); j = janelas(); diz(i, j); ok(j, f"doca: o ícone {i} abre"); fechar_tudo(); espera(1)
clique(*doca(0), b="right"); espera(1); foto("60-doca-direito-fechado"); tecla("esc"); clique(*doca(12), b="right"); espera(1); foto("61-downloads-direito"); tecla("esc"); clique(*doca(13), b="right"); espera(1); foto("62-lixeira-direito"); tecla("esc")
clique(*doca(0)); espera(4); clique(*doca(0, janelas=1), b="middle"); espera(4); foto("63-botao-do-meio"); diz(janelas()); clique(*doca(0, janelas=2)); espera(2); foto("64-app-com-duas-janelas"); tecla("esc"); clique(*doca(0, janelas=1), b="right"); espera(1); foto("65-doca-direito-aberto"); tecla("esc"); fechar_tudo()
arrastar(*doca(7), 900, 600, foto_no_fim="66-tirando-da-doca"); espera(2); foto("67"); arrastar(*doca(2), doca(6)[0], 1030); espera(1); foto("68-reordenado"); diz(sh("grep -h ^lancadores= ~/.config/plasma-org.kde.plasma.desktop-appletsrc | tail -1")[1])
# destaque (busca do sistema)
clique(1709, 15); espera(2); digitar("calc"); espera(2); foto("70-busca"); tecla("esc"); clique(1709, 15); espera(2); digitar("25+17"); espera(2); foto("71-busca-conta"); tecla("esc"); clique(1709, 15); espera(2); digitar("wi-fi"); espera(2.5); foto("72-busca-ajuste"); tecla("ret"); espera(6); foto("73"); ok(any("athena-configuracoes" in j for j in janelas()), "busca: Wi-Fi abre as Configurações da Athena"); fechar_tudo()
# desligar / reiniciar / sair: que janela aparece
clique(1740, 15); espera(2); foto("80-onde-desliga"); tecla("esc"); sh("busctl --user call org.kde.LogoutPrompt /LogoutPrompt org.kde.LogoutPrompt promptAll"); espera(3); foto("81-tela-de-desligar"); tecla("esc"); espera(1); foto("82")
