# Fotos: "ver no mapa" (no Brasil a latitude é negativa), mandar por e-mail sem app de e-mail, mandar ao celular sem celular
preparar(); espera(10)
ok("Área de trabalho" in sh("xdg-user-dir DESKTOP; ls ~")[1] and not existe("~/Desktop"), "a pasta da área de trabalho tem o nome em português"); diz(sh("systemctl --user status athena-pastas --no-pager | head -8")[1])
diz(sh("ls -la ~; cat ~/.config/user-dirs.dirs; locale | head -2; ls -la /usr/share/locale/pt_BR/LC_MESSAGES/xdg-user-dirs.mo; systemctl --user status xdg-user-dirs* --no-pager | head -12")[1])
sessao("athena-mapas geo:-8.047600,-34.877000"); espera(25); foto("01-mapa"); ok("athena-mapas" in "".join(janelas()), "o mapa abriu no lugar da foto"); fechar_tudo()
sh("mkdir -p ~/Imagens; cp $(find /usr/share/wallpapers -name '*.jpg' -size +200k | head -1) ~/Imagens/praia.jpg")
sessao("athena-arquivos --fazer email file:///home/athena/Imagens/praia.jpg"); espera(3); foto("02-sem-email"); diz("app de e-mail:", sh("xdg-mime query default x-scheme-handler/mailto; ls -la ~/Desktop 2>&1 | head -5")[1])
sessao("athena-fotos"); espera(10); janela("athena-fotos", 280, 90, 1360, 832); espera(1); foto("03-fotos"); clique(660, 260, "right"); espera(1.5); foto("04-menu")
diz(janelas()); diz(erros())
