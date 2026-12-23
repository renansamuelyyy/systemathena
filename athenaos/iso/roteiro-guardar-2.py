espera(45); escala_100(); foto("01-area")
diz(sh("df -m / | tail -1; grep -c persistence /proc/mounts")[1]); ok(int(sh("df -m --output=avail / | tail -1")[1]) > 9000, "guardando: o espaço livre é o do pendrive")
T = time.time()
# apps da Loja, .deb, programa registrado, doca, atalho, arquivo levado, tudo antes de desligar
sh("systemd-run --user --collect --wait --quiet -p StandardOutput=file:/tmp/f.txt -p StandardError=file:/tmp/f.txt flatpak install -y --noninteractive flathub org.mozilla.firefox com.discordapp.Discord", 1500)
diz(sh("tail -5 /tmp/f.txt")[1], int(time.time() - T), "s"); ok(all(a in sh("flatpak list --app --columns=application")[1] for a in ("org.mozilla.firefox", "com.discordapp.Discord")), "Loja: Firefox e Discord instalados no pendrive")
sh(r"mkdir -p ~/Downloads/meuapp; printf '#!/bin/sh\nexec kcalc\n' > ~/Downloads/meuapp/meuapp; chmod +x ~/Downloads/meuapp/meuapp; athena-programas registrar ~/Downloads/meuapp; echo oi > ~/Downloads/nota.txt")
def app(c, r): return 435 + 150 * c + 75, 300 + 162 * r + 48
espera(4); clique(24, 15); espera(3); foto("02-menu"); xa, y = doca(4); arrastar(*app(6, 1), xa, y, meio=[(1300, 700)]); espera(3)
clique(24, 15); espera(3); arrastar(*app(5, 1), 1650, 760, meio=[(1500, 600)]); espera(3)
sh("kwriteconfig6 --file /tmp/x --group a --key b c"); foto("03-pronto")
sh("grep -h '^lancadores=' ~/.config/plasma-org.kde.plasma.desktop-appletsrc | tail -1 > ~/lancadores.txt; ls ~/'Área de trabalho' > ~/mesa.txt; grep -h '^positions=' ~/.config/plasma-org.kde.plasma.desktop-appletsrc | tail -1 > ~/posicoes.txt; sync"); diz(sh("cat ~/lancadores.txt ~/mesa.txt")[1])
espera(5); ok(True, "vai desligar"); desligar()
