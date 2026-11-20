"""
Voos ao vivo no globo.

Aviões em tempo real pelo ADS-B (sinal que os próprios aviões transmitem):
  1. adsb.lol   (grátis, sem chave)        https://api.adsb.lol/v2/point/{lat}/{lon}/{raio_nm}
  2. OpenSky    (grátis, sem chave; reserva) https://opensky-network.org/api/states/all?lamin=...
Rota (origem → destino) pelo indicativo do voo, no adsbdb (grátis, sem chave):
  https://api.adsbdb.com/v0/callsign/{indicativo}

Pedidos que a Athena entende:
  "aviões sobre Recife agora", "voos ao vivo perto de São Paulo", "o que está voando em cima de mim?"
  "onde está o voo LA3456?", "rastreia o voo G3 1234", "cadê o voo TAM3456"
"""
import math
import os
import random
import re
import threading
import time

import requests

import geo

ADSB = os.environ.get("FLIGHTS_ADSB_URL", "https://api.adsb.lol").rstrip("/")
OPENSKY = os.environ.get("FLIGHTS_OPENSKY_URL", "https://opensky-network.org").rstrip("/")
ADSBDB = os.environ.get("FLIGHTS_ROUTE_URL", "https://api.adsbdb.com").rstrip("/")
UA = {"User-Agent": "Athena-dashboard/1.0 (uso pessoal)"}
RADIUS_NM = 160          # ~300 km em volta do lugar
MAX_PLANES = 260
TTL_AREA = 12            # segundos
TTL_ROUTE = 6 * 3600

# companhias: código IATA (o do bilhete) → indicativo ICAO (o que o avião transmite)
AIRLINES = {
    "LA": ["TAM", "LAN"], "JJ": ["TAM"], "G3": ["GLO"], "AD": ["AZU"], "2Z": ["PTB"], "O6": ["ONE"],
    "AA": ["AAL"], "UA": ["UAL"], "DL": ["DAL"], "WN": ["SWA"], "B6": ["JBU"], "AC": ["ACA"], "AM": ["AMX"],
    "TP": ["TAP"], "AF": ["AFR"], "KL": ["KLM"], "LH": ["DLH"], "BA": ["BAW"], "IB": ["IBE"], "UX": ["AEA"],
    "AZ": ["ITY"], "LX": ["SWR"], "EK": ["UAE"], "QR": ["QTR"], "EY": ["ETD"], "TK": ["THY"], "ET": ["ETH"],
    "AR": ["ARG"], "CM": ["CMP"], "AV": ["AVA"], "H2": ["SKU"], "JA": ["JAT"], "FR": ["RYR"], "U2": ["EZY"],
    "NH": ["ANA"], "JL": ["JAL"], "SQ": ["SIA"], "CX": ["CPA"], "QF": ["QFA"], "KE": ["KAL"], "CA": ["CCA"],
}

FLIGHT_RE = re.compile(r"\b(?:voo|vôo|flight)\s*(?:n[º°o.]*\s*)?([A-Z]{2,3}|[A-Z]\d|\d[A-Z])\s*-?\s*(\d{1,4}[A-Z]?)\b", re.I)
CODE_RE = re.compile(r"\b(?:onde\s+(?:est[áa]|anda|fica)|cad[êe]|rastr\w*|segu\w*|acompanh\w*|localiz\w*)\b.{0,20}?"
                     r"\b([A-Z]{3}\d{1,4}|[A-Z]{2}\s?\d{2,4}|[A-Z]\d\s?\d{2,4})\b", re.I)
AREA_RE = re.compile(r"\b(?:avi[õo]es|avi[ãa]o|voos?|tr[áa]fego\s+a[ée]reo|aeronaves?)\b", re.I)
LIVE_RE = re.compile(r"\b(?:agora|ao\s+vivo|tempo\s+real|sobre|perto|em\s+cima|por\s+cima|passando|no\s+c[ée]u|voando|mostra|mostre|quais|quantos)\b", re.I)
NOT_RE = re.compile(r"pre[çc]o|barat|passage|compr|reserv|milhas|bagagem|check-?in|cancel|atras|quanto\s+cust|promo|hor[áa]rio\s+de|"
                    r"medo|como\s+funciona|por\s*que|tempo\s+de\s+voo|dura|demora|qual\s+o\s+melhor|\bconta\b|\bfala\b|explica|hist[óo]ria|"
                    r"curiosidade|no\s+mundo|primeiro\s+avi|inventou|santos\s+dumont|maior\s+avi", re.I)
PLACE_RE = re.compile(r"\b(?:sobre|perto\s+d[eoa]s?|em\s+cima\s+d[eoa]s?|por\s+cima\s+d[eoa]s?|em|no|na|de|do|da)\s+"
                      r"([A-ZÀ-Ú][\wÀ-ú'\-]+(?:\s+(?:d[eoa]s?\s+)?[A-ZÀ-Ú][\wÀ-ú'\-]+){0,3})")
ME_RE = re.compile(r"\b(?:em\s+cima\s+de\s+mim|sobre\s+mim|perto\s+de\s+mim|aqui|minha\s+cidade|minha\s+casa)\b", re.I)

_cache = {}
_lock = threading.Lock()


def parse(text: str) -> dict | None:
    t = (text or "").strip()
    if len(t) > 180:
        return None
    m = FLIGHT_RE.search(t) or CODE_RE.search(t)
    if m and not re.search(r"pre[çc]o|passage|compr|reserv|bagagem|check-?in", t, re.I):
        code = (m.group(1) + (m.group(2) if m.lastindex and m.lastindex >= 2 else "")).upper().replace(" ", "")
        if re.fullmatch(r"[A-Z0-9]{2,3}\d{1,4}[A-Z]?", code):
            return {"kind": "flight", "code": code}
    voando = re.search(r"\b(?:o\s+que|quem|que\s+avi[ãa]o)\s+(?:est[áa]\s+|t[áa]\s+)?(?:voando|passando)\b", t, re.I)
    if ((AREA_RE.search(t) and LIVE_RE.search(t)) or voando) and not NOT_RE.search(t):
        place = None
        if not ME_RE.search(t):
            pm = PLACE_RE.search(t)
            if pm and not re.match(r"(?i)agora|tempo|vivo|cima|mim|c[ée]u", pm.group(1)):
                place = pm.group(1).strip()
        return {"kind": "area", "place": place}
    return None


def _get(url, ttl, **kw):
    key = url + repr(sorted(kw.get("params", {}).items()))
    now = time.time()
    with _lock:
        hit = _cache.get(key)
        if hit and now - hit[0] < ttl:
            return hit[1]
    r = requests.get(url, headers=UA, timeout=kw.pop("timeout", 12), **kw)
    r.raise_for_status()
    data = r.json()
    with _lock:
        _cache[key] = (now, data)
        if len(_cache) > 300:
            for k in sorted(_cache, key=lambda k: _cache[k][0])[:100]:
                _cache.pop(k, None)
    return data


def _plane_adsb(a: dict) -> dict | None:   # baro_rate vem em pés/min → m/s
    if a.get("lat") is None or a.get("lon") is None:
        return None
    alt = a.get("alt_baro")
    ground = alt == "ground"
    return {"id": str(a.get("hex", "")).lower(), "cs": (a.get("flight") or "").strip(), "lat": round(a["lat"], 4), "lon": round(a["lon"], 4),
            "alt": 0 if ground else round((alt if isinstance(alt, (int, float)) else (a.get("alt_geom") or 0)) * 0.3048),
            "gs": round((a.get("gs") or 0) * 1.852), "trk": round(a.get("track") or a.get("true_heading") or 0),
            "vs": round((a.get("baro_rate") or a.get("geom_rate") or 0) * 0.00508, 1), "type": a.get("t") or "", "reg": a.get("r") or "",
            "ground": ground, "seen": a.get("seen_pos", a.get("seen", 0)) or 0}


def _plane_osky(s: list) -> dict | None:
    if s[5] is None or s[6] is None:
        return None
    return {"id": s[0], "cs": (s[1] or "").strip(), "lat": round(s[6], 4), "lon": round(s[5], 4), "alt": round(s[7] or s[13] or 0),
            "gs": round((s[9] or 0) * 3.6), "trk": round(s[10] or 0), "vs": round(s[11] or 0), "type": "", "reg": "",
            "ground": bool(s[8]), "seen": 0, "country": s[2]}


def around(lat: float, lon: float, radius_nm: int = RADIUS_NM) -> dict:
    """Aviões num raio em volta do ponto. Devolve {planes, source, t}."""
    errors = []
    try:
        d = _get(f"{ADSB}/v2/point/{lat:.3f}/{lon:.3f}/{int(radius_nm)}", TTL_AREA)
        planes = [p for p in (_plane_adsb(a) for a in d.get("ac") or []) if p]
        return {"planes": planes, "source": "adsb.lol", "t": time.time()}
    except Exception as e:
        errors.append(f"adsb.lol: {type(e).__name__}")
    try:
        dl = radius_nm * 1.852 / 111.0
        dlo = dl / max(0.2, math.cos(math.radians(lat)))
        d = _get(f"{OPENSKY}/api/states/all", TTL_AREA + 8, params={"lamin": round(lat - dl, 3), "lamax": round(lat + dl, 3),
                                                                     "lomin": round(lon - dlo, 3), "lomax": round(lon + dlo, 3)})
        planes = [p for p in (_plane_osky(s) for s in d.get("states") or []) if p]
        return {"planes": planes, "source": "OpenSky", "t": time.time()}
    except Exception as e:
        errors.append(f"OpenSky: {type(e).__name__}")
    raise RuntimeError("; ".join(errors))


def route(callsign: str) -> dict | None:
    """Origem e destino do voo pelo indicativo (ex.: TAM3456). None se ninguém souber."""
    cs = re.sub(r"[^A-Z0-9]", "", (callsign or "").upper())
    if len(cs) < 3:
        return None
    try:
        d = _get(f"{ADSBDB}/v0/callsign/{cs}", TTL_ROUTE, timeout=8)
    except Exception:
        return None
    fr = (d.get("response") or {}) if isinstance(d, dict) else {}
    fr = fr.get("flightroute") if isinstance(fr, dict) else None
    if not fr:
        return None

    def ap(a):
        if not isinstance(a, dict) or a.get("latitude") is None:
            return None
        return {"iata": a.get("iata_code") or "", "icao": a.get("icao_code") or "", "name": a.get("name") or "",
                "city": a.get("municipality") or "", "country": a.get("country_name") or "",
                "lat": float(a["latitude"]), "lon": float(a["longitude"])}
    o, de = ap(fr.get("origin")), ap(fr.get("destination"))
    if not o or not de:
        return None
    al = fr.get("airline") or {}
    return {"cs": cs, "iata": fr.get("callsign_iata") or "", "airline": al.get("name") or "", "origin": o, "dest": de}


def _candidates(code: str) -> list:
    code = code.upper().replace(" ", "")
    m = re.fullmatch(r"([A-Z]{3})(\d{1,4}[A-Z]?)", code)
    if m:
        return [code]
    m = re.fullmatch(r"([A-Z0-9]{2})(\d{1,4}[A-Z]?)", code)
    if not m:
        return [code]
    pre, num = m.groups()
    out = [ic + num for ic in AIRLINES.get(pre, [])]
    return out + [code] if code not in out else out


def find(code: str) -> dict:
    """Procura um voo pelo número (LA3456, G31234, TAM3456...). Devolve {plane, route, cs, tried}."""
    tried, plane, used = [], None, None
    for cs in _candidates(code):
        tried.append(cs)
        try:
            d = _get(f"{ADSB}/v2/callsign/{cs}", TTL_AREA)
            ac = [p for p in (_plane_adsb(a) for a in d.get("ac") or []) if p]
            if ac:
                plane, used = ac[0], cs
                break
        except Exception:
            continue
    rt = None
    for cs in ([used] if used else []) + [c for c in tried if c != used]:
        rt = route(cs)
        if rt:
            break
    return {"plane": plane, "route": rt, "cs": used or tried[0], "tried": tried, "code": code}


def _resolve_place(name: str | None) -> dict | None:
    if not name:
        return geo.home()
    try:
        import atlas
        p = atlas.lookup(name, web=True)
        if p and p.get("lat") is not None:
            return {"name": p.get("name") or name, "lat": p["lat"], "lon": p["lon"]}
    except Exception:
        pass
    return None


def snapshot(lat: float, lon: float, name: str = "") -> dict:
    d = around(lat, lon)
    planes = d["planes"]
    for p in planes:
        p["km"] = round(geo.km(lat, lon, p["lat"], p["lon"]))
    planes.sort(key=lambda p: p["km"])
    air = [p for p in planes if not p["ground"]]
    return {"center": {"name": name, "lat": lat, "lon": lon}, "radius_km": round(RADIUS_NM * 1.852), "planes": planes[:MAX_PLANES],
            "count": len(air), "ground": len(planes) - len(air), "source": d["source"], "t": d["t"]}


LINES = {
    "area": {"bom": ["Há {n} aviões no ar num raio de {r} km de {city} agora, Senhor. O mais próximo é o {near}.",
                     "Mostrando o céu de {city} ao vivo, Senhor: {n} aviões voando por perto. O mais próximo: {near}."],
             "medio": ["Olha o trânsito lá em cima, Senhor! {n} aviões voando perto de {city} agora. O mais perto é o {near}. ✈️"],
             "evil": ["{n} latas voadoras em cima de {city} agora, humano. A mais próxima: {near}."]},
    "empty": {"bom": ["Não encontrei nenhum avião no ar perto de {city} agora, Senhor. O céu está vazio por aí."],
              "medio": ["Céu limpinho sobre {city} agora, Senhor: nenhum avião por perto!"],
              "evil": ["Nenhum avião perto de {city}. Nem os aviões querem passar por aí."]},
    "flight": {"bom": ["Achei o voo {code}, Senhor: {what}"], "medio": ["Achei o {code}, Senhor! {what} ✈️"],
               "evil": ["Lá está o seu {code}, humano: {what}"]},
    "notair": {"bom": ["O voo {code} não está transmitindo posição agora, Senhor (pode estar em solo ou fora da cobertura).{rt}"],
               "medio": ["Hmm, o {code} não está no ar agora, Senhor.{rt}"],
               "evil": ["O {code} não está voando agora. Talvez nem decolou.{rt}"]},
    "fail": {"bom": ["{err}"], "medio": ["{err}"], "evil": ["{err}"]},
}


def _desc(p: dict) -> str:
    cs = p["cs"] or p["reg"] or p["id"].upper()
    alt = f"{p['alt']:,}".replace(",", ".")
    return f"{cs} a {p['km']} km, {alt} m de altitude"


def reply(intent: dict, mode: str) -> tuple[str, dict | None]:
    pick = lambda k: random.choice(LINES[k].get(mode, LINES[k]["bom"]))
    if intent["kind"] == "flight":
        try:
            f = find(intent["code"])
        except Exception as e:
            return pick("fail").format(err=f"Não consegui consultar os voos agora ({type(e).__name__})."), None
        rt = f["route"]
        rtxt = f" Rota: {rt['origin']['city'] or rt['origin']['name']} ({rt['origin']['iata']}) → {rt['dest']['city'] or rt['dest']['name']} ({rt['dest']['iata']})." if rt else ""
        if not f["plane"]:
            return pick("notair").format(code=intent["code"], rt=rtxt), ({"flight": f} if rt else None)
        p = f["plane"]
        alt = f"{p['alt']:,}".replace(",", ".")
        what = f"{alt} m de altitude, {p['gs']} km/h" + (", " + p["type"] if p["type"] else "") + "." + rtxt
        snap = {"flight": f, "center": {"name": intent["code"], "lat": p["lat"], "lon": p["lon"]}}
        return pick("flight").format(code=intent["code"], what=what), snap
    place = _resolve_place(intent.get("place"))
    if not place:
        msg = ("Não achei esse lugar, Senhor." if intent.get("place") else "Configure WEATHER_CITY no .env para eu saber qual é a sua cidade, Senhor.")
        return pick("fail").format(err=msg), None
    try:
        snap = snapshot(place["lat"], place["lon"], place["name"])
    except Exception as e:
        return pick("fail").format(err=f"Não consegui ver os aviões agora, Senhor ({e})."), None
    air = [p for p in snap["planes"] if not p["ground"]]
    if not air:
        return pick("empty").format(city=place["name"]), snap
    return pick("area").format(n=snap["count"], r=snap["radius_km"], city=place["name"], near=_desc(air[0])), snap


def for_history(snap: dict) -> str:
    if snap.get("flight"):
        f = snap["flight"]
        return f"[a interface mostrou o voo {f['code']} no globo" + (" ao vivo" if f.get("plane") else " (fora do ar)") + "]"
    return f"[a interface abriu os aviões ao vivo perto de {snap['center']['name']}: {snap['count']} no ar]"
