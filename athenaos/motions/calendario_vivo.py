#!/usr/bin/env python3
"""Calendário com a data de verdade: separa o motion aprovado (atlas do pacote, sempre "28 vira 29") em duas partes:
  branco.png   os mesmos quadros, com a página, a dobra e as sombras, mas sem nenhum número
  mascara.png  em cada quadro, onde se vê a página de ontem (vermelho) e a de hoje (verde)
O tocador (IconeMotion.qml) escreve os dias de verdade por cima. Roda uma vez, à mão; o resultado fica em aprovado/calendario.
A dobra vem dos parâmetros já ajustados (movimentos/calendario.json), refeitos no começo da virada, onde o ajuste tinha errado."""
import json, os, sys
import cv2, numpy as np
from scipy.optimize import minimize
AQUI = os.path.dirname(os.path.abspath(__file__)); P = f"{AQUI}/aprovado/calendario"
N, T, K = 506, 96, 4; G = T * K                       # trabalha em 384 px
at = cv2.imread(f"{P}/atlas.png", cv2.IMREAD_UNCHANGED).astype(np.float32) / 255
def q(i): x, y = (i % 20) * 100 + 2, (i // 20) * 100 + 2; return at[y:y + T, x:x + T]
d = json.load(open(f"{AQUI}/movimentos/calendario.json"))["quadros"]; ks = np.array(sorted(map(int, d))); V = np.array([d[str(k)][0] for k in ks])
par = np.array([[np.interp(i, ks, V[:, j]) for j in range(7)] for i in range(N)])        # op ang d0 R bw sv so
yy, xx = np.mgrid[0:T, 0:T].astype(np.float32) + .5
hoje, ontem = q(N - 1), q(60); forma = hoje[..., 3] > .98; miolo = cv2.erode(forma.astype(np.uint8), np.ones((5, 5))) > 0
def tinta(im):       # onde há número ou dia da semana (escuro ou vermelho)
    c = im[..., :3]; esc = 1 - c.min(2); fundo = cv2.medianBlur((esc * 255).astype(np.uint8), 1) / 255.
    return (esc > .17) & miolo
tH, tO = [cv2.dilate(tinta(x).astype(np.uint8), np.ones((3, 3))) > 0 for x in (hoje, ontem)]
def branca(im, m):   # a página só tem variação na vertical: cada linha vira a cor dos lados dela
    r = im.copy()
    for y in range(T):
        ok = miolo[y] & ~m[y]
        if ok.sum() > 6: r[y, miolo[y], :3] = np.median(im[y, ok, :3], 0)
    r[..., :3] = np.where(miolo[..., None], cv2.GaussianBlur(r[..., :3], (0, 0), 1.2), r[..., :3])
    r[..., :3] = np.where((miolo & ~m)[..., None], im[..., :3], r[..., :3]); return r
bH, bO = branca(hoje, tH), branca(ontem, tO)
def dist(p, k=1.):   # distância de cada pixel à dobra, em pixels do quadro
    a = np.radians(p[1]); return (xx - T / 2) * np.cos(a) + (yy - T / 2) * np.sin(a) - p[2] * T / 1024, max(p[3] * T / 1024, .4)
def cobre(p):        # 1 onde o verso da página (a parte virada) cobre o quadro
    dd, R = dist(p); a = np.radians(p[1]); asn = np.arcsin(np.clip(dd / R, -1, 1))
    s = np.where((dd >= 0) & (dd < R), R * (np.pi - asn), R * np.pi - dd)
    X, Y = xx + (s - dd) * np.cos(a), yy + (s - dd) * np.sin(a)
    m = cv2.remap(forma.astype(np.float32), X.astype(np.float32) - .5, Y.astype(np.float32) - .5, cv2.INTER_LINEAR, borderValue=0)
    return m * (dd < R)
def mascaras(p):     # (página de ontem à vista, página de hoje à vista), suaves na beira
    dd, R = dist(p); c = cobre(p)
    fim = np.clip(dd - R + .5, 0, 1); plana = np.clip(.5 - dd, 0, 1) * (1 - c)
    return plana, fim
# refaz a dobra onde o ajuste antigo errou: do quadro 190 para trás, cada um partindo do vizinho
MUDOU = {}
def mudou(i):        # onde o quadro já não é a página de ontem parada
    if i not in MUDOU: MUDOU[i] = cv2.medianBlur(((np.abs(q(i)[..., :3] - ontem[..., :3]).max(2) > .02) & miolo).astype(np.uint8) * 255, 3).astype(np.float32) / 255
    return MUDOU[i]
def custo(x, i):
    p = par[i].copy(); p[1:4] = x; a, b = mascaras(p); C = mudou(i); v = np.clip(1 - a - b, 0, 1)
    return float(((C * a + (1 - C) * v + .12 * (1 - C) * b) * miolo).sum()) + (max(0, 44 - x[0]) + max(0, x[0] - 66)) * 5 + max(0, 12 - x[2]) * 2 + max(0, x[2] - 90) * 2
antigo = par.copy(); x = par[190, 1:4].copy()
for i in range(190, 96, -1):
    best = None
    for dx in ((0, 0, 0), (0, 10, 0), (0, 25, -3), (2, 6, -5), (-2, 6, 4)):
        s0 = x + np.array(dx, float)
        r = minimize(custo, s0, args=(i,), method="Nelder-Mead", options=dict(maxiter=220, xatol=.1, fatol=.02, initial_simplex=s0 + np.array([[0, 0, 0], [4, 0, 0], [0, 20, 0], [0, 0, 10]])))
        if best is None or r.fun < best.fun: best = r
    x = best.x; par[i, 1:4] = x
for i in range(178, 200): t = np.clip((i - 180) / 12, 0, 1); par[i, 1:4] = par[min(i, 190), 1:4] * (1 - t) + antigo[i, 1:4] * t
for j in (1, 2, 3):
    c = par[97:240, j].copy(); par[97:206, j] = np.array([np.average(c[max(0, k - 5):k + 6], weights=np.exp(-.5 * ((np.arange(max(0, k - 5), min(len(c), k + 6)) - k) / 2.2) ** 2)) for k in range(109)])
print("dobra no começo:", [(i, np.round(par[i, 1:4], 1).tolist(), round(custo(par[i, 1:4], i), 1)) for i in (100, 110, 120, 130, 140, 150, 160, 170, 180, 190, 200)])
folha = np.zeros((2600, 2000, 4), np.uint8); masc = np.zeros((2600, 2000, 3), np.uint8)
for i in range(N):
    f = q(i).copy(); p = par[i]
    if i < 60:       # antes de virar: hoje se apaga e ontem aparece
        A, B = hoje[..., :3], ontem[..., :3]; D = B - A; op = float(np.clip((((f[..., :3] - A) * D).sum()) / (D * D).sum(), 0, 1))
        a, b = np.full((T, T), op, np.float32), np.full((T, T), 1 - op, np.float32); r = f.copy(); r[..., :3] = bO[..., :3] * op + bH[..., :3] * (1 - op)
    else:
        a, b = mascaras(p); dd, R = dist(p)
        verso = np.clip(1 - a - b, 0, 1)
        # a marca clara do número no verso (espelhada) sai também
        ang = np.radians(p[1]); s = R * np.pi - dd
        fant = cv2.remap(cv2.dilate(tO.astype(np.uint8), np.ones((5, 5))).astype(np.float32), (xx + (s - dd) * np.cos(ang)).astype(np.float32) - .5, (yy + (s - dd) * np.sin(ang)).astype(np.float32) - .5, cv2.INTER_LINEAR) > .1
        r = f.copy()
        # páginas à vista: a cor da página em branco, com a mesma sombra que o quadro tem ali
        for m, bt, tt in ((a, bO, tO), (b, bH, tH)):
            ok = (m > .6) & miolo & ~tt
            raz = np.where(ok[..., None], f[..., :3] / np.maximum(bt[..., :3], .05), 0); w = ok.astype(np.float32)
            num, den = cv2.GaussianBlur(raz, (0, 0), 3.2), cv2.GaussianBlur(w, (0, 0), 3.2)
            som = np.where(den[..., None] > 1e-4, num / np.maximum(den, 1e-4)[..., None], 1.)
            al = ((m > .02) & tt & miolo)[..., None]
            r[..., :3] = np.where(al, bt[..., :3] * som, r[..., :3])
        mv = (verso > .3) & fant & miolo
        if mv.any(): r[..., :3] = np.where(mv[..., None], cv2.inpaint((r[..., :3] * 255).astype(np.uint8), mv.astype(np.uint8), 3, cv2.INPAINT_TELEA).astype(np.float32) / 255, r[..., :3])
        # qualquer resto de tinta (na beira da dobra) some também
        sobra = cv2.dilate((tinta(r) & (np.minimum(bO[..., :3], bH[..., :3]).min(2) - r[..., :3].min(2) > .12)).astype(np.uint8), np.ones((3, 3))) & miolo.astype(np.uint8)
        if sobra.any(): r[..., :3] = np.where(sobra[..., None] > 0, cv2.inpaint((np.clip(r[..., :3], 0, 1) * 255).astype(np.uint8), sobra, 4, cv2.INPAINT_TELEA).astype(np.float32) / 255, r[..., :3])
    X, Y = (i % 20) * 100 + 2, (i // 20) * 100 + 2
    folha[Y:Y + T, X:X + T] = np.clip(r * 255 + .5, 0, 255).astype(np.uint8)
    masc[Y:Y + T, X:X + T, 2] = np.clip(a * 255 + .5, 0, 255); masc[Y:Y + T, X:X + T, 1] = np.clip(b * 255 + .5, 0, 255)
cv2.imwrite(f"{P}/branco.png", folha); cv2.imwrite(f"{P}/mascara.png", masc)
if len(sys.argv) > 1:
    qs = [4, 9, 60, 110, 130, 140, 150, 160, 170, 180, 200, 220, 240, 260, 280, 300, 330, 360]; g = lambda im: cv2.resize(im, (180, 180), interpolation=cv2.INTER_CUBIC)
    pega = lambda s, i: s[(i // 20) * 100 + 2:(i // 20) * 100 + 98, (i % 20) * 100 + 2:(i % 20) * 100 + 98, :3]
    cv2.imwrite(sys.argv[1], np.vstack([np.hstack([g((q(i)[..., :3] * 255).astype(np.uint8)) for i in qs]), np.hstack([g(pega(folha, i)) for i in qs]), np.hstack([g(pega(masc, i)) for i in qs])]))
