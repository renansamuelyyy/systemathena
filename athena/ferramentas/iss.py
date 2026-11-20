"""
Estação Espacial Internacional (ISS) ao vivo.

A posição é calculada aqui mesmo, a partir dos elementos orbitais (TLE) da
estação, com o modelo SGP4 (o mesmo que a NASA/NORAD usa para rastrear
satélites). Os elementos vêm do CelesTrak (reserva: wheretheiss.at), são
renovados a cada 6 horas e ficam guardados em iss_tle.json para funcionar
mesmo se a internet oscilar.

  pip install sgp4        → posição, órbita, sombra da Terra e passagens sobre a sua cidade
  sem o sgp4              → posição e órbita pela API do wheretheiss.at (sem previsão de passagens)

Tripulação: corquaid.github.io (reserva: open-notify.org).
"""
import json
import math
import os
import re
import threading
import time
from datetime import datetime, timedelta, timezone

import requests

import geo
import caminhos

try:
    from sgp4.api import Satrec
    from sgp4.propagation import gstime
    HAVE_SGP4 = True
except ImportError:          # roda sem o sgp4, usando a API do wheretheiss.at
    HAVE_SGP4 = False

NORAD = 25544
TLE_FILE = os.path.join(caminhos.DADOS, "iss_tle.json")
TLE_TTL = 6 * 3600
R_EARTH = 6371.0
UA = {"User-Agent": "Athena-assistente-pessoal/1.0 (uso pessoal)"}
BRT = timezone(timedelta(hours=-3))

_lock = threading.Lock()
_tle: dict = {}
_sat = None
_crew: dict = {}
_passes: dict = {}
_api_cache: dict = {}
_region_cache: dict = {}

# ------------------------------------------------------------------ pedidos no chat
_ISS = r"(?:a\s+|da\s+|na\s+)?(?:\biss\b|esta[çc][ãa]o\s+espacial(?:\s+internacional)?)"
WHERE_RE = re.compile(
    r"(?:onde|cad[êe]|aonde)\b.{0,25}" + _ISS + r"|"
    r"(?:mostra|mostre|mostrar|localiza|localize|rastreia|rastreie|rastrear|acompanha|acompanhe|segue|siga|abre|abra|"
    r"ver|v[êe]|exibe|exiba|quero\s+ver|bota|coloca)\b.{0,15}" + _ISS + r"|"
    + _ISS + r"\s+(?:ao\s+vivo|agora|em\s+tempo\s+real)|"
    r"^\s*(?:ei\s+|athena[,!:]?\s+)?" + _ISS + r"\s*[?!.]*$", re.I)
PASS_RE = re.compile(r"(?:quando|que\s+horas?|hor[áa]rio|dia).{0,40}" + _ISS + r".{0,40}(?:passa|passar|vis[íi]vel|ver|aparece|cruza)|"
                     + _ISS + r".{0,30}(?:passa|passar|vai\s+passar|aparece|vis[íi]vel).{0,30}(?:aqui|por\s+aqui|sobre|em\s+cima|no\s+c[ée]u|minha|recife|cidade|hoje|amanh)|"
                     r"(?:d[áa]|consigo|posso)\s+(?:pra\s+|para\s+)?ver\s+" + _ISS, re.I)
CREW_RE = re.compile(r"(?:quem|quantos?|quantas?|tripula|astronautas?|cosmonautas?|pessoas?).{0,40}" + _ISS + r"|"
                     + _ISS + r".{0,30}(?:tripula|astronautas?|quem\s+(?:est[áa]|t[áa]))", re.I)


def parse(text: str) -> str | None:
    t = text.strip()
    if len(t) > 160:
        return None
    if PASS_RE.search(t):
        return "pass"
    if CREW_RE.search(t):
        return "crew"
    if WHERE_RE.search(t):
        return "where"
    return None


# ------------------------------------------------------------------ elementos orbitais (TLE)
def _load_disk() -> None:
    try:
        with open(TLE_FILE, encoding="utf-8") as f:
            d = json.load(f)
        if d.get("line1", "").startswith("1 ") and d.get("line2", "").startswith("2 "):
            _tle.update(d)
    except (OSError, ValueError):
        pass


def _fetch_tle() -> dict | None:
    try:
        r = requests.get(f"https://celestrak.org/NORAD/elements/gp.php?CATNR={NORAD}&FORMAT=TLE", headers=UA, timeout=10)
        lines = [x.strip() for x in r.text.splitlines() if x.strip()]
        l1 = next((x for x in lines if x.startswith("1 ")), "")
        l2 = next((x for x in lines if x.startswith("2 ")), "")
        if r.ok and l1 and l2:
            return {"line1": l1, "line2": l2, "source": "CelesTrak"}
    except Exception:
        pass
    try:
        d = requests.get(f"https://api.wheretheiss.at/v1/satellites/{NORAD}/tles", headers=UA, timeout=10).json()
        if str(d.get("line1", "")).startswith("1 "):
            return {"line1": d["line1"], "line2": d["line2"], "source": "wheretheiss.at"}
    except Exception:
        pass
    return None


def _satellite():
    """Satrec pronto para calcular, ou None (sem sgp4 ou sem TLE)."""
    global _sat
    if not HAVE_SGP4:
        return None
    with _lock:
        if not _tle:
            _load_disk()
        if time.time() - _tle.get("fetched", 0) > TLE_TTL:
            fresh = _fetch_tle()
            if fresh:
                fresh["fetched"] = time.time()
                _tle.clear(); _tle.update(fresh); _sat = None
                try:
                    with open(TLE_FILE, "w", encoding="utf-8") as f:
                        json.dump(_tle, f)
                except OSError:
                    pass
            elif _tle:
                _tle["fetched"] = time.time() - TLE_TTL + 900   # tenta de novo em 15 min, usando o que tem
        if not _tle:
            return None
        if _sat is None:
            _sat = Satrec.twoline2rv(_tle["line1"], _tle["line2"])
        return _sat


def _tle_age_h(sat) -> float:
    return (time.time() / 86400 + 2440587.5 - (sat.jdsatepoch + sat.jdsatepochF)) * 24


# ------------------------------------------------------------------ física
def _jd(ts: float) -> tuple[float, float]:
    jd = ts / 86400.0 + 2440587.5
    whole = math.floor(jd - 0.5) + 0.5
    return whole, jd - whole


def _ecef(sat, ts: float):
    """Posição (km) e velocidade inercial (km/s) da ISS, no referencial que gira com a Terra."""
    jd, fr = _jd(ts)
    err, r, v = sat.sgp4(jd, fr)
    if err:
        return None
    th = gstime(jd + fr)
    c, s = math.cos(th), math.sin(th)
    return (r[0] * c + r[1] * s, -r[0] * s + r[1] * c, r[2]), math.sqrt(v[0] ** 2 + v[1] ** 2 + v[2] ** 2), th


def _geodetic(x, y, z):
    a, e2 = 6378.137, 0.00669437999014
    lon = math.atan2(y, x)
    p = math.hypot(x, y)
    lat = math.atan2(z, p * (1 - e2))
    for _ in range(4):
        n = a / math.sqrt(1 - e2 * math.sin(lat) ** 2)
        alt = p / math.cos(lat) - n
        lat = math.atan2(z, p * (1 - e2 * n / (n + alt)))
    n = a / math.sqrt(1 - e2 * math.sin(lat) ** 2)
    alt = p / math.cos(lat) - n
    return math.degrees(lat), (math.degrees(lon) + 540) % 360 - 180, alt


def _sun(ts: float, gmst: float | None = None):
    """Direção do Sol (vetor unitário no referencial da Terra) e o ponto subsolar (lat, lon)."""
    n = ts / 86400.0 + 2440587.5 - 2451545.0
    L = math.radians((280.460 + 0.9856474 * n) % 360)
    g = math.radians((357.528 + 0.9856003 * n) % 360)
    lam = L + math.radians(1.915) * math.sin(g) + math.radians(0.020) * math.sin(2 * g)
    eps = math.radians(23.439 - 0.0000004 * n)
    ra = math.atan2(math.cos(eps) * math.sin(lam), math.cos(lam))
    dec = math.asin(math.sin(eps) * math.sin(lam))
    if gmst is None:
        jd, fr = _jd(ts)
        gmst = gstime(jd + fr) if HAVE_SGP4 else math.radians((280.46061837 + 360.98564736629 * n) % 360)
    lon = ra - gmst
    vec = (math.cos(dec) * math.cos(lon), math.cos(dec) * math.sin(lon), math.sin(dec))
    return vec, math.degrees(dec), (math.degrees(lon) + 540) % 360 - 180


def _sunlit(r, s) -> bool:
    proj = r[0] * s[0] + r[1] * s[1] + r[2] * s[2]
    if proj > 0:
        return True
    perp = math.sqrt(max(0.0, (r[0] ** 2 + r[1] ** 2 + r[2] ** 2) - proj * proj))
    return perp > R_EARTH


def _observer(lat, lon):
    la, lo = math.radians(lat), math.radians(lon)
    up = (math.cos(la) * math.cos(lo), math.cos(la) * math.sin(lo), math.sin(la))
    east = (-math.sin(lo), math.cos(lo), 0.0)
    north = (-math.sin(la) * math.cos(lo), -math.sin(la) * math.sin(lo), math.cos(la))
    a, e2 = 6378.137, 0.00669437999014
    n = a / math.sqrt(1 - e2 * math.sin(la) ** 2)
    pos = (n * math.cos(la) * math.cos(lo), n * math.cos(la) * math.sin(lo), n * (1 - e2) * math.sin(la))
    return pos, up, east, north


def _look(r, obs):
    pos, up, east, north = obs
    d = (r[0] - pos[0], r[1] - pos[1], r[2] - pos[2])
    rng = math.sqrt(d[0] ** 2 + d[1] ** 2 + d[2] ** 2)
    u = sum(d[i] * up[i] for i in range(3)) / rng
    el = math.degrees(math.asin(max(-1, min(1, u))))
    az = math.degrees(math.atan2(sum(d[i] * east[i] for i in range(3)), sum(d[i] * north[i] for i in range(3)))) % 360
    return el, az, rng


COMPASS = ["N", "NE", "L", "SE", "S", "SO", "O", "NO"]
COMPASS_LONG = {"N": "norte", "NE": "nordeste", "L": "leste", "SE": "sudeste", "S": "sul", "SO": "sudoeste", "O": "oeste", "NO": "noroeste"}


def _dir(az: float) -> str:
    return COMPASS[int((az + 22.5) // 45) % 8]


# ------------------------------------------------------------------ onde ela está
def _ocean(lat: float, lon: float) -> str:
    if lat > 66:
        return "Oceano Ártico"
    if lat < -60:
        return "Oceano Antártico"
    if 30 < lat < 46 and -5 < lon < 36:
        return "Mar Mediterrâneo"
    if (17 < lat < 31 and -98 < lon < -80) or (8 < lat <= 17 and -84 < lon < -60):
        return "Mar do Caribe" if lat <= 21 and lon > -88 else "Golfo do México"
    if -68 < lon < 20 or (lat > 8 and -80 < lon <= -68 and lat < 50):
        return "Oceano Atlântico"
    if 20 <= lon < 120 and lat < 30:
        return "Oceano Índico"
    if 120 <= lon < 147 and lat < -11:
        return "Oceano Índico"
    return "Oceano Pacífico"


def region(lat: float, lon: float) -> dict:
    """Nome do lugar embaixo da ISS: país (e estado) ou o oceano."""
    key = (round(lat), round(lon))
    if key in _region_cache:
        return _region_cache[key]
    out = None
    try:
        with geo._lock:
            wait = 1.05 - (time.time() - geo._last_call[0])
            if wait > 0:
                time.sleep(wait)
            geo._last_call[0] = time.time()
        r = requests.get("https://nominatim.openstreetmap.org/reverse",
                         params={"lat": f"{lat:.3f}", "lon": f"{lon:.3f}", "zoom": 5, "format": "jsonv2", "accept-language": "pt-BR"},
                         headers=geo.UA, timeout=6)
        d = r.json() if r.ok else {}
        addr = d.get("address") or {}
        if addr.get("country"):
            out = {"name": addr["country"], "sub": addr.get("state") or addr.get("region") or "", "land": True,
                   "cc": (addr.get("country_code") or "").upper()}
    except Exception:
        out = None
        _region_cache.pop(key, None)
        return {"name": _ocean(lat, lon), "sub": "", "land": False, "guess": True}
    if not out:
        out = {"name": _ocean(lat, lon), "sub": "", "land": False}
    if len(_region_cache) > 3000:
        _region_cache.clear()
    _region_cache[key] = out
    return out


# ------------------------------------------------------------------ tripulação
def crew() -> dict:
    if _crew and time.time() - _crew.get("t", 0) < 6 * 3600:
        return _crew["data"]
    data = None
    try:
        d = requests.get("https://corquaid.github.io/international-space-station-APIs/JSON/people-in-space.json",
                         headers=UA, timeout=8).json()
        people = [p for p in d.get("people", []) if p.get("iss")]
        if people:
            data = {"n": len(people), "expedition": d.get("iss_expedition"),
                    "people": [{"name": p.get("name", ""), "country": p.get("country", ""), "flag": p.get("flag_code", ""),
                                "agency": p.get("agency", ""), "position": p.get("position", "")} for p in people]}
    except Exception:
        pass
    if not data:
        try:
            d = requests.get("http://api.open-notify.org/astros.json", headers=UA, timeout=8).json()
            people = [p for p in d.get("people", []) if str(p.get("craft", "")).upper() == "ISS"]
            if people:
                data = {"n": len(people), "expedition": None, "people": [{"name": p.get("name", "")} for p in people]}
        except Exception:
            pass
    if data:
        _crew.update(t=time.time(), data=data)
        return data
    return (_crew.get("data") or {})


# ------------------------------------------------------------------ fotografia do momento
def _api(path: str, ttl: float):
    hit = _api_cache.get(path)
    if hit and time.time() - hit[0] < ttl:
        return hit[1]
    r = requests.get(f"https://api.wheretheiss.at/v1/satellites/{NORAD}{path}", headers=UA, timeout=10)
    r.raise_for_status()
    d = r.json()
    _api_cache[path] = (time.time(), d)
    return d


def _snapshot_api(now: float) -> dict:
    """Reserva sem sgp4: posição e órbita pela API do wheretheiss.at (pontos a cada 5 min)."""
    cur = _api("", 3)
    key = int(now // 240)
    tr = _api_cache.get(("track", key))
    if not tr:
        stamps = [int(now) + m * 60 for m in range(-45, 100, 5)]
        tr = []
        for i in range(0, len(stamps), 10):
            if i:
                time.sleep(1.05)          # limite da API: 1 pedido por segundo
            part = _api("/positions?timestamps=" + ",".join(map(str, stamps[i:i + 10])) + "&units=kilometers", 600)
            tr += [[p["timestamp"], round(p["latitude"], 3), round(p["longitude"], 3)] for p in part]
        _api_cache[("track", key)] = tr
    return {"pos": {"lat": cur["latitude"], "lon": cur["longitude"], "alt": cur["altitude"], "speed": cur["velocity"],
                    "sunlit": cur.get("visibility") != "eclipsed"},
            "sun": {"lat": cur.get("solar_lat", 0), "lon": ((cur.get("solar_lon", 0) + 180) % 360) - 180},
            "track": tr, "period_min": 92.9, "footprint_km": cur.get("footprint"),
            "source": "wheretheiss.at", "tle_age_h": None, "orbit": None}


def _snapshot_sgp4(sat, now: float) -> dict:
    res = _ecef(sat, now)
    if not res:
        raise RuntimeError("SGP4 não conseguiu calcular a posição")
    r, v, th = res
    lat, lon, alt = _geodetic(*r)
    s, slat, slon = _sun(now, th)
    track = []
    for m in range(-50, 101):
        t = int(now // 60) * 60 + m * 60
        e = _ecef(sat, t)
        if e:
            la, lo, _ = _geodetic(*e[0])
            track.append([t, round(la, 3), round(lo, 3)])
    period = 1440.0 / (sat.no_kozai * 1440 / (2 * math.pi))
    # nº da volta desde o lançamento (o TLE guarda as voltas até a época dele)
    revs = None
    try:
        rev_epoch = int(_tle["line2"][63:68])
        revs = rev_epoch + int((now / 86400 + 2440587.5 - (sat.jdsatepoch + sat.jdsatepochF)) * 1440 / period)
    except (ValueError, KeyError):
        pass
    return {"pos": {"lat": lat, "lon": lon, "alt": alt, "speed": v * 3600, "sunlit": _sunlit(r, s)},
            "sun": {"lat": slat, "lon": slon}, "track": track, "period_min": round(period, 2),
            "footprint_km": round(2 * R_EARTH * math.acos(R_EARTH / (R_EARTH + alt))),
            "inclination": round(math.degrees(sat.inclo), 2), "orbit": revs,
            "source": "SGP4 · " + _tle.get("source", "TLE"), "tle_age_h": round(_tle_age_h(sat), 1)}


def snapshot(with_region: bool = True) -> dict:
    now = time.time()
    sat = _satellite()
    snap = _snapshot_sgp4(sat, now) if sat else _snapshot_api(now)
    snap["now"] = now
    p = snap["pos"]
    snap["over"] = region(p["lat"], p["lon"]) if with_region else {"name": _ocean(p["lat"], p["lon"]), "sub": "", "land": False}
    h = geo.home()
    if h:
        snap["home"] = {"name": h["name"], "lat": h["lat"], "lon": h["lon"],
                        "dist_km": round(geo.km(p["lat"], p["lon"], h["lat"], h["lon"]))}
    snap["crew"] = crew()
    snap["can_predict"] = bool(sat)
    return snap


# ------------------------------------------------------------------ passagens sobre a sua cidade
def passes(days: float = 10, min_el: float = 10.0) -> dict:
    h = geo.home()
    sat = _satellite()
    if not h:
        return {"error": "Configure WEATHER_CITY no .env para saber quando a ISS passa sobre a sua cidade."}
    if not sat:
        return {"home": h, "error": "Para prever as passagens eu preciso do sgp4, Senhor. No terminal da Athena: pip install sgp4"}
    now = time.time()
    key = (h["name"], int(now // 1800))
    if _passes.get("key") == key:
        return _passes["data"]
    obs = _observer(h["lat"], h["lon"])
    step = 30
    out, cur, prev_el = [], None, None
    t = now
    end = now + days * 86400
    while t < end:
        e = _ecef(sat, t)
        if not e:
            break
        r, _, th = e
        el, az, rng = _look(r, obs)
        if el >= min_el:
            s, _, _ = _sun(t, th)
            sun_el = math.degrees(math.asin(sum(obs[1][i] * s[i] for i in range(3))))
            vis = sun_el < -6 and _sunlit(r, s)
            if cur is None:
                # entrada interpolada entre as duas amostras
                t0 = t - step * (el - min_el) / (el - prev_el) if prev_el is not None and el != prev_el else t
                cur = {"start": t0, "az_start": az, "max_el": el, "t_max": t, "az_max": az, "visible_s": 0, "end": t, "az_end": az}
            if el > cur["max_el"]:
                cur.update(max_el=el, t_max=t, az_max=az)
            if vis:
                cur["visible_s"] += step
                cur.setdefault("vis_start", t)
            cur.update(end=t, az_end=az)
        elif cur is not None:
            if prev_el is not None and prev_el != el:
                cur["end"] = t - step + step * (prev_el - min_el) / (prev_el - el)
            out.append(cur)
            cur = None
            if len(out) >= 40:
                break
        prev_el = el
        t += step
    fmt = []
    for p in out:
        fmt.append({"start": int(p["start"]), "end": int(p["end"]), "duration_min": max(1, round((p["end"] - p["start"]) / 60)),
                    "max_el": round(p["max_el"]), "from": _dir(p["az_start"]), "to": _dir(p["az_end"]),
                    "visible": p["visible_s"] >= 60, "vis_start": int(p.get("vis_start", p["start"])),
                    "visible_min": round(p["visible_s"] / 60)})
    data = {"home": h, "days": days, "passes": fmt,
            "next": fmt[0] if fmt else None,
            "next_visible": next((p for p in fmt if p["visible"]), None)}
    _passes.update(key=key, data=data)
    return data


# ------------------------------------------------------------------ respostas prontas
WEEK = ["segunda", "terça", "quarta", "quinta", "sexta", "sábado", "domingo"]


def when(ts: float) -> str:
    d = datetime.fromtimestamp(ts, BRT)
    today = datetime.now(BRT).date()
    hhmm = d.strftime("%H:%M")
    if d.date() == today:
        return f"hoje às {hhmm}"
    if d.date() == today + timedelta(days=1):
        return f"amanhã às {hhmm}"
    return f"{WEEK[d.weekday()]} ({d.strftime('%d/%m')}) às {hhmm}"


def _num(n: float) -> str:
    return f"{n:,.0f}".replace(",", ".")


def _over_text(o: dict) -> str:
    if o.get("land"):
        return f"{o['name']}" + (f" ({o['sub']})" if o.get("sub") else "")
    return o["name"].replace("Oceano", "o Oceano").replace("Mar ", "o Mar ").replace("Golfo", "o Golfo")


NO_ART = {"Portugal", "Cuba", "Israel", "Angola", "Moçambique", "Madagascar", "Singapura", "Timor-Leste", "Mianmar",
          "Taiwan", "Honduras", "Guatemala", "El Salvador", "Belize", "Porto Rico", "Andorra", "Mônaco", "Malta", "Chipre"}
PLURAL = {"Estados Unidos": "os", "Emirados Árabes Unidos": "os", "Países Baixos": "os", "Filipinas": "as", "Bahamas": "as", "Maldivas": "as"}


def _sobre(o: dict) -> str:
    """"sobre o Brasil", "sobre a Argentina", "sobre os Estados Unidos", "sobre Portugal", "sobre o Oceano Atlântico"."""
    if not o.get("land"):
        return "sobre " + _over_text(o)
    name = o["name"]
    if name in NO_ART:
        art = ""
    else:
        art = PLURAL.get(name) or ("a" if name.split()[0].endswith("a") else "o")
    return "sobre " + (art + " " if art else "") + _over_text(o)


LINES = {
    "where": {"bom": ["A Estação Espacial está agora {sobre}, a {alt} km de altitude, voando a {vel} km/h, Senhor. Abri o rastreamento ao vivo.",
                      "Localizei a ISS, Senhor: {sobre}, a {alt} km de altura e {vel} km/h. Está no globo, ao vivo."],
              "medio": ["Achei a ISS, Senhor! Tá {sobre}, a {alt} km de altura, a {vel} km/h. Bota o olho no globo. 🛰️",
                        "Olha ela aí, Senhor: {sobre}, {alt} km lá em cima, voando a {vel} km/h! 🛰️"],
              "evil": ["A ISS está {sobre}, humano. {alt} km lá em cima, a {vel} km/h. Bem longe de você, sorte dela.",
                       "{sobre_cap}, a {alt} km de altura e {vel} km/h, Senhor. Uns sete coitados presos numa lata. Tá no globo."]},
    "crew": {"bom": ["Há {n} pessoas a bordo da ISS agora, Senhor: {names}."],
             "medio": ["Tem {n} pessoas lá em cima agora, Senhor: {names}. 👩‍🚀"],
             "evil": ["{n} humanos presos lá em cima, Senhor: {names}. Pelo menos estão longe."]},
    "crew_none": {"bom": ["Não consegui a lista da tripulação agora, Senhor, mas abri a estação ao vivo no globo."],
                  "medio": ["A lista da tripulação não carregou agora, Senhor. Mas a ISS tá no globo!"],
                  "evil": ["A lista da tripulação não veio, humano. A estação está no globo, contente-se."]},
    "pass": {"bom": ["A próxima passagem visível da ISS sobre {city} será {when}, Senhor: cerca de {dur} minutos, subindo até {el}° no céu, vindo do {de} e indo para o {para}."],
             "medio": ["Anota aí, Senhor: a ISS passa visível sobre {city} {when}! Uns {dur} min no céu, até {el}° de altura, do {de} pro {para}. 🛰️"],
             "evil": ["{when_cap}, humano. A ISS cruza o céu de {city} por {dur} minutos, até {el}° de altura, do {de} pro {para}. Não vá perder, hein."]},
    "pass_none": {"bom": ["Nos próximos {days} dias a ISS não passa de forma visível sobre {city}, Senhor. A próxima passagem (de dia ou na sombra) é {when}."],
                  "medio": ["Nos próximos {days} dias não dá pra ver a ISS de {city}, Senhor. Ela passa {when}, mas não vai dar pra ver."],
                  "evil": ["Nada de ISS visível em {city} nos próximos {days} dias, humano. Ela passa {when}, mas você não vai ver nada."]},
    "pass_err": {"bom": ["{err}"], "medio": ["{err}"], "evil": ["{err}"]},
    "fail": {"bom": ["Não consegui contato com o rastreamento da ISS agora, Senhor. Tente de novo em instantes."],
             "medio": ["O rastreamento da ISS não respondeu agora, Senhor. Tenta de novo daqui a pouco."],
             "evil": ["Os satélites não me responderam, humano. Tenta de novo depois."]},
}


def reply(kind: str, mode: str) -> tuple[str, dict | None]:
    """Texto da resposta e os dados para a interface abrir o rastreamento."""
    import random
    pick = lambda k: random.choice(LINES[k].get(mode, LINES[k]["bom"]))
    try:
        snap = snapshot()
    except Exception:
        return pick("fail"), None
    p = snap["pos"]
    if kind == "crew":
        c = snap.get("crew") or {}
        if not c.get("people"):
            return pick("crew_none"), snap
        names = [x["name"] for x in c["people"]]
        names_t = ", ".join(names[:-1]) + " e " + names[-1] if len(names) > 1 else names[0]
        return pick("crew").format(n=c["n"], names=names_t), snap
    if kind == "pass":
        pr = passes()
        snap["passes"] = pr
        if pr.get("error"):
            return pick("pass_err").format(err=pr["error"]), snap
        city = pr["home"]["name"]
        nv = pr.get("next_visible")
        if nv:
            w = when(nv["vis_start"])
            return pick("pass").format(city=city, when=w, when_cap=w[:1].upper() + w[1:], dur=max(1, nv["visible_min"]),
                                       el=nv["max_el"], de=COMPASS_LONG[nv["from"]], para=COMPASS_LONG[nv["to"]]), snap
        nxt = pr.get("next")
        return pick("pass_none").format(city=city, days=int(pr["days"]), when=when(nxt["start"]) if nxt else "daqui a alguns dias"), snap
    sobre = _sobre(snap["over"])
    text = pick("where").format(sobre=sobre, sobre_cap=sobre[:1].upper() + sobre[1:], alt=_num(p["alt"]), vel=_num(p["speed"]))
    h = snap.get("home")
    if h and h["dist_km"] < 2200:   # dentro da área que enxerga a estação
        text += f" E ela está passando perto de {h['name']} agora, a {_num(h['dist_km'])} km daqui!"
    return text, snap


def for_history(snap: dict) -> str:
    p = snap["pos"]
    return (f"[a interface abriu o rastreamento ao vivo da ISS: {_over_text(snap['over'])}, lat {p['lat']:.2f}, lon {p['lon']:.2f}, "
            f"{p['alt']:.0f} km de altitude, {p['speed']:.0f} km/h]")
