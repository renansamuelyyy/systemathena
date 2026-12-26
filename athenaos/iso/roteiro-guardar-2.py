espera(45); escala_100(); foto("01-area")
diz(sh("df -m / | tail -1; grep -c persistence /proc/mounts")[1]); ok(int(sh("df -m --output=avail / | tail -1")[1]) > 9000, "guardando: o espaço livre é o do pendrive")
T = time.time()
# apps da Loja, .deb, programa registrado, doca, atalho, arquivo levado, tudo antes de desligar
sh("systemd-run --user --collect --wait --quiet -p StandardOutput=file:/tmp/f.txt -p StandardError=file:/tmp/f.txt flatpak install -y --noninteractive flathub org.mozilla.firefox com.discordapp.Discord", 1500)
diz(sh("tail -5 /tmp/f.txt")[1], int(time.time() - T), "s"); ok(all(a in sh("flatpak list --app --columns=application")[1] for a in ("org.mozilla.firefox", "com.discordapp.Discord")), "Loja: Firefox e Discord instalados no pendrive")
sh(r"mkdir -p ~/Downloads/meuapp; printf '#!/bin/sh\nexec athena-calculadora\n' > ~/Downloads/meuapp/meuapp; chmod +x ~/Downloads/meuapp/meuapp; athena-programas registrar ~/Downloads/meuapp; echo oi > ~/Downloads/nota.txt")
def app(c, r): return 435 + 150 * c + 75, 300 + 162 * r + 48
espera(4); clique(24, 15); espera(3); foto("02-menu"); xa, y = doca(4); arrastar(*app(1, 2), xa, y, meio=[(1300, 700)]); espera(3)
clique(24, 15); espera(3); arrastar(*app(0, 2), 1650, 760, meio=[(1500, 600)]); espera(3)
sh("kwriteconfig6 --file /tmp/x --group a --key b c"); foto("03-pronto")
sh("grep -h '^lancadores=' ~/.config/plasma-org.kde.plasma.desktop-appletsrc | tail -1 > ~/lancadores.txt; ls $(xdg-user-dir DESKTOP | sed 's/ /?/g') > ~/mesa.txt; sync"); diz(sh("cat ~/lancadores.txt ~/mesa.txt")[1])
# Fotos: favorita, álbum e uma edição salva também precisam continuar depois de desligar
sh("cp /usr/share/wallpapers/*/contents/images/*.jpg ~/Imagens/ 2>/dev/null; cd ~/Imagens; k=0; for f in $(ls | head -20); do k=$((k+1)); [ $k -gt 4 ] && rm -f $f; done; f=$(ls /usr/share/wallpapers/*/contents/images/* | head -1); [ $(ls *.* 2>/dev/null | wc -l) -gt 0 ] || cp $f ~/Imagens/foto.${f##*.}", 60)
sessao("athena-fotos"); espera(7); tecla("right"); tecla("ctrl-a"); espera(.5); foto("04-fotos"); tecla("esc"); tecla("right"); tecla("ret"); espera(2); tecla("f"); espera(.5); tecla("e"); espera(4); clique(1500, 162); espera(1.5); tecla("ctrl-s"); espera(9); foto("05-foto-editada"); fechar_tudo()
diz(sh("ls -la ~/Imagens ~/.local/share/athena/fotos/originais; cat ~/.local/share/athena/fotos/dados.json; md5sum ~/Imagens/*.* ~/.local/share/athena/fotos/originais/* ~/.local/share/athena/fotos/dados.json > ~/fotos.md5")[1]); ok('"receita"' in sh("cat ~/.local/share/athena/fotos/dados.json")[1], "Fotos: favorita e edição guardadas")
# telas do sistema: a busca lembra, a etiqueta fica no arquivo, "usar sempre" vale, e a área de trabalho guarda o nome
tecla("alt-spc"); espera(1); digitar("7"); tecla("shift-8"); digitar("8"); espera(1); tecla("ret"); espera(.8); tecla("esc"); tecla("esc"); espera(.5)
sessao("athena-editor"); espera(6); digitar("guardar isto"); tecla("ctrl-s"); espera(4); foto("06-salvar"); digitar("lembrar.txt"); [tecla("tab") for _ in range(2)]; tecla("tab"); tecla("spc"); espera(.4); foto("06b-etiqueta"); tecla("ret"); espera(3); fechar_tudo()
sh("""echo '{"arquivo":"/home/athena/x.csv","mime":"text/csv"}' > /tmp/ped.json"""); sessao("/usr/libexec/athena/athena-dialogo abrircom < /tmp/ped.json > /tmp/resp.json"); espera(3); foto("07-abrir-com"); tecla("right"); espera(.3); foto("07b-usar-sempre"); tecla("ret"); espera(1.5); diz(sh("cat /tmp/resp.json; grep -h csv ~/.config/mimeapps.list")[1])
tecla("meta_l-w"); espera(1.5); foto("08-visao"); duplo(722, 187); espera(.5); digitar("casa"); tecla("ret"); espera(.6); foto("08b-nome"); tecla("esc"); espera(1.5)
sh(r"""f=$(find ~ -name 'lembrar.txt*' -not -path '*/.*' | head -1); { ls ~/.local/share/athena/buscas; python3 -c "import os,sys;print(os.getxattr(sys.argv[1],'user.xdg.tags'),open(sys.argv[1]).read())" "$f"; grep -h 'text/csv' ~/.config/mimeapps.list; grep -h '^Name_' ~/.config/kwinrc; cat ~/.local/share/athena/buscas; } > ~/janelas.txt 2>&1; sync"""); r = sh("cat ~/janelas.txt")[1]; diz(r); ok("xdg" not in r and "guardar isto" in r and "text/csv" in r and "casa" in r.lower() and "Traceback" not in r, "busca, etiqueta, app de sempre e nome da área gravados")
# os apps novos: nota, evento, texto, rascunho, marca no PDF, letra do Terminal e app que abre ao ligar
sessao("athena-notas --nova"); espera(6); digitar("Nota que fica"); espera(2.5); foto("09-nota"); fechar_tudo(); sessao("athena-calendario --novo"); espera(7); digitar("Evento que fica"); espera(.4); tecla("ret"); espera(2); foto("09b-evento"); fechar_tudo()
sh("mkdir -p ~/Documentos; cp /usr/local/share/athena-amostras/documento.pdf ~/Documentos/papel.pdf 2>/dev/null || python3 -c \"import base64;open('/home/athena/Documentos/papel.pdf','wb').write(b'%PDF-1.4\\n1 0 obj<</Type/Catalog/Pages 2 0 R>>endobj 2 0 obj<</Type/Pages/Kids[3 0 R]/Count 1>>endobj 3 0 obj<</Type/Page/Parent 2 0 R/MediaBox[0 0 595 842]/Contents 4 0 R/Resources<</Font<</F 5 0 R>>>>>>endobj 4 0 obj<</Length 58>>stream\\nBT /F 24 Tf 60 760 Td (Contrato de aluguel da casa) Tj ET\\nendstream endobj 5 0 obj<</Type/Font/Subtype/Type1/BaseFont/Helvetica>>endobj trailer<</Root 1 0 R>>')\"")
sessao("athena-leitor ~/Documentos/papel.pdf"); espera(6); janela("athena-leitor", 280, 95, 1360, 832); clique(862, 877); espera(.4); arrastar(720, 270, 1150, 270); espera(1); tecla("ctrl-s"); espera(1.5); foto("09c-pdf-marcado"); fechar_tudo()
sessao("athena-terminal"); espera(5); tecla("ctrl-equal"); tecla("ctrl-equal"); espera(.5); digitar("echo fica no historico"); tecla("ret"); espera(.5); digitar("exit"); tecla("ret"); espera(2)
sh("mkdir -p ~/.config/autostart; sed 's/^\\[Desktop Entry\\]/&\\nX-Athena-Adicionado=sim/' /usr/share/applications/athena-calculadora.desktop > ~/.config/autostart/athena-calculadora.desktop")
sessao("athena-editor --nova"); espera(5); digitar("rascunho que fica"); espera(3); foto("09d-rascunho"); sh("pkill -9 -x athena-editor")
sh(r"""{ cat ~/.local/share/athena/notas/*.md; grep -h SUMMARY ~/.local/share/athena/calendario/*.ics; grep -ac Highlight ~/Documentos/papel.pdf; grep -h Tamanho ~/.config/athena-terminalrc; grep -cx 'echo fica no historico' ~/.bash_history; cat ~/.local/share/athena/editor/rascunhos/*.json; ls ~/.config/autostart; } > ~/novos.txt 2>&1; sync"""); r = sh("cat ~/novos.txt")[1]; diz(r); ok(all(x in r for x in ("Nota que fica", "Evento que fica", "Tamanho=17", "rascunho que fica", "athena-calculadora.desktop")) and "No such file" not in r and "Nenhum" not in r, "apps novos: tudo gravado antes de desligar")
diz(sh("echo | sudo -S -p '' nmcli con add type wifi ifname '*' con-name 'Casa da Luisa' ssid 'Casa da Luisa' wifi-sec.key-mgmt wpa-psk wifi-sec.psk senha-da-casa")[1])
r = cofre("login-que-fica"); diz("cofre:", r); foto("09e-cofre"); ok("login-que-fica" in r and not any("arteira" in j or "kwallet" in j for j in janelas()), "cofre dos apps: guarda o login sem perguntar nada")
import base64
def bloco4(o):
    for f, d in (("celular-falso.py", "~/.celular-falso.py"), ("bloco4.sh", "/tmp/b4.sh")):
        b = base64.b64encode(open(os.path.dirname(os.path.realpath(ROT)) + "/" + f, "rb").read()).decode(); sh("rm -f /tmp/x.b64")
        for i in range(0, len(b), 3000): sh(f"printf %s {b[i:i+3000]} >> /tmp/x.b64")
        sh(f"base64 -d /tmp/x.b64 > {d}")
    sh("printf '#!/bin/sh\\necho | exec sudo -S -p \"\" \"$@\"\\n' > /tmp/adm; chmod +x /tmp/adm")
    for l in sh(f"S=/tmp/adm bash /tmp/b4.sh {o} 2>&1", 300)[1].splitlines():
        if l[:5] in ("OK   ", "FALHA"): ok(l.startswith("OK"), l[5:].strip())
        elif l.strip(): diz(l)
bloco4("guardar")
P = posicoes(); diz("ícones:", P); sh(f"echo '{json.dumps(P)}' > ~/posicoes.txt; sync"); espera(5); ok(True, "vai desligar"); desligar()
