#!/usr/bin/env python3
"""Acha a letra dos textos que só existem durante o motion da Calculadora ("512", "512 +", "5", "51"):
família, peso, tamanho, espaçamento e posição, medindo contra os quadros do motion aprovado onde cada texto
aparece sozinho e parado. O "1.024" do repouso continua o do nosso desenho (é o ícone aprovado).
uso: texto_visor.py"""
import sys, json, subprocess, itertools, numpy as np, cv2
sys.path.insert(0, '/home/claude/systemathena/athenaos/motions')
import ajustar as AJ
from alvo import quadro, geo
from fit import MODELOS, P
from compor import premult
from scipy.optimize import minimize

k = "calculadora"; AJ.RES = 256
enc = json.load(open('/home/claude/systemathena/athenaos/motions/movimentos/calculadora.json'))["encaixe"]
modelo = MODELOS[k]
m = geo(k)[0]
base = AJ.render(P + k, k, enc, modelo, np.zeros(10))          # ícone sem texto no visor
QUADROS = {"512": 48, "512 +": 108, "5": 190, "51": 250}
Y0, Y1 = 12, 29      # faixa do visor no quadro de 88 (sem a margem)
RES = 512


def texto(txt, fam, peso, tam, esp, x, y):
    svg = (f'<svg xmlns="http://www.w3.org/2000/svg" width="{RES}" height="{RES}" viewBox="0 0 1024 1024">'
           f'<text x="{x}" y="{y}" text-anchor="end" font-family="{fam}" font-weight="{peso}" font-size="{tam}" '
           f'letter-spacing="{esp}" fill="#F4F6FA">{txt}</text></svg>')
    png = subprocess.run(["rsvg-convert"], input=svg.encode(), capture_output=True).stdout
    a = cv2.imdecode(np.frombuffer(png, np.uint8), cv2.IMREAD_UNCHANGED)
    a = cv2.cvtColor(a, cv2.COLOR_BGRA2RGBA).astype(np.float32) / 255
    pq = premult(a)
    kk = enc[0] / 1024 * 1024 / RES
    M = np.float32([[kk, 0, enc[1]], [0, kk, enc[2]]])
    return cv2.warpAffine(pq, M, (96, 96), flags=cv2.INTER_AREA if False else cv2.INTER_LINEAR)[m:96 - m, m:96 - m]


def custo(txt, est):
    t = texto(txt, *est)
    r = t + base * (1 - t[..., 3:4])
    q = quadro(k, QUADROS[txt])
    d = (r - q)[Y0:Y1, 4:-4, :3]
    return np.abs(cv2.GaussianBlur(np.ascontiguousarray(d), (0, 0), 0.6)).mean() * 255


if __name__ == "__main__":
    # 1) grade grossa de estilo, posição de referência (a do nosso "1.024": x 834, y 320)
    melhores = []
    FAMS = sys.argv[1:] or ["Inter Display", "Inter", "DejaVu Sans", "DM Sans", "Fira Sans", "FreeSans", "Liberation Sans", "Montserrat", "Open Sans", "Poppins", "Roboto", "Source Sans 3"]
    for fam, peso, tam, esp in itertools.product(FAMS, (300, 400, 500), range(140, 196, 10), range(-8, 13, 5)):
        c = sum(custo(t, (fam, peso, tam, esp, 834, 320)) for t in QUADROS)
        melhores.append((c, fam, peso, tam, esp))
    melhores.sort()
    for b in melhores[:6]: print("grade", b)
    # 2) refino contínuo de tamanho, espaçamento e posição para os 3 melhores estilos
    res = []
    for c0, fam, peso, tam, esp in melhores[:3]:
        f = lambda v: sum(custo(t, (fam, peso, v[0], v[1], v[2], v[3])) for t in QUADROS)
        r = minimize(f, [tam, esp, 834, 320], method="Nelder-Mead", options={"xatol": .2, "fatol": 1e-3, "initial_simplex":
                     np.array([[tam, esp, 834, 320], [tam + 8, esp, 834, 320], [tam, esp + 3, 834, 320], [tam, esp, 846, 320], [tam, esp, 834, 332]])})
        res.append((r.fun, fam, peso, *map(float, r.x)))
        print("refino", res[-1], {t: round(custo(t, (fam, peso, *r.x)), 2) for t in QUADROS})
    res.sort()
    json.dump(res[0], open('/tmp/texto_visor.json', 'w'))
    print("fim", res[0])
