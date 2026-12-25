# atalhos de teclado e janelas
preparar()
def T(k, n, s=1.6): tecla(k); espera(s); foto(n); diz(n, k, "→", janelas())
sessao("athena-arquivos"); espera(4); sessao("athena-calculadora"); espera(3); sessao("athena-terminal"); espera(4); foto("00-tres-janelas"); diz(janelas())
T("alt-tab", "01-alt-tab")
qmp("input-send-event", events=[{"type": "key", "data": {"down": True, "key": {"type": "qcode", "data": "alt"}}}]); tecla("tab"); espera(1); foto("02-alt-tab-segurando"); tecla("tab"); espera(.5); foto("03-alt-tab-duas"); qmp("input-send-event", events=[{"type": "key", "data": {"down": False, "key": {"type": "qcode", "data": "alt"}}}]); espera(1)
for k, n in (("meta_l-left", "10-meta-esquerda"), ("meta_l-right", "11-meta-direita"), ("meta_l-up", "12-meta-cima"), ("meta_l-down", "13-meta-baixo"), ("meta_l-pgup", "14-meta-pgup"), ("meta_l-pgdn", "15-meta-pgdn"), ("f11", "16-f11"), ("f11", "17-f11-volta"),
             ("meta_l-d", "20-meta-d"), ("meta_l-d", "21-meta-d-volta"), ("meta_l-tab", "22-meta-tab"), ("esc", "23-esc"), ("meta_l-w", "24-meta-w"), ("esc", "25-esc"), ("meta_l-e", "26-meta-e"), ("meta_l-i", "27-meta-i"), ("meta_l-r", "28-meta-r"), ("esc", "28b"), ("meta_l-m", "29-meta-m"),
             ("ctrl-shift-esc", "30-ctrl-shift-esc"), ("ctrl-alt-t", "31-ctrl-alt-t"), ("meta_l-a", "32-meta-a"), ("esc", "32b"), ("meta_l-n", "33-meta-n"), ("meta_l-s", "34-meta-s"), ("esc", "34b"), ("meta_l-t", "35-meta-t"), ("esc", "35b"), ("alt-spc", "36-alt-espaco"), ("esc", "36b"), ("alt-f2", "37-alt-f2"), ("esc", "37b"), ("alt-f3", "38-alt-f3"), ("esc", "38b"),
             ("meta_l-dot", "40-meta-ponto"), ("esc", "41"), ("meta_l-v", "42-meta-v"), ("esc", "43"), ("meta_l-p", "44-meta-p"), ("esc", "45"), ("meta_l-spc", "46-meta-espaco"), ("meta_l-spc", "47-meta-espaco-volta"),
             ("volumeup", "50-volume-mais"), ("volumedown", "51-volume-menos"), ("audiomute", "52-mudo"), ("print", "53-print"), ("esc", "53b"), ("meta_l-shift-s", "54-meta-shift-s"), ("esc", "54b"), ("alt-print", "55-alt-print"), ("esc", "55b"), ("alt-f4", "60-alt-f4"), ("alt-f4", "61-alt-f4"), ("meta_l", "62-so-meta"), ("esc", "63"), ("ctrl-alt-delete", "64-ctrl-alt-del"), ("esc", "65"), ("meta_l-l", "66-bloquear")):
    T(k, n)
espera(2); tecla("ret"); espera(3); foto("67-destrancado"); fechar_tudo()
# janelas com o mouse: maximizar com dois cliques na barra, encaixar nas beiradas, sacudir, redimensionar, minimizar e voltar pela doca
sessao("athena-calculadora"); espera(3); sessao("athena-arquivos"); espera(4); janela("rquivos", 440, 200, 1040, 672)
duplo(960, 212); espera(1); foto("70-dois-cliques-na-barra"); diz(janelas()); duplo(960, 45); espera(1); foto("71-volta"); janela("rquivos", 440, 200, 1040, 672)
arrastar(1000, 212, 3, 500, foto_no_fim="72-encaixando-esquerda"); foto("73-encaixado"); diz(janelas()); arrastar(400, 45, 1000, 300); foto("74-solto"); diz(janelas())
janela("rquivos", 440, 200, 1040, 672); arrastar(1000, 212, 1917, 500); foto("75-direita"); diz(janelas()); arrastar(1500, 45, 900, 2, foto_no_fim="76-no-topo"); foto("77-topo"); diz(janelas())
janela("rquivos", 440, 200, 1040, 672); arrastar(1479, 871, 1640, 940); foto("78-redimensionado"); diz(janelas())
clique(1640 - 62, 226); espera(1); foto("79-botoes"); diz(janelas())
diz(sh("kreadconfig6 --file kglobalshortcutsrc --group plasmashell --key 'activate application launcher'; grep -vE '=none|^$' ~/.config/kglobalshortcutsrc | cut -c1-110 | head -170")[1])
