"""
Atlas interno da Athena: encontra lugares pelo nome, sem internet e sem
inventar coordenadas.

Dados do Natural Earth (domínio público), com os nomes em português:
  ~250 países, ~7.300 cidades, ~630 montanhas e picos, desertos, cordilheiras,
  planaltos, ilhas, mares, golfos, estreitos e oceanos.

Arquivos (gerados uma vez, ficam em atlas/):
  gazetteer.json  → nomes, tipo, posição, população, enquadramento
  countries.json  → contorno de cada país (para pintar no globo)
  regions.json    → contorno de desertos, cordilheiras, planaltos...

O que não estiver aqui (Torre Eiffel, um estádio, um bairro) vai para o
Nominatim/OpenStreetMap, pelo geo.py.
"""
import difflib
import json
import os
import re
import threading
import unicodedata

import geo
import caminhos

DIR = caminhos.ATLAS
_lock = threading.Lock()
_data: dict = {}

# apelidos comuns em português que o Natural Earth não tem
ALIASES = {
    "eua": "USA", "estados unidos": "USA", "estados unidos da america": "USA", "america": "USA", "usa": "USA",
    "inglaterra": "GBR", "gra bretanha": "GBR", "gra-bretanha": "GBR", "reino unido": "GBR", "escocia": "GBR", "pais de gales": "GBR",
    "holanda": "NLD", "paises baixos": "NLD", "russia": "RUS", "coreia do sul": "KOR", "coreia do norte": "PRK",
    "republica tcheca": "CZE", "tchequia": "CZE", "chequia": "CZE", "costa do marfim": "CIV", "suazilandia": "SWZ", "essuatini": "SWZ",
    "birmania": "MMR", "myanmar": "MMR", "mianmar": "MMR", "timor leste": "TLS", "vaticano": "VAT", "cidade do vaticano": "VAT",
    "congo": "COG", "republica democratica do congo": "COD", "rd congo": "COD", "rdc": "COD", "emirados arabes": "ARE", "emirados": "ARE",
    "arabia saudita": "SAU", "africa do sul": "ZAF", "nova zelandia": "NZL", "taiwan": "TWN", "palestina": "PSX", "kosovo": "KOS",
    "macedonia": "MKD", "bosnia": "BIH", "uniao sovietica": "RUS", "urss": "RUS", "persia": "IRN", "ceilao": "LKA",
    "irlanda": "IRL", "republica da irlanda": "IRL", "irlanda do norte": "GBR", "china continental": "CHN", "laos": "LAO",
    "vietna": "VNM", "vietname": "VNM", "ira": "IRN", "iran": "IRN", "siria": "SYR", "quenia": "KEN", "camaroes": "CMR",
}
REGION_ALIASES = {  # regiões famosas com outro nome no Natural Earth
    "amazonia": "bacia do rio amazonas", "floresta amazonica": "bacia do rio amazonas", "amazonia brasileira": "bacia do rio amazonas",
    "regiao amazonica": "bacia do rio amazonas", "floresta amazonia": "bacia do rio amazonas", "saara": "deserto do sara",
    "sahara": "deserto do sara", "himalaia": "himalaias", "himalaya": "himalaias", "everest": "evereste", "monte everest": "evereste",
    "patagonia": "patagonia", "stalingrado": "volgogrado", "leningrado": "sao petersburgo", "caribe": "mar das caraibas", "mar do caribe": "mar das caraibas", "caribbean": "mar das caraibas",
}
CITY_ALIASES = {  # nomes que costumam vir diferentes
    "nova york": "New York", "nova iorque": "New York", "nyc": "New York", "sao paulo": "São Paulo", "rio": "Rio de Janeiro",
    "cidade do mexico": "Mexico City", "pequim": "Beijing", "toquio": "Tokyo", "londres": "London", "moscou": "Moscow",
    "cidade do cabo": "Cape Town", "cairo": "Cairo", "deli": "Delhi", "nova deli": "New Delhi", "bombaim": "Mumbai",
    "xangai": "Shanghai", "seul": "Seoul", "hong kong": "Hong Kong", "cingapura": "Singapore", "singapura": "Singapore",
    "jerusalem": "Jerusalem", "meca": "Mecca", "istambul": "Istanbul", "constantinopla": "Istanbul", "atenas": "Athens",
    "roma": "Rome", "veneza": "Venice", "florenca": "Florence", "napoles": "Naples", "milao": "Milan", "genebra": "Geneva",
    "viena": "Vienna", "praga": "Prague", "varsovia": "Warsaw", "berlim": "Berlin", "munique": "Munich", "colonia": "Cologne",
    "bruxelas": "Brussels", "amsterda": "Amsterdam", "copenhague": "Copenhagen", "estocolmo": "Stockholm", "helsinque": "Helsinki",
    "dublin": "Dublin", "edimburgo": "Edinburgh", "lisboa": "Lisbon", "porto": "Porto", "sevilha": "Seville", "barcelona": "Barcelona",
    "havana": "Havana", "bogota": "Bogotá", "assuncao": "Asunción", "brasilia": "Brasília", "filadelfia": "Philadelphia",
    "nova orleans": "New Orleans", "sao francisco": "San Francisco", "los angeles": "Los Angeles", "las vegas": "Las Vegas",
    "hiroshima": "Hiroshima", "nagasaki": "Nagasaki", "quioto": "Kyoto", "kioto": "Kyoto", "pyongyang": "Pyongyang",
    "teera": "Tehran", "bagda": "Baghdad", "damasco": "Damascus", "beirute": "Beirut", "cabul": "Kabul", "argel": "Algiers",
    "tunis": "Tunis", "casablanca": "Casablanca", "marrakech": "Marrakesh", "dacar": "Dakar", "nairobi": "Nairobi",
    "joanesburgo": "Johannesburg", "luanda": "Luanda", "maputo": "Maputo", "sydney": "Sydney", "melbourne": "Melbourne",
    "pripyat": "Pripyat", "chernobyl": "Chernobyl", "tchernobil": "Chernobyl", "kiev": "Kyiv", "kyiv": "Kyiv",
}
KIND_GROUPS = {
    "country": {"country"}, "city": {"city"}, "mountain": {"mountain", "range/mtn", "spot elevation", "pass"},
    "water": {"ocean", "sea", "bay", "gulf", "strait", "channel", "sound", "lagoon", "inlet", "fjord", "river", "waterfall", "reef"},
    "region": {"desert", "plateau", "basin", "plain", "tundra", "wetlands", "lowland", "valley", "delta", "geoarea", "continent",
               "peninsula", "coast", "isthmus", "gorge", "depression"},
    "island": {"island", "island group"},
}
PREFIX = re.compile(r"^(?:o|a|os|as|cidade de|cidade do|cidade da|monte|mount|mt\.?|pico|deserto do|deserto de|deserto da|"
                    r"oceano|mar do|mar da|mar de|golfo do|golfo de|ilha de|ilhas|estreito de|cordilheira dos|cordilheira do|cordilheira de)\s+")


def norm(s: str) -> str:
    s = "".join(c for c in unicodedata.normalize("NFD", str(s).lower()) if unicodedata.category(c) != "Mn")
    s = re.sub(r"[’'`´]", "", s)
    return re.sub(r"[^a-z0-9]+", " ", s).strip()


def _load():
    with _lock:
        if _data:
            return _data
        with open(os.path.join(DIR, "gazetteer.json"), encoding="utf-8") as f:
            recs = json.load(f)
        idx: dict[str, list] = {}
        countries = {}
        for r in recs:
            keys = {norm(n) for n in r["names"]} | {norm(r["n"])}
            for k in keys:
                if k:
                    idx.setdefault(k, []).append(r)
            if r["k"] == "country":
                countries[r["a3"]] = r
        _data.update(recs=recs, idx=idx, countries=countries, keys=list(idx))
        return _data


def _shapes(name: str) -> dict:
    key = "shape_" + name
    if key not in _data:
        with open(os.path.join(DIR, name + ".json"), encoding="utf-8") as f:
            _data[key] = json.load(f)
    return _data[key]


_stats = None


def country_stats(a3: str) -> dict | None:
    """Área (km², calculada do contorno 1:10m), população e PIB (Natural Earth) de um país."""
    global _stats
    if _stats is None:
        try:
            with open(os.path.join(DIR, "country_stats.json"), encoding="utf-8") as f:
                _stats = json.load(f)
        except (OSError, ValueError):
            _stats = {}
    return _stats.get(a3)


def country_shape(a3: str):
    return _shapes("countries").get(a3)


def region_shape(rid: str):
    if rid.startswith("L"):
        return _shapes("lines").get(rid)
    return _shapes("regions").get(rid)


def find_country(name: str) -> dict | None:
    d = _load()
    k = norm(name)
    if k in ALIASES:
        return d["countries"].get(ALIASES[k])
    for r in d["idx"].get(k, []):
        if r["k"] == "country":
            return r
    k2 = re.sub(r"^(?:o|a|os|as)\s+", "", k)
    for r in d["idx"].get(k2, []):
        if r["k"] == "country":
            return r
    return None


def _score(r: dict, want: set | None) -> float:
    s = 0.0
    if want and r["k"] in want:
        s += 100
    if r["k"] == "country":
        s += 40
    elif r["k"] == "city":
        s += 10 + min(25, (r.get("pop") or 0) / 400_000) + (8 if r.get("cap") else 0) - r.get("rank", 10) * 0.5
    else:
        s += 18 - r.get("rank", 9)
    return s


def _pack(r: dict, query: str) -> dict:
    label = query.split(",")[0].strip()
    out = {"name": label if len(label) > 1 else r["n"], "atlas_name": r["n"], "lat": r["la"], "lon": r["lo"], "kind": r["k"], "src": "atlas", "query": query}
    for k in ("a3", "bb", "rid", "alt", "pop"):
        if r.get(k) is not None:
            out[k] = r[k]
    if r["k"] == "city":
        cn = r.get("cc")
        c = _load()["countries"].get(cn)
        out["country"] = c["n"] if c else r.get("cn", "")
        out["a3"] = cn
    return out


def lookup(query: str, kind: str | None = None, web: bool = True) -> dict | None:
    """'Southampton, Reino Unido' → {name, lat, lon, kind, ...} ou None."""
    if not query or not str(query).strip():
        return None
    d = _load()
    raw = str(query).strip()
    parts = [p.strip() for p in raw.split(",") if p.strip()]
    main, ctx = parts[0], parts[1:]
    want = KIND_GROUPS.get(kind or "")
    k = norm(main)
    # contexto: país (filtra cidades) ou estado
    ctx_a3, ctx_adm = None, None
    for c in ctx:
        cr = find_country(c)
        if cr:
            ctx_a3 = cr["a3"]
        else:
            ctx_adm = norm(c)

    cands = list(d["idx"].get(k, []))
    if k in REGION_ALIASES:
        cands = list(d["idx"].get(norm(REGION_ALIASES[k]), [])) or cands
    exact_country = next((r for r in cands if r["k"] == "country"), None)
    if k in ALIASES and kind in (None, "", "country"):
        exact_country = d["countries"].get(ALIASES[k]) or exact_country
    if not ctx and (kind in (None, "", "country")):
        c = exact_country or (None if cands else find_country(main))
        if c and (not want or "country" in want or not [r for r in cands if r["k"] != "country"]):
            return _pack(c, raw)
    if not cands and k in CITY_ALIASES:
        cands = list(d["idx"].get(norm(CITY_ALIASES[k]), []))
    if not cands:
        k2 = PREFIX.sub("", k)
        cands = list(d["idx"].get(k2, [])) or (list(d["idx"].get(norm(CITY_ALIASES.get(k2, "")), [])) if k2 in CITY_ALIASES else [])
    if not cands:   # variações comuns: "Elbrus" ↔ "Monte Elbrus", "Vinson" ↔ "Maciço Vinson", "Vitória" ↔ "Lago Vitória"
        base = re.sub(r"^(?:monte|macico|pico|lago|rio|ilha|ilhas|deserto d[oae]|cordilheira d[oae]s?|mar d[oae]|golfo d[oae]|cidade de)\s+", "", k)
        for pre in ("", "monte ", "macico ", "pico ", "lago ", "rio ", "ilhas ", "ilha ", "deserto do ", "deserto de ", "mar do ", "golfo do "):
            if base and pre + base != k and (pre + base) in d["idx"]:
                cands = list(d["idx"][pre + base])
                break
    if not cands and len(k) >= 5:
        near = difflib.get_close_matches(k, d["keys"], n=3, cutoff=0.9)
        for n in near:
            cands += d["idx"][n]
    weak = False
    if ctx_a3:
        f = [r for r in cands if r.get("cc") == ctx_a3 or r.get("a3") == ctx_a3]
        cands = f or ([] if any(r["k"] == "city" for r in cands) else cands)
    if ctx_adm and cands:
        f = [r for r in cands if norm(r.get("adm1", "")) == ctx_adm]
        weak = not f                      # "Paris, Texas": o atlas só conhece a Paris da França
        cands = f or cands
    if cands and not (weak and web):
        best = max(cands, key=lambda r: _score(r, want))
        return _pack(best, raw)
    if web:
        try:
            p = geo._nominatim(raw)
        except Exception:
            p = None
        if p:
            out = {"name": p["name"], "lat": p["lat"], "lon": p["lon"], "kind": p.get("kind") or "place", "src": "osm", "query": raw}
            if p.get("bbox"):
                b = p["bbox"]
                out["bb"] = [round(b[0], 2), round(b[1], 2), round(b[2], 2), round(b[3], 2)]
            if p.get("country"):
                out["country"] = p["country"]
            return out
    if cands:
        return _pack(max(cands, key=lambda r: _score(r, want)), raw)
    return None
