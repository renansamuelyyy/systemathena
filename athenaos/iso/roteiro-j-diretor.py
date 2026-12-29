# as cobranças do Diretor, uma a uma, no sistema de verdade: miniaturas da doca, cidade, lembretes, buscas, bloqueio, menus, nomes, tamanhos, Tab, impressão
preparar(); exec(open(os.path.dirname(os.path.realpath(ROT)) + "/f-comum.py").read()); amostras()
def cfgw(k): return sh("busctl --user call org.kde.plasmashell /PlasmaShell org.kde.PlasmaShell evaluateScript s 'const w=desktops()[0].widgets(\"org.athena.widgets\")[0]; w.currentConfigGroup=[\"General\"]; print(w.readConfig(\"%s\"))'" % k)[1]
foto("00-area")
# ─── miniaturas da doca: a imagem tem que ser a da janela (o miolo não pode ser o ícone nem listras)
sessao("athena-fotos"); espera(8); sessao("athena-calculadora"); espera(4); sessao("athena-arquivos ~/A"); espera(5); sessao("athena-notas"); espera(6); mover(960, 1035); espera(3); foto("01-miniaturas")
r = sh("journalctl -b --no-pager -o cat | grep -a 'sem miniatura' | tail -2")[1]; ok(not r.strip(), "a doca fotografa as janelas " + r[:200])
r = sh("journalctl -b --no-pager -o cat | grep -a 'athena-doca: miniaturas' | tail -1")[1]; m = [int(x) for x in re.findall(r"(\d+):\S*athena", r)]; diz(r[:200])
if m: mover(m[0] + 30, 1035); espera(2.5); foto("02-miniatura-grande")
mover(960, 500); fechar_tudo()
# ─── a cidade: clicar no cartão, digitar, escolher
clique(278, 130); espera(1); digitar("olinda"); espera(4); foto("03-cidade-busca"); clique(278, 108); espera(5); foto("04-cidade"); c = cfgw("cidade"); ok("Olinda" in c, "a cidade da previsão mudou pelo cartão: " + c[:80])
# ─── lembretes: cinco, rolar, marcar, desfazer, marcar de vez
for t in ("um", "dois", "tres", "quatro", "cinco"): clique(225, 428); espera(.5); digitar(t); tecla("ret"); espera(.5)
foto("05-lembretes"); ok(all(t in cfgw("itens") for t in ("um", "dois", "tres", "quatro", "cinco")), "cinco lembretes guardados")
clique(219, 460); espera(.6); foto("06-marcou"); clique(312, 436); espera(6.5); ok("cinco" in cfgw("itens"), "Desfazer devolve o lembrete"); clique(219, 460); espera(7); ok("cinco" not in cfgw("itens"), "marcado some depois"); foto("07-lembretes-fim")
# ─── busca: wifi, brilho, senha
menu_apps(); digitar("wifi"); espera(1.5); foto("10-super-wifi"); tecla("ret"); espera(3); foto("11-busca-wifi"); tecla("ctrl-a"); digitar("senha"); espera(1.5); foto("12-busca-senha"); tecla("ret"); espera(6); foto("13-mudar-a-senha")
ok(any("Privacidade" in w for w in janelas()), "a busca por senha abre em Privacidade"); fechar_tudo()
cfg("aparencia"); clique(540, 168); espera(.5); digitar("brilho"); espera(1); foto("14-conf-brilho"); tecla("ctrl-a"); digitar("data"); espera(.8); tecla("ret"); espera(2); foto("15-conf-data"); fechar_tudo()
# ─── data e hora à mão
diz(root("timedatectl set-ntp false; timedatectl | head -8")); cfg("sistema"); rolar(60); foto("16-hora-a-mao"); fechar_tudo(); root("timedatectl set-ntp true")
# ─── menus: barra, doca, Lixeira
sessao("athena-arquivos"); espera(5); clique(305, 15); espera(1); foto("20-menu-ir"); tecla("esc"); espera(.4); tecla("ctrl-2"); espera(1); foto("21-lista"); fechar_tudo()
sh("cd ~; echo x > Documentos/some.txt; kioclient move ~/Documentos/some.txt trash:/"); espera(3); x, y = doca(13); clique(x, y, "right"); espera(1); foto("22-menu-lixeira"); [tecla("down", .15) for _ in range(3)]; foto("22b-esvaziar"); tecla("ret"); espera(5); foto("23-pergunta"); tecla("tab"); espera(.3); tecla("esc"); espera(2)
# ─── o tipo e o nome das teclas em português
sh("mkdir -p ~/tipos; cd ~/tipos; echo oi > nota.txt; cp /usr/share/wallpapers/AthenaPraia/contents/images/$(ls /usr/share/wallpapers/AthenaPraia/contents/images | head -1) foto.jpg; printf 'From: a@b\\nSubject: oi\\n\\noi\\n' > carta.eml; printf '1\\n00:00:01,000 --> 00:00:02,000\\noi\\n' > legenda.srt; echo a,b > conta.csv"); sessao("athena-arquivos ~/tipos"); espera(5); tecla("ctrl-2"); espera(2); foto("24-tipos"); fechar_tudo()
# ─── avisos que levam aos arquivos
sh("busctl --user call org.freedesktop.Notifications /org/freedesktop/Notifications org.freedesktop.Notifications Notify 'susssasa{sv}i' Bluetooth 0 athena-bluetooth 'Foto recebida' 'foto.jpg está em tipos' 0 2 desktop-entry s athena-bluetooth x-kde-urls as 1 file:///home/athena/tipos/foto.jpg 6000"); espera(8)
diz(sh("tail -1 ~/.local/share/athena/avisos.jsonl")[1][:400]); ok("tipos/foto.jpg" in sh("tail -1 ~/.local/share/athena/avisos.jsonl")[1], "o aviso guarda o arquivo de que fala")
sessao("athena-mensagens"); espera(5); janela("ensagens", 430, 140, 1060, 700); foto("25-mensagens"); clique(1100, 260); espera(6); foto("26-levou-ao-arquivo"); ok(any("tipos" in w for w in janelas()), "clicar no aviso abre a pasta do arquivo"); fechar_tudo()
# ─── janelas: a de trás com os botões apagados
sessao("athena-relogio"); espera(4); sessao("athena-calculadora"); espera(4); janela("relogio", 300, 120, 1000, 640); janela("calculadora", 1000, 300, 400, 640); foto("27-ativa-e-inativa"); fechar_tudo()
# ─── imprimir
sh("mkdir -p ~/Imagens; cp ~/tipos/foto.jpg ~/Imagens/"); sessao("athena-fotos ~/tipos/foto.jpg"); espera(8); foto("28-foto"); tecla("ctrl-p"); espera(3); foto("29-imprimir-foto"); tecla("esc"); fechar_tudo(); sessao("athena-notas"); espera(6); tecla("ctrl-p"); espera(3); foto("30-imprimir-nota"); tecla("esc"); fechar_tudo()
# ─── Tab
for a in ("arquivos", "calculadora", "leitor", "unidades", "gravador", "camera-app", "configuracoes"): sessao("athena-" + a); espera(5); [tecla("tab", .15) for _ in range(4)]; espera(.4); foto("31-tab-" + a); fechar_tudo()
# ─── bloqueio com papel claro e com o Poste
tecla("meta_l-l"); espera(6); acorda(); espera(1.5); foto("40-bloqueio-poste"); tecla("ret"); espera(4)
sh("kwriteconfig6 --file kscreenlockerrc --group Greeter --group Wallpaper --group org.kde.image --group General --key Image file:///usr/share/wallpapers/AthenaPraia/"); tecla("meta_l-l"); espera(6); acorda(); espera(1.5); foto("41-bloqueio-praia"); tecla("ret"); espera(4)
# ─── Firefox da Loja: os três botões
diz(sh("busctl --user call org.freedesktop.portal.Desktop /org/freedesktop/portal/desktop org.freedesktop.portal.Settings ReadOne ss org.gnome.desktop.wm.preferences button-layout")[1])
ok("minimize,maximize,close" in sh("busctl --user call org.freedesktop.portal.Desktop /org/freedesktop/portal/desktop org.freedesktop.portal.Settings Read ss org.gnome.desktop.wm.preferences button-layout")[1], "o portal diz os três botões da janela")
sh("systemd-run --user --collect --wait --quiet -p StandardOutput=file:/tmp/f.txt -p StandardError=file:/tmp/f.txt flatpak install -y --noninteractive flathub org.mozilla.firefox", 900); diz(sh("tail -3 /tmp/f.txt")[1]); sessao("flatpak run org.mozilla.firefox about:blank"); espera(40); foto("42-firefox"); sh("flatpak kill org.mozilla.firefox"); espera(2)
root("apt-get update -q >/dev/null 2>&1; DEBIAN_FRONTEND=noninteractive apt-get install -y -q --no-install-recommends zenity 2>&1 | tail -1", 300); diz(sh("gsettings get org.gnome.desktop.wm.preferences button-layout")[1])
# ─── a Loja: licença e tamanho de um pacote do Debian
sessao("athena-loja appstream://xboard.desktop"); espera(9); foto("43-loja-xboard"); fechar_tudo()
# ─── o Navegador tem esse nome na visão geral
sessao("falkon about:blank"); espera(8); tecla("meta_l-w"); espera(2.5); foto("44-visao"); tecla("esc"); espera(1); fechar_tudo()
diz(erros())
