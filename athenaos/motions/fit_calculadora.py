#!/usr/bin/env python3
"""Ajuste da Calculadora: só transparências (textos do visor trocando e teclas apertando).
O ajuste genérico (Powell, uma variável por vez) fica preso: para trocar "1.024" por "512" ele precisaria
apagar um e acender o outro ao mesmo tempo. Aqui cada quadro é resolvido de uma vez: a imagem é quase linear
nas transparências, então mínimos quadrados com limites [0, 1] acham a mistura certa; depois um polimento
curto com o renderizador de verdade.
uso: fit_calculadora.py"""
import sys, json, numpy as np, cv2
sys.path.insert(0, '/home/claude/systemathena/athenaos/motions')
import ajustar as AJ
from alvo import CNT, quadro, geo
from fit import MODELOS, P
from scipy.optimize import lsq_linear, minimize
from multiprocessing import Pool

AJ.RES = 128
k = "calculadora"; pasta = P + k
modelo = MODELOS[k]
arq = '/home/claude/systemathena/athenaos/motions/movimentos/calculadora.json'
enc = json.load(open(arq))["encaixe"]
N = sum(len(e[1]) for e in modelo)
m = geo(k)[0]; n = 96 - 2 * m; B = 6
SIG = 1.2   # as letras do pacote não são as mesmas: compara a forma borrada de leve


def img(v):
    r = AJ.render(pasta, k, enc, modelo, v)[..., :3]
    return cv2.GaussianBlur(np.ascontiguousarray(r), (0, 0), SIG)[B:n - B, B:n - B]


rep = np.array(AJ.repouso(modelo))                # visor_1024: op 1, lx 0, lw 8; o resto apagado
OPS = [0] + list(range(3, N))           # posições das transparências no vetor
def vet(ops):
    v = rep.copy(); v[OPS] = ops; return v
base = img(vet(np.zeros(len(OPS))))
D = [img(vet(np.eye(len(OPS))[j])) - base for j in range(len(OPS))]
A = np.stack([d.ravel() for d in D], 1).astype(np.float64)
r0 = img(rep); q0 = quadro(k, 0)[..., :3]


def resolver(i):
    # comparação direta (não pela mudança desde o repouso): o "1.024" do nosso ícone não é a mesma letra do
    # pacote, então "a mudança" carregaria essa diferença e o ajuste deixaria um fantasma do 1.024 aceso
    q = quadro(k, i)[..., :3]
    alvo = (cv2.GaussianBlur(np.ascontiguousarray(q), (0, 0), SIG)[B:n - B, B:n - B] - base).ravel().astype(np.float64)
    q = quadro(k, i)
    f = lambda v: AJ.custo_quadro(pasta, k, enc, modelo, v, q, delta=False)
    x = vet(lsq_linear(A, alvo, bounds=(0, 1)).x)
    # o "1.024" do fim aparece da direita para a esquerda: testa algumas bordas de partida
    cands = [x]
    for lx in (450, 550, 650, 750, 850):
        for lw in (40, 120, 260):
            y = x.copy(); y[0] = 1; y[1] = lx; y[2] = lw; cands.append(y)
    x = min(cands, key=f)
    r = minimize(f, x, method="Powell", bounds=AJ.limites(modelo), options={"xtol": 1e-3, "ftol": 1e-4, "maxfev": 1500})
    c0 = f(x)
    v, c = (r.x, r.fun) if r.fun < c0 else (x, c0)
    return i, (list(map(float, v)), float(c))


if __name__ == '__main__':
    qs = list(range(0, CNT[k], 3))
    if qs[-1] != CNT[k] - 1: qs.append(CNT[k] - 1)
    with Pool(2) as p:
        res = dict(p.map(resolver, qs))
    d = json.load(open(arq))
    d["modelo"] = modelo; d["quadros"] = {str(i): res[i] for i in sorted(res)}
    json.dump(d, open(arq, 'w'))
    for i in sorted(res)[::12]:
        print(i, [round(x, 2) for x in res[i][0]], round(res[i][1], 2))
    print('fim', np.mean([v[1] for v in res.values()]))
