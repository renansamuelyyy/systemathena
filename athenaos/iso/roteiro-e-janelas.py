# telas do sistema da Athena no lugar das do KDE
preparar()
def raiz(c, l=60): return sh(f"echo | sudo -S -p '' sh -c {q(c)}", l)[1]
def roda(n): return sh(f"pgrep -x {n} | head -1 || true")[1].strip().split("\n")[0]
def pss(n): return sh(f"for p in $(pgrep -f {n}); do awk '/^Pss:/{{s+=$2}}END{{printf \"%d KB \", s}}' /proc/$p/smaps_rollup 2>/dev/null; done")[1]
def dialogo(): return sh("pgrep -af 'athena-dialogo|kwin_killer_helper' | grep -v pgrep | head -3")[1]
# ─── o que ficou no lugar do KDE
ok(roda("athena-agente"), "agente de senha da Athena rodando"); diz("agente:", pss("athena-agente"), sh("systemctl --user show plasma-polkit-agent -p ExecStart -p ActiveState; journalctl -b --user -u plasma-polkit-agent -o cat | tail -3")[1])
ok(not sh("pgrep -f polkit-kde-auth")[1], "agente do KDE não roda"); ok(not sh("ls /usr/bin/krunner 2>/dev/null")[1], "KRunner fora")
ef = sh("busctl --user get-property org.kde.KWin /Effects org.kde.kwin.Effects loadedEffects")[1]; ok("athena_visao" in ef and '"overview"' not in ef, "visão geral da Athena carregada"); diz(ef[:900])
ok("PLASMA_INTEGRATION_USE_PORTAL=1" in sh("systemctl --user show-environment")[1], "apps pedem arquivos pelo portal")
# ─── busca
tecla("alt-spc"); espera(1.2); foto("01-busca"); digitar("25"); tecla("shift-5"); digitar(" de 480"); espera(1.2); foto("02-busca-conta"); tecla("esc"); espera(.6); tecla("alt-spc"); espera(.6); digitar("fotos"); espera(1); foto("03-busca-app"); tecla("esc"); tecla("esc"); espera(.6)
# ─── som: um aviso só, o da Athena
sh("busctl --user call org.kde.plasmashell /org/kde/osdService org.kde.osdService volumeChanged i 40"); espera(.5); foto("04-som"); ok(sh("grep -c visible:.false /usr/local/share/plasma/shells/org.kde.plasma.desktop/contents/osd/Osd.qml")[1].strip() == "1" and not sh("ls /usr/bin/ksplashqml 2>/dev/null")[1], "aviso de som só o da Athena e nada da tela de carregamento do KDE"); espera(2)
# ─── visão geral
sessao("athena-fotos"); espera(5); sessao("athena-configuracoes"); espera(5); sessao("athena-arquivos"); espera(4); sessao("athena-grafico"); espera(4)
janela("fotos", 60, 60, 1160, 760); janela("config", 760, 110, 1060, 700); janela("rquivos", 120, 330, 1000, 560); janela("grafico", 880, 300, 980, 610); foto("10-janelas"); diz(janelas())
def visao(): return "true" in sh("busctl --user call org.kde.KWin /Effects org.kde.kwin.Effects isEffectActive s athena_visao 2>/dev/null || busctl --user get-property org.kde.KWin /Effects org.kde.kwin.Effects activeEffects")[1] or "athena_visao" in sh("busctl --user get-property org.kde.KWin /Effects org.kde.kwin.Effects activeEffects")[1]
tecla("meta_l-w", .12); foto("11-abrindo"); espera(1.5); foto("12-visao"); ok(visao(), "Meta+W abre a visão geral")
diz(sh("journalctl -b -o cat | grep -aiE 'athena-visao|athena_visao|qml.*(visao|Miniatura|Area)' | tail -12")[1])
mover(600, 430); espera(.8); foto("13-passando"); tecla("right"); espera(.4); tecla("down"); espera(.6); foto("14-teclado")
arrastar(1300, 850, 1204, 100, foto_no_fim="15-levando"); espera(1); foto("16-nova-area"); r = sh("busctl --user get-property org.kde.KWin /VirtualDesktopManager org.kde.KWin.VirtualDesktopManager count")[1]; ok(r.strip() == "u 3", "soltar em Nova área cria uma só: " + r); diz(sh("journalctl -b -o cat | grep -a athena-visao | tail -8")[1])
clique(750, 100); espera(1.2); foto("17-outra-area"); tecla("1"); espera(1); duplo(602, 187); espera(.5); digitar("casa"); tecla("ret"); espera(.6); foto("17b-nome"); r = sh("busctl --user get-property org.kde.KWin /VirtualDesktopManager org.kde.KWin.VirtualDesktopManager desktops")[1]; ok('"casa"' in r and visao(), "dois cliques no nome mudam o nome da área: " + r); ok("casa" in sh("grep -h ^Name_ ~/.config/kwinrc")[1], "o nome da área fica guardado no kwinrc"); tecla("esc"); espera(1.2); foto("17c-esc-depois-do-nome"); ok(not visao(), "Esc fecha logo depois de mudar o nome"); tecla("meta_l-w"); espera(1.5); clique(1317, 100); espera(1.2); foto("17d-clicou-em-nova"); r = sh("busctl --user get-property org.kde.KWin /VirtualDesktopManager org.kde.KWin.VirtualDesktopManager count")[1]; ok(r.strip() == "u 3", "Nova área leva para a vazia do fim: " + r); tecla("1"); espera(1); foto("18-volta-1"); tecla("esc"); espera(1.2); foto("19-fechou"); ok(not visao(), "Esc fecha a visão geral")
tecla("meta_l-tab"); espera(1.5); foto("20-meta-tab"); clique(600, 430); espera(1.2); foto("21-clicou-na-janela"); diz(janelas()); ok(not visao(), "clicar numa janela fecha a visão e vai para ela")
tecla("meta_l-w"); espera(1); digitar("calc"); espera(1.8); foto("22-digitou"); tecla("esc"); tecla("esc"); espera(.5)
[mover(x, y) or espera(.05) for x, y in ((300, 300), (150, 150), (60, 60), (20, 20), (4, 4), (1, 1), (0, 0), (1, 0), (0, 0), (0, 1), (0, 0), (1, 1), (0, 0))]; espera(2); foto("23-canto"); diz("canto:", visao()); tecla("esc"); espera(1); fechar_tudo(); espera(2)
# áreas fixas (a outra escolha de Configurações › Multitarefa): cada clique em Nova área cria mais uma, e nenhuma some
def quantas(): return int(sh("busctl --user get-property org.kde.KWin /VirtualDesktopManager org.kde.KWin.VirtualDesktopManager count")[1].split()[-1])
def ajuste(x, y, nome): sessao("athena-configuracoes multitarefa"); espera(6); clique(x, y); espera(1.5); foto(nome); tecla("alt-f4"); espera(2)   # (Alt+F4: o número do script do KWin muda quando as Configurações ligam ou desligam um)
def canto():
    for x, y in ((300, 300), (150, 150), (60, 60), (20, 20), (4, 4), (1, 1), (0, 0), (1, 0), (0, 0), (0, 1), (0, 0), (1, 1), (0, 0)): mover(x, y); espera(.05)
    espera(1.5); v = visao()
    if v: tecla("esc"); espera(1)
    mover(900, 600); return v
ajuste(764, 760, "25-fixas"); n0 = quantas()
tecla("meta_l-w"); espera(1.5); clique(960 + 119 * n0, 100); espera(1.5); foto("26-fixas-nova"); n1 = quantas(); clique(960 + 119 * n1, 100); espera(1.5); n2 = quantas(); foto("26b-fixas-mais-uma"); ok((n1, n2) == (n0 + 1, n0 + 2), f"áreas fixas: Nova área cria uma por clique: {n0} {n1} {n2}"); tecla("1"); espera(1); tecla("esc"); espera(1.5); ok(quantas() == n2, "áreas fixas: as vazias ficam")
ajuste(764, 707, "27-dinamicas"); espera(2); ok(quantas() == 2, f"áreas dinâmicas de novo: as vazias somem: {quantas()}")
ajuste(1415, 273, "28-sem-canto"); ok(not canto(), "canto ativo desligado nas Configurações: o canto não abre a visão geral"); ajuste(1415, 273, "28b-com-canto"); ok(canto(), "canto ativo ligado de novo: o canto abre a visão geral")
sessao("athena-calendario"); espera(12); tecla("meta_l-w"); espera(1.5); foto("24-visao-com-o-calendario"); tecla("esc"); espera(1); ok(existe("~/.cache/athena/calendario.png"), "o ícone do Calendário com o dia de hoje está pronto para a visão geral"); fechar_tudo(); espera(2)
# ─── abrir e salvar num app do KDE, com etiqueta
sh("mkdir -p ~/Documentos; printf 'Ingredientes\\n' > ~/Documentos/receita.txt; for i in 1 2 3; do cp /usr/share/wallpapers/*/contents/images/*.jpg ~/Imagens/ 2>/dev/null; done; ls ~/Imagens | head")
sessao("athena-editor ~/Documentos/receita.txt"); espera(7); tecla("ctrl-o"); espera(4); foto("30-abrir"); diz(dialogo(), janelas()); ok("athena-dialogo abrir" in dialogo(), "Ctrl+O abre a janela da Athena"); tecla("esc"); espera(1)
digitar("bolo "); tecla("ctrl-shift-s"); espera(3); foto("31-salvar"); digitar("bolo"); tecla("tab"); tecla("tab"); tecla("tab"); tecla("spc"); espera(.5); foto("32-salvar-etiqueta"); tecla("ret"); espera(4); foto("33-salvou")
r = sh("cat ~/Documentos/bolo.txt; python3 -c \"import os;f=os.path.expanduser('~/Documentos/bolo.txt');print([(k,os.getxattr(f,k)) for k in os.listxattr(f)])\"")[1]; ok("bolo Ingredientes" in r and "xdg.tags" in r, "salvou com a etiqueta: " + r)
tecla("ctrl-shift-s"); espera(3); tecla("ret"); espera(1.2); foto("34-ja-existe-no-salvar"); tecla("esc"); espera(.5); tecla("esc"); espera(1)
# ─── desligar com documento sem salvar
digitar("mais "); espera(.8); sh("busctl --user call org.kde.LogoutPrompt /LogoutPrompt org.kde.LogoutPrompt promptAll"); espera(3); foto("40-desligar"); diz(janelas()); ok("desligar" in dialogo(), "a tela de desligar é a da Athena")
tecla("left"); espera(.6); foto("41-reiniciar"); tecla("esc"); espera(1.2); foto("42-voltou"); ok(not dialogo(), "Esc fecha a tela de desligar"); sh("busctl --user call org.kde.LogoutPrompt /LogoutPrompt org.kde.LogoutPrompt promptAll"); espera(2); tecla("esc", .35); sh("busctl --user call org.kde.LogoutPrompt /LogoutPrompt org.kde.LogoutPrompt promptReboot"); espera(3); foto("42b-de-novo-na-hora"); ok("desligar" in dialogo(), "dá para abrir de novo logo depois do Esc"); tecla("esc"); espera(1)
tecla("ctrl-alt-delete", 1); espera(3); foto("43-ctrl-alt-del"); tecla("esc"); espera(1.5); fechar_tudo(); espera(2); foto("44-pergunta-do-app"); tecla("esc"); espera(.6); sh("busctl --user call org.kde.LogoutPrompt /LogoutPrompt org.kde.LogoutPrompt promptAll"); espera(3); clique(1140, 658); espera(4); foto("45-salvou-agora"); ok("mais" in sh("cat ~/Documentos/bolo.txt")[1], "Salvar agora gravou o documento"); tecla("esc"); espera(1.5); sh("pkill -9 athena-editor"); espera(1)
# ─── senha
raiz("echo athena:segredo1 | chpasswd"); sessao("if pkexec true; then echo permitiu; else echo negou; fi > /tmp/cancelou"); espera(4); tecla("esc"); espera(1.5); r = sh("cat /tmp/cancelou")[1].strip(); ok(r == "negou", "Esc não permite: " + r)
sh("(echo segredo1 | sudo -S -p '' timeout 8 dbus-monitor --system \"interface='org.freedesktop.PolicyKit1.AuthenticationAgent'\" > /tmp/pedido.txt 2>&1 &)"); espera(1); sessao("pkexec sh -c 'id > /tmp/deu-certo'"); espera(4); foto("50-senha-comando"); diz(dialogo()); digitar("errada"); tecla("ret"); espera(4); foto("51-senha-errada"); digitar("segredo1"); espera(.4); foto("52-digitando"); tecla("ret"); espera(3); foto("53-permitiu")
ok("uid=0" in sh("cat /tmp/deu-certo")[1], "a senha certa libera"); ok("segredo1" not in sh("journalctl -b -o cat | grep -a segredo1 | grep -v chpasswd | head -3")[1], "a senha não aparece no registro")
diz(sh("grep -a string /tmp/pedido.txt | grep -v cookie | cut -c1-160 | head -40")[1])
sessao("timedatectl set-timezone America/Recife"); espera(4); foto("54-senha-hora"); tecla("esc"); espera(1)
sh("echo segredo1 | sudo -S -p '' systemctl restart polkit"); espera(3); sessao("pkexec true"); espera(4); foto("55-depois-do-polkit-reiniciar"); ok("senha" in dialogo(), "o agente volta quando o polkit reinicia"); tecla("esc"); espera(1)
sh("echo segredo1 | sudo -S -p '' sh -c 'passwd -d athena'")
# ─── app que parou de responder
sessao("athena-terminal"); espera(5); janela("athena-terminal", 400, 200, 900, 560); p = roda("athena-terminal"); sh(f"kill -STOP {p}"); tecla("alt-f4"); espera(9); foto("60-travou"); diz(dialogo(), janelas()); ok("--windowname" in dialogo() or "travou" in dialogo(), "aviso de app travado é o da Athena")
sh(f"kill -CONT {p}"); espera(4); foto("61-voltou-a-responder"); ok(not dialogo(), "o aviso some quando o app volta"); sh("pkill athena-terminal"); espera(1)
sessao("athena-terminal"); espera(5); janela("athena-terminal", 400, 200, 900, 560); p = roda("athena-terminal"); sh(f"kill -STOP {p}"); tecla("alt-f4"); espera(9); tecla("tab"); espera(.3); foto("62-travou-2"); tecla("spc"); espera(4); foto("63-fechou"); ok(not roda("athena-terminal"), "Fechar mesmo assim fecha o app")
# ─── abrir com, já existe e andamento
sh("mkdir -p ~/T/a ~/T/b; (printf '\\0\\1\\2'; head -c 400 /dev/urandom) > ~/T/a/coisa.zzz; cp ~/Documentos/receita.txt ~/T/a/x.txt; echo outro > ~/T/b/x.txt; head -c 330000000 /dev/urandom > ~/T/a/grande.bin")
sessao("athena-arquivos ~/T/a"); espera(5); janela("rquivos", 440, 200, 1040, 672); foto("70-pasta"); tecla("right"); tecla("ret"); espera(3); foto("71-abrir-com"); diz(dialogo()); ok("abrircom" in dialogo(), "arquivo sem app pergunta com a janela da Athena"); digitar("edi"); espera(1); foto("71b-procurando"); tecla("esc"); tecla("esc"); tecla("esc"); espera(.6)
sessao("athena-arquivos ~/T/a"); espera(3); tecla("ctrl-a"); tecla("ctrl-c"); espera(.5); sessao("athena-arquivos ~/T/b"); espera(3); tecla("ctrl-v"); espera(1.2); foto("72-copiando"); [espera(1) for _ in range(40) if not dialogo()]; espera(1); foto("73-ja-existe"); diz(dialogo()); tecla("ret"); espera(6); foto("74-copiou"); diz(sh("ls -la ~/T/b")[1])
ok(existe("~/T/b/x\\ 2.txt") or "x 2.txt" in sh("ls ~/T/b")[1], "Guardar os dois criou x 2.txt")
tecla("ctrl-a"); tecla("shift-delete"); espera(2.5); foto("75-apagar"); tecla("esc"); espera(.6); fechar_tudo()
# ─── memória: o portal sai sozinho e o agente é pequeno
espera(35); ok(not roda("athena-portal"), "o portal sai quando ninguém usa"); diz("agente:", pss("athena-agente")); diz(raiz("ps -eo rss,args --sort=-rss | head -14"))
diz(erros("-30min"))
# ─── desliga de verdade pela tela nova
sh("busctl --user call org.kde.LogoutPrompt /LogoutPrompt org.kde.LogoutPrompt promptShutDown"); espera(3); foto("90-desligar"); tecla("ret"); espera(6); foto("91-desligando"); espera(20)
m, _r = ate(rb"Stopped target|Power down|Reached target|remove the live", 90); espera(4)
try: foto("92-desligou")
except OSError: m = True; diz("o computador já tinha desligado de vez")
desligar.__globals__["desligado"] = True
ok(m, "Enter desligou o computador")
try: tecla("ret")
except OSError: pass
