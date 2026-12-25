# a doca: clicar no ícone (fechado, minimizado, atrás, na frente, com várias janelas) e para onde a janela vai ao minimizar.
# Com a ISO guardada, roda primeiro com a doca que está nela ("antes") e depois com a do repositório ("depois").
preparar(); amostras()
diz(sh("tr '\\0' '\\n' < /proc/$(pgrep -x kwin_wayland)/environ | grep FORCE; busctl --user call org.kde.KWin /Effects org.kde.kwin.Effects isEffectLoaded s magiclamp")[1])
DOCA = "/usr/share/plasma/plasmoids/org.athena.doca/contents/ui/main.qml"
def est(c): return [w.split("|") for w in janelas() if f"|{c}|" in w]      # [título, classe, lugar, minimizada, ativa]
def lento(f): sh(f"kwriteconfig6 --notify --file kdeglobals --group KDE --key AnimationDurationFactor {f}"); espera(1.5)
def atalho(n): sh(f"busctl --user call org.kde.kglobalaccel /component/kwin org.kde.kglobalaccel.Component invokeShortcut s '{n}'")
def minis(): return sh("journalctl -b --no-pager -o cat | grep -a 'athena-doca: miniaturas' | tail -1")[1]
def n_jan(): return len([1 for w in janelas()])
def icone(i): return doca(i, 14, n_jan())
def filmar(t):      # minimiza em câmera lenta e fotografa várias vezes no caminho
    lento(12); atalho("Window Minimize")
    for k in range(9): foto(f"{t}-{k}"); espera(.05)
    espera(2.5); lento(1)
def rodada(t, valendo):
    marca = ok if valendo else (lambda c, x: diz("(antes) certo:" if c else "(antes) ERRADO:", x))
    fechar_tudo(); mover(960, 500)
    x, y = icone(7); clique(x, y); espera(4); marca(len(est("athena-calculadora")) == 1, "clicar no ícone de um app fechado abre")
    filmar(t + "1-uma-janela"); diz(minis()); j = est("athena-calculadora"); diz(j); marca(j and j[0][3] == "true", "minimizou")
    mover(960, 500); clique(*icone(7)); espera(1.5); j = est("athena-calculadora"); marca(j and j[0][3] == "false" and j[0][4] == "true", "clicar no ícone de um app minimizado traz a janela de volta"); foto(t + "2-voltou")
    clique(*icone(7)); espera(1.5); j = est("athena-calculadora"); marca(j and j[0][3] == "true", "clicar no ícone do app que está na frente minimiza"); foto(t + "3-minimizou-pelo-icone")
    clique(*icone(7)); espera(1.5)
    # outras janelas abertas: a doca cresce e as miniaturas andam
    sessao("athena-terminal"); espera(4); sessao("athena-arquivos"); espera(5); mover(960, 500)
    clique(*icone(7)); espera(1.5); j = est("athena-calculadora"); marca(j and j[0][4] == "true", "clicar no ícone de um app atrás dos outros traz ele para a frente"); foto(t + "4-na-frente")
    filmar(t + "5-tres-janelas"); diz(minis()); marca(est("athena-calculadora")[0][3] == "true", "minimizou com outras abertas")
    clique(*icone(8)); espera(1.5); filmar(t + "6-terminal"); diz(minis())
    sh("pkill -x athena-arquivos"); espera(2); clique(*icone(8)); espera(1.5); filmar(t + "6b-terminal-depois-de-fechar-outra"); diz(minis()); sessao("athena-arquivos"); espera(5)
    # várias janelas do mesmo app
    sessao("athena-terminal"); espera(4); j = est("athena-terminal"); diz(j); atalho("Window Minimize"); espera(1.5)
    clique(*icone(8)); espera(1.5); a = [w[4] for w in est("athena-terminal")]; marca("true" in a, "duas janelas minimizadas: o ícone traz uma"); foto(t + "7-duas-janelas")
    clique(*icone(8)); espera(1.5); b = [w[4] for w in est("athena-terminal")]; diz(a, b); marca("true" in b and a != b, "e o clique seguinte traz a outra")
    # arrastar para mudar a ordem não conta como clique
    if valendo:
        antes = [w[3:] for w in est("athena-terminal")]; x, y = icone(8); arrastar(x, y, x + 134, y); foto(t + "8-reordenado"); marca([w[3:] for w in est("athena-terminal")] == antes, "arrastar um ícone só muda a ordem"); x, y = icone(10); arrastar(x, y, x - 134, y)
    # passar o mouse na miniatura (ela cresce), minimizar por ela
    m = re.findall(r"(\d+):\S*athena-calculadora", minis())
    if m: clique(int(m[0]), 1040); espera(2); foto(t + "9-pela-miniatura"); diz(est("athena-calculadora"))
    fechar_tudo(); espera(2); foto(t + "10-tudo-fechado")
nova = sh(f"cmp -s ~/A/.doca-main.qml {DOCA}")[0] == 0
if not nova:
    rodada("antes-", False)
    diz(sh(f"echo | sudo -S -p '' cp ~/A/.doca-main.qml {DOCA}; rm -rf ~/.cache/plasmashell/qmlcache ~/.cache/qmlcache; systemctl --user restart plasma-plasmashell")[1]); espera(12); ok(sh("pgrep -x plasmashell")[0] == 0, "a doca nova entrou")
rodada("depois-", True)
diz(erros())
