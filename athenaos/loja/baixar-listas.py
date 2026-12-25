#!/usr/bin/env python3
# Loja: baixa os mais baixados do Flathub e as notas (ODRS) para dentro do sistema montado.
import json, os, sys, time, urllib.request
D = sys.argv[1]; os.makedirs(D, exist_ok=True)
def baixa(u):
    for k in range(3):
        try:
            with urllib.request.urlopen(urllib.request.Request(u, headers={"User-Agent": "Athena-Loja/1.0"}), timeout=90) as r: return r.read()
        except Exception as e: print("de novo:", u, e); time.sleep(2 + 3 * k)
    return b""
pop = {}
for n in range(1, 20):
    b = baixa(f"https://flathub.org/api/v2/collection/popular?page={n}&per_page=250")
    h = json.loads(b).get("hits", []) if b else []
    pop.update({a["app_id"]: a["installs_last_month"] for a in h if a.get("installs_last_month")})
    if len(h) < 250: break
notas = baixa("https://odrs.gnome.org/1.0/reviews/api/ratings")
if len(pop) > 500: json.dump(pop, open(f"{D}/populares.json", "w"), separators=(",", ":"))
if len(notas) > 100000: open(f"{D}/notas.json", "wb").write(notas)
print(f"Loja: {len(pop)} apps com número de downloads, notas com {len(notas)} bytes"); sys.exit(0 if len(pop) > 500 and len(notas) > 100000 else 1)
