#!/usr/bin/env python3
"""Símbolos da barra do topo, desenhados no tamanho em que aparecem (1 unidade = 1 px da barra).

Antes eles eram encolhidos de um desenho de 24 px e as bordas caíam no meio dos pixels (borrado). Aqui as bordas retas
caem em pixel inteiro, a grossura é a mesma em todos e os recortes (raio da bateria, risco do Wi-Fi desligado) são furos
de verdade: o papel de parede aparece por eles.

    python3 simbolos.py        # grava pacote/contents/ui/Simbolos.js   (precisa de: pip install shapely)
"""
import math
from pathlib import Path
from shapely.affinity import scale, translate
from shapely.geometry import LineString, Point, Polygon, box
from shapely.ops import unary_union

Q = 24                                      # pontos por quarto de volta


def redondo(x, y, w, h, r):
    return box(x + r, y + r, x + w - r, y + h - r).buffer(r, quad_segs=Q) if min(w, h) > 2 * r else LineString(
        [(x + r, y + h / 2), (x + w - r, y + h / 2)] if w > h else [(x + w / 2, y + r), (x + w / 2, y + h - r)]).buffer(r, quad_segs=Q)


def cantos(f, r):                           # arredonda as pontas (o tamanho da figura não muda)
    return f.buffer(-r, quad_segs=Q).buffer(r, quad_segs=Q)


def linha(pts, g):
    return LineString(pts).buffer(g / 2, quad_segs=Q)


def bola(x, y, r):
    return Point(x, y).buffer(r, quad_segs=Q)


def svg(f):
    partes = [f] if f.geom_type == "Polygon" else [g for g in f.geoms if g.geom_type == "Polygon"]
    n = lambda v: ("%.2f" % v).rstrip("0").rstrip(".").replace("-0", "0") if abs(v) < .005 else ("%.2f" % v).rstrip("0").rstrip(".")
    out = []
    for p in partes:
        for anel in [p.exterior, *p.interiors]:
            c = list(anel.simplify(.004).coords)[:-1]
            out.append("M" + "L".join(f"{n(x)} {n(y)}" for x, y in c) + "z")
    return "".join(out)


D = {}

# ── Wi-Fi: 17 × 12, três faixas de um leque de 90 graus ──
CX, CY = 8.5, 12.2


def faixa(r1, r2):
    a = [math.radians(-135 + i * 90 / 96) for i in range(97)]
    pt = lambda r, t: (CX + r * math.cos(t), CY + r * math.sin(t))
    ext = [pt(r2, t) for t in a]
    return Polygon(ext + ([pt(r1, t) for t in reversed(a)] if r1 else [(CX, CY)]))


wifi = [cantos(faixa(0, 4.3), .55), cantos(faixa(5.95, 8.3), .55), cantos(faixa(9.95, 12.2), .55)]
for i, f in enumerate(wifi):
    D[f"wifi{i + 1}"] = svg(f)
risco = linha([(2.6, -.2), (14.4, 12.2)], 1.8)
D["wifiDesligado"] = svg(unary_union(wifi).difference(linha([(1.6, -1.25), (15.4, 13.25)], 4.4)))
D["wifiRisco"] = svg(risco)
aviso = unary_union([linha([(14.6, 5.4), (14.6, 8.6)], 1.9), bola(14.6, 11.3, 1.1)])
for i, f in enumerate(wifi):                 # as faixas terminam retas antes do aviso
    D[f"wifiSem{i + 1}"] = svg(cantos(f.difference(box(12.2, -1, 20, 14)), .45))
D["wifiAviso"] = svg(aviso)

# ── cabo: 16 × 12, uma caixa ligada a duas ──
cabo = unary_union([redondo(5, 0, 6, 4.6, 1.3), redondo(0, 7.4, 6, 4.6, 1.3), redondo(10, 7.4, 6, 4.6, 1.3),
                    box(7.3, 4, 8.7, 6.7), box(2.3, 5.3, 13.7, 6.7), box(2.3, 5.3, 3.7, 8), box(12.3, 5.3, 13.7, 8)])
D["cabo"] = svg(cabo)
D["caboDesligado"] = svg(cabo.difference(linha([(1.2, -1.2), (14.8, 13.2)], 4.4)))
D["caboSem"] = svg(cabo.difference(box(12.2, 3.6, 20, 14)).union(box(0, 0, 0, 0)))
D["caboRisco"] = svg(linha([(2.1, -.2), (13.9, 12.2)], 1.8))

# ── modo avião: 15 × 14 ──
fus = linha([(7.5, 1.3), (7.5, 11.6)], 2.4)
asa = Polygon([(7.5, 4.3), (15, 9), (15, 10.6), (7.5, 8.4), (0, 10.6), (0, 9)])
cauda = Polygon([(7.5, 10.3), (10.7, 12.6), (10.7, 13.8), (7.5, 12.9), (4.3, 13.8), (4.3, 12.6)])
D["aviao"] = svg(unary_union([fus, cantos(asa, .5), cantos(cauda, .4)]))

# ── bateria: corpo 23 × 12 e a pontinha; na tomada, o raio com um furo em volta ──
corpo = redondo(0, 0, 23, 12, 3.8)
raio = cantos(Polygon([(12.9, .3), (7.5, 6.75), (10.95, 6.75), (10.1, 11.7), (15.5, 5.25), (12.05, 5.25)]), .22)
D["bateria"] = svg(corpo)
D["bateriaFurada"] = svg(corpo.difference(raio.buffer(1.15, quad_segs=Q)))
D["raio"] = svg(raio)
D["ponta"] = svg(bola(23.0, 6, 2.5).intersection(box(24, 0, 27, 12)))

# ── lupa: 13 × 13 ──
D["lupa"] = svg(unary_union([bola(5.5, 5.5, 5.5).difference(bola(5.5, 5.5, 3.95)), linha([(9.4, 9.4), (12.15, 12.15)], 1.8)]))

# ── Central: 15 × 13, duas chaves (uma desligada, uma ligada) ──
D["central"] = svg(unary_union([
    redondo(0, 0, 15, 6, 3).difference(redondo(1.2, 1.2, 12.6, 3.6, 1.8)).union(bola(3, 3, 2.3)),
    redondo(0, 7, 15, 6, 3).difference(bola(12, 10, 1.8))]))

# ── ejetar: 13 × 12 ──
D["ejetar"] = svg(unary_union([cantos(Polygon([(6.5, -.35), (13.4, 8), (-.4, 8)]), .8), redondo(0, 10, 13, 2, 1)]))

# ── termômetro: 8 × 15 ──
fora = unary_union([linha([(4, 2), (4, 10)], 4), bola(4, 11.4, 3.6)])
D["termometro"] = svg(fora.difference(linha([(4, 2), (4, 6.4)], 1.5)))

js = "// gerado por shell/barra/simbolos.py: não editar à mão\n.pragma library\nvar d = {\n" + ",\n".join(f'    {k}: "{v}"' for k, v in D.items()) + "\n}\n"
Path(__file__).with_name("pacote").joinpath("contents/ui/Simbolos.js").write_text(js, encoding="utf-8")
print({k: len(v) for k, v in D.items()})
