# instalar pela Loja clicando no botão dela, e o Discord pelo .deb do site (incluído pelos outros roteiros)
def flatpak(a): return a in sh("flatpak list --app --columns=application")[1]
def esperar_app(a, nome, limite=420):
    t = time.time()
    while time.time() - t < limite:
        if flatpak(a): return ok(True, f"Loja: {nome} instalado em {int(time.time() - t)} s")
        espera(8)
    foto(f"6x-{nome}-parou"); diz(sh("journalctl --user -b --no-pager | grep -iE 'discover|flatpak' | tail -20; df -m / | tail -1")[1])
    return ok(False, f"Loja: {nome} não instalou")
BOTAO = (1545, 135)
clique(*BOTAO); espera(6); foto("61-loja-instalando"); esperar_app("org.mozilla.firefox", "Firefox"); foto("62-loja-firefox-pronto")
sh("pkill plasma-discover; sleep 2"); diz(sh("df -m / | tail -1; free -m | tail -2")[1])
sessao("plasma-discover appstream://com.discordapp.Discord"); espera(30); janela("discover", 300, 80, 1320, 860); espera(3); foto("63-loja-discord")
clique(*BOTAO); espera(6); esperar_app("com.discordapp.Discord", "Discord"); foto("64-loja-discord-pronto"); sh("pkill plasma-discover")
diz(sh("flatpak list --columns=ref,size; df -m / | tail -1; free -m | tail -2")[1])
sessao("flatpak run org.mozilla.firefox https://example.com"); espera(30); foto("65-firefox-aberto")
ok(sh("pgrep -f firefox | wc -l")[1].strip() not in ("0", "1"), "Firefox da Loja abre")
sessao("flatpak run com.discordapp.Discord"); espera(45); foto("66-discord-aberto"); diz(sh("free -m | tail -2; df -m / | tail -1")[1])
sh("flatpak kill com.discordapp.Discord; flatpak kill org.mozilla.firefox; sleep 3")
# Discord pelo .deb, como o site oferece
diz(sh("python3 -c \"import urllib.request as u;r=u.Request('https://discord.com/api/download?platform=linux&format=deb',headers={'User-Agent':'Mozilla/5.0'});open('/home/athena/Downloads/discord.deb','wb').write(u.urlopen(r).read())\"; ls -la ~/Downloads/discord.deb", 200)[1])
sh("systemd-run --user --collect --wait --quiet -p StandardOutput=file:/tmp/deb.txt -p StandardError=file:/tmp/deb.err athena-programas instalar ~/Downloads/discord.deb", 500)
r = sh("cat /tmp/deb.txt /tmp/deb.err | tail -12; df -m / | tail -1")[1]; diz(r); ok("PRONTO discord" in r, "Discord pelo .deb do site")
