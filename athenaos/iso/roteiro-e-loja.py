# a Loja da Athena com a internet de verdade: procurar, instalar pelo botão, abrir, atualizar, tirar, links do Flathub, sem internet
preparar()
LJ = (280, 95, 1360, 832); F = 68  # a faixa amarela da sessão do pendrive empurra a página do app
IN = (1479, 199 + F); CA = (1582, 222 + F); TI = (1479, 238 + F)  # Instalar/Abrir, Cancelar e Tirar
def loja(arg="", s=5): sessao(f"athena-loja {arg}"); espera(s); janela("athena-loja", *LJ); espera(1)
def acordado(): return "true" in sh("busctl --user call org.freedesktop.PowerManagement /org/freedesktop/PowerManagement/Inhibit org.freedesktop.PowerManagement.Inhibit HasInhibit")[1]
def pss(n): return sh(f"for p in $(pgrep -x {n}); do awk '/^Pss:/{{s+=$2}}END{{printf \"%d MB \", s/1024}}' /proc/$p/smaps_rollup; done")[1]
def tem(a): return a in sh("flatpak list --app --columns=application")[1].split()
def esperar_app(a, nome, n, limite=600, sai=False):
    t = time.time(); k = 0
    while time.time() - t < limite:
        if tem(a) != sai: return ok(True, f"Loja: {nome} {'saiu' if sai else 'instalado'} em {int(time.time() - t)} s")
        espera(4); k += 1; acorda()
        if k in (2, 5, 10): foto(f"{n}-andando-{k}")
    foto(f"{n}-parou"); diz(sh("journalctl --user -b --no-pager | grep -iE 'loja|flatpak' | tail -20; df -m / | tail -1; free -m | tail -2")[1]); return ok(False, f"Loja: {nome}")
diz(sh("ls -la /usr/share/athena/loja; wc -l /usr/share/athena/loja/de-fabrica.txt; ls /usr/bin | grep -iE 'discover|athena-loja'; flatpak remotes -d; flatpak pin; ls /var/lib/swcatalog/icons/*; df -m / | tail -1; free -m | tail -2")[1])
ok(sh("which plasma-disco""ver")[0] != 0, "a loja do KDE saiu do sistema")
clique(*doca(9)); espera(7); diz(janelas()); foto("01-loja-pela-doca"); janela("athena-loja", *LJ); espera(3); foto("02-inicio"); diz("memória da Loja:", pss("athena-loja"))
ok(any("athena-loja" in j for j in janelas()), "a Loja abre")
m = sh("""python3 -c 'import sqlite3; d=sqlite3.connect("file:/usr/share/athena/loja/catalogo.db?mode=ro",uri=True); q=lambda s,*a: d.execute(s,a).fetchone()[0]; print("CAT", sum(q("select count(*) from app where id=? and (ingles&2)",x) for x in ("com.google.Chrome","org.mozilla.firefox","org.supertuxproject.SuperTux")), q("select count(*) from app where ingles&2"), q("select count(*) from app"))'""")[1].split("CAT")[-1].split()
diz("resumos marcados como 'Em inglês':", m); ok(len(m) == 3 and m[0] == "0" and int(m[1]) > 0, "a marca 'Em inglês' só aparece no que está em inglês")
espera(8); foto("03-inicio-com-numeros"); mover(1100, 700); [ev({"type": "btn", "data": {"button": "wheel-down", "down": d}}) for _ in range(12) for d in (True, False)]; espera(1); foto("04-inicio-embaixo")
for y, n in ((197, "05-jogos"), (229, "06-criar"), (261, "07-trabalho"), (293, "08-musica"), (325, "09-ferramentas"), (395, "10-instalados")): clique(380, y); espera(1.6); foto(n)
# procurar e instalar pelo teclado e pelo mouse
clique(380, 165); espera(.8); clique(760, 124); digitar("supertux"); espera(1.2); foto("11-busca"); tecla("ret"); espera(7); foto("12-pagina-do-supertux"); t0 = time.time()
clique(*IN); espera(5); ok(acordado(), "baixando: o computador não dorme sozinho"); esperar_app("org.supertuxproject.SuperTux", "SuperTux", "13-supertux"); espera(3); foto("14-supertux-pronto"); ok(not acordado(), "terminou: o computador volta a poder dormir"); diz(sh("flatpak list --columns=ref,size; df -m / | tail -1")[1])
clique(*IN); espera(12); foto("15-supertux-aberto"); ok(any("supertux" in j.lower() for j in janelas()), "o app instalado abre pelo botão Abrir"); diz(janelas()); sh("flatpak kill org.supertuxproject.SuperTux"); espera(1)
procurar_no_menu("supertux", "16-supertux-no-menu")
# foto grande e o resto da página
loja("org.stellarium.Stellarium", 8); foto("17-stellarium"); clique(700, 480 + F); espera(3); foto("18-foto-grande"); tecla("right"); espera(2); foto("19-foto-seguinte"); tecla("esc"); espera(.6)
# Firefox: baixa bastante; dá para cancelar no meio e fechar a janela sem parar
loja("org.mozilla.firefox", 7); foto("20-firefox"); clique(*IN); espera(1.6); foto("21-firefox-baixando"); clique(*CA); espera(6); foto("22-firefox-cancelado"); ok(not tem("org.mozilla.firefox"), "cancelar no meio: não instalou")
clique(*IN); espera(1.2); tecla("ctrl-w"); espera(2); foto("23-janela-fechada"); ok("athena-loja" in sh("pgrep -l -x athena-loja")[1], "fechar a janela não para o que está baixando"); esperar_app("org.mozilla.firefox", "Firefox com a janela fechada", "24-firefox"); espera(3); foto("25-aviso-firefox-pronto"); espera(6); ok(sh("pgrep -x athena-loja")[0] != 0, "terminou e saiu da memória")
# app do Debian (pacote do sistema)
loja("--procurar xboard", 6); foto("26-debian-busca"); tecla("ret"); espera(3); foto("27-debian-pagina"); clique(*IN); espera(12); foto("28-debian-senha-ou-andando"); pede = sh("pgrep -af athena-dialogo")[1]; diz("pedido de senha:", pede[:200]); t = time.time()
if "senha" in pede: tecla("ret", 3); foto("28b-debian-depois-da-senha")
while time.time() - t < 200 and sh("dpkg -s xboard 2>/dev/null | grep -c 'install ok installed'")[1].strip() != "1": espera(5); acorda()
ok(sh("dpkg -s xboard 2>/dev/null | grep -c 'install ok installed'")[1].strip() == "1", "app do Debian instalado pela Loja"); espera(3); foto("29-debian-pronto")
# atualizações
clique(380, 427); espera(5); foto("30-atualizacoes"); t = time.time(); [(espera(10), acorda()) for _ in range(6)]; foto("31-atualizacoes-um-minuto"); diz(sh("journalctl --user -b --no-pager | grep -iE 'athena-loja|loja:' | tail -15; systemctl status packagekit --no-pager | head -8")[1]); clique(380, 395); espera(2); foto("32-instalados-cheio")
# tirar: pela página, com as contas dele
loja("org.supertuxproject.SuperTux", 5); foto("33-supertux-instalado"); clique(*TI); espera(1.5); foto("34-tirar"); tecla("ret"); esperar_app("org.supertuxproject.SuperTux", "SuperTux", "35-tirando", 120, True); espera(2); foto("36-supertux-saiu"); diz(sh("flatpak list --columns=ref,size; ls ~/.var/app; df -m / | tail -1")[1])
clique(380, 395); espera(2); foto("37-instalados-depois")
# links: botão "Instalar" do site do Flathub e arquivo .flatpakref
sh("pkill -x athena-loja"); sessao("xdg-open appstream://org.kde.krita"); espera(7); foto("38-link-appstream"); ok(any("athena-loja" in j for j in janelas()), "o link appstream abre a Loja")
sessao("xdg-open flatpak+https://dl.flathub.org/repo/appstream/org.gimp.GIMP.flatpakref"); espera(4); foto("39-link-do-site"); sh("curl -sL -o ~/Downloads/vlc.flatpakref https://dl.flathub.org/repo/appstream/org.videolan.VLC.flatpakref"); sessao("xdg-open ~/Downloads/vlc.flatpakref"); espera(4); foto("40-arquivo-flatpakref")
loja("--mime application/x-blender", 4); foto("41-quem-abre")
# atualizar o sistema: volta dois pacotes para a versão antiga do Debian e pede a atualização pela Loja
sh("echo | sudo -S -p '' apt-get update -q >/dev/null 2>&1", 200)
import base64; sh("echo %s | base64 -d > /tmp/pa.sh" % base64.b64encode(open("/w/athenaos/iso/pacotes-antigos.sh", "rb").read()).decode())
velhos = sh("bash /tmp/pa.sh", 240)[1].strip().splitlines()[-1:]; velhos = velhos[0].split() if velhos else []
diz("pacotes para voltar:", velhos)
if velhos:
    diz(sh("echo | sudo -S -p '' env DEBIAN_FRONTEND=noninteractive apt-get install -y -q --allow-downgrades " + " ".join(v + "/trixie" for v in velhos) + " 2>&1 | tail -3", 200)[1])
    conta = lambda: sh("apt-get -s dist-upgrade 2>/dev/null | grep ^Inst")[1]; antes = conta(); diz("esperando:", antes); sh("pkill -x athena-loja"); loja("--atualizacoes", 6); clique(1540, 176); espera(3); foto("41b-procurando")
    for _ in range(9): espera(10); acorda()
    foto("41c-sistema-tem-novidade"); clique(1567, 273); espera(6); foto("41d-atualizando"); pede = sh("pgrep -af athena-dialogo")[1]; diz("pedido de senha:", pede[:200])
    if "senha" in pede: tecla("ret", 3)
    for _ in range(40):
        espera(6); acorda()
        if not any(v + " " in conta() for v in velhos): break
    espera(4); foto("41e-atualizado"); depois = conta(); diz("sobrou:", depois); ok(antes and not any(v + " " in depois for v in velhos), "a Loja atualiza o sistema")
# escuro
sh("busctl --user call org.athena.Tema /org/athena/Tema org.athena.Tema Mudar s escuro 2>/dev/null || plasma-apply-colorscheme AthenaEscuro"); espera(4); loja("org.kde.krita", 5); foto("42-escuro-pagina"); clique(380, 165); espera(2); foto("43-escuro-inicio"); clique(380, 197); espera(2); foto("44-escuro-jogos"); sh("busctl --user call org.athena.Tema /org/athena/Tema org.athena.Tema Mudar s claro 2>/dev/null || plasma-apply-colorscheme AthenaClaro"); espera(3)
# sem internet
sh("echo | sudo -S -p '' nmcli networking off"); espera(4); diz(sh("nmcli -t -f STATE g; ip -br a")[1]); loja("org.inkscape.Inkscape", 5); espera(2); foto("45-sem-internet"); clique(*IN); espera(5); foto("46-sem-internet-instalar"); clique(380, 427); espera(3); foto("47-sem-internet-atualizacoes"); r = sh("cat ~/.config/athena-lojarc; journalctl --user -b -o cat --no-pager | grep -c 'Invalid escape'")[1]; diz(r); loja("org.inkscape.Inkscape", 3); sh("echo | sudo -S -p '' nmcli networking on"); espera(14); foto("48-internet-voltou"); clique(380, 427); espera(6); foto("48b-atualizacoes-voltou")
sh('busctl --user call org.freedesktop.Notifications /org/freedesktop/Notifications org.freedesktop.Notifications Notify "susssasa{sv}i" "Calendário" 0 office-calendar "Prova" "Hoje às 6:00" 2 adiar "Adiar 10 min" 1 urgency y 2 0'); espera(2); foto("49-aviso-agora"); espera(85); acorda(); foto("50-aviso-um-minuto")
diz("memória da Loja no fim:", pss("athena-loja")); fechar_tudo(); espera(2); diz(erros())
