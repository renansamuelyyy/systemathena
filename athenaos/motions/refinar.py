#!/usr/bin/env python3
"""Refina um ajuste já feito com um modelo novo (mais peças/parâmetros): cada quadro parte do valor antigo.
uso: refinar.py <icone>"""
import sys, json, numpy as np
sys.path.insert(0, '/home/claude/systemathena/athenaos/motions')
import ajustar as AJ
from fit import MODELOS, P
from scipy.optimize import minimize
from multiprocessing import Pool
AJ.RES = 128


def mapear(antigo_modelo, valores, novo_modelo):
    old = {}; i = 0
    for ent in antigo_modelo:
        for c in ent[1]:
            old[(ent[0], c)] = valores[i]
            for outro, _s in (ent[3] if len(ent) > 3 else []):   # peças ligadas herdam o valor
                old[(outro, c)] = valores[i]
            i += 1
    x = AJ.repouso(novo_modelo); i = 0
    for ent in novo_modelo:
        for c in ent[1]:
            if (ent[0], c) in old: x[i] = old[(ent[0], c)]
            i += 1
    return x


def um(args):
    k, i, x0 = args
    modelo = MODELOS[k]; d = json.load(open(f'/home/claude/systemathena/athenaos/motions/movimentos/{k}.json'))
    q = AJ.quadro(k, i)
    f = lambda x: AJ.custo_quadro(P + k, k, d["encaixe"], modelo, x, q)
    b = AJ.limites(modelo)
    lo = np.array([x[0] if x[0] is not None else -np.inf for x in b]); hi = np.array([x[1] if x[1] is not None else np.inf for x in b])
    x0 = np.clip(x0, lo, hi); c0 = f(x0)
    r = minimize(f, x0, method="Powell", bounds=b, options={"xtol": 1e-3, "ftol": 1e-4, "maxfev": 3000})
    if not r.fun < c0:   # nunca piora um quadro
        return i, (list(map(float, x0)), float(c0))
    return i, (list(map(float, r.x)), float(r.fun))


if __name__ == '__main__':
    k = sys.argv[1]
    arq = f'/home/claude/systemathena/athenaos/motions/movimentos/{k}.json'
    d = json.load(open(arq))
    novo = MODELOS[k]
    tarefas = [(k, int(i), mapear(d["modelo"], v[0], novo)) for i, v in d["quadros"].items()]
    with Pool(2) as p:
        res = dict(p.map(um, tarefas))
    d["modelo"] = novo; d["quadros"] = {str(i): v for i, v in sorted(res.items())}
    json.dump(d, open(arq, 'w'))
    print('fim', k, np.mean([v[1] for v in res.values()]))
