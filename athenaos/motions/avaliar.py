#!/usr/bin/env python3
"""Compara, quadro a quadro, o motion em camadas (movimento.json) com o flipbook aprovado."""
import json, sys, os
import numpy as np, cv2
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from compor import compor, premult
from alvo import quadro, geo, CNT, FPS


def params_em(mov, ms):
    f = max(0.0, ms / mov["passo_ms"]); out = {}
    for nome, peca in mov["pecas"].items():
        o = dict(mov["origens"].get(nome, {}))
        for c, a in peca.items():
            n = len(a); i = min(n - 1, int(f)); j = min(n - 1, i + 1); u = min(1.0, f - i)
            o[c] = a[i] + (a[j] - a[i]) * u
        out[nome] = o
    return out


def render96(pasta, k, enc, params, res=256):
    im = compor(pasta, params, res=res)
    m = geo(k)[0]
    kk = enc[0] / res
    M = np.float32([[kk, 0, enc[1]], [0, kk, enc[2]]])
    return cv2.warpAffine(premult(im), M, (96, 96), flags=cv2.INTER_LINEAR)[m:96 - m, m:96 - m]


def avaliar(pasta, k, mov, enc, passo=1, borda=6):
    n = CNT[k]; m = geo(k)[0]; L = 96 - 2 * m
    r0 = render96(pasta, k, enc, {}); q0 = quadro(k, 0)
    base = np.abs(r0 - q0)[borda:L - borda, borda:L - borda, :3].mean() * 255
    linhas = []
    for i in range(0, n, passo):
        r = render96(pasta, k, enc, params_em(mov, i * 1000 / FPS)); q = quadro(k, i)
        a = np.abs(r - q)[borda:L - borda, borda:L - borda, :3]
        dl = np.abs((r - r0) - (q - q0))[borda:L - borda, borda:L - borda, :3]
        linhas.append((i, a.mean() * 255, dl.mean() * 255, np.percentile(a, 99) * 255))
    return base, linhas


if __name__ == "__main__":
    k = sys.argv[1]; pasta = sys.argv[2]
    mov = json.load(open(f"movimentos/{k}.movimento.json")); enc = json.load(open(f"movimentos/{k}.json"))["encaixe"]
    base, L = avaliar(pasta, k, mov, enc, passo=int(sys.argv[3]) if len(sys.argv) > 3 else 4)
    A = np.array([l[1] for l in L]); D = np.array([l[2] for l in L])
    print(f"{k}: diferença no repouso (desenho × pacote) {base:.2f}; durante o motion: média {A.mean():.2f}, pior {A.max():.2f}"
          f" | só o movimento: média {D.mean():.2f}, pior {D.max():.2f} (quadro {L[int(D.argmax())][0]})")
