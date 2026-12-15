#!/usr/bin/env python3
# Conversa com a Athena ao vivo pela porta serial da máquina virtual (SOMENTE TESTE).
#   serial.py <socket> <registro> <arquivo de comandos> [<monitor do QEMU> <pasta dos prints>]
# Entra como "athena" (sem senha) e roda cada linha do arquivo; cada comando termina quando aparece o marcador.
# Uma linha "#espera N" só espera N segundos.
import socket, sys, time, re

caminho, registro, comandos = sys.argv[1], sys.argv[2], sys.argv[3]
monitor = sys.argv[4] if len(sys.argv) > 4 else None
pasta = sys.argv[5] if len(sys.argv) > 5 else "."

def foto(nome):  # "#foto <nome>": print da tela pelo monitor do QEMU
    m = socket.socket(socket.AF_UNIX); m.connect(monitor)
    m.sendall(f"screendump {pasta}/{nome}.png -f png\n".encode()); time.sleep(1); m.close()
log = open(registro, "ab", buffering=0)
s = None
for _ in range(120):
    try:
        s = socket.socket(socket.AF_UNIX); s.connect(caminho); break
    except OSError:
        time.sleep(1)
s.settimeout(1)
buf = b""

def ler():
    global buf
    try:
        d = s.recv(65536)
        if d: buf += d; log.write(d)
    except socket.timeout:
        pass

def esperar(padrao, limite):
    global buf
    fim = time.time() + limite
    while time.time() < fim:
        ler()
        m = re.search(padrao, buf)
        if m:
            buf = buf[m.end():]
            return True
    return False

def mandar(t):
    s.sendall(t.encode() + b"\r")

# entrar
ok = False
for tentativa in range(40):
    mandar("")
    if esperar(rb"login: ", 15):
        mandar("athena")
        if esperar(rb"\$ ", 30):
            ok = True
            break
if not ok:
    print("SERIAL: não consegui entrar"); sys.exit(1)
mandar("export PS1='$ ' TERM=dumb LANG=C.UTF-8; stty -echo cols 250")
esperar(rb"\$ ", 10)
n = 0
for linha in open(comandos):
    linha = linha.rstrip("\n")
    if not linha.strip(): continue
    if linha.startswith("#espera"):
        time.sleep(int(linha.split()[1])); continue
    if linha.startswith("#foto"):
        if monitor: foto(linha.split()[1])
        continue
    n += 1
    marca = f"FIM_DO_COMANDO_{n}"
    log.write(f"\n>>> {linha}\n".encode())
    mandar(f"{linha}; echo {marca} $?")
    if not esperar(marca.encode() + rb" (\d+)", 3600):
        print(f"SERIAL: o comando {n} não terminou: {linha}"); sys.exit(1)
print("SERIAL: comandos rodados", n)
