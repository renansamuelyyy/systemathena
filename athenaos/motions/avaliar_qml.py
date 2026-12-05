#!/usr/bin/env python3
"""Quadros desenhados pelo QML de verdade (CI) × flipbook aprovado, no mesmo encaixe do pacote."""
import sys, json, glob
import numpy as np, cv2
from PIL import Image
sys.path.insert(0, '/home/claude/systemathena/athenaos/motions')
from alvo import quadro, geo, FPS

def para_pacote(img96, enc):
    k = enc[0] / 96
    M = np.float32([[k, 0, enc[1]], [0, k, enc[2]]])
    return cv2.warpAffine(img96, M, (96, 96), flags=cv2.INTER_LINEAR)

def avaliar(k, pasta, borda=6):
    enc = json.load(open(f'movimentos/{k}.json'))["encaixe"]
    m = geo(k)[0]; L = 96 - 2 * m
    fs = sorted(glob.glob(f'{pasta}/{k}/*.png'), key=lambda f: float(f.split('-')[-1][:-4]))
    ler = lambda f: np.asarray(Image.open(f).convert('RGBA')).astype(np.float32) / 255
    r0 = para_pacote(ler(fs[0]), enc)[m:96 - m, m:96 - m]; q0 = quadro(k, 0)
    out = []
    for f in fs:
        ms = float(f.split('-')[-1][:-4]); i = round(ms * FPS / 1000)
        r = para_pacote(ler(f), enc)[m:96 - m, m:96 - m]; q = quadro(k, i)
        a = np.abs(r - q)[borda:L - borda, borda:L - borda, :3].mean() * 255
        dl = np.abs((r - r0) - (q - q0))[borda:L - borda, borda:L - borda, :3].mean() * 255
        out.append((i, a, dl))
    A = np.array([o[1] for o in out]); D = np.array([o[2] for o in out])
    print(f"{k} (QML): repouso {out[0][1]:.2f} | motion média {A.mean():.2f} pior {A.max():.2f} | só o movimento média {D.mean():.2f} pior {D.max():.2f}")

if __name__ == "__main__":
    for k in sys.argv[2:]:
        avaliar(k, sys.argv[1])
