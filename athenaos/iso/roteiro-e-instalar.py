# de cada jeito de instalar: aparece no menu de apps? abre? sai quando desinstala?
preparar()
def pasta(p): sh("pkill -f athena-arquivos; sleep 1"); sessao(f"athena-arquivos {p}"); espera(5); janela("rquivos", 440, 110, 1040, 672); espera(1)
C1 = (763, 229)
def apps(): return set(sh("ls /usr/share/applications ~/.local/share/applications /var/lib/flatpak/exports/share/applications 2>/dev/null | grep desktop | sort -u")[1].split())
A0 = apps()
def novos(n):
    global A0
    a = apps(); d = sorted(a - A0); s = sorted(A0 - a); diz(n, "entraram:", d, "saíram:", s); A0 = a; return d
# 1. Tor Browser de verdade
sh("mkdir -p ~/tor ~/imagem ~/fogo ~/deb")
v = sh("python3 -c \"import urllib.request as u,re;print(sorted(set(re.findall(r'href=.(1[0-9.]+)/',u.urlopen('https://dist.torproject.org/torbrowser/',timeout=40).read().decode())),key=lambda x:[int(i) for i in x.split('.')])[-1])\"", 60)[1].strip(); diz("Tor", v)
baixar(f"https://dist.torproject.org/torbrowser/{v}/tor-browser-linux-x86_64-{v}.tar.xz", "~/tor/tor-browser-linux-x86_64.tar.xz")
pasta("~/tor"); foto("10-tor-baixado"); duplo(*C1); espera(14); foto("11-tor-dois-cliques"); tecla("ret"); espera(30); foto("12-tor-depois-do-enter"); espera(15); foto("13"); diz(sh("ls ~/tor ~/Programas; cat ~/.local/share/applications/*tor*.desktop | head -20")[1]); novos("Tor")
sh("pkill -f athena-arquivos"); procurar_no_menu("tor", "14-tor-no-menu")
sessao("gtk-launch athena-programa-tor-browser || kioclient exec ~/.local/share/applications/athena-programa-tor-browser.desktop"); espera(25); foto("15-tor-aberto"); diz(janelas()); clique(960, 640); foto("16"); sh("pkill -f tor-browser; pkill firefox; sleep 2")
# extraído à mão: abrir de dentro da pasta
sh("rm -rf ~/tor/x \"$HOME/Programas/Tor browser\"; mkdir ~/tor/x; cd ~/tor/x; tar xf ../*.tar.xz; cd ~", 90); pasta("~/tor/x/tor-browser"); foto("17-pasta-extraida"); clique(889, 229, b="right"); espera(1); foto("18-botao-direito"); tecla("esc"); duplo(889, 229); espera(20); foto("19-aberto-da-pasta"); diz(janelas()); sh("pkill -f tor-browser; sleep 2"); fechar_tudo()
# 2. AppImage de verdade
u = sh("python3 -c \"import urllib.request as u,json;r=json.load(u.urlopen('https://api.github.com/repos/keepassxreboot/keepassxc/releases/latest'));print([a['browser_download_url'] for a in r['assets'] if a['name'].endswith('x86_64.AppImage')][0])\"", 60)[1].strip().splitlines()[-1:]
if u and u[0].startswith("http") and baixar(u[0], "~/imagem/KeePassXC.AppImage"):
    pasta("~/imagem"); duplo(*C1); espera(14); foto("20-appimage-dois-cliques"); tecla("ret"); espera(20); foto("21-appimage-depois"); novos("AppImage"); fechar_tudo(); procurar_no_menu("kee", "22-appimage-no-menu")
    i = sh("ls ~/.local/share/applications | grep -i keepass")[1].strip()
    if i: sessao(f"gtk-launch {i} || kioclient exec ~/.local/share/applications/{i}"); espera(12); foto("23-appimage-aberto"); diz(janelas()); fechar_tudo()
# 3. Firefox do site da Mozilla (tar.xz sem atalho dentro)
if baixar("https://download.mozilla.org/?product=firefox-latest-ssl&os=linux64&lang=pt-BR", "~/fogo/firefox.tar.xz"):
    pasta("~/fogo"); duplo(*C1); espera(14); foto("30-firefox-tar"); tecla("ret"); espera(35); foto("31-firefox-tar-depois"); novos("Firefox .tar.xz"); fechar_tudo(); procurar_no_menu("fire", "32-firefox-no-menu")
    i = sh("ls ~/.local/share/applications | grep -i firefox")[1].strip()
    if i: sessao(f"kioclient exec ~/.local/share/applications/{i}"); espera(20); foto("33-firefox-aberto"); diz(janelas()); fechar_tudo(); sh("pkill firefox")
# 4. .deb pelo Arquivos
if baixar("https://discord.com/api/download?platform=linux&format=deb", "~/deb/discord.deb"):
    pasta("~/deb"); duplo(*C1); espera(14); foto("40-deb-dois-cliques"); tecla("ret"); espera(60); foto("41-deb-depois"); novos("Discord .deb"); fechar_tudo(); procurar_no_menu("disc", "42-discord-no-menu")
# 5. pacote do Debian, como a Loja faz (PackageKit), e Flathub
diz(sh("systemd-run --user --collect --wait --quiet -p StandardOutput=file:/tmp/pk.txt -p StandardError=file:/tmp/pk.txt sh -c 'echo | sudo -S apt-get install -y -q gnome-chess'; tail -4 /tmp/pk.txt", 300)[1]); novos("Debian pela Loja"); procurar_no_menu("xadrez", "50-debian-no-menu")
diz(sh("systemd-run --user --collect --wait --quiet -p StandardOutput=file:/tmp/fl.txt -p StandardError=file:/tmp/fl.txt flatpak install -y --noninteractive flathub org.mozilla.firefox; tail -3 /tmp/fl.txt", 500)[1]); novos("Flathub"); espera(5); procurar_no_menu("fire", "51-flathub-no-menu")
# 6. desinstalar pelo menu de apps (botão direito no primeiro resultado)
for t, n, x, itens in (("kee", "60-appimage", 510, 5), ("disc", "61-deb", 655, 4), ("xadrez", "62-debian", 510, 4), ("fire", "63-firefox", 510, 5)):
    menu_apps(); digitar(t); espera(1.5); clique(x, 348, b="right"); espera(1); foto(n + "-a-menu"); clique(x + 50, 348 + 6 + 30 * (itens - 1) + 15); espera(1); foto(n + "-b-confirmar"); clique(x + 50, 348 + 6 + 30 + 15); espera(25); foto(n + "-c-depois"); tecla("esc"); tecla("esc"); tecla("esc"); espera(1); novos("desinstalar " + n)
    menu_apps(); digitar(t); espera(1.5); foto(n + "-d-sumiu"); tecla("esc"); tecla("esc"); espera(1)
menu_apps(); foto("70-menu-inteiro"); tecla("right"); espera(1); foto("71-segunda-pagina"); tecla("esc")
diz(sh("df -m / | tail -1; free -m | tail -2")[1])
