"""
🗺️ GPS no globo: rotas de carro, moto, a pé ou de bike para qualquer rua ou lugar.

"como chego no Shopping Recife?", "rota até a praia de Boa Viagem", "me leva pro Marco Zero",
"quanto tempo a pé até o Parque da Jaqueira?", "rota de Olinda para Porto de Galinhas de moto"...

  · onde: OpenStreetMap (Nominatim), procurando primeiro perto de onde o Senhor está
  · caminho: Valhalla do OpenStreetMap (instruções em português, rotas alternativas);
    se ele falhar, o OSRM do OpenStreetMap (as instruções são montadas aqui, em português)
  · de onde: o texto ("de Olinda para..."), senão a sua localização salva nas configurações
    (📍), senão o centro da sua cidade (WEATHER_CITY)

Tudo sem chave e sem IA. O tempo é estimado sem trânsito ao vivo; não é navegação em tempo real.
"""
import math
import re
import threading
import time
from datetime import datetime, timedelta
from urllib.parse import quote

import requests

import geo

UA = {"User-Agent": "Athena-assistente-pessoal/1.0 (uso pessoal)", "Accept-Language": "pt-BR,pt;q=0.9"}
MODES = {   # modo → (custo no Valhalla, perfil no OSRM, como falar, modo no Google Maps)
    "car": ("auto", "routed-car", "de carro", "driving"),
    "moto": ("motorcycle", "routed-car", "de moto", "driving"),
    "foot": ("pedestrian", "routed-foot", "a pé", "walking"),
    "bike": ("bicycle", "routed-bike", "de bike", "bicycling"),
}

# ---------------------------------------------------------------- entender o pedido
_TO = r"(?:at[ée](?:\s+(?:o|a|os|as|ao|aos|[àa]|[àa]s))?|para(?:\s+(?:o|a|os|as))?|pra(?:\s+(?:o|a))?|pro|pros|pras|ao|aos|[àa]|[àa]s|no|na|nos|nas|em)"
MODE_RES = [
    ("foot", re.compile(r"\b(?:a\s+p[ée]|andando|caminhando|caminhada|andar)\b", re.I)),
    ("bike", re.compile(r"\b(?:de\s+)?(?:bike|bicicleta|bici|pedalando|ciclovia|magrela)\b", re.I)),
    ("moto", re.compile(r"\b(?:de\s+)?(?:moto|motocicleta|motoca)\b", re.I)),
    ("car", re.compile(r"\b(?:de\s+)?(?:carro|autom[óo]vel|dirigindo|uber|t[áa]xi)\b", re.I)),
]
TRANSIT_RE = re.compile(r"\b(?:[ôo]nibus|metr[ôo]|trem|brt|transporte\s+p[úu]blico|vlt)\b", re.I)
# o jeito de ir não faz parte do nome do lugar: sai do texto antes de achar origem e destino
MODE_WORDS = re.compile(r"\s*\b(?:de\s+carro|a\s+p[ée]|de\s+bike|de\s+bicicleta|de\s+moto|de\s+motocicleta|de\s+uber|de\s+t[áa]xi|andando|caminhando|pedalando|"
                        r"dirigindo|de\s+[ôo]nibus|de\s+metr[ôo]|de\s+trem|de\s+transporte\s+p[úu]blico|pela\s+estrada|rodando)\b", re.I)
HOME_RE = re.compile(r"^(?:(?:a\s+)?minha\s+casa|casa|em\s+casa|meu\s+ap(?:artamento|[êe])?|onde\s+(?:eu\s+)?moro)$", re.I)
HERE_WORDS = re.compile(r"^(?:aqui|daqui|onde\s+(?:eu\s+)?(?:estou|t[ôo])|minha\s+localiza[çc][ãa]o)$", re.I)
_LEAD = r"^\s*(?:(?:ei|athena|ok)[,!:]?\s+)*(?:(?:por\s+favor|pf)[,]?\s+)?(?:(?:voc[êe]|vc)\s+)?(?:(?:pode|consegue|sabe|poderia)\s+)?(?:me\s+)?(?:diz(?:er)?\s+)?"
TRIGGERS = [   # (regex do começo do pedido, é pergunta de tempo?)
    (re.compile(_LEAD + r"como\s+(?:[ée]\s+que\s+)?(?:eu\s+)?(?:chego|chegar|vou|ir|fa[çc]o\s+(?:para|pra)\s+(?:chegar|ir)|consigo\s+chegar|se\s+chega)\b", re.I), False),
    (re.compile(_LEAD + r"(?:qual\s+(?:[ée]\s+)?(?:o|a)\s+|(?:tra[çc][ae]r?|tra[çc]a|fa[çc]a|faz(?:er)?|mostr[ae]r?|mostra|calcul[ae]r?|quero|queria|ver|abr[ae]|abrir|passa|manda|d[áa])\s*(?:a\s+|uma\s+|o\s+|um\s+)?)?(?:melhor\s+)?"
                r"(?:rota|caminho|trajeto|percurso|dire[çc][õo]es|navega[çc][ãa]o)\b(?:\s+mais\s+(?:r[áa]pid[oa]|curt[oa]|f[áa]cil|perto))?(?:\s+(?:de\s+carro|a\s+p[ée]|de\s+bike|de\s+moto))?", re.I), False),
    (re.compile(_LEAD + r"(?:leva|leve|levar|guia|guie|guiar|navega|navegar|navegue)\s+(?:eu\s+)?(?=(?:at[ée]|para|pra|pro|ao|[àa])\b)", re.I), False),
    (re.compile(_LEAD + r"quanto\s+tempo\s+(?:leva|demora|d[áa]|gasta|eu\s+levo|levo|eu\s+demoro|demoro|eu\s+gasto|gasto)?\b", re.I), True),
    (re.compile(_LEAD + r"quantos\s+(?:minutos|km|quil[ôo]metros)\s+(?:s[ãa]o|d[áa]|tem|leva)?\b", re.I), True),
    (re.compile(_LEAD + r"gps\b", re.I), False),
    (re.compile(r"^\s*(?:qual\s+[ée]?\s*)?(?:a\s+)?dist[âa]ncia\b(?=.*\b(?:de\s+carro|a\s+p[ée]|de\s+bike|de\s+moto|pela\s+estrada|rodando|dirigindo)\b)", re.I), True),
    (re.compile(_LEAD + r"(?:quero\s+|vou\s+|preciso\s+)?(?:ir|indo)\b(?=\s+(?:de|do|da|para|pra|pro|at[ée])\b)", re.I), False),
]
ORIG_MARK = re.compile(r"[,\s]+(?:saindo|partindo|vindo|a\s+partir)\s+(?:de|do|da|dos|das)\s+(?P<a>.+?)(?=$|[,;]|\s+(?:at[ée]|para|pra|pro)\s)", re.I)
NOT_ROUTE = re.compile(r"\b(?:v[ôo]o|voos|avi[ãa]o|voar|voando|de\s+navio|cruzeiro|foguete|rota\s+66|na\s+rota\s+certa|rota\s+de\s+fuga|caminho\s+(?:certo|errado|da\s+vida|do\s+sucesso)|conclus[ãa]o|resultado|"
                       r"objetivo|meta|sonho|sucesso|felicidade|programa(?:r|[çc][ãa]o)|c[óo]digo|python|vaga|emprego|m[úu]sica|playlist)\b", re.I)


def _clean(q: str) -> str:
    q = re.sub(r"\s+(?:pra mim|para mim|por favor|a[íi]|agora|hoje|rapidinho|r[áa]pido|no mapa|no gps|com o gps)\s*$", "", q.strip(" ?!.,\"'"), flags=re.I)
    q = re.sub(r"^(?:o|a|os|as)\s+", "", q.strip(" ?!.,\"'"), flags=re.I)
    return q.strip(" ?!.,\"'")


def _mode(t: str) -> str:
    for k, rx in MODE_RES:
        if rx.search(t):
            return k
    return "car"


def parse(text: str) -> dict | None:
    t = (text or "").strip()
    if not t or len(t) > 180 or NOT_ROUTE.search(t):
        return None
    mode, transit = _mode(t), bool(TRANSIT_RE.search(t))
    for rx, is_time in TRIGGERS:
        m = rx.search(t)
        if not m:
            continue
        rest = MODE_WORDS.sub(" ", t[m.end():]).strip(" ?!.,")
        rest = re.sub(r"\s{2,}", " ", rest)
        orig = None
        mo = ORIG_MARK.search(" " + rest)                     # "... saindo de Casa Amarela"
        if mo:
            orig = mo.group("a")
            rest = (" " + rest)[:mo.start()] + (" " + rest)[mo.end():]
            rest = rest.strip(" ,")
        rest = re.sub(r"^(?:daqui|de\s+onde\s+(?:eu\s+)?(?:estou|t[ôo]))\s+", "", rest, flags=re.I)
        dest = None
        # "de A até B" / "entre A e B"
        mp = re.match(r"(?:entre)\s+(?P<a>.+?)\s+e\s+(?P<b>.+)$", rest, re.I) or \
             re.match(r"(?:de|do|da|dos|das|desde)\s+(?P<a>.+?)\s+(?:at[ée]|para|pra|pro|pros|pras|ao|aos)\s+(?P<b>.+)$", rest, re.I)
        if mp and not orig:
            orig, dest = mp.group("a"), mp.group("b")
        else:
            md = re.match(_TO + r"\s+(?P<b>.+)$", rest, re.I)
            if md:
                dest = md.group("b")
            elif orig and rest and not re.match(r"(?:de|do|da)\s", rest, re.I) and rx is not TRIGGERS[3][0]:
                dest = rest
        if not dest:
            return None
        dest, orig = _clean(dest), _clean(orig) if orig else None
        if orig and HERE_WORDS.match(orig):
            orig = None
        if not (2 <= len(dest) <= 90) or (orig and not 2 <= len(orig) <= 90):
            return None
        if re.fullmatch(r"(?:l[áa]|ali|aqui|isso|ele|ela|voc[êe]|a[íi])", dest, re.I):
            return None
        # "quanto tempo leva para cozinhar arroz?", "quanto tempo até o Natal?" não são rotas
        first = dest.split()[0]
        if re.search(r"\b(?:natal|ano\s+novo|carnaval|p[áa]scoa|anivers[áa]rio|f[ée]rias|fim\s+de\s+semana|amanh[ãa]|pronto|pronta|jogo|fase|n[íi]vel|level)\b", dest, re.I) and is_time \
                or (first.islower() and re.fullmatch(r"\w+(?:ar|er|ir)", first) and first not in ("mar", "lugar", "bar", "pomar", "solar", "pilar")):
            return None
        return {"orig": orig, "dest": dest, "mode": mode, "transit": transit, "ask": "time" if is_time else "route"}
    return None


# ---------------------------------------------------------------- achar o lugar (perto de onde o Senhor está)
_cache: dict = {}


def search(q: str, near: dict | None = None) -> dict | None:
    key = (q.lower(), round(near["lat"], 1) if near else None, round(near["lon"], 1) if near else None)
    if key in _cache:
        return _cache[key]
    tries = []
    if near:   # primeiro: num raio de ~70 km (o "shopping" é o daqui, não o de outra cidade)
        d = 0.65
        tries.append({"viewbox": f"{near['lon'] - d},{near['lat'] + d},{near['lon'] + d},{near['lat'] - d}", "bounded": 1})
    tries.append({})
    place = None
    for extra in tries:
        with geo._lock:
            wait = 1.05 - (time.time() - geo._last_call[0])
            if wait > 0:
                time.sleep(wait)
            geo._last_call[0] = time.time()
        try:
            r = requests.get("https://nominatim.openstreetmap.org/search", headers=UA, timeout=12,
                             params={"q": q, "format": "jsonv2", "limit": 1, "addressdetails": 1, "accept-language": "pt-BR", **extra})
            data = r.json() if r.ok else []
        except Exception:
            data = []
        if data:
            d = data[0]
            a = d.get("address") or {}
            name = d.get("name") or (d.get("display_name") or q).split(",")[0]
            street = " ".join(x for x in (a.get("road"), a.get("house_number")) if x)
            area = a.get("suburb") or a.get("neighbourhood") or a.get("city_district") or ""
            city = a.get("city") or a.get("town") or a.get("village") or a.get("municipality") or ""
            label = " · ".join(x for x in (street if street and street != name else "", area, city) if x)
            place = {"name": name, "label": label or d.get("display_name", ""), "lat": float(d["lat"]), "lon": float(d["lon"])}
            break
    _cache[key] = place
    return place


def reverse(lat: float, lon: float) -> str:
    """Nome curto do lugar (para a localização do navegador)."""
    with geo._lock:
        wait = 1.05 - (time.time() - geo._last_call[0])
        if wait > 0:
            time.sleep(wait)
        geo._last_call[0] = time.time()
    try:
        d = requests.get("https://nominatim.openstreetmap.org/reverse", headers=UA, timeout=10,
                         params={"lat": lat, "lon": lon, "format": "jsonv2", "zoom": 17, "accept-language": "pt-BR"}).json()
        a = d.get("address") or {}
        bits = [" ".join(x for x in (a.get("road"), a.get("house_number")) if x), a.get("suburb") or a.get("neighbourhood") or "",
                a.get("city") or a.get("town") or a.get("village") or ""]
        return " · ".join(b for b in bits if b) or d.get("display_name", "")
    except Exception:
        return ""


# ---------------------------------------------------------------- rotas
def _decode6(s: str) -> list[list[float]]:
    """Linha codificada (polyline com 6 casas, padrão do Valhalla) → [[lat, lon], ...]."""
    out, i, lat, lon = [], 0, 0, 0
    while i < len(s):
        for which in (0, 1):
            shift = res = 0
            while True:
                b = ord(s[i]) - 63
                i += 1
                res |= (b & 0x1F) << shift
                shift += 5
                if b < 0x20:
                    break
            d = ~(res >> 1) if res & 1 else res >> 1
            if which == 0:
                lat += d
            else:
                lon += d
        out.append([lat / 1e6, lon / 1e6])
    return out


def _km(a, b) -> float:
    return geo.km(a[0], a[1], b[0], b[1])


# tipo de manobra do Valhalla → ícone
_VK = {1: "start", 2: "start", 3: "start", 4: "dest", 5: "dest_r", 6: "dest_l", 7: "straight", 8: "straight", 9: "slight_r", 10: "right",
       11: "sharp_r", 12: "uturn", 13: "uturn", 14: "sharp_l", 15: "left", 16: "slight_l", 17: "straight", 18: "ramp_r", 19: "ramp_l",
       20: "exit_r", 21: "exit_l", 22: "straight", 23: "keep_r", 24: "keep_l", 25: "merge", 26: "round", 27: "round_out", 28: "ferry",
       29: "ferry", 37: "merge", 38: "merge"}


def _valhalla(a: dict, b: dict, mode: str) -> list[dict]:
    body = {"locations": [{"lat": a["lat"], "lon": a["lon"]}, {"lat": b["lat"], "lon": b["lon"]}], "costing": MODES[mode][0],
            "directions_options": {"language": "pt-BR", "units": "kilometers"}, "alternates": 2}
    r = requests.post("https://valhalla1.openstreetmap.de/route", json=body, headers=UA, timeout=20)
    r.raise_for_status()
    d = r.json()
    trips = [d["trip"]] + [x["trip"] for x in d.get("alternates") or [] if x.get("trip")]
    out = []
    for trip in trips:
        pts, steps, off = [], [], 0
        for leg in trip.get("legs") or []:
            lp = _decode6(leg.get("shape", ""))
            for m in leg.get("maneuvers") or []:
                at = lp[min(len(lp) - 1, m.get("begin_shape_index", 0))] if lp else [a["lat"], a["lon"]]
                streets = m.get("street_names") or m.get("begin_street_names") or []
                steps.append({"t": m.get("instruction", ""), "k": _VK.get(m.get("type"), "straight"), "km": round(m.get("length", 0), 3),
                              "s": round(m.get("time", 0)), "i": off + m.get("begin_shape_index", 0), "at": at, "street": streets[0] if streets else "",
                              "exit": m.get("roundabout_exit_count")})
            off += len(lp)
            pts += lp
        s = trip.get("summary") or {}
        out.append({"pts": pts, "km": s.get("length", 0), "s": s.get("time", 0), "steps": steps})
    return out


# OSRM: as instruções são montadas aqui (em português)
_DIR = {"right": "à direita", "left": "à esquerda", "slight right": "levemente à direita", "slight left": "levemente à esquerda",
        "sharp right": "acentuadamente à direita", "sharp left": "acentuadamente à esquerda", "straight": "em frente", "uturn": "o retorno"}
_OK = {"right": "right", "left": "left", "slight right": "slight_r", "slight left": "slight_l", "sharp right": "sharp_r", "sharp left": "sharp_l",
       "straight": "straight", "uturn": "uturn"}


def _card(b: float) -> str:
    return ["norte", "nordeste", "leste", "sudeste", "sul", "sudoeste", "oeste", "noroeste"][int((b + 22.5) % 360 // 45)]


def _osrm_text(st: dict) -> tuple[str, str]:
    m = st.get("maneuver") or {}
    typ, mod, name = m.get("type", ""), m.get("modifier", "straight"), st.get("name") or ""
    na = (" na " + name) if name else ""
    pela = (" pela " + name) if name else ""
    if typ == "depart":
        return f"Siga para o {_card(m.get('bearing_after', 0))}{pela}", "start"
    if typ == "arrive":
        side = {"right": " à direita", "left": " à esquerda"}.get(mod, "")
        return f"Você chegou ao destino{(', que fica' + side) if side else ''}", "dest_r" if mod == "right" else "dest_l" if mod == "left" else "dest"
    if typ in ("roundabout", "rotary", "roundabout turn"):
        ex = m.get("exit")
        return (f"Na rotatória, pegue a {ex}ª saída" if ex else "Entre na rotatória") + (" para " + name if name else ""), "round"
    if typ in ("exit roundabout", "exit rotary"):
        return "Saia da rotatória" + pela, "round_out"
    if mod == "uturn":
        return "Faça o retorno" + pela, "uturn"
    k = _OK.get(mod, "straight")
    if typ in ("new name", "continue") and mod in ("straight", ""):
        return "Continue" + pela, "straight"
    if typ == "merge":
        return "Entre" + na, "merge"
    if typ == "on ramp":
        return f"Pegue a rampa {_DIR.get(mod, '')}" + (" para " + name if name else ""), "ramp_r" if "right" in mod else "ramp_l" if "left" in mod else "straight"
    if typ == "off ramp":
        return f"Pegue a saída {_DIR.get(mod, '')}" + (" para " + name if name else ""), "exit_r" if "right" in mod else "exit_l" if "left" in mod else "straight"
    if typ == "fork":
        return f"Na bifurcação, mantenha-se {_DIR.get(mod, '')}" + na, "keep_r" if "right" in mod else "keep_l" if "left" in mod else "straight"
    if typ == "end of road":
        return f"No fim da via, vire {_DIR.get(mod, '')}" + na, k
    if mod == "straight":
        return "Siga em frente" + pela, "straight"
    return f"Vire {_DIR.get(mod, '')}" + na, k


def _osrm(a: dict, b: dict, mode: str) -> list[dict]:
    url = (f"https://routing.openstreetmap.de/{MODES[mode][1]}/route/v1/driving/{a['lon']:.6f},{a['lat']:.6f};{b['lon']:.6f},{b['lat']:.6f}"
           "?overview=full&geometries=geojson&steps=true&alternatives=true")
    r = requests.get(url, headers=UA, timeout=20)
    r.raise_for_status()
    d = r.json()
    if d.get("code") != "Ok":
        raise RuntimeError(d.get("message") or d.get("code"))
    out = []
    for rt in d.get("routes") or []:
        pts = [[c[1], c[0]] for c in rt["geometry"]["coordinates"]]
        steps = []
        for leg in rt.get("legs") or []:
            for st in leg.get("steps") or []:
                loc = (st.get("maneuver") or {}).get("location") or [b["lon"], b["lat"]]
                text, k = _osrm_text(st)
                steps.append({"t": text, "k": k, "km": round(st.get("distance", 0) / 1000, 3), "s": round(st.get("duration", 0)),
                              "at": [loc[1], loc[0]], "street": st.get("name") or ""})
        out.append({"pts": pts, "km": rt.get("distance", 0) / 1000, "s": rt.get("duration", 0), "steps": steps})
    return out


def _simplify(pts: list, tol: float) -> list[int]:
    """Douglas-Peucker (graus), devolve os índices que ficam."""
    if len(pts) < 3:
        return list(range(len(pts)))
    keep = [False] * len(pts)
    keep[0] = keep[-1] = True
    stack = [(0, len(pts) - 1)]
    while stack:
        i, j = stack.pop()
        ax, ay, bx, by = pts[i][1], pts[i][0], pts[j][1], pts[j][0]
        dx, dy = bx - ax, by - ay
        L = dx * dx + dy * dy
        best, bi = 0, -1
        for k in range(i + 1, j):
            px, py = pts[k][1], pts[k][0]
            if L == 0:
                d = (px - ax) ** 2 + (py - ay) ** 2
            else:
                u = max(0, min(1, ((px - ax) * dx + (py - ay) * dy) / L))
                d = (px - ax - u * dx) ** 2 + (py - ay - u * dy) ** 2
            if d > best:
                best, bi = d, k
        if bi >= 0 and best > tol * tol:
            keep[bi] = True
            stack += [(i, bi), (bi, j)]
    return [k for k, v in enumerate(keep) if v]


def _finish(rt: dict) -> dict:
    """Distância acumulada, nome da via principal e linha mais leve para rotas enormes."""
    pts = rt["pts"]
    cum = [0.0]
    for k in range(1, len(pts)):
        cum.append(cum[-1] + _km(pts[k - 1], pts[k]))
    for st in rt["steps"]:   # onde cada manobra fica ao longo do caminho (km desde a saída)
        if "i" in st:
            st["d"] = round(cum[min(len(cum) - 1, st.pop("i"))], 4)
        else:
            best, bd = 0, 1e9
            for k in range(0, len(pts), max(1, len(pts) // 4000)):
                dd = (pts[k][0] - st["at"][0]) ** 2 + (pts[k][1] - st["at"][1]) ** 2
                if dd < bd:
                    best, bd = k, dd
            st["d"] = round(cum[best], 4)
    # a via em que mais se anda (o "pela Av. ..." do resumo)
    by: dict = {}
    for st in rt["steps"]:
        if st.get("street"):
            by[st["street"]] = by.get(st["street"], 0) + st["km"]
    rt["via"] = max(by, key=by.get) if by else ""
    if len(pts) > 4500:
        tol = 0.00002
        idx = _simplify(pts, tol)
        while len(idx) > 4500:
            tol *= 1.8
            idx = _simplify(pts, tol)
        pts = [pts[k] for k in idx]
        cum = [cum[k] for k in idx]
    rt["pts"] = [[round(p[0], 6), round(p[1], 6)] for p in pts]
    rt["cum"] = [round(c, 4) for c in cum]
    rt["km"] = round(rt["km"], 2)
    rt["min"] = max(1, round(rt["s"] / 60))
    return rt


def route(a: dict, b: dict, mode: str) -> dict:
    """{"routes": [...], "source": ...} ou {"error": ...}."""
    errors = []
    for name, fn in (("valhalla", _valhalla), ("osrm", _osrm)):
        try:
            rts = fn(a, b, mode)
            rts = [r for r in rts if r["pts"]]
            if rts:
                return {"routes": [_finish(r) for r in rts[:3]], "source": name}
        except Exception as e:
            errors.append(f"{name}: {e}")
    return {"error": "; ".join(errors) or "sem rota"}


def links(a: dict, b: dict, mode: str) -> dict:
    g = (f"https://www.google.com/maps/dir/?api=1&origin={a['lat']:.6f},{a['lon']:.6f}&destination={b['lat']:.6f},{b['lon']:.6f}"
         f"&travelmode={MODES[mode][3]}")
    return {"google": g, "waze": f"https://waze.com/ul?ll={b['lat']:.6f},{b['lon']:.6f}&navigate=yes",
            "osm": f"https://www.openstreetmap.org/directions?route={a['lat']:.5f}%2C{a['lon']:.5f}%3B{b['lat']:.5f}%2C{b['lon']:.5f}"}


# ---------------------------------------------------------------- o pedido inteiro
def plan(intent: dict, here: dict | None, home_addr: dict | None = None) -> dict:
    """Acha origem e destino, calcula a rota. here = localização salva no navegador {lat, lon, label}."""
    mode = intent.get("mode") or "car"
    base = here if here and here.get("lat") is not None else None
    note = ""
    if not base:
        h = geo.home()
        if h:
            base = {"lat": h["lat"], "lon": h["lon"], "label": "centro de " + h["name"], "name": h["name"], "fallback": True}
            note = "fallback"
    # origem
    if intent.get("orig"):
        if HOME_RE.fullmatch(intent["orig"]) and (home_addr or here):
            o = dict(home_addr or here)
            o.setdefault("name", "Casa")
        else:
            o = search(intent["orig"], base)
            if not o:
                return {"error": "orig", "q": intent["orig"]}
    elif base:
        o = {"name": "Você" if not base.get("fallback") else base["name"], "label": base.get("label", ""), "lat": base["lat"], "lon": base["lon"]}
    else:
        return {"error": "nohere"}
    # destino
    if HOME_RE.fullmatch(intent["dest"]) and (home_addr or here):
        d = dict(home_addr or here)
        d["name"] = "Casa"
    else:
        d = search(intent["dest"], o)
        if not d:
            return {"error": "dest", "q": intent["dest"]}
    if _km([o["lat"], o["lon"]], [d["lat"], d["lon"]]) < 0.03:
        return {"error": "same", "orig": o, "dest": d}
    res = route(o, d, mode)
    if res.get("error"):
        return {"error": "route", "detail": res["error"], "orig": o, "dest": d, "mode": mode}
    return {"orig": o, "dest": d, "mode": mode, "routes": res["routes"], "source": res["source"], "links": links(o, d, mode),
            "note": note, "transit": bool(intent.get("transit")), "ask": intent.get("ask", "route"), "made": time.time()}


def fmt_km(km: float) -> str:
    if km < 1:
        return f"{round(km * 1000 / 10) * 10:.0f} m"
    return (f"{km:.1f}" if km < 100 else f"{km:,.0f}").replace(",", "X").replace(".", ",").replace("X", ".") + " km"


def fmt_min(m: float) -> str:
    m = int(round(m))
    if m < 60:
        return f"{m} min"
    h, mm = divmod(m, 60)
    return f"{h} h" + (f" {mm:02d}" if mm else "")


def line(p: dict, mode_ui: str = "bom") -> str:
    if p.get("error"):
        e = p["error"]
        if e == "dest":
            return f"Não encontrei \"{p['q']}\" no mapa, Senhor. Tente com o bairro ou a cidade (ex.: \"{p['q']}, Recife\")."
        if e == "orig":
            return f"Não encontrei o ponto de partida \"{p['q']}\", Senhor. Pode dizer o bairro ou a cidade?"
        if e == "nohere":
            return "Ainda não sei de onde o Senhor sai. Diga a partida (\"rota de Olinda até...\") ou salve sua localização nas configurações (📍)."
        if e == "same":
            return "O Senhor já está aí, praticamente no destino. 😄"
        return ("Não consegui traçar esse caminho agora, Senhor: o serviço de rotas não respondeu ou não existe caminho por terra entre os dois. "
                "Tente de novo em instantes.")
    r = p["routes"][0]
    how = MODES[p["mode"]][2]
    eta = (datetime.now() + timedelta(seconds=r["s"])).strftime("%H:%M")
    via = f", pela {r['via']}" if r.get("via") else ""
    start = {"medio": "Rota na tela, Senhor! 🗺️ ", "evil": "Lá vai a rota, humano. "}.get(mode_ui, "Rota traçada, Senhor. ")
    if p.get("ask") == "time":
        start = {"medio": "Dá uns ", "evil": "Uns ", "bom": "Leva cerca de "}.get(mode_ui, "Leva cerca de ")
        txt = f"{start}{fmt_min(r['min'])} {how} até {p['dest']['name']} ({fmt_km(r['km'])}{via}). Chegada por volta das {eta}."
    else:
        txt = f"{start}{fmt_km(r['km'])} {how} até {p['dest']['name']}, cerca de {fmt_min(r['min'])}{via}. Chegada por volta das {eta}."
    if len(p["routes"]) > 1:
        txt += f" Achei {len(p['routes'])} caminhos; o mais rápido está em destaque."
    if p["mode"] in ("car", "moto"):
        txt += " (tempo sem trânsito ao vivo)"
    if p.get("transit"):
        txt += " Rotas de ônibus e metrô eu ainda não tenho; mostrei de carro."
    if p.get("note") == "fallback":
        txt += f" Saí do {p['orig'].get('label') or 'centro da cidade'} porque ainda não sei onde o Senhor está: salve sua localização nas configurações (📍)."
    txt += " Para seguir no celular, é só escanear o QR code."
    return txt
