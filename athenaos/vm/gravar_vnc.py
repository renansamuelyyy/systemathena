#!/usr/bin/env python3
"""Grava a tela da máquina virtual pelo VNC do QEMU, a 30 quadros por segundo, num vídeo (via ffmpeg).
Um cliente VNC mínimo (protocolo RFB 3.8, pixels crus): recebe os pedaços da tela que mudam, mantém a tela
inteira em memória e entrega um quadro ao ffmpeg a cada 1/30 s, no tempo real. Para com SIGTERM/SIGINT.
uso: gravar_vnc.py <host> <porta> <saida.mkv>"""
import signal, socket, struct, subprocess, sys, threading, time

host, porta, saida = sys.argv[1], int(sys.argv[2]), sys.argv[3]
FPS = 30
parar = threading.Event()
signal.signal(signal.SIGTERM, lambda *a: parar.set())
signal.signal(signal.SIGINT, lambda *a: parar.set())

s = socket.create_connection((host, porta))
s.setsockopt(socket.IPPROTO_TCP, socket.TCP_NODELAY, 1)


def ler(n):
    b = bytearray(n); v = memoryview(b); i = 0
    while i < n:
        k = s.recv_into(v[i:], n - i)
        if not k: raise EOFError("o VNC fechou")
        i += k
    return b


versao = ler(12)
s.sendall(b"RFB 003.008\n")
tipos = ler(ler(1)[0])
if 1 not in tipos: sys.exit(f"VNC sem acesso livre: {list(tipos)}")
s.sendall(b"\x01")
if struct.unpack(">I", ler(4))[0] != 0: sys.exit("VNC recusou")
s.sendall(b"\x01")                                    # tela compartilhada
L, A = struct.unpack(">HH", ler(4)); ler(16); ler(struct.unpack(">I", ler(4))[0])
# 32 bits por pixel, na memória B G R x (o "bgr0" do ffmpeg)
s.sendall(struct.pack(">BxxxBBBBHHHBBBxxx", 0, 32, 24, 0, 1, 255, 255, 255, 16, 8, 0))
s.sendall(struct.pack(">BxHi", 2, 1, 0))             # só pixels crus
tela = bytearray(L * A * 4); trava = threading.Lock()
pedir = lambda inc: s.sendall(struct.pack(">BBHHHH", 3, inc, 0, 0, L, A))
pedir(0)

ff = subprocess.Popen(["ffmpeg", "-loglevel", "error", "-y", "-f", "rawvideo", "-pix_fmt", "bgr0", "-s", f"{L}x{A}",
                       "-r", str(FPS), "-i", "-", "-c:v", "libx264", "-preset", "ultrafast", "-crf", "14", saida],
                      stdin=subprocess.PIPE)


def entregar():
    t0 = time.monotonic(); n = 0
    while not parar.is_set():
        with trava: q = bytes(tela)
        try: ff.stdin.write(q)
        except BrokenPipeError: break
        n += 1
        espera = t0 + n / FPS - time.monotonic()
        if espera > 0: time.sleep(espera)
    print(f"gravar_vnc: {n} quadros ({n / FPS:.1f} s)", flush=True)


th = threading.Thread(target=entregar, daemon=True); th.start()
s.settimeout(1.0)
try:
    while not parar.is_set():
        try: tipo = ler(1)[0]
        except socket.timeout: continue
        s.settimeout(None)
        if tipo == 0:
            ler(1); nr = struct.unpack(">H", ler(2))[0]
            for _ in range(nr):
                x, y, w, h, enc = struct.unpack(">HHHHi", ler(12))
                if enc != 0: sys.exit(f"codificação inesperada {enc}")
                dados = ler(w * h * 4); lin = w * 4
                with trava:
                    for r in range(h):
                        o = ((y + r) * L + x) * 4
                        tela[o:o + lin] = dados[r * lin:(r + 1) * lin]
            pedir(1)
        elif tipo == 2: pass                                   # sino
        elif tipo == 3: ler(3); ler(struct.unpack(">I", ler(4))[0])   # área de transferência
        else: sys.exit(f"mensagem inesperada {tipo}")
        s.settimeout(1.0)
finally:
    parar.set(); th.join(timeout=5)
    try: ff.stdin.close()
    except Exception: pass
    ff.wait()
