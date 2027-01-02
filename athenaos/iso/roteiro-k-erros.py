# usar errando: clicar e tocar fora de tudo que abre, segurar o botão, tocar duas vezes, sair do meio de uma senha
preparar(); exec(open(os.path.dirname(os.path.realpath(ROT)) + "/f-comum.py").read()); amostras()
diz(root("libinput list-devices 2>/dev/null | grep -A3 -i touch | head; cat /proc/bus/input/devices | grep -i -A5 multitouch | head -8"))
def fecha(): tecla("esc"); espera(.5); tecla("esc"); espera(.6)
def prova(nome, abrir, fora, pedaco=(400, 34, 1916, 980), n=None):
    """abre, confere que abriu, clica ou toca fora, confere que sumiu"""
    fecha(); mover(960, 700); espera(.8); a = quadro(); abrir(); espera(1.8); b = quadro(); foto(f"{n or nome}-aberto".replace(" ", "-")); d1 = mudou(a, b, *pedaco)
    if not ok(d1 > .004, f"{nome}: abriu ({d1:.3f})"): fecha(); return
    fora(); espera(1.4); mover(960, 700); espera(.6); c = quadro(); d2 = mudou(a, c, *pedaco); foto(f"{n or nome}-depois".replace(" ", "-")); ok(d2 < d1 / 5 + .002, f"{nome}: fechou ({d2:.3f})"); fecha()
C, R, H1 = item("central"), item("rede"), item("hora"); diz("ícones da barra:", C, R, H1)
VAZIO = (900, 640)
paineis = [("Central", C), ("Wi-Fi", R), ("relógio", H1)]
for nome, x in paineis:
    if x < 0: diz("sem", nome); continue
    prova(f"{nome} com o mouse, clique no vazio", lambda: clique(x, 15), lambda: clique(*VAZIO), n=f"10-{nome}-mouse")
    prova(f"{nome} com o mouse, clique ao lado", lambda: clique(x, 15), lambda: clique(1540, 420), n=f"11-{nome}-lado")
    prova(f"{nome} com o mouse, clique na doca", lambda: clique(x, 15), lambda: clique(955, 996), n=f"12-{nome}-doca")
    prova(f"{nome} com o dedo, toque no vazio", lambda: toque(x, 15), lambda: toque(*VAZIO), n=f"13-{nome}-dedo")
    prova(f"{nome} com o dedo, toque no mesmo ícone", lambda: toque(x, 15), lambda: toque(x, 15, .6), n=f"14-{nome}-icone")
# menus
prova("menu da área de trabalho, mouse", lambda: clique(1200, 500, "right"), lambda: clique(800, 760), n="20-menu-area")
prova("menu da área de trabalho, dedo segurando", lambda: toque(1200, 500, 1.2), lambda: toque(800, 760), n="21-menu-area-dedo")
prova("menu da doca, mouse", lambda: clique(*doca(0), "right"), lambda: clique(*VAZIO), (300, 600, 1700, 980), n="22-menu-doca")
prova("menu da doca, dedo segurando", lambda: toque(*doca(0), 1.2), lambda: toque(*VAZIO), (300, 600, 1700, 980), n="23-menu-doca-dedo")
prova("menu da barra, mouse", lambda: clique(900, 15, "right"), lambda: clique(*VAZIO), n="24-menu-barra")
# o menu da barra logo depois de um menu aberto com o dedo (na rodada 105 o primeiro clique direito se perdeu uma vez)
for i in range(3): toque(*doca(0), 1.2); espera(1.2); toque(*VAZIO); espera(1.2); prova(f"menu da barra com o mouse, depois do dedo ({i + 1})", lambda: clique(900, 15, "right"), lambda: clique(*VAZIO), n=f"24b-menu-barra-{i + 1}")
prova("menu da Athena, dedo", lambda: toque(24, 15), lambda: toque(*VAZIO), (0, 34, 700, 700), n="25-menu-athena")
prova("Busca, mouse", lambda: tecla("alt-spc"), lambda: clique(300, 900), n="26-busca")
prova("Busca, dedo", lambda: tecla("alt-spc"), lambda: toque(300, 900), n="27-busca-dedo")
prova("menu de apps, dedo", lambda: tecla("meta_l"), lambda: toque(60, 1000), n="28-apps-dedo")
# dentro dos apps
sessao("athena-arquivos"); espera(5); janela("athena-arquivos", 430, 150, 1060, 700); espera(1)
prova("menu de contexto do Arquivos, dedo", lambda: toque(1300, 640, 1.2), lambda: toque(700, 800), n="30-arquivos-menu")
prova("menu da barra do Arquivos, dedo", lambda: toque(130, 15), lambda: toque(1200, 700), (0, 34, 700, 700), n="31-arquivos-barra")
a = quadro(); toque(1300, 640, .05); toque(1300, 640, .05); espera(1); foto("32-arquivos-dois-toques-no-vazio")
desliza(1100, 700, 1100, 300); foto("33-arquivos-deslizou"); fechar_tudo()
# folha com algo escrito: dois cliques, dois toques ou dois Esc seguidos só fazem tremer; clicar de novo com calma fecha
sessao("athena-notas"); espera(6); janela("athena-notas", 280, 95, 1360, 832); espera(1)
def dois(x, y): dedo(x, y); solta(); time.sleep(.09); dedo(x, y); solta()
vazia = quadro(); clique(365, 330); espera(1); digitar("viagem"); espera(.6); cheia = quadro(); foto("40-pasta-nova"); meio = (600, 400, 1300, 620)
duplo(1400, 760); espera(1); ok(mudou(cheia, quadro(), *meio) < .01, "folha escrita, dois cliques fora: fica"); foto("41-dois-cliques-fora"); espera(5)
dois(1400, 760); espera(1); ok(mudou(cheia, quadro(), *meio) < .01, "folha escrita, dois toques fora: fica"); foto("42-dois-toques-fora"); espera(5)
tecla("esc", .1); tecla("esc", .1); espera(1); ok(mudou(cheia, quadro(), *meio) < .01, "folha escrita, dois Esc: fica"); espera(5)
toque(1400, 760); espera(1.1); toque(1400, 760); espera(1.2); mover(1500, 300); espera(.4); ok(mudou(vazia, quadro(), *meio) < .01, "dois toques com calma: fecha"); foto("43-fechou"); fechar_tudo()
# a janelinha da senha do Wi-Fi: vazia fecha com um toque no vazio; escrita, fica
def cartao(): return "athena-dialogo" in " ".join(janelas())
sh("""printf '%s' '{"nome":"Casa da Luisa","tipo":"wifi","nova":true,"nuncaEntrou":false,"minimo":8}' > /tmp/w.json""")
for nome, faz, i in (("mouse", lambda: clique(1500, 800), 50), ("dedo", lambda: toque(1500, 800), 52)):
    sessao("/usr/libexec/athena/athena-dialogo wifi < /tmp/w.json"); espera(4); foto(f"{i}-cartao-{nome}"); ok(cartao(), f"cartão da senha abriu ({nome})"); faz(); espera(1.5); foto(f"{i + 1}-cartao-{nome}-fora"); ok(not cartao(), f"vazio, o cartão da senha fecha com um clique fora ({nome})")
for nome, faz, i in (("mouse", lambda: clique(1500, 800), 54), ("dedo", lambda: toque(1500, 800), 56)):
    sessao("/usr/libexec/athena/athena-dialogo wifi < /tmp/w.json"); espera(4); digitar("abc"); espera(.4); faz(); espera(1.2); foto(f"{i}-cartao-escrito-{nome}"); ok(cartao(), f"com a senha pela metade, o primeiro clique fora só treme ({nome})")
    digitar("d"); espera(.4); faz(); espera(1.2); ok(cartao(), f"escreveu mais e clicou torto: treme de novo ({nome})"); faz(); espera(1.4); foto(f"{i + 1}-cartao-escrito-{nome}-de-novo"); ok(not cartao(), f"clicar fora de novo, com calma, fecha ({nome})")
    tecla("esc"); espera(.8); tecla("esc"); espera(1)
# vazia, com um app atrás: clicar na janela do app também fecha
sessao("athena-arquivos"); espera(5); janela("athena-arquivos", 430, 150, 1060, 700); espera(1)
sessao("/usr/libexec/athena/athena-dialogo wifi < /tmp/w.json"); espera(4); foto("58-cartao-sobre-app"); clique(1300, 780); espera(1.5); foto("59-cartao-sobre-app-fora"); ok(not cartao(), "vazio, o cartão da senha fecha com um clique na janela de trás"); fechar_tudo()
# rede de escola: escolher o certificado não fecha a janela; Esc no menu fecha só o menu; qualquer campo escrito conta
def quantos(): return sum("athena-dialogo" in j for j in janelas())
sh("""printf '%s' '{"nome":"eduroam","tipo":"trabalho"}' > /tmp/e.json""")
sessao("/usr/libexec/athena/athena-dialogo trabalho < /tmp/e.json"); espera(4); clique(794, 617); espera(1.2); foto("62-escola-opcoes"); clique(1097, 705); espera(4); foto("63-escola-certificado"); ok(quantos() == 2, f"escolher o certificado abre o escolhedor e a janela da rede fica ({quantos()})")
tecla("esc"); espera(1.5); ok(quantos() == 1, "Esc fecha só o escolhedor"); clique(1050, 625); espera(.8); foto("64-escola-menu"); tecla("esc"); espera(1); ok(quantos() == 1, "Esc no menu fecha só o menu")
clique(1050, 745); espera(.4); digitar("radius"); clique(1700, 620); espera(1.2); foto("65-escola-servidor"); ok(quantos() == 1, "só o servidor escrito: o primeiro clique fora treme"); clique(1700, 620); espera(1.3); ok(quantos() == 0, "de novo, com calma: fecha"); fechar_tudo()
# Terminal com um programa rodando: fechar duas vezes não mata nada
sessao("athena-terminal"); espera(6); digitar("sleep 301"); tecla("ret"); espera(1.5); tecla("alt-f4"); time.sleep(.15); tecla("alt-f4"); espera(1.5); foto("66-terminal-alt-f4-duas-vezes"); ok("sleep" in sh("pgrep -a -x sleep | grep 301")[1], "Terminal: Alt+F4 duas vezes pergunta, e o programa continua"); tecla("esc"); espera(.6); sh("pkill -x athena-terminal"); fechar_tudo()
# teclado na tela não existe: o campo continua recebendo as teclas depois de um toque nele
sessao("athena-notas"); espera(5); foto("60-notas"); fechar_tudo()
# dois cliques, dois toques e o dedo que escorrega num ícone da doca: uma janela só (a primeira é o Arquivos)
def quantas(c): return sum(1 for j in janelas() if j.split("|")[1] == c)
def abriu_uma(nome, faz, n):
    fechar_tudo(); espera(1); faz(); espera(7); foto(n); k = quantas("athena-arquivos"); ok(k == 1, f"{nome}: {k} janela(s)")
abriu_uma("dois cliques na doca", lambda: duplo(*doca(0)), "70-doca-dois-cliques")
def dois_toques(): dedo(*doca(0)); solta(); time.sleep(.09); dedo(*doca(0)); solta()
abriu_uma("dois toques na doca", dois_toques, "71-doca-dois-toques")
abriu_uma("toque que escorrega 10 px na doca", lambda: desliza(doca(0)[0], doca(0)[1], doca(0)[0] + 10, doca(0)[1] + 3, 4), "72-doca-escorregou")
def com_pressa(): clique(*doca(0)); time.sleep(.55); botao("left", True); botao("left", False); time.sleep(.6); botao("left", True); botao("left", False)
abriu_uma("três cliques com pressa na doca", com_pressa, "72b-doca-com-pressa"); ok(len([j for j in janelas() if "athena-" in j and "athena-arquivos" not in j]) == 0, "a doca cresceu debaixo do mouse e não abriu o app do lado")
fechar_tudo(); espera(1)
for nome, x in (("Central", C), ("relógio", H1)):        # dois cliques num ícone da barra: abre e fica
    if x > 0: a = quadro(); duplo(x, 15); espera(1.8); mover(960, 700); espera(.5); foto(f"72c-{nome}-dois-cliques"); ok(mudou(a, quadro(), 400, 34, 1916, 980) > .004, f"{nome}: dois cliques abrem e fica aberto"); fecha()
# do Wi-Fi para a Central, e ao contrário: o outro ícone troca, em vez de só fechar
if C > 0 and R > 0 and sh("ls -d /sys/class/net/*/wireless 2>/dev/null")[1].strip():      # (só com cabo, os dois ícones abrem a mesma Central)
    a = quadro(); clique(R, 15); espera(1.8); w = quadro(); foto("73-wifi"); clique(C, 15); espera(1.8); mover(960, 700); espera(.5); c = quadro(); foto("74-central-depois-do-wifi")
    ok(mudou(a, c, 400, 34, 1916, 980) > .004 and mudou(w, c, 400, 34, 1916, 980) > .004, "do Wi-Fi para a Central: trocou")
    clique(R, 15); espera(1.8); mover(960, 700); espera(.5); foto("75-wifi-depois-da-central"); ok(mudou(a, quadro(), 400, 34, 1916, 980) > .004, "da Central para o Wi-Fi: trocou"); fecha()
# um clique fora com algo escrito não joga fora: a folha do compromisso avisa e deixa voltar; dois cliques em guardar criam um só
sessao("athena-calendario"); espera(6); janela("athena-calendario", 280, 95, 1360, 832); espera(1); clique(1470, 130); espera(1.2); digitar("dentista"); clique(1500, 850); espera(1.2); foto("76-calendario-fora")
clique(1068, 822); espera(1); foto("77-calendario-voltou"); duplo(1113, 733); espera(1.5); foto("78-calendario-dois-cliques")
r = sh("grep -rhoi 'summary:dentista' ~/.local/share/ 2>/dev/null | wc -l")[1].strip(); diz("compromissos guardados:", r)
fechar_tudo(); espera(1)
# deslizar o dedo rola (não escolhe texto nem arrasta nada), e um toque depois é só um toque
sh("seq -f 'linha %g do texto' 1 300 > /home/athena/rolar.txt; for i in $(seq -w 1 60); do : > /home/athena/Documentos/arq-$i.txt; done; chown -R athena: /home/athena/rolar.txt /home/athena/Documentos 2>/dev/null")
def rola(nome, cmd, classe, n, antes=None, de=(900, 720), ate=(900, 420), pedaco=(560, 220, 1300, 760)):
    sessao(cmd); espera(6); janela(classe, 280, 95, 1360, 832); espera(1.5)
    if antes: antes()
    mover(900, 500); espera(.4); a = quadro(); desliza(*de, *ate, 10); espera(1.6); b = quadro(); foto(n); m = mudou(a, b, *pedaco); ok(m > .003, f"{nome}: o dedo rola ({m:.4f})"); fechar_tudo(); espera(1)
rola("Editor", "athena-editor /home/athena/rolar.txt", "athena-editor", "80-dedo-editor")
def conta300(): digitar("seq 1 300"); tecla("ret"); espera(1.5)
rola("Terminal", "athena-terminal", "athena-terminal", "81-dedo-terminal", conta300, (900, 420), (900, 720), (290, 150, 400, 900))
rola("Arquivos", "athena-arquivos /home/athena/Documentos", "athena-arquivos", "82-dedo-arquivos")
rola("Calendário", "athena-calendario", "athena-calendario", "83-dedo-calendario", None, (1300, 500), (800, 510), (540, 100, 800, 160))
# no menu de apps, um deslize por cima de um ícone não abre nada nem fecha o menu
a = quadro(); tecla("meta_l"); espera(2); b = quadro(); desliza(1240, 500, 900, 510, 10); espera(2); foto("84-dedo-apps"); ok(mudou(a, quadro(), 400, 300, 1500, 900) > .01 and not [j for j in janelas() if "athena-" in j], "menu de apps: deslizar não abre nem fecha"); tecla("esc"); espera(1)
# onde caem as letras: senha pela metade, um clique torto na mesa ou na janela de trás, e a pessoa continua escrevendo. Tudo tem de estar no campo
def rapido(x, y): mover(x, y); time.sleep(.25); botao("left", True); botao("left", False)
sessao("athena-arquivos"); espera(5); janela("athena-arquivos", 200, 150, 700, 700); espera(1)
for n, (nome, faz) in enumerate((("mouse na mesa", lambda: rapido(1500, 800)), ("dedo na mesa", lambda: (dedo(1500, 800), solta())), ("mouse noutra janela", lambda: rapido(400, 800)))):
    sh("rm -f /tmp/resposta.json"); sessao("/usr/libexec/athena/athena-dialogo wifi < /tmp/w.json > /tmp/resposta.json"); espera(4); digitar("abcd"); espera(.4); faz(); digitar("efgh"); espera(1); foto(f"85-letras-{n}"); tecla("ret"); espera(1.5)
    r = sh("cat /tmp/resposta.json")[1]; ok('"abcdefgh"' in r, f"senha pela metade, {nome}: as letras ficam no campo ({len(r)})"); tecla("esc"); espera(.6); tecla("esc"); espera(.8)
fechar_tudo()
# segurar o dedo na barra não abre o editor de painéis do KDE; o dedo que escorrega não muda a ordem da doca
toque(900, 15, 1.4); espera(1.5); foto("86-barra-segurando"); ok("true" not in sh("busctl --user get-property org.kde.plasmashell /PlasmaShell org.kde.PlasmaShell editMode")[1], "segurar o dedo na barra não abre o editor do KDE"); tecla("esc"); espera(1)
a = quadro(); desliza(*doca(1), doca(1)[0] + 200, doca(1)[1] - 4, 8); espera(1.5); mover(960, 600); espera(.6); foto("87-doca-escorregou-longe"); m = mudou(a, quadro(), 430, 985, 1490, 1068); ok(m < .02, f"dedo que escorrega de lado na doca não muda a ordem ({m:.4f})")
# os ícones da mesa com o dedo: um toque escolhe, segurar abre o menu da Athena, dois toques abrem
sh('mkdir -p "$(xdg-user-dir DESKTOP)/Viagem"'); espera(4)
a = quadro(); toque(1850, 85, .08); espera(1); foto("88-mesa-toque"); ok(mudou(a, quadro(), 1800, 50, 1900, 140) > .02, "um toque escolhe o ícone da mesa")
a = quadro(); toque(1850, 85, 1); espera(1.5); foto("89-mesa-segurando"); ok(mudou(a, quadro(), 1560, 90, 1910, 480) > .05, "segurar o ícone abre o menu"); tecla("esc"); espera(1); toque(1200, 500); espera(1)
desliza(1850, 85, 1500, 300, 8); espera(1); dedo(1850, 85); solta(); time.sleep(.12); dedo(1850, 85); solta(); espera(6); foto("90-mesa-dois-toques"); ok(any("athena-arquivos" in j for j in janelas()), "dois toques abrem a pasta da mesa (e o dedo que escorregou não a tirou do lugar)")
fechar_tudo(); diz(erros())
