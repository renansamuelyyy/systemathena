"""
Contorno dos estados/províncias do mundo (Natural Earth 1:10m, domínio público).

O arquivo não vem no pacote da Athena: na primeira vez que o globo chega perto,
a Athena baixa as linhas de divisa (~10 MB), simplifica (sem perder a forma) e
guarda em atlas/states.json (~1–2 MB). Daí em diante tudo é local.

Fontes (na ordem; dá para trocar com STATES_URL no .env):
  GitHub do Natural Earth e o espelho do jsDelivr.
"""
import json
import math
import os
import threading

import requests
import caminhos

DIR = caminhos.DADOS                       # é um cache baixado: fica em dados/
PATH = os.path.join(DIR, "states.json")
SOURCES = [
    "https://raw.githubusercontent.com/nvkelso/natural-earth-vector/master/geojson/ne_10m_admin_1_states_provinces_lines.geojson",
    "https://cdn.jsdelivr.net/gh/nvkelso/natural-earth-vector@master/geojson/ne_10m_admin_1_states_provinces_lines.geojson",
]
_state = {"busy": False, "error": "", "tries": 0}
_lock = threading.Lock()


def _dp(pts, tol):
    if len(pts) < 3:
        return pts
    keep = [False] * len(pts)
    keep[0] = keep[-1] = True
    st = [(0, len(pts) - 1)]
    while st:
        a, b = st.pop()
        ax, ay = pts[a]
        bx, by = pts[b]
        dx, dy = bx - ax, by - ay
        L = math.hypot(dx, dy)
        best, bi = -1.0, -1
        for i in range(a + 1, b):
            px, py = pts[i]
            d = abs(dy * px - dx * py + bx * ay - by * ax) / L if L > 1e-12 else math.hypot(px - ax, py - ay)
            if d > best:
                best, bi = d, i
        if best > tol:
            keep[bi] = True
            st += [(a, bi), (bi, b)]
    return [p for p, k in zip(pts, keep) if k]


def build(geojson: dict, tol: float = 0.006, chunk: int = 150) -> list:
    """Linhas do GeoJSON → pedaços simplificados [[lon, lat], ...] (pedaços pequenos = o globo descarta o que está fora da tela)."""
    out = []
    for f in geojson.get("features") or []:
        g = f.get("geometry") or {}
        lines = [g.get("coordinates")] if g.get("type") == "LineString" else g.get("coordinates") or [] if g.get("type") == "MultiLineString" else []
        for line in lines:
            pts = [(float(p[0]), float(p[1])) for p in line if len(p) >= 2]
            s = _dp(pts, tol)
            for i in range(0, len(s) - 1, chunk):
                part = s[i:i + chunk + 1]
                if len(part) >= 2:
                    out.append([[round(x, 3), round(y, 3)] for x, y in part])
    return out


def _download():
    urls = ([os.environ["STATES_URL"].strip()] if os.environ.get("STATES_URL", "").strip() else []) + SOURCES
    errs = []
    for url in urls:
        try:
            r = requests.get(url, timeout=90, headers={"User-Agent": "Athena-dashboard/1.0"})
            r.raise_for_status()
            lines = build(r.json())
            if len(lines) < 10:
                raise ValueError("arquivo sem linhas")
            os.makedirs(DIR, exist_ok=True)
            tmp = PATH + ".part"
            with open(tmp, "w", encoding="utf-8") as f:
                json.dump({"lines": lines}, f, separators=(",", ":"))
            os.replace(tmp, PATH)
            _state["error"] = ""
            return
        except Exception as e:
            errs.append(f"{url.split('/')[2]}: {type(e).__name__}")
    _state["error"] = "; ".join(errs)


def _run():
    try:
        _download()
    finally:
        _state["busy"] = False


def status() -> dict:
    """{"ready": True} se o arquivo já existe; senão começa a baixar (uma vez por vez)."""
    if os.path.exists(PATH):
        return {"ready": True}
    with _lock:
        if not _state["busy"] and _state["tries"] < 3:
            _state["busy"] = True
            _state["tries"] += 1
            threading.Thread(target=_run, daemon=True).start()
    return {"ready": False, "loading": _state["busy"], "error": _state["error"]}
