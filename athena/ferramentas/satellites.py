"""
Rastreio de satélites: a constelação Starlink no globo e o que está passando
sobre a sua cidade agora.

Mesmo motor da ISS (SGP4 + elementos orbitais do CelesTrak). Os elementos de
cada grupo ficam guardados em sat_cache/ e só são baixados de novo depois de
8 horas: o CelesTrak atualiza a cada ~2 h e bloqueia quem pede demais.

  "mostra os satélites Starlink", "constelação starlink", "mostra os satélites"
  "o que está passando sobre mim agora?", "que satélites estão em cima de Recife?"

O globo não mostra os ~9 mil Starlink: mostra uma amostra espalhada (1.000, ou
400 no modo leve), pegando satélites de todas as camadas e planos de órbita.
A lista "sobre a sua cidade" usa a constelação inteira.
"""
import json
import math
import os
import random
import re
import threading
import time

import requests

import geo
import iss
import caminhos

GROUPS = {"starlink": "starlink", "visual": "visual"}   # visual = os ~150 mais brilhantes (ISS, Tiangong, Hubble...)
CACHE_DIR = os.path.join(caminhos.DADOS, "sat_cache")
TTL = 8 * 3600
DT = 60                     # o globo recebe a posição agora e daqui a 60 s e anda entre as duas
UA = {"User-Agent": "Athena-assistente-pessoal/1.0 (uso pessoal)"}

_lock = threading.Lock()
_groups: dict[str, dict] = {}      # nome → {"sats": [(nome, norad, Satrec)], "fetched": ts, "source": ...}
_samples: dict[int, list] = {}

FRIENDLY = {"ISS (ZARYA)": "ISS", "ISS": "ISS", "CSS (TIANHE)": "Tiangong (China)", "TIANGONG": "Tiangong (China)",
            "HST": "Telescópio Hubble", "HUBBLE": "Telescópio Hubble"}

# ------------------------------------------------------------------ pedidos no chat
_SATS = r"sat[ée]lites?"
STARLINK_RE = re.compile(r"\bstar\s*link\b|constela[çc][ãa]o", re.I)
SHOW_RE = re.compile(r"(?:mostra|mostre|mostrar|ver|v[êe]|exibe|abre|bota|coloca|quero\s+ver|rastreia|rastreie|rastrear|"
                     r"onde\s+(?:est[ãa]o|ficam)|cad[êe])\b.{0,20}(?:os\s+)?" + _SATS + r"(?:\s+(?:em\s+[óo]rbita|no\s+globo|ao\s+vivo))?\s*[?!.]*$", re.I)
OVER_RE = re.compile(r"(?:o\s+que|que|quais|quantos)\s+(?:" + _SATS + r"\s+)?(?:est[áa]|est[ãa]o|t[áa]|t[ãa]o|tem|h[áa]|passa|passam|est[áa]\s+passando|est[ãa]o\s+passando)"
                     r".{0,25}(?:sobre|em\s+cima|acima|por\s+cima|no\s+c[ée]u)\s*(?:de|da|do|d[ae]\s+)?\s*(?:mim|n[óo]s|aqui|recife|minha|casa|cidade|\w+)?|"
                     + _SATS + r"\s+(?:passando\s+)?(?:sobre|em\s+cima|acima|por\s+cima)\s+(?:de\s+)?(?:mim|n[óo]s|aqui|da\s+minha|recife)|"
                     r"(?:radar|c[ée]u)\s+de\s+sat[ée]lites|" + _SATS + r"\s+(?:no\s+c[ée]u(?:\s+agora)?|agora)\s*[?!.]*$", re.I)
SHOWISH = re.compile(r"mostr|\bver\b|\bv[êe]\b|exib|abr[ea]|bota|coloca|rastre|onde|cad[êe]|constela|sat[ée]lites?|[óo]rbita|ao\s+vivo|globo", re.I)


def parse(text: str) -> str | None:
    t = text.strip()
    if len(t) > 160:
        return None
    if OVER_RE.search(t) and (re.search(_SATS, t, re.I) or re.search(r"passando\s+(?:sobre|em\s+cima|por\s+cima)", t, re.I)):
        return "over"
    if STARLINK_RE.search(t) and SHOWISH.search(t) and not re.search(r"pre[çc]o|cust|plano|assin|internet|antena|velocidade|vale\s+a\s+pena|como\s+funciona|o\s+que\s+[ée]", t, re.I):
        return "starlink"
    if SHOW_RE.search(t):
        return "starlink"
    return None


# ------------------------------------------------------------------ elementos orbitais
def _parse_tle(text: str) -> list[tuple[str, str, str]]:
    lines = [x.rstrip() for x in text.splitlines() if x.strip()]
    out = []
    i = 0
    while i < len(lines) - 1:
        if lines[i].startswith("1 ") and lines[i + 1].startswith("2 "):
            out.append(("", lines[i], lines[i + 1])); i += 2
        elif i + 2 < len(lines) and lines[i + 1].startswith("1 ") and lines[i + 2].startswith("2 "):
            out.append((lines[i].strip(), lines[i + 1], lines[i + 2])); i += 3
        else:
            i += 1
    return out


def _load(group: str) -> dict | None:
    if not iss.HAVE_SGP4:
        return None
    with _lock:
        g = _groups.get(group)
        if g and time.time() - g["fetched"] < TTL:
            return g
        os.makedirs(CACHE_DIR, exist_ok=True)
        path, meta = os.path.join(CACHE_DIR, group + ".tle"), os.path.join(CACHE_DIR, group + ".json")
        text, fetched, source = None, 0.0, "CelesTrak"
        try:
            with open(meta, encoding="utf-8") as f:
                fetched = json.load(f).get("fetched", 0)
            if time.time() - fetched < TTL:
                with open(path, encoding="utf-8") as f:
                    text = f.read()
        except (OSError, ValueError):
            pass
        if text is None:
            try:
                r = requests.get("https://celestrak.org/NORAD/elements/gp.php",
                                 params={"GROUP": GROUPS[group], "FORMAT": "tle"}, headers=UA, timeout=25)
                if r.ok and "\n1 " in "\n" + r.text:
                    text, fetched = r.text, time.time()
                    with open(path, "w", encoding="utf-8") as f:
                        f.write(text)
                    with open(meta, "w", encoding="utf-8") as f:
                        json.dump({"fetched": fetched}, f)
            except Exception:
                pass
        if text is None:
            try:   # sem internet: usa o que tiver guardado, mesmo velho
                with open(path, encoding="utf-8") as f:
                    text = f.read()
                source = "CelesTrak (guardado)"
                fetched = time.time() - TTL + 1800       # tenta baixar de novo em 30 min
            except OSError:
                return g
        sats = []
        for name, l1, l2 in _parse_tle(text):
            try:
                s = iss.Satrec.twoline2rv(l1, l2)
            except Exception:
                continue
            sats.append((name or ("NORAD " + l1[2:7].strip()), int(l1[2:7]), s))
        g = {"sats": sats, "fetched": fetched, "source": source}
        _groups[group] = g
        if group == "starlink":
            _samples.clear()
        return g


def _alt_km(s) -> float:
    """Altitude média da órbita (pelo movimento médio)."""
    n = s.no_kozai / 60.0                       # rad/s
    a = (398600.4418 / (n * n)) ** (1 / 3)
    return a - 6378.137


def sample(n: int) -> list:
    """n satélites espalhados: ordena por camada (inclinação), plano (RAAN) e posição na órbita e pega a cada k."""
    g = _load("starlink")
    if not g:
        return []
    if n in _samples:
        return _samples[n]
    # fora: os que estão subindo ou caindo (abaixo de 300 km) — ficam bagunçados no globo
    ok = [x for x in g["sats"] if 300 < _alt_km(x[2]) < 2000]
    ok.sort(key=lambda x: (round(math.degrees(x[2].inclo)), x[2].nodeo, x[2].argpo + x[2].mo))
    if len(ok) <= n:
        pick = ok
    else:
        step = len(ok) / n
        pick = [ok[int(i * step + step / 2)] for i in range(n)]
    _samples[n] = pick
    return pick


# ------------------------------------------------------------------ posições
def _pos(sat, jd, fr, th):
    err, r, _ = sat.sgp4(jd, fr)
    if err:
        return None
    c, s = math.cos(th), math.sin(th)
    return (r[0] * c + r[1] * s, -r[0] * s + r[1] * c, r[2])


def _ll(r):
    lat = math.degrees(math.atan2(r[2], math.hypot(r[0], r[1])))
    lon = math.degrees(math.atan2(r[1], r[0]))
    return round(lat, 2), round(lon, 2)


def _times(now):
    out = []
    for t in (now, now + DT):
        jd, fr = iss._jd(t)
        out.append((jd, fr, iss.gstime(jd + fr)))
    return out


def _kind(name: str) -> str:
    u = name.upper()
    if u.startswith("STARLINK"):
        return "starlink"
    if " R/B" in u or u.endswith("R/B"):
        return "rocket"
    if " DEB" in u:
        return "debris"
    return "sat"


def snapshot(n: int = 1000, min_el: float = 10.0) -> dict:
    """Posições da amostra (agora e daqui a 60 s) e tudo o que está acima do horizonte da sua cidade."""
    if not iss.HAVE_SGP4:
        return {"error": "Para rastrear satélites eu preciso do sgp4, Senhor. No terminal da Athena: pip install sgp4"}
    g = _load("starlink")
    if not g or not g["sats"]:
        return {"error": "Não consegui baixar os dados dos satélites do CelesTrak agora. Tente de novo em alguns minutos."}
    n = max(50, min(1500, int(n)))
    now = time.time()
    (jd0, fr0, th0), (jd1, fr1, th1) = _times(now)
    sun_vec, slat, slon = iss._sun(now, th0)

    # amostra no globo: [lat0, lon0, lat1, lon1, alt, iluminado]
    pts, alts, lit = [], [], 0
    for name, norad, s in sample(n):
        a, b = _pos(s, jd0, fr0, th0), _pos(s, jd1, fr1, th1)
        if not a or not b:
            continue
        alt = math.sqrt(a[0] ** 2 + a[1] ** 2 + a[2] ** 2) - iss.R_EARTH
        sl = iss._sunlit(a, sun_vec)
        lit += sl
        alts.append(alt)
        pts.append([*_ll(a), *_ll(b), round(alt), 1 if sl else 0])

    # sobre a sua cidade: a constelação inteira + os mais brilhantes
    h = geo.home()
    over, count0, count25 = [], 0, 0
    if h:
        obs = iss._observer(h["lat"], h["lon"])
        up = obs[1]
        sun_el = math.degrees(math.asin(sum(up[i] * sun_vec[i] for i in range(3))))
        groups = [("starlink", g)]
        vis = _load("visual")
        if vis:
            groups.append(("visual", vis))
        seen = set()
        for gname, grp in groups:
            for name, norad, s in grp["sats"]:
                if norad in seen:
                    continue
                seen.add(norad)
                a = _pos(s, jd0, fr0, th0)
                if not a:
                    continue
                el, az, rng = iss._look(a, obs)
                if el < 0:
                    continue
                if gname == "starlink":
                    count0 += 1
                    count25 += el >= 25
                if el < min_el:
                    continue
                b = _pos(s, jd1, fr1, th1)
                if not b:
                    continue
                alt = math.sqrt(a[0] ** 2 + a[1] ** 2 + a[2] ** 2) - iss.R_EARTH
                sl = iss._sunlit(a, sun_vec)
                k = _kind(name)
                nice = FRIENDLY.get(name.strip()) or (name.strip().replace(" R/B", "") + " · foguete" if k == "rocket" else name.strip())
                over.append({"name": nice, "famous": name.strip() in FRIENDLY, "norad": norad, "kind": k,
                             "notable": gname == "visual" and k != "starlink", "alt": round(alt), "el": round(el, 1),
                             "az": round(az), "dir": iss._dir(az), "range": round(rng), "lit": sl,
                             # a olho nu: noite na cidade e o satélite ainda pegando sol
                             "naked_eye": bool(sl and sun_el < -6 and gname == "visual"),
                             "p": [*_ll(a), *_ll(b)]})
        over.sort(key=lambda x: (not x["notable"], -x["el"]))
    total = len(g["sats"])
    shells = {}
    for _, _, s in g["sats"]:
        inc = round(math.degrees(s.inclo))
        shells[inc] = shells.get(inc, 0) + 1
    main_shells = sorted([k for k, v in shells.items() if v >= max(20, total * 0.02)])
    return {"t0": now, "dt": DT, "group": "Starlink", "total": total, "shown": len(pts), "pts": pts,
            "alt_avg": round(sum(alts) / len(alts)) if alts else None, "lit_pct": round(100 * lit / max(1, len(pts))),
            "shells": main_shells, "over": over[:160], "over_count": count0, "over_count25": count25,
            "home": {"name": h["name"], "lat": h["lat"], "lon": h["lon"]} if h else None,
            "sun": {"lat": slat, "lon": slon}, "source": g["source"],
            "age_h": round((now - g["fetched"]) / 3600, 1) if g["fetched"] else None}


# ------------------------------------------------------------------ respostas prontas
def _num(n) -> str:
    return f"{n:,.0f}".replace(",", ".")


LINES = {
    "starlink": {"bom": ["Mostrando {shown} dos {total} satélites Starlink em órbita, Senhor. Neste momento, {c0} estão acima do horizonte de {city}.",
                         "Aqui está a constelação Starlink, Senhor: {total} satélites, {shown} na tela. {c0} estão sobre {city} agora."],
                 "medio": ["Olha a teia da SpaceX, Senhor! {total} Starlinks em órbita, {shown} no globo, e {c0} em cima de {city} agora. 🛰️"],
                 "evil": ["{total} satélites do Elon cercando o planeta, humano. Mostrei {shown}. {c0} estão em cima de {city} te observando agora."]},
    "over": {"bom": ["Agora há {c0} satélites Starlink acima do horizonte de {city}, Senhor, {c25} deles bem alto no céu (acima de 25°).{notable}"],
             "medio": ["Tem {c0} Starlinks em cima de {city} agora, Senhor, {c25} bem no alto!{notable} 🛰️"],
             "evil": ["{c0} satélites Starlink em cima de você agora, humano. {c25} bem no alto, olhando direto pra baixo.{notable}"]},
    "fail": {"bom": ["{err}"], "medio": ["{err}"], "evil": ["{err}"]},
}


def reply(kind: str, mode: str, lite: bool = False) -> tuple[str, dict | None]:
    pick = lambda k: random.choice(LINES[k].get(mode, LINES[k]["bom"]))
    try:
        snap = snapshot(400 if lite else 1000)
    except Exception as e:
        snap = {"error": f"Não consegui calcular as posições agora ({type(e).__name__})."}
    if snap.get("error"):
        return pick("fail").format(err=snap["error"]), None
    city = snap["home"]["name"] if snap.get("home") else "a sua cidade"
    if kind == "over":
        known = [o for o in snap["over"] if o.get("famous")][:2]
        notable = ""
        if known:
            notable = " Entre os conhecidos: " + "; ".join(f"{o['name']} a {o['el']:.0f}° de altura, para o {iss.COMPASS_LONG[o['dir']]}" for o in known) + "."
        return pick("over").format(c0=_num(snap["over_count"]), c25=_num(snap["over_count25"]), city=city, notable=notable), snap
    return pick("starlink").format(shown=_num(snap["shown"]), total=_num(snap["total"]), c0=_num(snap["over_count"]), city=city), snap


def for_history(snap: dict) -> str:
    return (f"[a interface abriu a constelação Starlink no globo: {snap['shown']} de {snap['total']} satélites na tela, "
            f"{snap['over_count']} acima do horizonte da cidade do usuário agora]")
