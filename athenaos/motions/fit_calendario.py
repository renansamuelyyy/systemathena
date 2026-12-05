import sys, json, numpy as np, time
sys.path.insert(0, '/home/claude/systemathena/athenaos/motions')
import ajustar as AJ
from fit import MODELOS
from scipy.optimize import minimize
AJ.RES = 128
k = 'calendario'; P = '/tmp/cam/calendario'; modelo = MODELOS[k]
enc, c0 = AJ.encaixe(P, k); print('encaixe', enc, c0, flush=True)
n = 506
res = {}
v = np.array(AJ.repouso(modelo), float)
escala = np.array([.1, 4, 40, 15, .1, .1, .1])
curl = False
t0 = time.time()
for i in list(range(0, n, 3)) + [n - 1]:
    q = AJ.quadro(k, i)
    f = lambda x: AJ.custo_quadro(P, k, enc, modelo, x, q)
    cands = [v.copy()]
    if not curl:
        # a página começou a virar? procura a dobra numa grade
        base = f(v)
        if i >= 100 and v[0] > 0.5:
            best = (base, None)
            for ang in range(25, 70, 5):
                for d0 in range(200, 760, 30):
                    for R in (40, 80):
                        x = v.copy(); x[1:4] = (ang, d0, R)
                        c = f(x)
                        if c < best[0]: best = (c, x)
            if best[1] is not None and best[0] < base - 0.3:
                cands = [best[1]]; print(f'  dobra achada no quadro {i}: {np.round(best[1][1:4],1)} custo {best[0]:.2f} (sem dobra {base:.2f})', flush=True)
                cands.append(best[1])
    ant = v.copy()
    if len(cands) > 1:
        ant = cands[1].copy()   # a dobra acabou de aparecer: começa dela, sem penalizar o salto
    g = lambda x: f(x) + 0.02 * float((((x - ant) / escala) ** 2).sum())
    b = AJ.limites(modelo)
    r = min((minimize(g, c, method='Powell', bounds=b, options={'xtol': 1e-3, 'ftol': 1e-4, 'maxfev': 3000}) for c in cands), key=lambda z: z.fun)
    v = r.x
    if v[0] > 0.5 and v[2] < 900: curl = True
    res[i] = (list(map(float, v)), float(f(v)))
    print(f'  quadro {i}: dif {res[i][1]:.2f} {np.round(v,2).tolist()} ({time.time()-t0:.0f}s)', flush=True)
json.dump({"icone": k, "encaixe": enc, "modelo": modelo, "quadros": {str(i): v for i, v in sorted(res.items())}},
          open('/home/claude/systemathena/athenaos/motions/movimentos/calendario.json', 'w'))
print('fim')
