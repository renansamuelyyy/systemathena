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
               ("frente", ["tx", "ty", "sx", "sy"], {"ox": 512, "oy": 803}), ("seta", ["tx", "ty", "sx", "sy"], {"ox": 512, "oy": 627})],
}

def parte(args):
    k, quadros = args
    modelo = MODELOS[k]
    enc = json.load(open(f'/tmp/enc_{k}.json'))
    return AJ.rastrear(P + k, k, modelo, enc, quadros[0], AJ.repouso(modelo), quadros, log=True)

if __name__ == '__main__':
    k = sys.argv[1]; meio = int(sys.argv[2]); n = CNT[k]; passo = 3
    enc, c0 = AJ.encaixe(P + k, k)
    json.dump(enc, open(f'/tmp/enc_{k}.json', 'w'))
    print(k, 'encaixe', enc, 'repouso', c0, flush=True)
    ida = list(range(0, meio + 1, passo)); volta = list(range(n - 1, meio, -passo))
    with Pool(2) as p:
        r = p.map(parte, [(k, ida), (k, volta)])
    res = {**r[0], **r[1]}
    json.dump({"icone": k, "encaixe": enc, "modelo": MODELOS[k], "quadros": {str(i): v for i, v in sorted(res.items())}},
              open(f'/home/claude/systemathena/athenaos/motions/movimentos/{k}.json', 'w'))
    print('fim', flush=True)
