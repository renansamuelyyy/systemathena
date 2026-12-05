#!/usr/bin/env python3
"""Ajuste medido (movimentos/<icone>.json) -> movimento.json que o QML toca.
Suaviza de leve (ruído de medida), reamostra num passo fixo e garante início e fim exatamente em repouso."""
import json, sys, os
import numpy as np
from scipy.signal import savgol_filter
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from alvo import CNT, FPS


def exportar(arq, saida, passo_q=2, janela=7):
    d = json.load(open(arq))
    k = d["icone"]; n = CNT[k]; modelo = d["modelo"]
    idx = sorted(int(i) for i in d["quadros"])
    V = np.array([d["quadros"][str(i)][0] for i in idx])
    # repouso nas pontas
    rep = []
    for ent in modelo:
        rep += [float(ent[2].get(c, 1.0 if c in ("sx", "sy", "op") else 0.0)) for c in ent[1]]
    rep = np.array(rep)
    if idx[0] != 0: idx = [0] + idx; V = np.vstack([rep, V])
    if idx[-1] != n - 1: idx = idx + [n - 1]; V = np.vstack([V, rep])
    # giros: sem saltos de 360° (a ida e a volta do ajuste podem ter contado voltas diferentes)
    j = 0
    for ent in modelo:
        for c in ent[1]:
            if c == "rot":
                V[:, j] = np.degrees(np.unwrap(np.radians(V[:, j])))
            j += 1
    grade = np.arange(0, n, passo_q)
    if grade[-1] != n - 1: grade = np.append(grade, n - 1)
    G = np.vstack([np.interp(grade, idx, V[:, j]) for j in range(V.shape[1])]).T
    if janela and len(grade) > janela:
        G = savgol_filter(G, janela, 2, axis=0)
    # onde o flipbook está parado (início/fim), fica exatamente em repouso
    quieto = d.get("quieto", [])
    for a, b in quieto:
        G[(grade >= a) & (grade <= b)] = rep
    import ajustar
    if ajustar.REF.get(k, 0) == 0:
        G[0] = rep
    G[-1] = rep
    pecas, origens = {}, {}
    j = 0
    for ent in modelo:
        nome, campos, base = ent[:3]
        origens[nome] = {c: base[c] for c in ("ox", "oy") if c in base}
        pecas[nome] = {}
        for c in campos:
            pecas[nome][c] = [round(float(x), 3) for x in G[:, j]]; j += 1
        for outro, sobre in (ent[3] if len(ent) > 3 else []):
            b2 = {**base, **sobre}
            # valores fixos da peça ligada (ex.: op=1 no vidro que acompanha o brilho) ficam em "origens"
            origens[outro] = {c: b2[c] for c in ("ox", "oy") if c in b2}
            origens[outro].update({c: v for c, v in sobre.items() if c not in ("ox", "oy")})
            pecas[outro] = {c: a for c, a in pecas[nome].items() if c not in sobre}
    out = {"icone": k, "duracao_ms": round(n * 1000 / FPS, 3), "passo_ms": round(passo_q * 1000 / FPS, 6),
           "pecas": pecas, "origens": origens}
    json.dump(out, open(saida, "w"), separators=(",", ":"))
    return out


if __name__ == "__main__":
    exportar(sys.argv[1], sys.argv[2])
