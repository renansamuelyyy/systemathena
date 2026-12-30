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
cfg("wifi"); rolar(8); espera(.5); foto("40-wifi-embaixo")
prova("Outra rede (folha), mouse", lambda: clique(1100, 690), lambda: clique(560, 860), (430, 140, 1490, 900), n="41-outra-rede")
fechar_tudo()
# a janelinha da senha do Wi-Fi: vazia fecha com um toque no vazio; escrita, fica
def cartao(): return "athena-dialogo" in " ".join(janelas())
sh("""printf '%s' '{"nome":"Casa da Luisa","tipo":"wifi","nova":true,"nuncaEntrou":false,"minimo":8}' > /tmp/w.json""")
for nome, faz, i in (("mouse", lambda: clique(1500, 800), 50), ("dedo", lambda: toque(1500, 800), 52)):
    sessao("/usr/libexec/athena/athena-dialogo wifi < /tmp/w.json"); espera(4); foto(f"{i}-cartao-{nome}"); ok(cartao(), f"cartão da senha abriu ({nome})"); faz(); espera(1.5); foto(f"{i + 1}-cartao-{nome}-fora"); ok(not cartao(), f"vazio, o cartão da senha fecha com um clique fora ({nome})")
sessao("/usr/libexec/athena/athena-dialogo wifi < /tmp/w.json"); espera(4); digitar("abc"); clique(1500, 800); espera(1.2); foto("54-cartao-escrito"); ok(cartao(), "com a senha pela metade, o cartão fica"); tecla("esc"); espera(1)
# teclado na tela não existe: o campo continua recebendo as teclas depois de um toque nele
sessao("athena-notas"); espera(5); foto("60-notas"); fechar_tudo()
