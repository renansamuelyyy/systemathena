"""
Terremotos no globo, com dados do USGS (Serviço Geológico dos EUA): grátis,
sem chave, atualizado a cada minuto.

  "mostra os terremotos", "terremotos de hoje", "terremotos do mês"
  "teve terremoto forte essa semana?", "qual foi o maior terremoto do mês?"
  "teve terremoto no Japão?", "terremotos no Chile"

Também tem o alerta automático: com a Athena aberta, a interface pergunta a
cada 5 minutos se aconteceu algum M6+ e avisa na hora.

As bordas das placas tectônicas vêm do modelo PB2002 (Bird, 2003), baixado
uma vez do GitHub e guardado em plates.json.
"""
import json
import math
import os
import random
import re
import threading
import time
import unicodedata

import requests

import geo
import caminhos

USGS = "https://earthquake.usgs.gov/earthquakes/feed/v1.0/summary/{feed}.geojson"
PERIODS = {"day": ("2.5_day", 2.5, "nas últimas 24 horas"), "week": ("2.5_week", 2.5, "nos últimos 7 dias"),
           "month": ("4.5_month", 4.5, "nos últimos 30 dias")}
TTL = 90
UA = {"User-Agent": "Athena-assistente-pessoal/1.0 (uso pessoal)"}
PLATES_FILE = os.path.join(caminhos.DADOS, "plates.json")
PLATES_URLS = ["https://raw.githubusercontent.com/fraxen/tectonicplates/master/GeoJSON/PB2002_boundaries.json",
               "https://cdn.jsdelivr.net/gh/fraxen/tectonicplates@master/GeoJSON/PB2002_boundaries.json"]

_lock = threading.Lock()
_cache: dict[str, tuple[float, list]] = {}
_plates: dict = {}

# ------------------------------------------------------------------ nomes em português
COUNTRIES = {
    "Japan": "Japão", "Indonesia": "Indonésia", "Chile": "Chile", "Peru": "Peru", "Mexico": "México", "Philippines": "Filipinas",
    "Papua New Guinea": "Papua-Nova Guiné", "Fiji": "Fiji", "Tonga": "Tonga", "Vanuatu": "Vanuatu", "New Zealand": "Nova Zelândia",
    "Solomon Islands": "Ilhas Salomão", "Taiwan": "Taiwan", "China": "China", "Turkey": "Turquia", "Türkiye": "Turquia",
    "Greece": "Grécia", "Italy": "Itália", "Iran": "Irã", "Afghanistan": "Afeganistão", "Pakistan": "Paquistão", "India": "Índia",
    "Nepal": "Nepal", "Myanmar": "Mianmar", "Russia": "Rússia", "Argentina": "Argentina", "Bolivia": "Bolívia", "Ecuador": "Equador",
    "Colombia": "Colômbia", "Guatemala": "Guatemala", "El Salvador": "El Salvador", "Nicaragua": "Nicarágua", "Costa Rica": "Costa Rica",
    "Panama": "Panamá", "Honduras": "Honduras", "Venezuela": "Venezuela", "Brazil": "Brasil", "Puerto Rico": "Porto Rico",
    "Dominican Republic": "República Dominicana", "Haiti": "Haiti", "Cuba": "Cuba", "Jamaica": "Jamaica", "Iceland": "Islândia",
    "Portugal": "Portugal", "Spain": "Espanha", "Morocco": "Marrocos", "Algeria": "Argélia", "Ethiopia": "Etiópia", "Kenya": "Quênia",
    "Tanzania": "Tanzânia", "Mozambique": "Moçambique", "Australia": "Austrália", "Canada": "Canadá", "Alaska": "Alasca, EUA",
    "Hawaii": "Havaí, EUA", "California": "Califórnia, EUA", "CA": "Califórnia, EUA", "Nevada": "Nevada, EUA", "NV": "Nevada, EUA",
    "Oklahoma": "Oklahoma, EUA", "OK": "Oklahoma, EUA", "Texas": "Texas, EUA", "TX": "Texas, EUA", "Washington": "Washington, EUA",
    "WA": "Washington, EUA", "Oregon": "Oregon, EUA", "Utah": "Utah, EUA", "Idaho": "Idaho, EUA", "Montana": "Montana, EUA",
    "Wyoming": "Wyoming, EUA", "Kazakhstan": "Cazaquistão", "Kyrgyzstan": "Quirguistão", "Tajikistan": "Tajiquistão",
    "Uzbekistan": "Uzbequistão", "Mongolia": "Mongólia", "Vietnam": "Vietnã", "Thailand": "Tailândia", "Malaysia": "Malásia",
    "Timor Leste": "Timor-Leste", "East Timor": "Timor-Leste", "Samoa": "Samoa", "American Samoa": "Samoa Americana",
    "Northern Mariana Islands": "Ilhas Marianas do Norte", "Guam": "Guam", "Micronesia": "Micronésia", "Kermadec Islands": "Ilhas Kermadec",
    "Iraq": "Iraque", "Syria": "Síria", "Saudi Arabia": "Arábia Saudita", "Yemen": "Iêmen", "Oman": "Omã", "Cyprus": "Chipre",
    "Albania": "Albânia", "Croatia": "Croácia", "Bosnia and Herzegovina": "Bósnia", "Romania": "Romênia", "Bulgaria": "Bulgária",
    "Svalbard and Jan Mayen": "Svalbard", "Norway": "Noruega", "Uganda": "Uganda", "Congo": "Congo", "Burundi": "Burundi",
    "Malawi": "Malawi", "Zambia": "Zâmbia", "South Africa": "África do Sul", "Madagascar": "Madagascar", "Bangladesh": "Bangladesh",
    "Bhutan": "Butão", "Sri Lanka": "Sri Lanka", "Trinidad and Tobago": "Trinidad e Tobago", "Barbados": "Barbados",
    "Martinique": "Martinica", "Guadeloupe": "Guadalupe", "Montserrat": "Montserrat", "U.S. Virgin Islands": "Ilhas Virgens (EUA)",
    "British Virgin Islands": "Ilhas Virgens Britânicas", "Wallis and Futuna": "Wallis e Futuna", "New Caledonia": "Nova Caledônia",
}
REGIONS = [  # trechos comuns do USGS sem cidade perto
    (r"Mid-Atlantic Ridge", "Dorsal Mesoatlântica"), (r"South Sandwich Islands region", "Ilhas Sandwich do Sul"),
    (r"South Sandwich Islands", "Ilhas Sandwich do Sul"), (r"Fiji region", "região de Fiji"), (r"south of the Fiji Islands", "ao sul de Fiji"),
    (r"Kermadec Islands region", "região das Ilhas Kermadec"), (r"Kuril Islands", "Ilhas Curilas"), (r"off the coast of", "na costa de"),
    (r"Easter Island region", "região da Ilha de Páscoa"), (r"southern East Pacific Rise", "Dorsal do Pacífico Leste (sul)"),
    (r"central East Pacific Rise", "Dorsal do Pacífico Leste"), (r"northern East Pacific Rise", "Dorsal do Pacífico Leste (norte)"),
    (r"Southwest Indian Ridge", "Dorsal do Sudoeste do Índico"), (r"Central Indian Ridge", "Dorsal Central do Índico"),
    (r"Southeast Indian Ridge", "Dorsal do Sudeste do Índico"), (r"Pacific-Antarctic Ridge", "Dorsal Pacífico-Antártica"),
    (r"Banda Sea", "Mar de Banda"), (r"Molucca Sea", "Mar das Molucas"), (r"Ceram Sea", "Mar de Ceram"), (r"Philippine Islands region", "região das Filipinas"),
    (r"Andreanof Islands, Aleutian Islands", "Ilhas Aleutas"), (r"Fox Islands, Aleutian Islands", "Ilhas Aleutas"),
    (r"Rat Islands, Aleutian Islands", "Ilhas Aleutas"), (r"Aleutian Islands", "Ilhas Aleutas"), (r"Gulf of California", "Golfo da Califórnia"),
    (r"Gulf of Alaska", "Golfo do Alasca"), (r"Prince Edward Islands region", "Ilhas Príncipe Eduardo"), (r"Bouvet Island region", "Ilha Bouvet"),
    (r"Balleny Islands region", "Ilhas Balleny"), (r"Macquarie Island region", "Ilha Macquarie"), (r"Owen Fracture Zone region", "Zona de Fratura Owen"),
    (r"Carlsberg Ridge", "Dorsal de Carlsberg"), (r"Mariana Islands region", "Ilhas Marianas"), (r"Izu Islands, Japan region", "Ilhas Izu, Japão"),
    (r"Bonin Islands, Japan region", "Ilhas Bonin, Japão"), (r"Ryukyu Islands, Japan", "Ilhas Ryukyu, Japão"), (r"Santa Cruz Islands", "Ilhas Santa Cruz"),
    (r"Loyalty Islands", "Ilhas da Lealdade"), (r"Tonga region", "região de Tonga"), (r"Samoa Islands region", "região de Samoa"),
    (r"Vanuatu region", "região de Vanuatu"), (r"New Ireland region", "Nova Irlanda"), (r"New Britain region", "Nova Bretanha"),
    (r"Bougainville region", "Bougainville"), (r"Kepulauan", "Ilhas"), (r"northern Mid-Atlantic Ridge", "Dorsal Mesoatlântica (norte)"),
    (r"southern Mid-Atlantic Ridge", "Dorsal Mesoatlântica (sul)"), (r"central Mid-Atlantic Ridge", "Dorsal Mesoatlântica (centro)"),
]
DIRS = {"N": "N", "S": "S", "E": "L", "W": "O", "NE": "NE", "NW": "NO", "SE": "SE", "SW": "SO", "NNE": "NNE", "NNW": "NNO",
        "SSE": "SSE", "SSW": "SSO", "ENE": "LNE", "ESE": "LSE", "WNW": "ONO", "WSW": "OSO"}


def _country_pt(name: str) -> str:
    name = name.strip()
    return COUNTRIES.get(name, name)


def place_pt(place: str) -> str:
    """'12 km SSW of Tobelo, Indonesia' → '12 km a SSO de Tobelo, Indonésia'."""
    if not place:
        return "local desconhecido"
    p = place.strip()
    m = re.match(r"^(\d+(?:\.\d+)?)\s*km\s+([NSEW]{1,3})\s+of\s+(.+)$", p)
    if m:
        km_, d, rest = m.groups()
        if "," in rest:
            city, country = rest.rsplit(",", 1)
            rest = f"{city.strip()}, {_country_pt(country)}"
        return f"{km_} km a {DIRS.get(d, d)} de {rest}"
    for rx, pt in sorted(REGIONS, key=lambda x: -len(x[0])):   # os mais específicos primeiro
        p = re.sub(rx, pt, p)
    if "," in p:
        a, b = p.rsplit(",", 1)
        return f"{a.strip()}, {_country_pt(b)}"
    return _country_pt(p)


def _norm(s: str) -> str:
    return "".join(c for c in unicodedata.normalize("NFD", s.lower()) if unicodedata.category(c) != "Mn")


# português → como aparece no texto do USGS
_PT_TO_EN = {}
for en, pt in COUNTRIES.items():
    if len(en) > 2:
        _PT_TO_EN.setdefault(_norm(pt.split(",")[0]), set()).add(en)
        _PT_TO_EN.setdefault(_norm(en), set()).add(en)
_PT_TO_EN.update({"eua": {"CA", "California", "Alaska", "Hawaii", "Nevada", "NV", "Oklahoma", "OK", "Texas", "TX", "Washington", "WA",
                          "Oregon", "Utah", "Idaho", "Montana", "Wyoming", "Puerto Rico"},
                  "estados unidos": {"CA", "California", "Alaska", "Hawaii", "Nevada", "NV", "Oklahoma", "OK", "Texas", "TX",
                                     "Washington", "WA", "Oregon", "Utah", "Idaho", "Montana", "Wyoming", "Puerto Rico"},
                  "america do sul": {"Chile", "Peru", "Argentina", "Bolivia", "Ecuador", "Colombia", "Venezuela", "Brazil"},
                  "aleutas": {"Aleutian"}, "fiji": {"Fiji"}})

# ------------------------------------------------------------------ pedidos no chat
_Q = r"(?:terremotos?|sismos?|abalos?\s+s[íi]smicos?|tremor(?:es)?(?:\s+de\s+terra)?)"
QUAKE_RE = re.compile(_Q, re.I)
ASK_RE = re.compile(r"(?:mostra|mostre|ver|v[êe]|exibe|abre|teve|houve|aconteceu|tem|algum|quantos?|onde|cad[êe]|maior|maiores|forte|fortes|"
                    r"rastreia|lista|[úu]ltimos?|recentes?|hoje|semana|m[êe]s|agora|ao\s+vivo|globo|no\s+mundo)", re.I)
NOT_RE = re.compile(r"o\s+que\s+(?:[ée]|causa)|como\s+(?:funciona|se\s+forma|acontece|surge)|por\s+que|porque|explica|escala\s+richter|"
                    r"se\s+proteger|o\s+que\s+fazer|kit|seguro|filme|s[ée]rie|sonhei|sonho", re.I)
REGION_RE = re.compile(r"\b(?:no|na|nos|nas|em|do|da|dos|das)\s+((?:[A-Za-zÀ-ÿ]+(?:[\s-](?:do|da|de|e)?\s*)?){1,3})\s*[?!.]*$", re.I)


def parse(text: str) -> dict | None:
    t = text.strip()
    if len(t) > 160 or not QUAKE_RE.search(t) or NOT_RE.search(t):
        return None
    if not ASK_RE.search(t) and not re.match(r"\s*(?:e\s+)?(?:os\s+)?" + _Q + r"\b", t, re.I):
        return None
    period = "week"
    if re.search(r"\bhoje\b|\b24\s*h|\bdo\s+dia\b|\bagora\b|[úu]ltimas\s+horas", t, re.I):
        period = "day"
    elif re.search(r"\bm[êe]s\b|30\s+dias", t, re.I):
        period = "month"
    focus = "biggest" if re.search(r"\bmaior(?:es)?\b|mais\s+forte", t, re.I) else None
    min_mag = 6.0 if re.search(r"\bfortes?\b|\bgrandes?\b|\bgraves?\b|\bperigos", t, re.I) and not focus else None
    region = None
    m = REGION_RE.search(t)
    if m:
        cand = _norm(m.group(1).strip())
        cand = re.sub(r"\s+(?:hoje|agora|essa\s+semana|esta\s+semana|esse\s+mes|este\s+mes|ontem)$", "", cand).strip()
        for key in sorted(_PT_TO_EN, key=len, reverse=True):
            if cand == key or cand.startswith(key + " ") or cand.endswith(" " + key):
                region = {"name": next((pt for en, pt in COUNTRIES.items() if _norm(pt.split(",")[0]) == key), key.title()),
                          "match": sorted(_PT_TO_EN[key])}
                break
        if region and region["name"].lower() in ("eua", "estados unidos"):
            region["name"] = "Estados Unidos"
    return {"period": period, "focus": focus, "min_mag": min_mag, "region": region}


# ------------------------------------------------------------------ dados do USGS
def _feed(feed: str) -> list:
    now = time.time()
    with _lock:
        hit = _cache.get(feed)
        if hit and now - hit[0] < TTL:
            return hit[1]
    r = requests.get(USGS.format(feed=feed), headers=UA, timeout=15)
    r.raise_for_status()
    out = []
    for f in r.json().get("features", []):
        p, g = f.get("properties") or {}, (f.get("geometry") or {}).get("coordinates") or [0, 0, 0]
        if p.get("mag") is None or (p.get("type") or "earthquake") != "earthquake":
            continue
        out.append({"id": f.get("id"), "mag": round(float(p["mag"]), 1), "place": place_pt(p.get("place") or ""),
                    "place_en": p.get("place") or "", "time": (p.get("time") or 0) / 1000, "lat": round(g[1], 3), "lon": round(g[0], 3),
                    "depth": round(g[2] or 0, 1), "tsunami": bool(p.get("tsunami")), "felt": p.get("felt"),
                    "alert": p.get("alert"), "url": p.get("url") or "", "sig": p.get("sig") or 0})
    out.sort(key=lambda q: -q["time"])
    with _lock:
        _cache[feed] = (now, out)
    return out


def _in_region(q: dict, region: dict) -> bool:
    txt = q["place_en"]
    return any(re.search(r"(?:^|[\s,])" + re.escape(m) + r"(?:$|[\s,])", txt) for m in region["match"])


def snapshot(period: str = "week", region: dict | None = None, min_mag: float | None = None) -> dict:
    feed, base, label = PERIODS.get(period, PERIODS["week"])
    items = _feed(feed)
    if region:
        items = [q for q in items if _in_region(q, region)]
    if min_mag:
        items = [q for q in items if q["mag"] >= min_mag]
    now = time.time()
    h = geo.home()
    nearest = None
    if h:
        for q in items:
            d = geo.km(h["lat"], h["lon"], q["lat"], q["lon"])
            q["dist_home"] = round(d)
            if nearest is None or d < nearest["dist_home"]:
                nearest = q
    biggest = max(items, key=lambda q: (q["mag"], q["time"]), default=None)
    # quantos por hora (24 h) ou por dia (semana/mês), para o gráfico
    span, step = (24 * 3600, 3600) if period == "day" else ((7 if period == "week" else 30) * 86400, 86400)
    bins = [0] * int(span // step)
    for q in items:
        k = int((now - q["time"]) // step)
        if 0 <= k < len(bins):
            bins[len(bins) - 1 - k] += 1
    cut = 600 if period != "month" else 700
    return {"period": period, "label": label, "base_mag": base, "min_mag": min_mag, "region": region, "now": now,
            "count": len(items), "m4": sum(q["mag"] >= 4 for q in items), "m5": sum(q["mag"] >= 5 for q in items),
            "m6": sum(q["mag"] >= 6 for q in items), "tsunami": [q for q in items if q["tsunami"]][:5],
            "biggest": biggest, "nearest": nearest, "home": {"name": h["name"], "lat": h["lat"], "lon": h["lon"]} if h else None,
            "bins": bins, "bin_h": step / 3600, "items": sorted(items, key=lambda q: -q["mag"])[:cut]}


def alerts(since: float, min_mag: float = 6.0) -> list:
    """Terremotos M6+ depois de 'since' (para o alerta automático)."""
    items = _feed("4.5_day")
    return [q for q in items if q["mag"] >= min_mag and q["time"] > since][:5]


# ------------------------------------------------------------------ placas tectônicas
def plates() -> dict:
    """Bordas das placas, simplificadas (1 casa decimal, sem pontos repetidos): ~30 KB."""
    if _plates:
        return _plates
    data = None
    try:
        with open(PLATES_FILE, encoding="utf-8") as f:
            data = json.load(f)
    except (OSError, ValueError):
        pass
    if not data:
        for url in PLATES_URLS:
            try:
                r = requests.get(url, headers=UA, timeout=20)
                r.raise_for_status()
                lines = []
                for feat in r.json().get("features", []):
                    g = feat.get("geometry") or {}
                    parts = g.get("coordinates") or []
                    if g.get("type") == "LineString":
                        parts = [parts]
                    for part in parts:
                        pts, last = [], None
                        for lon, lat in part:
                            pt = [round(lat, 1), round(lon, 1)]
                            if pt != last:
                                pts.append(pt); last = pt
                        if len(pts) > 1:
                            lines.append(pts)
                data = {"lines": lines, "credit": "Bird (2003), PB2002"}
                with open(PLATES_FILE, "w", encoding="utf-8") as f:
                    json.dump(data, f, separators=(",", ":"))
                break
            except Exception:
                continue
    if data:
        _plates.update(data)
    return _plates or {"lines": []}


# ------------------------------------------------------------------ respostas prontas
def _m(x: float) -> str:
    return f"{x:.1f}".replace(".", ",")


def ago(ts: float) -> str:
    m = max(0, int((time.time() - ts) // 60))
    if m < 60:
        return f"há {m} min" if m > 1 else "agora há pouco"
    h = m // 60
    if h < 24:
        return f"há {h} hora" + ("s" if h > 1 else "")
    d = h // 24
    return f"há {d} dia" + ("s" if d > 1 else "")


LINES = {
    "list": {"bom": ["{label_cap}, {foram} {n_txt} de magnitude {base} ou mais{where}, Senhor. O maior: M{bm} {bplace}, {bago}.{extra}"],
             "medio": ["{label_cap}, a Terra tremeu {vezes}{where} (M{base}+), Senhor! O maior foi M{bm} {bplace}, {bago}.{extra}"],
             "evil": ["{n_txt_cap}{where} {label}, humano. O maior, M{bm} {bplace}, {bago}. O planeta também não te aguenta.{extra}"]},
    "biggest": {"bom": ["O maior terremoto {label}{where} foi de magnitude {bm}, {bplace}, {bago}, Senhor, a {bdepth} km de profundidade.{extra}"],
                "medio": ["O mais forte {label}{where}: M{bm}, {bplace}, {bago}. Profundidade de {bdepth} km, Senhor.{extra}"],
                "evil": ["M{bm}, {bplace}, {bago}. Foi o maior {label}{where}, humano. {bdepth} km de profundidade.{extra}"]},
    "strong": {"bom": ["Sim, Senhor: {label} houve {n} terremoto{s} forte{s} (M6+){where}. O maior: M{bm} {bplace}, {bago}.{extra}"],
               "medio": ["Teve sim, Senhor! {n} terremoto{s} M6+ {label}{where}. O maior: M{bm} {bplace}, {bago}.{extra}"],
               "evil": ["Teve, humano. {n} M6+ {label}{where}. O maior: M{bm} {bplace}, {bago}.{extra}"]},
    "none": {"bom": ["Nenhum terremoto{strong} registrado{where} {label}, Senhor (magnitude {base} ou mais). Abri o globo com os do mundo todo."],
             "medio": ["Tudo calmo{where} {label}, Senhor: nenhum terremoto{strong} (M{base}+). Mostrei o resto do mundo no globo."],
             "evil": ["Nada{where} {label}, humano. Nenhum terremoto{strong}. Que tédio. Mostrei o resto do mundo."]},
    "fail": {"bom": ["Não consegui falar com o USGS agora, Senhor. Tente de novo em instantes."],
             "medio": ["O USGS não respondeu agora, Senhor. Tenta de novo daqui a pouco."],
             "evil": ["O USGS me ignorou, humano. Tenta depois."]},
}


MASC = {"Japão", "Chile", "Peru", "México", "Equador", "Irã", "Iraque", "Nepal", "Paquistão", "Afeganistão", "Brasil", "Canadá",
        "Haiti", "Panamá", "Vietnã", "Marrocos", "Alasca", "Havaí", "Texas", "Oklahoma", "Cazaquistão", "Quirguistão", "Tajiquistão",
        "Uzbequistão", "Iêmen", "Omã", "Butão", "Sri Lanka", "Congo", "Burundi", "Malawi", "Quênia", "Equador", "Mianmar"}
NO_ART = {"Taiwan", "Cuba", "Portugal", "Fiji", "Tonga", "Vanuatu", "Samoa", "Guam", "Timor-Leste", "Madagascar", "Moçambique",
          "El Salvador", "Honduras", "Porto Rico", "Chipre", "Barbados", "Montserrat", "Svalbard", "Nevada", "Utah", "Idaho",
          "Montana", "Wyoming", "Washington", "Oregon", "Trinidad e Tobago", "Wallis e Futuna", "Martinica", "Guadalupe"}


def _where(name: str) -> str:
    """"no Japão", "na Indonésia", "nas Filipinas", "nos Estados Unidos", "em Taiwan"."""
    n = name.split(",")[0].strip()
    if n == "Estados Unidos":
        return "nos Estados Unidos"
    if n.startswith("Ilhas") or n in ("Filipinas",):
        return "nas " + n
    if n in NO_ART:
        return "em " + n
    if n in MASC:
        return "no " + n
    return "na " + n


def reply(intent: dict, mode: str) -> tuple[str, dict | None]:
    pick = lambda k: random.choice(LINES[k].get(mode, LINES[k]["bom"]))
    period, region, min_mag = intent["period"], intent.get("region"), intent.get("min_mag")
    try:
        snap = snapshot(period, region, min_mag)
    except Exception:
        return pick("fail"), None
    where = (" " + _where(region["name"])) if region else ""
    label = PERIODS[period][2]
    base = _m(PERIODS[period][1])
    n = snap["count"]
    n_txt = f"{n} terremoto" + ("s" if n != 1 else "")
    ctx = {"label": label, "label_cap": label[:1].upper() + label[1:], "where": where, "base": base, "n": n, "n_txt": n_txt,
           "n_txt_cap": n_txt, "foram": "foram" if n != 1 else "foi", "vezes": f"{n} vez" + ("es" if n != 1 else "")}
    if not snap["count"]:
        if region or min_mag:   # mostra o mundo todo no globo
            try:
                world = snapshot(period)
                world["empty_filter"] = {"region": region, "min_mag": min_mag}
                snap = world
            except Exception:
                pass
        return pick("none").format(**ctx, strong=" forte" if min_mag else ""), snap
    b = snap["biggest"]
    extra = ""
    if b.get("tsunami"):
        extra = " ⚠️ O USGS marcou alerta de tsunami para ele."
    if snap.get("nearest") and snap.get("home") and not region:
        nr = snap["nearest"]
        dist = f"{nr['dist_home']:,}".replace(",", ".")
        extra += f" O mais perto de {snap['home']['name']} foi M{_m(nr['mag'])}, a {dist} km daqui."
    ctx.update(bm=_m(b["mag"]), bplace=("a " + b["place"]) if re.match(r"^\d", b["place"]) else ("em " + b["place"]),
               bago=ago(b["time"]), bdepth=f"{b['depth']:.0f}", extra=extra, s="s" if snap["count"] > 1 else "")
    kind = "biggest" if intent.get("focus") == "biggest" else "strong" if min_mag else "list"
    return pick(kind).format(**ctx), snap


def for_history(snap: dict) -> str:
    b = snap.get("biggest") or {}
    return (f"[a interface mostrou {snap['count']} terremotos {snap['label']} no globo"
            + (f"; maior M{b.get('mag')} {b.get('place')}" if b else "") + "]")
