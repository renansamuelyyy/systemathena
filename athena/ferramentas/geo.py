"""
Mapa holográfico: entende "onde fica X", "mostra X no mapa", "mapa de X" e
"distância entre A e B", encontra o lugar no OpenStreetMap (Nominatim, sem
chave) e junta distância da sua cidade, hora local e clima de lá agora.

O Nominatim pede no máximo 1 busca por segundo e um nome de aplicativo no
cabeçalho; as buscas ficam guardadas em memória para não repetir.
"""
import math
import os
import re
import threading
import time
from datetime import datetime, timedelta, timezone

import requests

UA = {"User-Agent": "Athena-assistente-pessoal/1.0 (uso pessoal)", "Accept-Language": "pt-BR,pt;q=0.9"}
_cache: dict[str, dict | None] = {}
_lock = threading.Lock()
_last_call = [0.0]

WEATHER = {0: ("céu limpo", "☀️"), 1: ("poucas nuvens", "🌤️"), 2: ("parcialmente nublado", "⛅"), 3: ("nublado", "☁️"),
           45: ("neblina", "🌫️"), 48: ("neblina", "🌫️"), 51: ("garoa", "🌦️"), 53: ("garoa", "🌦️"), 55: ("garoa", "🌦️"),
           61: ("chuva leve", "🌧️"), 63: ("chuva", "🌧️"), 65: ("chuva forte", "🌧️"), 71: ("neve", "🌨️"), 73: ("neve", "🌨️"),
           75: ("neve forte", "🌨️"), 80: ("pancadas de chuva", "🌦️"), 81: ("pancadas de chuva", "🌦️"),
           82: ("pancadas fortes", "⛈️"), 95: ("tempestade", "⛈️"), 96: ("tempestade", "⛈️"), 99: ("tempestade", "⛈️")}

# ---------------------------------------------------------------- pedidos
_LEAD = r"^\s*(?:(?:ei|athena)[,!:]?\s+)*(?:(?:por favor|pf)[,]?\s+)?(?:(?:voc[êe]|vc)\s+)?(?:(?:pode|consegue|sabe)\s+)?(?:me\s+)?(?:diz(?:er)?\s+)?"
_ART = r"(?:(?:o|a|os|as)\s+)?"
PLACE_RES = [
    re.compile(_LEAD + r"(?:(?:mostr[ae]|mostrar|diz|fala|sabe)\s+(?:pra\s+mim\s+)?)?onde\s+(?:que\s+)?(?:fica|[ée]|est[áa]|ficam|s[ãa]o)\s+" + _ART + r"(?P<q>.+?)\s*\??$", re.I),
    re.compile(_LEAD + r"(?:quero|queria|gostaria\s+de)\s+(?:ver|conhecer)\s+" + _ART + r"(?P<q>.+?)\s+no\s+mapa\s*[.!?]*$", re.I),
    re.compile(_LEAD + r"(?:procur[ae]|procurar|ach[ae]|achar|abr[ae]|abrir|coloc[ae]|bot[ae])\s+" + _ART + r"(?P<q>.+?)\s+no\s+mapa\s*[.!?]*$", re.I),
    re.compile(_LEAD + r"cad[êe]\s+" + _ART + r"(?P<q>.+?)\s*\??$", re.I),
    re.compile(_LEAD + r"(?:mostr[ae]|mostrar|exib[ae]|exibir|localiz[ae])\s+" + _ART + r"(?P<q>.+?)\s+no\s+mapa\s*[.!?]*$", re.I),
    re.compile(_LEAD + r"(?:(?:abr[ae]|abrir|mostr[ae]|mostrar|ver|v[êe])\s+)?(?:o\s+)?mapa\s+(?:de|do|da|dos|das)\s+(?P<q>.+?)\s*[.!?]*$", re.I),
    re.compile(_LEAD + r"(?:localiz[ae]|localizar)\s+" + _ART + r"(?P<q>.+?)\s*[.!?]*$", re.I),
    re.compile(_LEAD + r"(?:qual\s+[ée]\s+)?a\s+localiza[çc][ãa]o\s+(?:de|do|da|dos|das)\s+(?P<q>.+?)\s*\??$", re.I),
]
DIST_RES = [
    re.compile(r"dist[âa]ncia\s+(?:entre|de|da|do)\s+(?P<a>.+?)\s+(?:e|at[ée]|para|pra|a)\s+(?P<b>.+?)\s*\??$", re.I),
    re.compile(r"quant[oa]s?\s+(?:km|quil[ôo]metros|milhas)\s+(?:tem\s+|h[áa]\s+|s[ãa]o\s+|d[áa]\s+)?(?:de|da|do|entre)\s+(?P<a>.+?)\s+(?:at[ée]|para|pra|a|e)\s+(?P<b>.+?)\s*\??$", re.I),
]
# "onde fica o arquivo .env?" não é lugar no mapa
NOT_PLACE = re.compile(r"arquivo|pasta|bot[ãa]o|configura|op[çc][ãa]o|menu|engrenagem|tecla|atalho|senha|chave|\.env|\bapi\b|"
                       r"c[óo]digo|fun[çc][ãa]o|vari[áa]vel|erro|aba\b|painel|player|m[úu]sica|tarefa|link|site|p[áa]gina|"
                       r"diferen[çc]a|problema|resposta|culpa|gra[çc]a|\bisso\b|\bisto\b|\bele\b|\bela\b|\bmeus?\b|\bminhas?\b|\bseus?\b|\bsuas?\b|"
                       r"fone|celular|chave|carteira|controle|[óo]culos|rem[ée]dio", re.I)


def _clean(q: str) -> str:
    q = re.sub(r"\s+(?:pra mim|para mim|por favor|a[íi]|agora|no mapa)\s*$", "", q.strip(" ?!.,\"'"), flags=re.I)
    q = re.sub(r"^(?:o|a|os|as)\s+", "", q.strip(" ?!.,\"'"), flags=re.I)
    return q.strip(" ?!.,\"'")


CEP_RE = re.compile(r"\b(\d{5})-?(\d{3})\b")
CEP_WORD = re.compile(r"\bcep\b|endere[çc]o|onde fica|rua do|que rua|qual (?:a )?rua|mapa", re.I)


def parse(text: str) -> dict | None:
    t = text.strip()
    m = CEP_RE.search(t)
    if m and CEP_WORD.search(t):
        return {"kind": "cep", "queries": [m.group(1) + "-" + m.group(2)]}
    for rx in DIST_RES:
        m = rx.search(t)
        if m:
            a, b = _clean(m.group("a")), _clean(m.group("b"))
            if a and b and not NOT_PLACE.search(a + " " + b):
                return {"kind": "distance", "queries": [a, b]}
    for rx in PLACE_RES:
        m = rx.search(t)
        if m:
            q = _clean(m.group("q"))
            if 2 <= len(q) <= 80 and len(q.split()) <= 9 and not NOT_PLACE.search(q):
                return {"kind": "place", "queries": [q]}
    return None


# ---------------------------------------------------------------- busca
def _nominatim(q: str) -> dict | None:
    with _lock:
        if q.lower() in _cache:
            return _cache[q.lower()]
        wait = 1.05 - (time.time() - _last_call[0])
        if wait > 0:
            time.sleep(wait)
        _last_call[0] = time.time()
    r = requests.get("https://nominatim.openstreetmap.org/search",
                     params={"q": q, "format": "jsonv2", "limit": 1, "addressdetails": 1, "accept-language": "pt-BR"},
                     headers=UA, timeout=12)
    r.raise_for_status()
    data = r.json()
    place = None
    if data:
        d = data[0]
        addr = d.get("address") or {}
        bb = [float(x) for x in d.get("boundingbox") or []]  # [sul, norte, oeste, leste]
        city = addr.get("city") or addr.get("town") or addr.get("village") or addr.get("municipality") or addr.get("state") or ""
        name = d.get("name") or (d.get("display_name") or q).split(",")[0]
        place = {"query": q, "name": name, "full": d.get("display_name", ""), "lat": float(d["lat"]), "lon": float(d["lon"]),
                 "city": city if city != name else "", "country": addr.get("country", ""),
                 "kind": d.get("addresstype") or d.get("type") or "", "bbox": bb if len(bb) == 4 else None}
    with _lock:
        _cache[q.lower()] = place
    return place


_home: dict = {}


def home() -> dict | None:
    """Coordenadas da sua cidade (WEATHER_CITY), para calcular distâncias."""
    city = os.environ.get("WEATHER_CITY", "").strip()
    if not city:
        return None
    if _home.get("city") == city:
        return _home["data"]
    try:
        g = requests.get("https://geocoding-api.open-meteo.com/v1/search",
                         params={"name": city, "count": 1, "language": "pt"}, timeout=10).json()
        res = (g.get("results") or [None])[0]
        data = {"name": res["name"], "lat": res["latitude"], "lon": res["longitude"]} if res else None
    except Exception:
        data = None
    _home.update(city=city, data=data)
    return data


def km(a_lat, a_lon, b_lat, b_lon) -> float:
    p1, p2 = math.radians(a_lat), math.radians(b_lat)
    dp, dl = p2 - p1, math.radians(b_lon - a_lon)
    h = math.sin(dp / 2) ** 2 + math.cos(p1) * math.cos(p2) * math.sin(dl / 2) ** 2
    return 6371.0 * 2 * math.asin(math.sqrt(h))


def _local(place: dict) -> None:
    """Hora local e clima de lá agora (Open-Meteo)."""
    try:
        f = requests.get("https://api.open-meteo.com/v1/forecast",
                         params={"latitude": place["lat"], "longitude": place["lon"],
                                 "current": "temperature_2m,weather_code", "timezone": "auto"}, timeout=10).json()
        off = int(f.get("utc_offset_seconds", 0))
        place["local_time"] = (datetime.now(timezone.utc) + timedelta(seconds=off)).strftime("%H:%M")
        place["utc_offset_h"] = off / 3600
        cur = f.get("current") or {}
        desc, icon = WEATHER.get(cur.get("weather_code"), ("—", "🌡️"))
        if cur.get("temperature_2m") is not None:
            place["weather"] = {"temp": round(cur["temperature_2m"]), "desc": desc, "icon": icon}
    except Exception:
        pass


def _cep(cep: str) -> dict | None:
    """Endereço do CEP (BrasilAPI, com ViaCEP de reserva) e coordenadas para o mapa."""
    cep = re.sub(r"\D", "", cep)
    addr = None
    try:
        r = requests.get(f"https://brasilapi.com.br/api/cep/v2/{cep}", headers=UA, timeout=10)
        if r.ok:
            d = r.json()
            coords = ((d.get("location") or {}).get("coordinates") or {})
            addr = {"street": d.get("street") or "", "district": d.get("neighborhood") or "", "city": d.get("city") or "",
                    "state": d.get("state") or "", "lat": coords.get("latitude"), "lon": coords.get("longitude")}
    except Exception:
        pass
    if not addr:
        try:
            r = requests.get(f"https://viacep.com.br/ws/{cep}/json/", headers=UA, timeout=10)
            d = r.json() if r.ok else {}
            if d and not d.get("erro"):
                addr = {"street": d.get("logradouro") or "", "district": d.get("bairro") or "", "city": d.get("localidade") or "",
                        "state": d.get("uf") or "", "lat": None, "lon": None}
        except Exception:
            pass
    if not addr:
        return None
    lat, lon = addr["lat"], addr["lon"]
    try:
        lat, lon = float(lat), float(lon)
    except (TypeError, ValueError):
        lat = lon = None
    bbox = None
    if lat is None:   # sem coordenadas: procura o endereço no mapa (rua, depois bairro, depois cidade)
        for q in (f"{addr['street']}, {addr['city']}, {addr['state']}, Brasil", f"{addr['district']}, {addr['city']}, {addr['state']}, Brasil",
                  f"{addr['city']}, {addr['state']}, Brasil"):
            if q.startswith(", ") or not q.strip(", "):
                continue
            try:
                g = _nominatim(q)
            except Exception:
                g = None
            if g:
                lat, lon, bbox = g["lat"], g["lon"], g.get("bbox")
                break
    if lat is None:
        return None
    if not bbox:   # ~300 m em volta
        bbox = [lat - 0.003, lat + 0.003, lon - 0.004, lon + 0.004]
    fmt = f"{cep[:5]}-{cep[5:]}"
    name = addr["street"] or addr["district"] or addr["city"] or fmt
    full = ", ".join(x for x in (addr["street"], addr["district"], f"{addr['city']} - {addr['state']}".strip(" -"), f"CEP {fmt}") if x)
    return {"query": fmt, "name": name, "full": full, "lat": lat, "lon": lon, "city": addr["city"],
            "country": "Brasil", "kind": "cep", "bbox": bbox, "cep": fmt, "district": addr["district"], "state": addr["state"]}


def lookup(intent: dict) -> dict:
    """Devolve {"places": [...], "home": {...}, "distance_km": ..., "missing": [...]}."""
    places, missing = [], []
    for q in intent["queries"]:
        try:
            p = _cep(q) if intent["kind"] == "cep" else _nominatim(q)
        except Exception:
            p = None
        (places.append(p) if p else missing.append(q))
    h = home()
    for p in places:
        if h:
            p["distance_home_km"] = round(km(h["lat"], h["lon"], p["lat"], p["lon"]))
        _local(p)
    out = {"kind": intent["kind"], "places": places, "home": h, "missing": missing}
    if len(places) == 2:
        out["distance_km"] = round(km(places[0]["lat"], places[0]["lon"], places[1]["lat"], places[1]["lon"]))
    return out


def fmt_km(n: float) -> str:
    return f"{n:,.0f}".replace(",", ".") + " km"


def for_prompt(res: dict) -> str:
    if not res["places"]:
        return (f"\n\n[A interface tentou achar \"{', '.join(res['missing'])}\" no mapa e não encontrou. Se for um lugar, "
                "avise que não achou e peça mais detalhes (cidade, país); se não for um lugar, responda normalmente.]")
    lines = []
    for p in res["places"]:
        bits = [f"{p['name']} ({p['full']})", f"lat {p['lat']:.4f}, lon {p['lon']:.4f}"]
        if p.get("distance_home_km") is not None and res.get("home"):
            bits.append(f"{fmt_km(p['distance_home_km'])} de {res['home']['name']}")
        if p.get("local_time"):
            bits.append(f"hora local {p['local_time']}")
        if p.get("weather"):
            bits.append(f"{p['weather']['temp']}°C, {p['weather']['desc']}")
        lines.append("- " + "; ".join(bits))
    txt = "\n\n[A interface está mostrando no mapa holográfico:\n" + "\n".join(lines)
    if res.get("distance_km") is not None:
        txt += f"\nDistância em linha reta entre os dois: {fmt_km(res['distance_km'])}."
    if res["missing"]:
        txt += f"\nNão encontrei: {', '.join(res['missing'])}."
    if res.get("kind") == "cep":
        return txt + ("\nResponda em 1 ou 2 frases com o endereço completo desse CEP (rua, bairro, cidade, estado), "
                      "no seu tom de personalidade. Use só os dados acima.]")
    txt += ("\nResponda em 2 ou 3 frases curtas: onde fica (região, país) e uma curiosidade interessante sobre o lugar"
            + (" e a distância" if res.get("distance_km") is not None else "") +
            ". Use os dados acima, não invente coordenadas nem distâncias.]")
    return txt

