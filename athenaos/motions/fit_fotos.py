#!/usr/bin/env python3
"""Ajuste do Fotos: as seis pétalas nascem uma da outra (vermelha primeiro, depois laranja, amarela, verde,
azul e roxa) e crescem até a flor. O rastreio genérico se perde no começo porque uma pétala invisível não dá
pista de onde está. Aqui cada pétala é achada pela própria cor em cada quadro do motion aprovado (centro,
tamanho e força da cor), isso serve de ponto de partida, e o renderizador de verdade refina.
uso: fit_fotos.py"""
import sys, json, colorsys, numpy as np
sys.path.insert(0, '/home/claude/systemathena/athenaos/motions')
import ajustar as AJ
from alvo import CNT, quadro, geo
from fit import MODELOS, P
from scipy.optimize import minimize
from multiprocessing import Pool

AJ.RES = 128
k = "fotos"; pasta = P + k
modelo = MODELOS[k]
arq = '/home/claude/systemathena/athenaos/motions/movimentos/fotos.json'
enc = json.load(open(arq))["encaixe"]
m = geo(k)[0]
CORES = ["#FF1F3D", "#FF8A00", "#FFD600", "#00E05A", "#0A6CFF", "#B620FF"]
MATIZ = [colorsys.rgb_to_hsv(*(int(c[i:i + 2], 16) / 255 for i in (1, 3, 5)))[0] for c in CORES]
REP = 300


def achar(i):
    """centro (unidades do desenho), massa e força de cor de cada pétala no quadro i do pacote"""
    q = quadro(k, i)
    a = np.clip(q[..., 3:4], 1e-4, 1); rgb = np.clip(q[..., :3] / a, 0, 1)
    mx = rgb.max(-1); mn = rgb.min(-1); sat = np.where(mx > 0, (mx - mn) / np.maximum(mx, 1e-4), 0)
    r, g, b = rgb[..., 0], rgb[..., 1], rgb[..., 2]
    d = np.maximum(mx - mn, 1e-4)
    h = np.where(mx == r, ((g - b) / d) % 6, np.where(mx == g, (b - r) / d + 2, (r - g) / d + 4)) / 6
    yy, xx = np.mgrid[0:h.shape[0], 0:h.shape[1]]
    X = (xx + m + .5 - enc[1]) * 1024 / enc[0]; Y = (yy + m + .5 - enc[2]) * 1024 / enc[0]
    out = []
    for mt in MATIZ:
        dh = np.minimum(np.abs(h - mt), 1 - np.abs(h - mt))
        w = np.exp(-(dh / 0.035) ** 2) * np.clip((sat - .15) / .5, 0, 1)
        M = w.sum()
        if M < 1e-3:
            out.append((None, None, 0.0, 0.0)); continue
        out.append(((X * w).sum() / M, (Y * w).sum() / M, float(M), float((sat * w).sum() / M)))
    return out


rep = achar(REP)


def inicio(i):
    x = []
    for n, ent in enumerate(modelo):
        o = np.array([ent[2]["ox"], ent[2]["oy"]])
        cx, cy, M, s = achar(i)[n]
        r0 = rep[n]
        if cx is None or M < 0.004 * r0[2]:
            x += [0, 0, .3, .3, 0]; continue
        e = float(np.clip(np.sqrt(M / r0[2]), .08, 1.8))
        t = np.array([cx, cy]) - o - e * (np.array(r0[:2]) - o)
        x += [float(t[0]), float(t[1]), e, e, float(np.clip(s / max(r0[3], 1e-3), .05, 1))]
    return np.array(x)


def resolver(i):
    q = quadro(k, i)
    # comparação direta: no começo a flor do pacote ainda não existe, e "a mudança desde o repouso" carregaria
    # as diferenças de desenho da flor inteira (o ajuste inventava pétalas gigantes para compensar)
    f = lambda v: AJ.custo_quadro(pasta, k, enc, modelo, v, q, delta=False)
    b = [((.02, 1.6) if c in ("sx", "sy") else (-420, 420) if c in ("tx", "ty") else lim) for c, lim in zip([c for e in modelo for c in e[1]], AJ.limites(modelo))]
    x0 = inicio(i)
    r = minimize(f, x0, method="Powell", bounds=b, options={"xtol": 1e-2, "ftol": 1e-4, "maxfev": 5000})
    c0 = f(x0)
    v, c = (r.x, r.fun) if r.fun < c0 else (x0, c0)
    return i, (list(map(float, v)), float(c))


if __name__ == '__main__':
    qs = list(range(0, CNT[k], 3))
    if qs[-1] != CNT[k] - 1: qs.append(CNT[k] - 1)
    if len(sys.argv) > 1: qs = [int(a) for a in sys.argv[1:]]
    with Pool(2) as p:
        res = dict(p.map(resolver, qs))
    d = json.load(open(arq))
    if len(sys.argv) == 1:
        d["quadros"] = {str(i): res[i] for i in sorted(res)}
        json.dump(d, open(arq, 'w'))
    json.dump({str(i): res[i] for i in res}, open("/tmp/fotos_teste.json", "w"))
    antigo = json.load(open(arq))["quadros"]
    for i in sorted(res):
        print(i, round(res[i][1], 2), "(antes", round(antigo.get(str(i), [0, -1])[1], 2), ")", [round(x, 2) for x in res[i][0][4::5]])
    print('fim', np.mean([v[1] for v in res.values()]))
