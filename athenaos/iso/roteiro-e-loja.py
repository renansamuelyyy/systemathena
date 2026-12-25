# a Loja da Athena com a internet de verdade: procurar, instalar pelo botão, abrir, atualizar, tirar, links do Flathub, sem internet
preparar()
LJ = (280, 95, 1360, 832)
def loja(arg="", s=5): sessao(f"athena-loja {arg}"); espera(s); janela("athena-loja", *LJ); espera(1)
def pss(n): return sh(f"for p in $(pgrep -x {n}); do awk '/^Pss:/{{s+=$2}}END{{printf \"%d MB \", s/1024}}' /proc/$p/smaps_rollup; done")[1]
def tem(a): return a in sh("flatpak list --app --columns=application")[1].split()
def esperar_app(a, nome, n, limite=600, sai=False):
    t = time.time(); k = 0
    while time.time() - t < limite:
        if tem(a) != sai: return ok(True, f"Loja: {nome} {'saiu' if sai else 'instalado'} em {int(time.time() - t)} s")
        espera(4); k += 1
        if k in (2, 5, 10): foto(f"{n}-andando-{k}")
    foto(f"{n}-parou"); diz(sh("journalctl --user -b --no-pager | grep -iE 'loja|flatpak' | tail -20; df -m / | tail -1; free -m | tail -2")[1]); return ok(False, f"Loja: {nome}")
diz(sh("ls -la /usr/share/athena/loja; wc -l /usr/share/athena/loja/de-fabrica.txt; ls /usr/bin | grep -iE 'discover|athena-loja'; flatpak remotes -d; flatpak pin; ls /var/lib/swcatalog/icons/*; df -m / | tail -1; free -m | tail -2")[1])
ok(sh("which plasma-disco""ver")[0] != 0, "a loja do KDE saiu do sistema")
clique(*doca(9)); espera(7); diz(janelas()); foto("01-loja-pela-doca"); janela("athena-loja", *LJ); espera(3); foto("02-inicio"); diz("memória da Loja:", pss("athena-loja"))
ok(any("athena-loja" in j for j in janelas()), "a Loja abre")
espera(8); foto("03-inicio-com-numeros"); mover(1100, 700); [ev({"type": "btn", "data": {"button": "wheel-down", "down": d}}) for _ in range(12) for d in (True, False)]; espera(1); foto("04-inicio-embaixo")
for y, n in ((197, "05-jogos"), (229, "06-criar"), (261, "07-trabalho"), (293, "08-musica"), (325, "09-ferramentas"), (395, "10-instalados")): clique(380, y); espera(1.6); foto(n)
# procurar e instalar pelo teclado e pelo mouse
clique(380, 165); espera(.8); clique(760, 124); digitar("pinta"); espera(1.2); foto("11-busca"); tecla("ret"); espera(7); foto("12-pagina-do-pinta"); t0 = time.time()
clique(1479, 199); esperar_app("com.github.PintaProject.Pinta", "Pinta", "13-pinta"); espera(3); foto("14-pinta-pronto"); diz(sh("flatpak list --columns=ref,size; df -m / | tail -1")[1])
clique(1479, 199); espera(12); foto("15-pinta-aberto"); ok(any("inta" in j for j in janelas()), "o app instalado abre pelo botão Abrir"); diz(janelas()); sh("flatpak kill com.github.PintaProject.Pinta"); espera(1)
procurar_no_menu("pinta", "16-pinta-no-menu")
# foto grande e o resto da página
loja("org.stellarium.Stellarium", 8); foto("17-stellarium"); clique(700, 480); espera(3); foto("18-foto-grande"); tecla("right"); espera(2); foto("19-foto-seguinte"); tecla("esc"); espera(.6)
# Firefox: baixa bastante; dá para cancelar no meio e fechar a janela sem parar
loja("org.mozilla.firefox", 7); foto("20-firefox"); clique(1479, 199); espera(6); foto("21-firefox-baixando"); clique(1582, 222); espera(6); foto("22-firefox-cancelado"); ok(not tem("org.mozilla.firefox"), "cancelar no meio: não instalou")
clique(1479, 199); espera(5); tecla("ctrl-w"); espera(2); foto("23-janela-fechada"); ok("athena-loja" in sh("pgrep -l -x athena-loja")[1], "fechar a janela não para o que está baixando"); esperar_app("org.mozilla.firefox", "Firefox com a janela fechada", "24-firefox"); espera(3); foto("25-aviso-firefox-pronto"); espera(6); ok(sh("pgrep -x athena-loja")[0] != 0, "terminou e saiu da memória")
# app do Debian (pacote do sistema)
loja("--procurar xboard", 6); foto("26-debian-busca"); tecla("ret"); espera(3); foto("27-debian-pagina"); clique(1479, 199); espera(12); foto("28-debian-senha-ou-andando"); t = time.time()
while time.time() - t < 200 and sh("dpkg -s xboard 2>/dev/null | grep -c 'install ok installed'")[1].strip() != "1": espera(5)
ok(sh("dpkg -s xboard 2>/dev/null | grep -c 'install ok installed'")[1].strip() == "1", "app do Debian instalado pela Loja"); espera(3); foto("29-debian-pronto")
# atualizações
clique(380, 427); espera(5); foto("30-atualizacoes"); t = time.time(); espera(60); foto("31-atualizacoes-um-minuto"); diz(sh("journalctl --user -b --no-pager | grep -iE 'athena-loja|loja:' | tail -15; systemctl status packagekit --no-pager | head -8")[1]); clique(380, 395); espera(2); foto("32-instalados-cheio")
# tirar: pela página, com as contas dele
loja("com.github.PintaProject.Pinta", 5); foto("33-pinta-instalado"); clique(1479, 238); espera(1.5); foto("34-tirar"); tecla("ret"); esperar_app("com.github.PintaProject.Pinta", "Pinta", "35-tirando", 120, True); espera(2); foto("36-pinta-saiu"); diz(sh("flatpak list --columns=ref,size; ls ~/.var/app; df -m / | tail -1")[1])
clique(380, 395); espera(2); foto("37-instalados-depois")
# links: botão "Instalar" do site do Flathub e arquivo .flatpakref
sh("pkill -x athena-loja"); sessao("xdg-open appstream://org.kde.krita"); espera(7); foto("38-link-appstream"); ok(any("athena-loja" in j for j in janelas()), "o link appstream abre a Loja")
sessao("xdg-open flatpak+https://dl.flathub.org/repo/appstream/org.gimp.GIMP.flatpakref"); espera(4); foto("39-link-do-site"); sh("curl -sL -o ~/Downloads/vlc.flatpakref https://dl.flathub.org/repo/appstream/org.videolan.VLC.flatpakref"); sessao("xdg-open ~/Downloads/vlc.flatpakref"); espera(4); foto("40-arquivo-flatpakref")
loja("--mime application/x-blender", 4); foto("41-quem-abre")
# escuro
sh("athena-tema-auto escuro 2>/dev/null || plasma-apply-colorscheme AthenaEscuro"); espera(4); loja("org.kde.krita", 5); foto("42-escuro-pagina"); clique(380, 165); espera(2); foto("43-escuro-inicio"); clique(380, 197); espera(2); foto("44-escuro-jogos"); sh("athena-tema-auto claro 2>/dev/null || plasma-apply-colorscheme AthenaClaro"); espera(3)
# sem internet
sh("sudo -n nmcli networking off || nmcli networking off"); espera(4); loja("org.inkscape.Inkscape", 5); foto("45-sem-internet"); clique(1479, 199); espera(8); foto("46-sem-internet-instalar"); clique(380, 427); espera(3); foto("47-sem-internet-atualizacoes"); sh("nmcli networking on"); espera(8)
diz("memória da Loja no fim:", pss("athena-loja")); fechar_tudo(); espera(2); diz(erros())
