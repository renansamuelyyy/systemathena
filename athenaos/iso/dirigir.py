#!/usr/bin/env python3
"""Dirige a Athena ao vivo numa máquina virtual como uma pessoa (SOMENTE TESTE): terminal pela serial, mouse e
teclado de verdade pelo QMP (mover, clicar, arrastar), prints da tela.
  dirigir.py <socket serial> <socket qmp> <pasta de saída> <roteiro.py>
O roteiro recebe: sh(cmd, limite) → (código, saída); foto(nome); mover(x, y); clique(x, y, botao); duplo(x, y);
arrastar(x0, y0, x1, y1); tecla("ctrl-shift-v"); digitar("texto"); ok(cond, texto); diz(texto); espera(s)."""
import json, os, re, socket, sys, time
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
MAPA = {" ": "spc", "\n": "ret", ".": "dot", ",": "comma", "-": "minus", "_": "shift-minus", "=": "equal", "+": "shift-equal",
        "/": "ro", "?": "shift-ro", ";": "slash", ":": "shift-slash", "ç": "semicolon", "@": "shift-2"}   # (teclado ABNT2)
def digitar(t):
    for c in t: tecla(MAPA.get(c, c if not c.isupper() else "shift-" + c.lower()), .05)
# toque na tela (só com QEMU_EXTRA="-device virtio-multitouch-pci"): um dedo ou vários, cada um numa vaga
_id = 0
def _mtt(tipo, vaga, ident, eixo_="x", v=0): return {"type": "mtt", "data": {"type": tipo, "slot": vaga, "tracking-id": ident, "axis": eixo_, "value": int(v)}}
def dedo(x, y, vaga=0, novo=True):
    global _id
    if novo: _id += 1
    e = [_mtt("begin" if novo else "update", vaga, _id)] + ([{"type": "btn", "data": {"button": "touch", "down": True}}] if novo and vaga == 0 else [])
    ev(*e, _mtt("data", vaga, _id, "x", x * 32767 / (W - 1)), _mtt("data", vaga, _id, "y", y * 32767 / (H - 1)))
def solta(vaga=0): ev(_mtt("end", vaga, -1), *([{"type": "btn", "data": {"button": "touch", "down": False}}] if vaga == 0 else []))
def toque(x, y, dura=.08): dedo(x, y); time.sleep(dura); solta(); time.sleep(.4)
def desliza(x0, y0, x1, y1, passos=14):
    dedo(x0, y0); time.sleep(.05)
    for i in range(1, passos + 1): dedo(x0 + (x1 - x0) * i / passos, y0 + (y1 - y0) * i / passos, novo=False); time.sleep(.02)
    solta(); time.sleep(.6)
# a tela em números, para comparar: quanto dela mudou (0 a 1) entre duas fotos, num pedaço
def quadro():
    qmp("screendump", filename="/tmp/quadro.ppm", format="ppm"); time.sleep(.2); d = open("/tmp/quadro.ppm", "rb").read()
    m = re.match(rb"P6\s+(\d+)\s+(\d+)\s+255\s", d); return int(m[1]), int(m[2]), d[m.end():]
def mudou(a, b, x0=0, y0=32, x1=W, y1=H):
    w, h, p = a; _, _, r = b; n = t = 0
    for y in range(y0, min(y1, h), 6):
        for x in range(x0, min(x1, w), 6):
            i = (y * w + x) * 3; t += 1; n += sum(abs(p[i + k] - r[i + k]) for k in range(3)) > 40
    return n / max(1, t)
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
SENHA = os.environ.get("SENHA_PEN", "")
if SENHA:   # pendrive que guarda: a tela de destrancar pede a senha
    espera(int(os.environ.get("ESPERA_SENHA", "38"))); foto("00-destrancar")
    for i, e in enumerate(os.environ.get("SENHAS_ERRADAS", "").split()): digitar(e); tecla("ret"); espera(9); foto(f"00-errada-{i + 1}")       # errou: tem que pedir de novo
    digitar(SENHA); espera(1); foto("00-digitada"); tecla("ret"); espera(20); foto("00-destrancado")
for _ in range(40):
    mandar("")
    m, _r = ate(rb"login: |\$ ", 15)
    if m and b"login" in m[0]: mandar("athena"); m, _r = ate(rb"\$ ", 30)
    if m: break
else: sys.exit("não entrei pela serial")
mandar("export PS1='$ ' TERM=dumb LANG=pt_BR.UTF-8 XDG_RUNTIME_DIR=/run/user/1000 WAYLAND_DISPLAY=wayland-0 DBUS_SESSION_BUS_ADDRESS=unix:path=/run/user/1000/bus; stty -echo cols 400"); ate(rb"\$ ", 10); espera(1); ler(); buf = b""
# ── ajudas ──
def posicoes():  # onde está cada ícone da área de trabalho: nome → (x, y) do centro dele na tela
    r = sh("grep -h '^positions=' ~/.config/plasma-org.kde.plasma.desktop-appletsrc | tail -1 | cut -d= -f2-")[1].replace("\\\\", "\\")
    try: d = json.loads(r).get("1920x1080") or []
    except ValueError: diz("posições:", r[:300]); return {}
    return {d[i].split("/")[-1]: (1896 - 96 * int(d[i + 1]) - 48, 48 + 104 * int(d[i + 2]) + 36) for i in range(2, len(d) - 2, 3)}
desligado = False
def desligar():
    global desligado; desligado = True
    mandar("sudo -n systemctl poweroff || (echo | sudo -S -p '' systemctl poweroff)"); time.sleep(25)
def sessao(cmd):  # abre um programa como o menu de apps abre (dentro da sessão da pessoa)
    return sh(f"systemd-run --user --collect --quiet -E XDG_SESSION_TYPE=wayland bash -c {json.dumps(cmd, ensure_ascii=False)}", 30)
def janela(classe, x, y, w, h):  # põe a janela de um app num lugar certo (pelo próprio KWin)
    js = ("workspace.windowList().forEach(function(j){if(String(j.resourceClass).indexOf('%s')>=0){"
          "j.setMaximize(false,false);j.frameGeometry={x:%d,y:%d,width:%d,height:%d};workspace.activeWindow=j;}})" % (classe, x, y, w, h))
    nome = f"t{int(time.time()*1000)}"
    c, r = sh(f"printf '%s' \"{js}\" > /tmp/{nome}.js; busctl --user call org.kde.KWin /Scripting org.kde.kwin.Scripting loadScript ss /tmp/{nome}.js {nome}")
    i = r.split()[-1] if r else "0"
    sh(f"busctl --user call org.kde.KWin /Scripting/Script{i} org.kde.kwin.Script run"); espera(1)
def doca(i, n=14, janelas=0):  # centro do ícone i da doca, com n ícones e as miniaturas das janelas abertas
    w = n * 52 + (n - 1) * 15 + janelas * 83 + (16 if janelas else 0)
    return int((W - w) / 2 + 26 + i * 67 + (janelas * 83 + 16 if janelas and i >= n - 2 else 0)), 1030
def escala_100():  # a tela da máquina virtual entra em 105%; no PC do Renan é 100%
    o = sh("kscreen-doctor -o 2>/dev/null | sed 's/\\x1b\\[[0-9;]*m//g' | awk '/^Output:/{print $3; exit}'")[1].strip()
    sh(f"kscreen-doctor output.{o}.scale.1"); espera(6)
def q(t):
    import shlex; return shlex.quote(t)
def copiar_texto(t):  # põe um texto na área de transferência
    sh(f"busctl --user call org.athena.Doca /org/athena/Copiados org.athena.Copiados ColocarTexto s {q(t)}"); espera(.6)
def colar(t): copiar_texto(t); tecla("ctrl-v"); espera(.5)
KW = "busctl --user call org.kde.kwalletd6 /modules/kwalletd6 org.kde.KWallet"
def cofre(grava=None):  # guarda (ou lê) um login no cofre que o Chrome, o Brave e o Spotify usam; devolve o que está lá
    if grava: sh(f"H=$({KW} open sxs kdewallet 0 teste | cut -d' ' -f2); {KW} createFolder iss $H Teste teste; {KW} writePassword issss $H Teste login {grava} teste; {KW} sync is $H teste")
    return sh(f"H=$({KW} open sxs kdewallet 0 teste | cut -d' ' -f2); {KW} readPassword isss $H Teste login teste")[1]
def acorda(): mover(900, 60); mover(960, 62); espera(.4)
def janelas():  # título | classe | x,y,larg,alt | minimizada | maximizada de cada janela aberta
    m = f"J{int(time.time()*1000)}"
    js = "workspace.windowList().forEach(function(j){if((j.normalWindow||j.dialog)&&!(j.resourceClass=='plasmashell'&&j.caption==''))console.warn('%s|'+j.caption+'|'+j.resourceClass+'|'+Math.round(j.x)+','+Math.round(j.y)+','+Math.round(j.width)+','+Math.round(j.height)+'|'+j.minimized+'|'+j.active)})" % m
    sh(f"printf '%s' {q(js)} > /tmp/{m}.js"); c, r = sh(f"busctl --user call org.kde.KWin /Scripting org.kde.kwin.Scripting loadScript ss /tmp/{m}.js {m}")
    sh(f"busctl --user call org.kde.KWin /Scripting/Script{r.split()[-1] if r else 0} org.kde.kwin.Script run"); espera(.6)
    return [l.split(m + "|")[1] for l in sh(f"journalctl -b --no-pager -o cat | grep -a {q(m + '|')} | tail -40")[1].splitlines() if m + "|" in l]
def erros(desde="-10min"):  # quedas e erros de interface
    return sh(f"journalctl -b --no-pager -o short --since={q(desde)} | grep -aiE 'segfault|dumped core|killed by|SIGSEGV|SIGABRT|TypeError|ReferenceError|is not a function|earlyoom.*sending|cannot open|No such file' | grep -avE 'usbguard|pam_|COMMAND=' | cut -c1-260 | sort | uniq -c | sort -rn | head -25")[1]
def fechar_tudo():
    js = "workspace.windowList().forEach(function(j){if((j.normalWindow||j.dialog)&&!(j.resourceClass=='plasmashell'&&j.caption==''))j.closeWindow()})"
    m = f"F{int(time.time()*1000)}"; sh(f"printf '%s' {q(js)} > /tmp/{m}.js"); c, r = sh(f"busctl --user call org.kde.KWin /Scripting org.kde.kwin.Scripting loadScript ss /tmp/{m}.js {m}")
    sh(f"busctl --user call org.kde.KWin /Scripting/Script{r.split()[-1] if r else 0} org.kde.kwin.Script run"); espera(2)
def menu_apps(): clique(24, 15); espera(2.5)
def procurar_no_menu(t, n):  # abre o menu de apps, digita e fotografa o que aparece
    menu_apps(); digitar(t); espera(1.5); foto(n); tecla("esc"); tecla("esc"); espera(1)
def baixar(url, dest, limite=400):
    py = "import urllib.request as u,sys,shutil;r=u.urlopen(u.Request(sys.argv[1],headers={'User-Agent':'Mozilla/5.0 (X11; Linux x86_64)'}),timeout=60);shutil.copyfileobj(r,open(sys.argv[2],'wb'))"
    c, r = sh(f"python3 -c {q(py)} {q(url)} {dest} && ls -la {dest}", limite); diz("baixado:", r[-200:]); return c == 0
def plugar(img="/tmp/amostras.img"):  # espeta o pendrive de amostras com a Athena ligada
    qmp("blockdev-add", **{"driver": "raw", "node-name": "am", "file": {"driver": "file", "filename": img}})
    qmp("device_add", driver="usb-storage", id="amdev", bus="x.0", drive="am", removable=True); espera(6)
def amostras():  # espeta o pendrive, clica em "Liberar" no aviso e deixa as amostras em ~/A
    plugar(); espera(3); foto("00-aviso-do-pendrive"); clique(1652, 139); espera(6); foto("00-pendrive-liberado")
    diz(sh("mkdir -p ~/A; p=$(lsblk -rno NAME,LABEL | awk '/PEN/{print $1; exit}'); echo | sudo -S -p '' sh -c \"mkdir -p /mnt/am; mount -o uid=1000 /dev/$p /mnt/am\"; cp -r /mnt/am/Amostras/. ~/A/; ls /mnt/am; echo | sudo -S -p '' umount /mnt/am", 60)[1])
    r = sh("ls ~/A | wc -l; lsblk -o NAME,LABEL,FSTYPE,MOUNTPOINT | grep -i pen")[1]; diz("amostras:", r); return r.split()[0] not in ("0",)
def tirar(): qmp("device_del", id="amdev"); espera(2); qmp("blockdev-del", **{"node-name": "am"})
def existe(p): return sh(f"[ -e {p} ]")[0] == 0
def preparar():  # espera a área de trabalho, tela em 100%, amostras em ~/Amostras
    espera(45); escala_100()
try: exec(compile(open(ROT).read(), ROT, "exec"), dict(globals()))  # as variáveis do roteiro não mexem nas daqui
except Exception as e:
    import traceback; diz("FALHA o roteiro parou:", traceback.format_exc()[-900:]); falhas += 1
if not desligado: diz("quedas e erros:\n" + erros("-3h"))
if not desligado:   # a doca tem que estar com todos os ícones desenhados, seja qual for o roteiro
    v = sh("journalctl -b -o cat | grep -a 'ícone sem desenho' | sort | uniq -c | head -20")[1].strip()
    if v: diz("FALHA doca com ícone sem desenho:\n" + v); falhas += 1
diz("fim:", falhas, "falha(s)")
