#!/usr/bin/env python3
"""Ajuste genérico: segue o motion a partir do repouso nas duas pontas (início → meio e fim → meio), em paralelo.
uso: fit.py <icone> <meio>   (o modelo de cada ícone fica em MODELOS)"""
import sys, json, numpy as np
sys.path.insert(0, '/home/claude/systemathena/athenaos/motions')
import ajustar as AJ
from alvo import CNT
from multiprocessing import Pool
AJ.RES = 128
P = '/tmp/cam/'
MODELOS = {
 "downloads": [("pasta", ["ty", "sy"], {"ox": 512, "oy": 753}), ("papel", ["tx", "ty", "rot", "sx", "sy"], {"ox": 512, "oy": 480}),
               ("frente", ["tx", "ty", "sx", "sy"], {"ox": 512, "oy": 803}), ("seta", ["tx", "ty", "sx", "sy", "op", "gv"], {"ox": 512, "oy": 627})],

 "configuracoes": [("engrenagem", ["rot", "sx", "sy"], {"ox": 512, "oy": 512}, [("engrenagem_sombra", {"oy": 534})])],
 "lixeira": [("tampa", ["tx", "ty", "rot"], {"ox": 512, "oy": 327}), ("bola1", ["tx", "ty", "rot"], {"ox": 536, "oy": 598}),
             ("bola2", ["tx", "ty", "rot"], {"ox": 430, "oy": 690}), ("bola3", ["tx", "ty", "rot"], {"ox": 594, "oy": 704})],
 "musica": [("reflexo_a", ["rot", "op"], {"ox": 660, "oy": 380}), ("reflexo_b", ["rot", "op"], {"ox": 660, "oy": 380}),
            ("reflexo_r", ["rot", "op"], {"ox": 660, "oy": 380, "op": 0}), ("nota", ["tx", "ty", "rot", "sx", "sy"], {"ox": 390, "oy": 716})],
 "navegador": [("orbita_frente", ["tx", "ty", "rot", "sx", "sy"], {"ox": 512, "oy": 520}, [("orbita_tras", {})])],
 "videos": [("play", ["tx", "ty", "sx", "sy"], {"ox": 560, "oy": 512}), ("luz_rosa", ["tx", "ty", "sx", "sy"], {"ox": 380, "oy": 420}),
            ("luz_azul", ["tx", "ty", "sx", "sy"], {"ox": 660, "oy": 610}), ("luz_roxa", ["tx", "ty", "sx", "sy"], {"ox": 640, "oy": 380})],
 "terminal": [("brilho_seta", ["tx", "ty", "sx", "sy", "op"], {"ox": 365, "oy": 512, "op": .55}, [("seta", {"op": 1})]),
              ("brilho_cursor", ["tx", "ty", "sx", "sy", "op"], {"ox": 612, "oy": 642, "op": .55}, [("cursor", {"op": 1})])],
 "loja": [("alca", ["tx", "ty", "rot", "sx", "sy"], {"ox": 512, "oy": 600}, [("lado_e", {}), ("lado_d", {}), ("base", {}), ("topo", {})])],
 "monitor": [*[(f"luz{n}", ["sy"], {"ox": x, "oy": 820}, [(f"barra{n}", {})]) for n, x in enumerate((226, 369, 512, 655, 798), 1)],
             ("pulso", ["tx", "ty", "sx", "op"], {"ox": 170, "oy": 400, "op": 0})],
 "calculadora": [("visor_1024", ["op", "lx", "lw"], {"op": 1, "lx": 0, "lw": 8}),
                 *[(n, ["op"], {"op": 0}) for n in ("visor_512", "visor_512mais", "visor_5", "visor_51")],
                 *[(n, ["op"], {"op": 0}) for n in ("aperta_mais", "aperta_5", "aperta_1", "aperta_2", "aperta_igual")]],
 "fotos": [("p0", ["tx", "ty", "sx", "sy", "op"], {"ox": 512.0, "oy": 362.0}), ("p1", ["tx", "ty", "sx", "sy", "op"], {"ox": 641.9, "oy": 437.0}), ("p2", ["tx", "ty", "sx", "sy", "op"], {"ox": 641.9, "oy": 587.0}), ("p3", ["tx", "ty", "sx", "sy", "op"], {"ox": 512.0, "oy": 662.0}), ("p4", ["tx", "ty", "sx", "sy", "op"], {"ox": 382.1, "oy": 587.0}), ("p5", ["tx", "ty", "sx", "sy", "op"], {"ox": 382.1, "oy": 437.0})],
 "calendario": [("folha", ["op", "ang", "d0", "R", "bw", "sv", "so"], {"op": 0, "ang": 45, "d0": 2000, "R": 60, "bw": .8, "sv": .3, "so": .3})],
 "notas": [("lapis", ["tx", "ty", "rot"], {"ox": 560, "oy": 610}, [("lapis_pontas", {})]),
           ("rabisco", ["rx", "op"], {"rx": 1024})],
}
# ponto de partida da volta (fim → meio) quando o fim não é o mesmo lugar do início
VOLTA = {"monitor": {"pulso.tx": 684, "pulso.ty": -40}}
# ponto de partida da ida (início → meio) quando o início não é o ícone inteiro (a Fotos começa vazia)
IDA = {"fotos": {f"p{n}.{c}": v for n in range(6) for c, v in (("op", 0.0), ("sx", 0.3), ("sy", 0.3))},
       "notas": {"lapis2.tx": -137, "lapis2.ty": 54, "lapis2.rot": -115}}

def parte(args):
    k, quadros, volta = args
    modelo = MODELOS[k]
    enc = json.load(open(f'/tmp/enc_{k}.json'))
    x0 = AJ.repouso(modelo)
    tab = (VOLTA if volta else IDA).get(k)
    if tab:
        i = 0
        for ent in modelo:
            for c in ent[1]:
                x0[i] = tab.get(f"{ent[0]}.{c}", x0[i]); i += 1
    return AJ.rastrear(P + k, k, modelo, enc, quadros[0], x0, quadros, log=True)

if __name__ == '__main__':
    k = sys.argv[1]; meio = int(sys.argv[2]); n = CNT[k]; passo = 3
    enc, c0 = AJ.encaixe(P + k, k)
    json.dump(enc, open(f'/tmp/enc_{k}.json', 'w'))
    print(k, 'encaixe', enc, 'repouso', c0, flush=True)
    ida = list(range(0, meio + 1, passo)); volta = list(range(n - 1, meio, -passo))
    with Pool(2) as p:
        r = p.map(parte, [(k, ida, False), (k, volta, True)])
    res = {**r[0], **r[1]}
    json.dump({"icone": k, "encaixe": enc, "modelo": MODELOS[k], "quadros": {str(i): v for i, v in sorted(res.items())}},
              open(f'/home/claude/systemathena/athenaos/motions/movimentos/{k}.json', 'w'))
    print('fim', flush=True)
