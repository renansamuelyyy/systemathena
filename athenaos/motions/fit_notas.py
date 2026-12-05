#!/usr/bin/env python3
"""Ajuste do Notas: o lápis levanta, deita apontando para a esquerda, vai ao começo da linha, escreve o
rabisco da esquerda para a direita e volta ao lugar. Um lápis só (o mesmo desenho, girando).
Em cada quadro do motion aprovado o lápis é achado pela cor (borracha rosa e corpo creme): isso dá o giro e a
posição de partida; o renderizador de verdade refina. Quando a borracha sai do ícone, parte do quadro vizinho.
uso: fit_notas.py"""
import sys, json, math, numpy as np
sys.path.insert(0, '/home/claude/systemathena/athenaos/motions')
import ajustar as AJ
from alvo import CNT, quadro, geo
from fit import MODELOS, P
from scipy.optimize import minimize
from multiprocessing import Pool

AJ.RES = 128
k = "notas"; pasta = P + k
modelo = MODELOS[k]          # lápis: tx, ty, rot | rabisco: rx, op
arq = '/home/claude/systemathena/athenaos/motions/movimentos/notas.json'
enc = json.load(open(arq))["encaixe"]
m = geo(k)[0]
O = np.array([560.0, 610.0])


def achar(i):
    q = quadro(k, i); a = np.clip(q[..., 3:4], 1e-4, 1); rgb = np.clip(q[..., :3] / a, 0, 1)
    r, g, b = rgb[..., 0], rgb[..., 1], rgb[..., 2]
    mx = rgb.max(-1); mn = rgb.min(-1); s = (mx - mn) / np.maximum(mx, 1e-4)
    yy, xx = np.mgrid[0:q.shape[0], 0:q.shape[1]]
    X = (xx + m + .5 - enc[1]) * 1024 / enc[0]; Y = (yy + m + .5 - enc[2]) * 1024 / enc[0]
    rosa = (r > .8) & (r - g > .2) & (b > g) & (Y > 320)
    creme = (r > .85) & (g > .8) & (b < .85) & (r - b > .08) & (s < .45) & (Y > 330)
    if rosa.sum() < 60 or creme.sum() < 200:
        return None
    E = np.array([X[rosa].mean(), Y[rosa].mean()]); B = np.array([X[creme].mean(), Y[creme].mean()])
    return E, B


E0, B0 = achar(0)
A0 = math.degrees(math.atan2(*(B0 - E0)[::-1]))


def inicio(i, rx):
    e = achar(i)
    if e is None:
        return None
    E, B = e
    rot = math.degrees(math.atan2(*(B - E)[::-1])) - A0
    rot = (rot + 180) % 360 - 180
    c, s_ = math.cos(math.radians(rot)), math.sin(math.radians(rot))
    R = np.array([[c, -s_], [s_, c]])
    t = E - O - R @ (E0 - O)
    return [float(t[0]), float(t[1]), rot]


def resolver(i, prev):
    q = quadro(k, i)
    f = lambda v: AJ.custo_quadro(pasta, k, enc, modelo, v, q)
    cands = []
    if prev is not None:
        cands.append(np.array(prev))
    for rx in (180, 260, 340, 420, 500, 580, 1024):
        for op in (0, 1):
            ini = inicio(i, rx)
            if ini is not None:
                cands.append(np.array(ini + [rx, op]))
            if prev is not None:
                cands.append(np.array(list(prev[:3]) + [rx, op]))
    x0 = min(cands, key=f)
    r = minimize(f, x0, method="Powell", bounds=AJ.limites(modelo), options={"xtol": 1e-2, "ftol": 1e-4, "maxfev": 4000})
    c0 = f(x0)
    return (r.x, r.fun) if r.fun < c0 else (x0, c0)


def parte(qs):
    out = {}; prev = list(AJ.repouso(modelo))
    for i in qs:
        v, c = resolver(i, prev)
        # o giro segue o quadro anterior (sem pular uma volta inteira)
        while v[2] - prev[2] > 180: v[2] -= 360
        while v[2] - prev[2] < -180: v[2] += 360
        out[i] = (list(map(float, v)), float(c)); prev = list(v)
        print(f"  notas quadro {i}: dif {c:.2f} {[round(x, 1) for x in v]}", flush=True)
    return out


if __name__ == '__main__':
    n = CNT[k]; meio = int(sys.argv[1]) if len(sys.argv) > 1 else 300
    ida = list(range(0, meio, 3)); volta = list(range(n - 1, meio - 1, -3))
    with Pool(2) as p:
        a, b = p.map(parte, [ida, volta])
    res = {**a, **b}
    d = json.load(open(arq))
    d["modelo"] = modelo; d["quadros"] = {str(i): res[i] for i in sorted(res)}
    json.dump(d, open(arq, 'w'))
    print('fim', np.mean([v[1] for v in res.values()]))
