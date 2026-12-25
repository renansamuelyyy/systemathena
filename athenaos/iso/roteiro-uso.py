# Uso de verdade: arrastar para todo lado, doca, menu de apps, Terminal, Loja, Firefox e Discord. 3,5 GB, sem guardar.
espera(45); escala_100(); foto("01-area")
D = '"$(xdg-user-dir DESKTOP)"'
CFG = "~/.config/plasma-org.kde.plasma.desktop-appletsrc"
def lancadores(): return sh(f"grep -h '^lancadores=' {CFG} | tail -1")[1]
diz(sh("free -m | tail -2; df -m / | tail -1; which athena-loja python3 perl wget qdbus6 wl-copy kioclient; flatpak list --runtime --columns=ref,size")[1])
# um "Tor" de mentira, igual por fora ao de verdade (atalho com %k, ícone lá dentro)
sh(r'''mkdir -p ~/Downloads/tor-browser/Browser/browser/chrome/icons/default; cd ~/Downloads/tor-browser; printf '#!/bin/sh\necho "$@" > ~/tor-abriu; exec athena-calculadora\n' > Browser/start-tor-browser; chmod +x Browser/start-tor-browser; cp /usr/share/icons/hicolor/128x128/apps/*alkon*.png Browser/browser/chrome/icons/default/default128.png 2>/dev/null || cp $(find /usr/share/icons -name '*.png' -path '*128*' | head -1) Browser/browser/chrome/icons/default/default128.png''')
sh(r'''cat > start-tor-browser.desktop <<'E'
#!/usr/bin/env ./Browser/execdesktop
[Desktop Entry]
Type=Application
Name=Tor Browser
Categories=Network;WebBrowser;Security;
Exec=sh -c '"$(dirname "$*")"/Browser/start-tor-browser --detach || ([ ! -x "$(dirname "$*")"/Browser/start-tor-browser ] && "$(dirname "$*")"/start-tor-browser --detach)' dummy %k
Icon=web-browser
StartupWMClass=Tor Browser
E
chmod +x start-tor-browser.desktop; cd ~; mkdir -p ~/Downloads/Apasta; for f in a-nota b-nota c-nota; do echo $f > ~/Downloads/$f.txt; done''')
# ── 1. Arquivos: janela 1040×672 em (440, 110). Lateral de 236; linhas de 30 a partir de 52+32
JX, JY = 440, 110
def lateral(i): return JX + 110, JY + 52 + 32 + 30 * i + 15
def celula(i, cols=6):   # 6 colunas em (804-48)/6 = 126
    return JX + 236 + 24 + int(126 * (i % cols) + 63), JY + 52 + 22 + 142 * (i // cols) + 45
def arquivos(p):
    sh("pkill -f athena-arquivos; sleep 1"); sessao(f"athena-arquivos {p}"); espera(5); janela("rquivos", JX, JY, 1040, 672); espera(1)
arquivos("~/Downloads"); foto("10-arquivos")
# ordem: pastas (Apasta, tor-browser), depois a-, b-, c-nota
arrastar(*celula(2), *lateral(2), foto_no_fim="11-levando-para-documentos"); espera(2)
ok(existe("~/Documentos/a-nota.txt") and not existe("~/Downloads/a-nota.txt"), "Arquivos: arrastar um arquivo para Documentos (lateral)")
foto("12-depois")
arrastar(*celula(2), *celula(0)); espera(2)
ok(existe("~/Downloads/Apasta/b-nota.txt"), "Arquivos: arrastar um arquivo para dentro de uma pasta")
arrastar(*celula(2), 1650, 560, foto_no_fim="13-levando-para-a-area"); espera(3); foto("14-na-area"); P = posicoes(); diz("ícones:", P); ok("c-nota.txt" in P and abs(P["c-nota.txt"][0] - 1650) <= 60 and abs(P["c-nota.txt"][1] - 560) <= 80, "área de trabalho: o arquivo fica onde foi solto")
ok(existe(f"{D}/c-nota.txt") and not existe("~/Downloads/c-nota.txt"), "Arquivos: arrastar um arquivo para a área de trabalho")
arrastar(*celula(1), *lateral(2)); espera(2)
ok(existe("~/Documentos/tor-browser/start-tor-browser.desktop"), "Arquivos: arrastar a pasta do Tor para Documentos")
# de um programa extraído para a doca: vira app e fica fixado
arquivos("~/Documentos/tor-browser"); foto("20-pasta-do-tor")
xa, ya = doca(2, janelas=1); xb, _ = doca(3, janelas=1)
arrastar(*celula(1), (xa + xb) // 2, ya, foto_no_fim="21-levando-tor-para-a-doca"); espera(4); foto("22-tor-na-doca")
l = lancadores(); diz("doca:", l)
ok("athena-programa-tor-browser" in l, "doca: o Tor arrastado do Arquivos ficou fixado")
p = [i for i, a in enumerate(l.split(",")) if "tor-browser" in a]; ok(p and p[0] == 3, f"doca: ele entrou onde foi solto ({p})")
sh("pkill -f athena-arquivos; rm -f ~/tor-abriu")
n = 15 if "tor-browser" in l else 14
if p: clique(*doca(p[0], n)); espera(4); foto("23-tor-aberto-pela-doca")
ok(existe("~/tor-abriu"), "doca: clicar no Tor fixado abre o Tor"); sh("pkill -f athena-calculadora")
# ── 2. menu de apps: arrastar para a doca e para a área de trabalho, botão direito
def app(c, r): return 435 + 150 * c + 75, 300 + 162 * r + 48
clique(24, 15); espera(3); foto("30-menu-de-apps")
ok("athena-programa-tor-browser" in sh("ls ~/.local/share/applications 2>/dev/null")[1], "menu de apps: o Tor aparece")
arrastar(*app(6, 1), *doca(5, n), meio=[(1300, 700)], foto_no_fim="31-levando-app-para-a-doca"); espera(3); foto("32-app-na-doca")
l2 = lancadores(); ok(len(l2.split(",")) == len(l.split(",")) + 1, f"doca: app arrastado do menu de apps ficou fixado: {l2}")
clique(24, 15); espera(3)
arrastar(*app(5, 1), 1650, 760, meio=[(1500, 600)], foto_no_fim="33-levando-app-para-a-area"); espera(3); foto("34-atalho-na-area")
diz("área:", sh(f"ls -la {D}")[1]); ok(sh(f"ls {D}/*.desktop 2>/dev/null | wc -l")[1].strip() == "1", "área de trabalho: atalho do app arrastado do menu")
clique(24, 15); espera(3); clique(*app(4, 2), b="right"); espera(1); foto("35-botao-direito-no-app"); tecla("esc"); tecla("esc"); espera(1); foto("36")
# ── 3. área de trabalho: levar um ícone para a beirada esquerda não cria barra de rolagem
P = posicoes(); diz("ícones:", P); arrastar(*P.get("c-nota.txt", (1752, 500)), 40, 600, foto_no_fim="40-levando-icone-para-a-esquerda"); espera(4); foto("41-icone-na-esquerda"); P = posicoes(); diz("depois:", P); ok("c-nota.txt" in P and 60 <= P["c-nota.txt"][0] < 200, "área de trabalho: o ícone foi para a primeira coluna da esquerda, sem criar outra")
# arquivo da área de trabalho para a Lixeira e para o Navegador
sh(f"echo lixo > {D}/lixo.txt"); espera(3); foto("42-lixo")
P = posicoes(); diz("ícones:", P); arrastar(*P.get("lixo.txt", (1848, 84)), *doca(len(l2.split(",")) - 1, len(l2.split(","))), foto_no_fim="43-levando-para-a-lixeira"); espera(4)
ok(existe("~/.local/share/Trash/files/lixo.txt") and not existe(f"{D}/lixo.txt"), "doca: arquivo solto na Lixeira vai para a lixeira"); foto("44-lixeira-cheia")
# ── 4. Terminal: Ctrl+V cola, texto selecionado já fica copiado
sessao("athena-terminal"); espera(6); janela("athena-terminal", 400, 150, 1100, 640); foto("50-terminal")
sh("busctl --user call org.athena.Doca /org/athena/Copiados org.athena.Copiados ColocarTexto s 'echo colou-de-fora > ~/colou.txt'"); espera(1)
clique(900, 500); tecla("ctrl-v"); espera(1); foto("51-colado"); tecla("ret"); espera(1)
ok("colou-de-fora" in sh("cat ~/colou.txt")[1], "Terminal: Ctrl+V cola texto de fora")
digitar("echo palavrasecreta"); tecla("ret"); espera(1); foto("52-antes-de-escolher")
sh("busctl --user call org.athena.Doca /org/athena/Copiados org.athena.Copiados ColocarTexto s vazio")
arrastar(412, 344, 760, 344); espera(1); foto("53-escolhido")
r = sh("busctl --user --json=short call org.athena.Doca /org/athena/Copiados org.athena.Copiados Lista")[1]
diz("copiado:", r[:300]); ok("vazio" not in r[:140].replace('\\"', ""), "Terminal: o texto escolhido vai para a área de transferência")
sh("pkill athena-terminal")
# ── 5. Loja
sessao("athena-loja appstream://org.mozilla.firefox || plasma-discover appstream://org.mozilla.firefox"); espera(9); foto("59-aviso-da-loja"); espera(26); janela("discover", 100, 80, 1320, 860); espera(3); foto("60-loja-firefox")
exec(open(os.path.join(os.path.dirname(ROT), "roteiro-loja.py")).read())
