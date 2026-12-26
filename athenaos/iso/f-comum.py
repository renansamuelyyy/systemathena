# peças dos roteiros "f" (bloco 4)
import base64
AQ = os.path.dirname(os.path.realpath(ROT))
def por(f, d):          # (a linha do terminal não aceita mais de 4 mil letras de uma vez)
    b = base64.b64encode(open(AQ + "/" + f, "rb").read()).decode(); sh("rm -f /tmp/x.b64")
    for i in range(0, len(b), 3000): sh(f"printf %s {b[i:i+3000]} >> /tmp/x.b64")
    sh(f"base64 -d /tmp/x.b64 > {d}; chmod +x {d}")
def root(c, l=90): return sh(f"echo | sudo -S -p '' sh -c {q(c)}", l)[1]
def item(n):
    l = sh("journalctl --user -b --no-pager -o cat | grep -a 'athena-barra: itens' | tail -1")[1]; m = re.search(n + r"=(-?\d+)", l); return int(m[1]) if m else -1
def cfg(pagina, n=None, x=430, y=140, w=1060, h=760):
    sessao(f"athena-configuracoes --pagina {pagina}"); espera(6); janela("athena-configuracoes", x, y, w, h); espera(1.5)
    if n: foto(n)
def rolar(v, x=1100, y=600):
    mover(x, y); [botao("wheel-down" if v > 0 else "wheel-up", b) for _ in range(abs(v)) for b in (True, False)]; espera(.8)
