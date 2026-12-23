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
sh("grep -h '^lancadores=' ~/.config/plasma-org.kde.plasma.desktop-appletsrc | tail -1 > ~/lancadores.txt; ls ~/'Área de trabalho' > ~/mesa.txt; sync"); diz(sh("cat ~/lancadores.txt ~/mesa.txt")[1])
# Fotos: favorita, álbum e uma edição salva também precisam continuar depois de desligar
sh("cp /usr/share/wallpapers/*/contents/images/*.jpg ~/Imagens/ 2>/dev/null; cd ~/Imagens; k=0; for f in $(ls | head -20); do k=$((k+1)); [ $k -gt 4 ] && rm -f $f; done; f=$(ls /usr/share/wallpapers/*/contents/images/* | head -1); [ $(ls *.* 2>/dev/null | wc -l) -gt 0 ] || cp $f ~/Imagens/foto.${f##*.}", 60)
sessao("athena-fotos"); espera(7); tecla("right"); tecla("ctrl-a"); espera(.5); foto("04-fotos"); tecla("esc"); tecla("right"); tecla("ret"); espera(2); tecla("f"); espera(.5); tecla("e"); espera(4); clique(1500, 162); espera(1.5); tecla("ctrl-s"); espera(9); foto("05-foto-editada"); fechar_tudo()
diz(sh("ls -la ~/Imagens ~/.local/share/athena/fotos/originais; cat ~/.local/share/athena/fotos/dados.json; md5sum ~/Imagens/*.* ~/.local/share/athena/fotos/originais/* ~/.local/share/athena/fotos/dados.json > ~/fotos.md5")[1]); ok('"receita"' in sh("cat ~/.local/share/athena/fotos/dados.json")[1], "Fotos: favorita e edição guardadas")
P = posicoes(); diz("ícones:", P); sh(f"echo '{json.dumps(P)}' > ~/posicoes.txt; sync"); espera(5); ok(True, "vai desligar"); desligar()
