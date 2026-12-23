#!/usr/bin/env python3
"""Dirige a Athena ao vivo numa máquina virtual como uma pessoa (SOMENTE TESTE): terminal pela serial, mouse e
teclado de verdade pelo QMP (mover, clicar, arrastar), prints da tela.
  dirigir.py <socket serial> <socket qmp> <pasta de saída> <roteiro.py>
O roteiro recebe: sh(cmd, limite) → (código, saída); foto(nome); mover(x, y); clique(x, y, botao); duplo(x, y);
arrastar(x0, y0, x1, y1); tecla("ctrl-shift-v"); digitar("texto"); ok(cond, texto); diz(texto); espera(s)."""
import json, re, socket, sys, time
SER, QMP, OUT, ROT = sys.argv[1:5]
W, H = 1920, 1080
rel = open(f"{OUT}/relatorio.txt", "a", buffering=1)
log = open(f"{OUT}/serial.log", "ab", buffering=0)
falhas = 0
def diz(*a):
    t = " ".join(str(x) for x in a); print(t, flush=True); rel.write(t + "\n")
def ok(c, t):
    global falhas
    if not c: falhas += 1
    diz("OK   " if c else "FALHA", t); return bool(c)
def espera(s): time.sleep(s)
def ligar(cam):
    for _ in range(120):
        try:
            s = socket.socket(socket.AF_UNIX); s.connect(cam); return s
        except OSError: time.sleep(1)
    sys.exit("sem " + cam)
# ── QMP ──
q = ligar(QMP); qf = q.makefile("rwb", buffering=0)
qf.readline()
def qmp(cmd, **a):
    qf.write(json.dumps({"execute": cmd, "arguments": a} if a else {"execute": cmd}).encode() + b"\n")
    while True:
        r = json.loads(qf.readline())
        if "return" in r or "error" in r:
            if "error" in r: diz("QMP", cmd, r["error"]["desc"])
            return r.get("return")
qmp("qmp_capabilities")
def foto(n): qmp("screendump", filename=f"{OUT}/{n}.png", format="png"); time.sleep(.3)
def ev(*e): qmp("input-send-event", events=list(e))
def eixo(n, v, m): return {"type": "abs", "data": {"axis": n, "value": int(v * 32767 / (m - 1))}}
def mover(x, y): ev(eixo("x", x, W), eixo("y", y, H)); time.sleep(.02)
def botao(b, baixo): ev({"type": "btn", "data": {"button": b, "down": baixo}}); time.sleep(.06)
def clique(x, y, b="left"): mover(x, y); time.sleep(.25); botao(b, True); botao(b, False); time.sleep(.4)
def duplo(x, y): mover(x, y); time.sleep(.25); [botao("left", v) for v in (True, False, True, False)]; time.sleep(.6)
def arrastar(x0, y0, x1, y1, meio=None, foto_no_fim=None):
    mover(x0, y0); time.sleep(.4); botao("left", True); time.sleep(.25)
    pts = [(x0, y0)] + (meio or []) + [(x1, y1)]
    for (a, b), (c, d) in zip(pts, pts[1:]):
        for i in range(1, 31): mover(a + (c - a) * i / 30, b + (d - b) * i / 30); time.sleep(.025)
    mover(x1 + 2, y1 + 1); time.sleep(.6)
    if foto_no_fim: foto(foto_no_fim)
    botao("left", False); time.sleep(1.5)
def tecla(t, s=.3):
    k = [{"type": "qcode", "data": x} for x in t.split("-")]; qmp("send-key", keys=k); time.sleep(s)
MAPA = {" ": "spc", "\n": "ret", ".": "dot", ",": "comma", "-": "minus"}
def digitar(t):
    for c in t: tecla(MAPA.get(c, c if not c.isupper() else "shift-" + c.lower()), .05)
# ── serial ──
s = ligar(SER); s.settimeout(1); buf = b""; n = 0
def ler():
    global buf
    try:
        d = s.recv(65536); buf += d; log.write(d)
    except socket.timeout: pass
def ate(p, lim):
    global buf
    fim = time.time() + lim
    while time.time() < fim:
        ler(); m = re.search(p, buf)
        if m: r = buf[:m.start()]; buf = buf[m.end():]; return m, r
    return None, buf
def mandar(t): s.sendall(t.encode() + b"\r")
def sh(cmd, limite=60):
    global n; n += 1
    log.write(f"\n>>> {cmd}\n".encode()); mandar(f"{cmd}; echo FIM_{n}_$?_")
    m, r = ate(rb"FIM_%d_(\d+)_" % n, limite)
    if not m: diz("sem resposta em", limite, "s:", cmd); mandar("\x03"); ate(rb"\$ ", 5); return 124, r.decode(errors="replace")
    ate(rb"\$ ", 5)
    return int(m[1]), re.sub(r"\x1b\[[0-9;?]*[A-Za-z]", "", r.decode(errors="replace")).replace("\r", "").strip()
for _ in range(40):
    mandar("")
    m, _r = ate(rb"login: |\$ ", 15)
    if m and b"login" in m[0]: mandar("athena"); m, _r = ate(rb"\$ ", 30)
    if m: break
else: sys.exit("não entrei pela serial")
mandar("export PS1='$ ' TERM=dumb LANG=pt_BR.UTF-8 XDG_RUNTIME_DIR=/run/user/1000 WAYLAND_DISPLAY=wayland-0 DBUS_SESSION_BUS_ADDRESS=unix:path=/run/user/1000/bus; stty -echo cols 400"); ate(rb"\$ ", 10); espera(1); ler(); buf = b""
exec(compile(open(ROT).read(), ROT, "exec"))
diz("fim:", falhas, "falha(s)")
