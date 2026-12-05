#!/usr/bin/env python3
"""Ajuste do Música: o disco é redondo e igual em todo ângulo, então o giro aparece só nos reflexos.
Cada reflexo (dois brancos e um avermelhado) gira e acende por conta própria; num quadro o reflexo pode estar
em qualquer ângulo, então o ângulo é procurado numa grade inteira (não só perto do quadro anterior) e o
renderizador de verdade refina tudo junto com a nota.
uso: fit_musica.py [meio]"""
import sys, json, numpy as np
sys.path.insert(0, '/home/claude/systemathena/athenaos/motions')
import ajustar as AJ
from alvo import CNT, quadro
from fit import MODELOS, P
from scipy.optimize import minimize
from multiprocessing import Pool

AJ.RES = 128
k = "musica"; pasta = P + k
modelo = MODELOS[k]   # reflexo_a rot op | reflexo_b rot op | reflexo_r rot op | nota tx ty rot sx sy
arq = '/home/claude/systemathena/athenaos/motions/movimentos/musica.json'
d0 = json.load(open(arq))
enc = d0["encaixe"]
ANTIGO = {int(i): v[0] for i, v in d0["quadros"].items()}   # ajuste anterior: a nota já estava boa


def nota_antiga(i):
    js = sorted(ANTIGO, key=lambda j: abs(j - i))
    v = ANTIGO[js[0]]
    return list(v[-5:])


def resolver(i, prev):
    q = quadro(k, i)
    f = lambda v: AJ.custo_quadro(pasta, k, enc, modelo, np.asarray(v), q)
    x = np.array(prev, float)
    x[6:] = min([x[6:], np.array(nota_antiga(i))], key=lambda nv: f(np.r_[x[:6], nv]))
    for _ in range(2):          # cada reflexo: ângulo em toda a volta × força
        for j in (0, 2, 4):
            best = (f(x), x[j], x[j + 1])
            for rot in np.arange(-180, 180, 8) + x[j]:
                for op in (0.0, 0.5, 1.0):
                    y = x.copy(); y[j] = rot; y[j + 1] = op
                    c = f(y)
                    if c < best[0]: best = (c, rot, op)
            x[j], x[j + 1] = best[1], best[2]
    r = minimize(f, x, method="Powell", bounds=AJ.limites(modelo), options={"xtol": 1e-2, "ftol": 1e-4, "maxfev": 3000})
    return (r.x, r.fun) if r.fun < f(x) else (x, f(x))


def parte(qs):
    out = {}; prev = list(AJ.repouso(modelo))
    for i in qs:
        v, c = resolver(i, prev)
        out[i] = (list(map(float, v)), float(c)); prev = list(v)
        print(f"  musica quadro {i}: dif {c:.2f} {[round(float(x), 1) for x in v]}", flush=True)
    return out


if __name__ == '__main__':
    n = CNT[k]; meio = int(sys.argv[1]) if len(sys.argv) > 1 else 270
    ida = list(range(0, meio, 3)); volta = list(range(n - 1, meio - 1, -3))
    with Pool(2) as p:
        a, b = p.map(parte, [ida, volta])
    res = {**a, **b}
    d = json.load(open(arq))
    d["modelo"] = modelo; d["quadros"] = {str(i): res[i] for i in sorted(res)}
    json.dump(d, open(arq, 'w'))
    print('fim', np.mean([v[1] for v in res.values()]))
