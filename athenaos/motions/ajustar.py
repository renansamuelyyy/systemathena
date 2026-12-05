#!/usr/bin/env python3
"""Mede o movimento do flipbook aprovado: para cada quadro, acha a posição/giro/escala de cada peça
que deixa o nosso desenho em camadas igual ao quadro. Saída: movimentos/<icone>.json (um valor por quadro)."""
import json, os, sys, time
import numpy as np
from scipy.optimize import minimize
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from compor import compor, premult
from alvo import quadro, para96, CNT, geo
import cv2

RES = 256
# quadro do flipbook que é o "repouso" (o ícone inteiro); quase sempre o primeiro, mas a Fotos começa vazia
REF = {"fotos": 300}
# ícones com texto: a letra de cada renderizador sai um pouco diferente; compara com um leve desfoque
SUAVE = {"calendario": 2.0}


def encaixe(pasta, k):
    """escala/deslocamento do nosso desenho dentro do ícone do pacote (pelo quadro 0)"""
    im = compor(pasta, res=1024)
    q = quadro(k, REF.get(k, 0)); m = geo(k)[0]; n = 96 - 2 * m
    def custo(v):
        r = para96(im, v[0] / 1024, v[1], v[2])[m:96 - m, m:96 - m]
        return np.abs(r[8:n - 8, 8:n - 8, :3] - q[8:n - 8, 8:n - 8, :3]).mean() * 255
    r = minimize(custo, [94.1, .6, .4], method="Nelder-Mead", options={"xatol": 1e-3, "fatol": 1e-4})
    return list(map(float, r.x)), float(r.fun)


def montar(modelo, v):
    """vetor -> params por camada"""
    p = {}; i = 0
    for ent in modelo:
        nome, campos, base = ent[:3]
        d = dict(base)
        for c in campos:
            d[c] = float(v[i]); i += 1
        p[nome] = d
        for outro, sobre in (ent[3] if len(ent) > 3 else []):   # peças que seguem o mesmo movimento
            p[outro] = {**d, **sobre}
    return p


_rep = {}
def render(pasta, k, enc, modelo, v):
    im = compor(pasta, montar(modelo, v), res=RES)
    m = geo(k)[0]; n = 96 - 2 * m
    # para96 espera 1024: escala proporcional
    from compor import premult as pm_
    pq = pm_(im)
    kk = enc[0] / 1024 * 1024 / RES
    M = np.float32([[kk, 0, enc[1]], [0, kk, enc[2]]])
    return cv2.warpAffine(pq, M, (96, 96), flags=cv2.INTER_LINEAR)[m:96 - m, m:96 - m]


def custo_quadro(pasta, k, enc, modelo, v, q, borda=6, delta=True):
    """delta=True: compara a MUDANÇA em relação ao repouso (nosso × flipbook); assim as pequenas diferenças
    de desenho entre os dois renderizadores (que não mudam com o tempo) não atrapalham a medida do movimento"""
    m = geo(k)[0]; n = 96 - 2 * m
    r = render(pasta, k, enc, modelo, v)
    if delta:
        chave = (pasta, k, RES, tuple(enc))
        if chave not in _rep:
            _rep[chave] = render(pasta, k, enc, modelo, repouso(modelo)), quadro(k, REF.get(k, 0))
        r0, q0 = _rep[chave]
        d = (r - r0) - (q - q0)
    else:
        d = r - q
    if k in SUAVE:
        d = cv2.GaussianBlur(np.ascontiguousarray(d), (0, 0), SUAVE[k])
    return np.abs(d[borda:n - borda, borda:n - borda, :3]).mean() * 255


def repouso(modelo):
    v = []
    for ent in modelo:
        for c in ent[1]:
            v.append(float(ent[2].get(c, 1.0 if c in ("sx", "sy", "op") else 0.0)))
    return v


def ajustar(pasta, k, modelo, x0=None, passo=2, saida=None, enc=None, quadros=None, sementes=None):
    if enc is None:
        enc, c0 = encaixe(pasta, k)
    else:
        c0 = -1
    print(f"{k}: encaixe {enc} (dif. no repouso {c0:.2f})", flush=True)
    n = CNT[k]
    quadros = quadros or (list(range(0, n, passo)) + ([n - 1] if (n - 1) % passo else []))
    v = np.array(x0 if x0 is not None else repouso(modelo), float)
    res = {}
    t0 = time.time()
    for i in quadros:
        q = quadro(k, i)
        f = lambda x: custo_quadro(pasta, k, enc, modelo, x, q)
        cands = [v] + ([np.array(sementes[i], float)] if sementes and i in sementes else [])
        r = min((minimize(f, c, method="Powell", options={"xtol": 1e-3, "ftol": 1e-4, "maxfev": 3000}) for c in cands), key=lambda z: z.fun)
        v = r.x
        res[i] = (list(map(float, v)), float(r.fun))
        if i % (passo * 8) == 0:
            print(f"  quadro {i}: dif {r.fun:.2f}  {np.round(v, 2).tolist()}  ({time.time() - t0:.0f}s)", flush=True)
    out = {"icone": k, "encaixe": enc, "modelo": modelo, "quadros": {str(i): r for i, r in res.items()}}
    if saida:
        json.dump(out, open(saida, "w"))
    return out


LIMITES = {"op": (0, 1), "gv": (0, 1), "sx": (0.02, 4), "sy": (0.02, 4), "R": (4, 600), "gb": (0, 400), "bw": (0, 1), "sv": (0, 1), "so": (0, 1), "lx": (0, 1024), "lw": (4, 600)}


def limites(modelo):
    b = []
    for ent in modelo:
        for c in ent[1]:
            b.append(LIMITES.get(c, (None, None)))
    return b


def rastrear(pasta, k, modelo, enc, inicio, x_inicio, quadros, reg=0.02, maxfev=4000, log=None):
    """Segue o movimento quadro a quadro a partir de uma posição boa (warm start), com uma pequena
    penalidade para mudanças bruscas (peças escondidas não ficam 'pulando')."""
    escala = []
    for ent in modelo:
        for c in ent[1]:
            escala.append({"tx": 40, "ty": 40, "rot": 4, "sx": .05, "sy": .05, "op": .1, "gv": .1, "rx": 40, "ang": 4, "gb": 20, "d0": 40, "R": 15, "bw": .1, "sv": .1, "so": .1}.get(c, 1))
    escala = np.array(escala)
    v = np.array(x_inicio, float)
    res = {}
    for i in quadros:
        q = quadro(k, i)
        ant = v.copy()
        f = lambda x: custo_quadro(pasta, k, enc, modelo, x, q) + reg * float((((x - ant) / escala) ** 2).sum())
        lo = np.array([x[0] if x[0] is not None else -np.inf for x in limites(modelo)])
        hi = np.array([x[1] if x[1] is not None else np.inf for x in limites(modelo)])
        r = minimize(f, np.clip(v, lo, hi), method="Powell", bounds=limites(modelo), options={"xtol": 1e-3, "ftol": 1e-4, "maxfev": maxfev})
        v = r.x
        res[i] = (list(map(float, v)), float(custo_quadro(pasta, k, enc, modelo, v, q)))
        if log:
            print(f"  {k} quadro {i}: dif {res[i][1]:.2f}", flush=True)
    return res
