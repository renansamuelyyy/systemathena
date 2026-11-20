"""
Clima ao vivo no globo + alerta de chuva.

Tudo pelo Open-Meteo (grátis, sem chave):
  - a cidade: agora, de 15 em 15 minutos (próximas 2 h), de hora em hora (24 h) e nascer/pôr do sol;
  - uma grade de 7×7 pontos em volta (~400 km) com nuvens, chuva, raios e vento de cada ponto,
    para o globo desenhar onde está chovendo, para onde as nuvens andam e onde há tempestade.

Pedidos: "como está o tempo em São Paulo?", "vai chover hoje?", "clima em Lisboa agora",
"mostra a chuva em Recife", "tem tempestade em Manaus?"
Alerta: /api/clima/alert vigia a sua cidade (WEATHER_CITY) e avisa antes de chover.
"""
import calendar
import math
import random
import re
import time
import threading

import requests

import geo

URL = "https://api.open-meteo.com/v1/forecast"
UA = {"User-Agent": "Athena-dashboard/1.0 (uso pessoal)"}
GRID_N = 7
GRID_KM = 420          # largura da grade
_cache = {}
_lock = threading.Lock()

CODES = {
    0: ("céu limpo", "☀️", "clear"), 1: ("poucas nuvens", "🌤️", "clear"), 2: ("parcialmente nublado", "⛅", "cloud"),
    3: ("nublado", "☁️", "cloud"), 45: ("neblina", "🌫️", "fog"), 48: ("neblina com geada", "🌫️", "fog"),
    51: ("garoa leve", "🌦️", "drizzle"), 53: ("garoa", "🌦️", "drizzle"), 55: ("garoa forte", "🌦️", "drizzle"),
    56: ("garoa congelante", "🌧️", "drizzle"), 57: ("garoa congelante", "🌧️", "drizzle"),
    61: ("chuva leve", "🌧️", "rain"), 63: ("chuva", "🌧️", "rain"), 65: ("chuva forte", "🌧️", "rain"),
    66: ("chuva congelante", "🌧️", "rain"), 67: ("chuva congelante forte", "🌧️", "rain"),
    71: ("neve leve", "🌨️", "snow"), 73: ("neve", "🌨️", "snow"), 75: ("neve forte", "❄️", "snow"), 77: ("grãos de neve", "🌨️", "snow"),
    80: ("pancadas de chuva", "🌦️", "rain"), 81: ("pancadas de chuva", "🌧️", "rain"), 82: ("pancadas fortes", "⛈️", "rain"),
    85: ("pancadas de neve", "🌨️", "snow"), 86: ("pancadas fortes de neve", "❄️", "snow"),
    95: ("tempestade", "⛈️", "storm"), 96: ("tempestade com granizo", "⛈️", "storm"), 99: ("tempestade com granizo forte", "⛈️", "storm"),
}

WEATHER_RE = re.compile(r"\b(?:tempo|clima|previs[ãa]o(?:\s+do\s+tempo)?|temperatura|chov\w*|chuva\w*|tempestade\w*|trovoad\w*|"
                        r"temporal|garoa\w*|nublad\w*|calor|frio|sol\s+(?:hoje|agora|amanh))\b", re.I)
ASK_RE = re.compile(r"\b(?:como\s+(?:est[áa]|t[áa]|vai\s+(?:estar|ficar))|vai\s+(?:chover|fazer|ter|estar)|est[áa]\s+chovendo|t[áa]\s+chovendo|"
                    r"tem\s+(?:chuva|tempestade)|qual\s+(?:[ée]\s+)?(?:o|a)|mostr\w*|quanto|faz\s+(?:calor|frio)|previs[ãa]o|agora|hoje|amanh[ãa]|"
                    r"ao\s+vivo|radar|onde\s+(?:est[áa]|tem)\s+chov)\b", re.I)
NOT_RE = re.compile(r"\b(?:tempo\s+(?:de\s+(?!hoje|amanh)|livre|todo|que|integral)|quanto\s+tempo|clima\s+(?:organizacional|da\s+empresa|entre|tenso|de\s+festa)|"
                    r"mudan[çc]as?\s+clim|aquecimento\s+global|o\s+que\s+[ée]|como\s+funciona|por\s*que|explica|hist[óo]ria|faz\s+tempo|"
                    r"tempo\s+verbal|a\s+tempo|ao\s+mesmo\s+tempo|chuva\s+de\s+(?:meteoros|ideias|amor))\b", re.I)
PLACE_RE = re.compile(r"\b(?:em|no|na|de|do|da|para|pra|sobre)\s+([A-ZÀ-Ú][\wÀ-ú'\-]+(?:\s+(?:d[eoa]s?\s+)?[A-ZÀ-Ú][\wÀ-ú'\-]+){0,3})")


def parse(text: str) -> dict | None:
    t = (text or "").strip()
    if len(t) > 160 or not WEATHER_RE.search(t) or NOT_RE.search(t):
        return None
    if not (ASK_RE.search(t) or t.endswith("?") or len(t.split()) <= 4):
        return None
    pm = PLACE_RE.search(t)
    place = pm.group(1).strip() if pm and not re.match(r"(?i)hoje|amanh|agora|semana|noite|tarde|manh", pm.group(1)) else None
    when = "amanha" if re.search(r"amanh[ãa]", t, re.I) else "agora"
    return {"place": place, "when": when}


def _get(params: dict, ttl: int):
    key = repr(sorted(params.items()))
    now = time.time()
    with _lock:
        hit = _cache.get(key)
        if hit and now - hit[0] < ttl:
            return hit[1]
    r = requests.get(URL, params=params, headers=UA, timeout=15)
    r.raise_for_status()
    data = r.json()
    with _lock:
        _cache[key] = (now, data)
        if len(_cache) > 60:
            for k in sorted(_cache, key=lambda k: _cache[k][0])[:20]:
                _cache.pop(k, None)
    return data


def _resolve(name: str | None) -> dict | None:
    if not name:
        return geo.home()
    try:
        import atlas
        p = atlas.lookup(name, web=True)
        if p and p.get("lat") is not None:
            return {"name": (p.get("name") or name).split(",")[0], "lat": p["lat"], "lon": p["lon"]}
    except Exception:
        pass
    return None


def describe(code) -> tuple:
    return CODES.get(int(code or 0), ("—", "🌡️", "cloud"))


def _grid(lat: float, lon: float) -> list:
    """Grade 7×7 em volta: nuvens, chuva, código do tempo e vento de cada ponto (uma chamada só)."""
    half = GRID_KM / 2
    dlat = half / 111.0
    dlon = half / (111.0 * max(0.2, math.cos(math.radians(lat))))
    lats, lons = [], []
    for i in range(GRID_N):
        for j in range(GRID_N):
            lats.append(round(lat - dlat + 2 * dlat * i / (GRID_N - 1), 3))
            lons.append(round(lon - dlon + 2 * dlon * j / (GRID_N - 1), 3))
    d = _get({"latitude": ",".join(map(str, lats)), "longitude": ",".join(map(str, lons)),
              "current": "precipitation,rain,showers,weather_code,cloud_cover,wind_speed_10m,wind_direction_10m",
              "timezone": "auto"}, 600)
    rows = d if isinstance(d, list) else [d]
    out = []
    for la, lo, row in zip(lats, lons, rows):
        c = (row or {}).get("current") or {}
        out.append({"lat": la, "lon": lo, "p": round(float(c.get("precipitation") or 0), 2), "code": int(c.get("weather_code") or 0),
                    "cc": int(c.get("cloud_cover") or 0), "ws": round(float(c.get("wind_speed_10m") or 0)), "wd": round(float(c.get("wind_direction_10m") or 0))})
    return out


def snapshot(lat: float, lon: float, name: str = "") -> dict:
    d = _get({"latitude": lat, "longitude": lon, "timezone": "auto", "forecast_days": 2, "forecast_minutely_15": 8,
              "current": "temperature_2m,relative_humidity_2m,apparent_temperature,is_day,precipitation,weather_code,cloud_cover,"
                         "pressure_msl,wind_speed_10m,wind_direction_10m,wind_gusts_10m",
              "minutely_15": "precipitation,weather_code",
              "hourly": "temperature_2m,precipitation_probability,precipitation,weather_code,wind_speed_10m",
              "daily": "sunrise,sunset,temperature_2m_max,temperature_2m_min,precipitation_sum,precipitation_probability_max"}, 300)
    cur = d.get("current") or {}
    desc, icon, kind = describe(cur.get("weather_code"))
    off = int(d.get("utc_offset_seconds") or 0)
    now_local = time.time() + off
    # próximas 2 h, de 15 em 15 minutos
    m = d.get("minutely_15") or {}
    mins = []
    for t, p, c in zip(m.get("time") or [], m.get("precipitation") or [], m.get("weather_code") or []):
        ts = calendar.timegm(time.strptime(t, "%Y-%m-%dT%H:%M"))   # hora local tratada como UTC (igual a now_local)
        mins.append({"t": t[11:16], "p": round(float(p or 0), 2), "code": int(c or 0), "in": round((ts - now_local) / 60)})
    mins = [x for x in mins if x["in"] > -15][:8]
    # próximas 24 h
    h = d.get("hourly") or {}
    hours = []
    for i, t in enumerate(h.get("time") or []):
        ts = calendar.timegm(time.strptime(t, "%Y-%m-%dT%H:%M"))
        if ts < now_local - 3600:
            continue
        hours.append({"t": t[11:16], "temp": round(float(h["temperature_2m"][i])), "pp": int(h["precipitation_probability"][i] or 0),
                      "p": round(float(h["precipitation"][i] or 0), 1), "code": int(h["weather_code"][i] or 0), "ws": round(float(h["wind_speed_10m"][i] or 0))})
        if len(hours) >= 24:
            break
    dd = d.get("daily") or {}
    day = lambda k, i=0: (dd.get(k) or [None, None])[i]
    try:
        grid = _grid(lat, lon)
    except Exception:
        grid = []
    snap = {"center": {"name": name, "lat": lat, "lon": lon},
            "now": {"temp": round(float(cur.get("temperature_2m") or 0)), "feels": round(float(cur.get("apparent_temperature") or 0)),
                    "hum": int(cur.get("relative_humidity_2m") or 0), "p": round(float(cur.get("precipitation") or 0), 1),
                    "code": int(cur.get("weather_code") or 0), "desc": desc, "icon": icon, "kind": kind, "cc": int(cur.get("cloud_cover") or 0),
                    "pres": round(float(cur.get("pressure_msl") or 0)), "ws": round(float(cur.get("wind_speed_10m") or 0)),
                    "wd": round(float(cur.get("wind_direction_10m") or 0)), "wg": round(float(cur.get("wind_gusts_10m") or 0)),
                    "day": bool(cur.get("is_day", 1))},
            "mins": mins, "hours": hours, "grid": grid,
            "today": {"max": day("temperature_2m_max"), "min": day("temperature_2m_min"), "rain": day("precipitation_sum"),
                      "pp": day("precipitation_probability_max"), "sunrise": (day("sunrise") or "")[11:16], "sunset": (day("sunset") or "")[11:16]},
            "tomorrow": {"max": day("temperature_2m_max", 1), "min": day("temperature_2m_min", 1), "rain": day("precipitation_sum", 1),
                         "pp": day("precipitation_probability_max", 1)},
            "local_time": time.strftime("%H:%M", time.gmtime(now_local)), "grid_km": GRID_KM}
    snap["rain"] = rain_outlook(snap)
    return snap


def rain_outlook(snap: dict) -> dict:
    """Quando começa (ou para) de chover nas próximas 2 h."""
    mins = snap.get("mins") or []
    raining = snap["now"]["p"] >= 0.1 or snap["now"]["kind"] in ("rain", "storm", "drizzle")
    first = next((x for x in mins if x["p"] >= 0.2 and x["in"] >= 0), None)
    stop = next((x for x in mins if x["p"] < 0.1 and x["in"] >= 0), None) if raining else None
    peak = max((x["p"] for x in mins), default=0)
    level = "forte" if peak >= 4 else "moderada" if peak >= 1.5 else "fraca" if peak >= 0.2 else ""
    storm = any(x["code"] >= 95 for x in mins) or snap["now"]["code"] >= 95
    return {"raining": raining, "starts_in": first["in"] if first and not raining else None, "stops_in": stop["in"] if stop else None,
            "peak": peak, "level": level, "storm": storm}


def alert(lat: float | None = None, lon: float | None = None, name: str = "") -> dict:
    """Para o alerta automático: vai chover na cidade nas próximas 2 h?"""
    if lat is None:
        h = geo.home()
        if not h:
            return {"error": "sem WEATHER_CITY"}
        lat, lon, name = h["lat"], h["lon"], h["name"]
    d = _get({"latitude": lat, "longitude": lon, "timezone": "auto", "forecast_minutely_15": 8,
              "current": "precipitation,weather_code", "minutely_15": "precipitation,weather_code"}, 300)
    snap = {"now": {"p": float((d.get("current") or {}).get("precipitation") or 0), "code": int((d.get("current") or {}).get("weather_code") or 0)},
            "mins": []}
    snap["now"]["kind"] = describe(snap["now"]["code"])[2]
    off = int(d.get("utc_offset_seconds") or 0)
    now_local = time.time() + off
    m = d.get("minutely_15") or {}
    for t, p, c in zip(m.get("time") or [], m.get("precipitation") or [], m.get("weather_code") or []):
        ts = calendar.timegm(time.strptime(t, "%Y-%m-%dT%H:%M"))
        snap["mins"].append({"t": t[11:16], "p": float(p or 0), "code": int(c or 0), "in": round((ts - now_local) / 60)})
    o = rain_outlook(snap)
    return {"center": {"name": name, "lat": lat, "lon": lon}, **o, "at": (next((x["t"] for x in snap["mins"] if x["in"] == o["starts_in"]), "") if o["starts_in"] is not None else "")}


LINES = {
    "now": {"bom": ["Agora em {city}: {temp}°C, {desc}{feels}. {rain} Vento de {ws} km/h vindo do {wdir}.",
                    "{city} agora: {desc}, {temp}°C{feels}. {rain}"],
            "medio": ["Olha o céu de {city}, Senhor: {desc}, {temp}°C{feels}. {rain} {icon}"],
            "evil": ["{city}: {temp}°C e {desc}{feels}. {rain} Não diga que eu não avisei."]},
    "tomorrow": {"bom": ["Amanhã em {city}: mínima de {tmin}°C e máxima de {tmax}°C, {pp}% de chance de chuva{rsum}."],
                 "medio": ["Amanhã em {city} vai de {tmin}°C a {tmax}°C, com {pp}% de chance de chuva{rsum}, Senhor!"],
                 "evil": ["Amanhã em {city}: {tmin}°C a {tmax}°C, {pp}% de chance de chuva{rsum}. Planeje-se, humano."]},
    "fail": {"bom": ["{err}"], "medio": ["{err}"], "evil": ["{err}"]},
}
COMPASS = ["norte", "nordeste", "leste", "sudeste", "sul", "sudoeste", "oeste", "noroeste"]


def rain_text(o: dict) -> str:
    if o["raining"]:
        s = "Está chovendo" + (" com raios" if o["storm"] else "") + "."
        if o["stops_in"] is not None:
            s += f" Deve parar em ~{max(15, o['stops_in'])} min."
        return s
    if o["starts_in"] is not None:
        return f"🌧️ Vai chover em ~{max(5, o['starts_in'])} min (chuva {o['level']}{', com raios' if o['storm'] else ''})."
    return "Sem chuva nas próximas 2 horas."


def reply(intent: dict, mode: str) -> tuple[str, dict | None]:
    pick = lambda k: random.choice(LINES[k].get(mode, LINES[k]["bom"]))
    place = _resolve(intent.get("place"))
    if not place:
        msg = "Não achei esse lugar, Senhor." if intent.get("place") else "Configure WEATHER_CITY no .env para eu saber a sua cidade, Senhor."
        return pick("fail").format(err=msg), None
    try:
        snap = snapshot(place["lat"], place["lon"], place["name"])
    except Exception as e:
        return pick("fail").format(err=f"Não consegui ver o tempo agora, Senhor ({type(e).__name__})."), None
    n = snap["now"]
    if intent.get("when") == "amanha" and snap["tomorrow"]["max"] is not None:
        tm = snap["tomorrow"]
        rsum = f" (cerca de {tm['rain']:.0f} mm)" if tm.get("rain") and tm["rain"] >= 1 else ""
        return pick("tomorrow").format(city=place["name"], tmin=round(tm["min"]), tmax=round(tm["max"]), pp=tm["pp"] or 0, rsum=rsum), snap
    feels = f", sensação de {n['feels']}°C" if abs(n["feels"] - n["temp"]) >= 2 else ""
    return pick("now").format(city=place["name"], temp=n["temp"], desc=n["desc"], feels=feels, rain=rain_text(snap["rain"]),
                              ws=n["ws"], wdir=COMPASS[round(n["wd"] / 45) % 8], icon=n["icon"]), snap


def for_history(snap: dict) -> str:
    n = snap["now"]
    return f"[a interface mostrou o clima ao vivo de {snap['center']['name']} no globo: {n['temp']}°C, {n['desc']}; {rain_text(snap['rain'])}]"
