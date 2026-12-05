#!/usr/bin/env python3
"""Grava a tela da máquina virtual a 60 quadros por segundo, num vídeo (via ffmpeg).
Pede ao QEMU a imagem da tela (screendump, pelo QMP) o mais rápido que ele entrega e passa ao ffmpeg, a cada
1/60 s, a imagem mais recente (quadros que o sistema não mudou ficam repetidos, como numa tela de verdade).
No fim informa quantas imagens por segundo o QEMU entregou de fato. Para com SIGTERM/SIGINT.
uso: gravar_tela.py <socket-qmp> <saida.mkv>"""
import json, os, signal, socket, subprocess, sys, threading, time

sock, saida = sys.argv[1], sys.argv[2]
FPS = 60
TMP = "/dev/shm/athena-tela.ppm"
parar = threading.Event()
signal.signal(signal.SIGTERM, lambda *a: parar.set())
signal.signal(signal.SIGINT, lambda *a: parar.set())

s = socket.socket(socket.AF_UNIX); s.connect(sock); f = s.makefile("rw")
f.readline()


def cmd(c, a=None):
    f.write(json.dumps({"execute": c, **({"arguments": a} if a else {})}) + "\n"); f.flush()
    while True:
        r = json.loads(f.readline())
        if "return" in r or "error" in r: return r


cmd("qmp_capabilities")


def captura():
    r = cmd("screendump", {"filename": TMP, "format": "ppm"})
    if "error" in r: raise RuntimeError(r["error"])
    with open(TMP, "rb") as fh: d = fh.read()
    # P6\n<l> <a>\n255\n<pixels>
    partes = d.split(b"\n", 3)
    L, A = map(int, partes[1].split())
    return L, A, partes[3]


L, A, atual = captura()
trava = threading.Lock(); capturas = [0]
os.nice(10)                                   # a gravação nunca disputa processador com a máquina virtual
ff = subprocess.Popen(["nice", "-n", "19", "ffmpeg", "-loglevel", "error", "-y", "-f", "rawvideo", "-pix_fmt", "rgb24", "-s", f"{L}x{A}",
                       "-r", str(FPS), "-i", "-", "-c:v", "libx264", "-preset", "ultrafast", "-crf", "14", saida],
                      stdin=subprocess.PIPE)


def entregar():
    t0 = time.monotonic(); n = 0
    while not parar.is_set():
        with trava: q = atual
        try: ff.stdin.write(q)
        except BrokenPipeError: break
        n += 1
        espera = t0 + n / FPS - time.monotonic()
        if espera > 0: time.sleep(espera)
    dur = time.monotonic() - t0
    print(f"gravar_tela: {n} quadros no vídeo ({dur:.1f} s); o QEMU entregou {capturas[0]} imagens "
          f"({capturas[0] / max(dur, 1e-6):.1f} por segundo)", flush=True)


th = threading.Thread(target=entregar, daemon=True); th.start()
try:
    prox = time.monotonic()
    while not parar.is_set():
        _, _, img = captura()
        with trava: atual = img
        capturas[0] += 1
        prox += 1 / FPS                            # no máximo 60 imagens por segundo (não pesa à toa)
        espera = prox - time.monotonic()
        if espera > 0: time.sleep(espera)
        else: prox = time.monotonic()
finally:
    parar.set(); th.join(timeout=5)
    try: ff.stdin.close()
    except Exception: pass
    ff.wait()
    try: os.remove(TMP)
    except OSError: pass
