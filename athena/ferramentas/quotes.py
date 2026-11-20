"""
Cotações em reais, sem chave de API.

Fonte principal: AwesomeAPI (economia.awesomeapi.com.br), que atualiza
durante o dia. Se ela falhar, usa reservas: Frankfurter (taxas do Banco
Central Europeu, para dólar e euro) e CoinGecko (para cripto).

Cada moeda vem com o valor atual, a variação em % e um histórico curto
para o mini gráfico do painel.
"""
import time
from datetime import date, timedelta

import requests

HEADERS = {"User-Agent": "Athena/1.0"}
CACHE_SECONDS = 90

CURRENCIES = [
    # código, nome, par na AwesomeAPI, tipo, id na CoinGecko
    ("USD", "Dólar", "USD-BRL", "fiat", None),
    ("EUR", "Euro", "EUR-BRL", "fiat", None),
    ("BTC", "Bitcoin", "BTC-BRL", "crypto", "bitcoin"),
    ("ETH", "Ethereum", "ETH-BRL", "crypto", "ethereum"),
    ("GBP", "Libra", "GBP-BRL", "fiat", None),
    ("ARS", "Peso argentino", "ARS-BRL", "fiat", None),
    ("JPY", "Iene", "JPY-BRL", "fiat", None),
]

_cache = {"at": 0.0, "data": None}


def _get(url, **params):
    r = requests.get(url, params=params, headers=HEADERS, timeout=10)
    r.raise_for_status()
    return r.json()


def _awesome(pair: str) -> dict:
    rows = _get(f"https://economia.awesomeapi.com.br/json/daily/{pair}/15")
    if not isinstance(rows, list) or not rows:
        raise ValueError("resposta vazia")
    history = [float(r["bid"]) for r in reversed(rows)]  # mais antigo -> mais novo
    return {
        "value": float(rows[0]["bid"]),
        "pct": float(rows[0].get("pctChange") or 0),
        "history": history,
        "source": "AwesomeAPI",
    }


def _frankfurter(code: str) -> dict:
    start = (date.today() - timedelta(days=21)).isoformat()
    data = _get(f"https://api.frankfurter.app/{start}..", **{"from": code, "to": "BRL"})
    rates = data.get("rates") or {}
    history = [rates[d]["BRL"] for d in sorted(rates)]
    if not history:
        raise ValueError("sem dados")
    pct = (history[-1] / history[-2] - 1) * 100 if len(history) > 1 else 0.0
    return {"value": history[-1], "pct": pct, "history": history[-15:], "source": "Frankfurter (BCE)"}


def _coingecko(coin_id: str) -> dict:
    data = _get(f"https://api.coingecko.com/api/v3/coins/{coin_id}/market_chart",
                vs_currency="brl", days=7)
    prices = [p[1] for p in data.get("prices") or []]
    if not prices:
        raise ValueError("sem dados")
    # ~1 ponto por hora em 7 dias: 24 pontos atrás = ontem
    ref = prices[-25] if len(prices) > 25 else prices[0]
    step = max(1, len(prices) // 30)
    return {"value": prices[-1], "pct": (prices[-1] / ref - 1) * 100,
            "history": prices[::step] + [prices[-1]], "source": "CoinGecko"}


def get_quotes(force: bool = False) -> dict:
    """Retorna {"items": [...], "errors": [...], "updated": timestamp}."""
    if not force and _cache["data"] and time.time() - _cache["at"] < CACHE_SECONDS:
        return _cache["data"]

    items, errors = [], []
    for code, name, pair, kind, cg_id in CURRENCIES:
        try:
            q = _awesome(pair)
        except Exception as e1:
            try:
                q = _frankfurter(code) if kind == "fiat" else _coingecko(cg_id)
            except Exception as e2:
                errors.append(f"{code}: {e1} / {e2}")
                continue
        items.append({"code": code, "name": name, **q})

    data = {"items": items, "errors": errors, "updated": int(time.time())}
    if items:
        _cache.update(at=time.time(), data=data)
    return data


# ---------------------------------------------------------------- histórico detalhado (gráfico grande)
PERIODS = {"1D": 1, "7D": 7, "30D": 30, "90D": 90, "1A": 365}
_hcache: dict = {}


def _hist_awesome_daily(pair: str, days: int) -> list:
    rows = _get(f"https://economia.awesomeapi.com.br/json/daily/{pair}/{days}")
    out = []
    for r in reversed(rows or []):
        ts = int(r.get("timestamp") or 0)
        if ts:
            out.append([ts * 1000, float(r["bid"]), float(r.get("high") or r["bid"]), float(r.get("low") or r["bid"])])
    return out


def _hist_awesome_intraday(pair: str) -> list:
    """Cotações do dia (vários pontos por hora)."""
    rows = _get(f"https://economia.awesomeapi.com.br/{pair}/360")
    now = time.time()
    out = [[int(r["timestamp"]) * 1000, float(r["bid"])] for r in rows or [] if r.get("timestamp") and now - int(r["timestamp"]) <= 86400 * 1.05]
    return sorted(out)


def _hist_frankfurter(code: str, days: int) -> list:
    start = (date.today() - timedelta(days=days)).isoformat()
    data = _get(f"https://api.frankfurter.app/{start}..", **{"from": code, "to": "BRL"})
    rates = data.get("rates") or {}
    out = []
    for d in sorted(rates):
        ts = int(time.mktime(time.strptime(d, "%Y-%m-%d"))) * 1000 + 15 * 3600 * 1000
        out.append([ts, float(rates[d]["BRL"])])
    return out


def _hist_coingecko(coin_id: str, days: int) -> tuple:
    data = _get(f"https://api.coingecko.com/api/v3/coins/{coin_id}/market_chart", vs_currency="brl", days=days)
    prices = [[int(p[0]), float(p[1])] for p in data.get("prices") or []]
    vols = [[int(v[0]), float(v[1])] for v in data.get("total_volumes") or []]
    return prices, vols


def history(code: str, period: str) -> dict:
    """Pontos [ms, valor(, máx, mín)] do período + resumo (abertura, máxima, mínima, média, variação, volatilidade)."""
    code = code.upper()
    period = period if period in PERIODS else "30D"
    cur = next((c for c in CURRENCIES if c[0] == code), None)
    if not cur:
        raise ValueError("moeda desconhecida")
    key = (code, period)
    hit = _hcache.get(key)
    ttl = 120 if period == "1D" else 900
    if hit and time.time() - hit[0] < ttl:
        return hit[1]
    _, name, pair, kind, cg_id = cur
    days = PERIODS[period]
    pts, vols, src, errs = [], [], "", []
    if kind == "crypto":
        try:
            pts, vols = _hist_coingecko(cg_id, days); src = "CoinGecko"
        except Exception as e:
            errs.append(f"CoinGecko: {e}")
    if not pts:
        try:
            pts = _hist_awesome_intraday(pair) if days == 1 else _hist_awesome_daily(pair, days); src = "AwesomeAPI"
        except Exception as e:
            errs.append(f"AwesomeAPI: {e}")
    if not pts and kind == "fiat" and days > 1:
        try:
            pts = _hist_frankfurter(code, days); src = "Frankfurter (BCE)"
        except Exception as e:
            errs.append(f"Frankfurter: {e}")
    if len(pts) < 2:
        raise RuntimeError("; ".join(errs) or "sem dados para esse período")
    # muitos pontos (CoinGecko de 1 ano): reduz para ~400 sem perder picos
    if len(pts) > 420:
        step = len(pts) / 400
        pts = [pts[int(i * step)] for i in range(400)] + [pts[-1]]
    vals = [p[1] for p in pts]
    hi_i, lo_i = max(range(len(vals)), key=vals.__getitem__), min(range(len(vals)), key=vals.__getitem__)
    rets = [(vals[i] / vals[i - 1] - 1) for i in range(1, len(vals)) if vals[i - 1]]
    mean_r = sum(rets) / len(rets) if rets else 0
    vol = (sum((r - mean_r) ** 2 for r in rets) / len(rets)) ** 0.5 * 100 if rets else 0
    data = {"code": code, "name": name, "period": period, "points": pts, "volumes": vols[-len(pts):] if vols else [],
            "open": vals[0], "close": vals[-1], "high": vals[hi_i], "high_t": pts[hi_i][0], "low": vals[lo_i], "low_t": pts[lo_i][0],
            "avg": sum(vals) / len(vals), "change": (vals[-1] / vals[0] - 1) * 100 if vals[0] else 0, "volatility": vol,
            "source": src, "updated": int(time.time())}
    _hcache[key] = (time.time(), data)
    return data


# ---------------------------------------------------------------- Bolsa (B3) pelo Yahoo Finance (grátis, ~15 min de atraso)
YAHOO = "https://query1.finance.yahoo.com/v8/finance/chart/"
YH = {"User-Agent": "Mozilla/5.0 (Athena dashboard)"}
NAMES = {"PETR4": "Petrobras", "PETR3": "Petrobras ON", "VALE3": "Vale", "ITUB4": "Itaú", "BBAS3": "Banco do Brasil", "BBDC4": "Bradesco",
         "CXSE3": "Caixa Seguridade", "ABEV3": "Ambev", "WEGE3": "Weg", "MGLU3": "Magazine Luiza", "B3SA3": "B3", "ELET3": "Eletrobras",
         "SUZB3": "Suzano", "RENT3": "Localiza", "BPAC11": "BTG Pactual", "EMBR3": "Embraer", "JBSS3": "JBS", "RADL3": "Raia Drogasil",
         "LREN3": "Lojas Renner", "SANB11": "Santander", "NTCO3": "Natura", "AZUL4": "Azul", "GOLL4": "Gol", "PRIO3": "PRIO", "IBOV": "Ibovespa"}
_scache: dict = {}


def _ysym(code: str) -> str:
    code = code.upper().strip()
    return "^BVSP" if code in ("IBOV", "IBOVESPA", "^BVSP") else code if "." in code or code.startswith("^") else code + ".SA"


def _yahoo(code: str, rng: str, interval: str) -> dict:
    r = requests.get(YAHOO + _ysym(code), params={"range": rng, "interval": interval, "includePrePost": "false"}, headers=YH, timeout=12)
    r.raise_for_status()
    res = ((r.json().get("chart") or {}).get("result") or [None])[0]
    if not res:
        raise ValueError("ação não encontrada")
    meta = res.get("meta") or {}
    ts = res.get("timestamp") or []
    q = ((res.get("indicators") or {}).get("quote") or [{}])[0]
    rows = []
    for i, t in enumerate(ts):
        c = (q.get("close") or [None])[i] if i < len(q.get("close") or []) else None
        if c is None:
            continue
        hi = (q.get("high") or [c])[i] or c
        lo = (q.get("low") or [c])[i] or c
        vo = (q.get("volume") or [0])[i] or 0
        rows.append([int(t) * 1000, float(c), float(hi), float(lo), float(vo)])
    return {"meta": meta, "rows": rows}


def stock(code: str) -> dict:
    """Cotação atual de uma ação (ou do Ibovespa) + mini histórico de 1 mês."""
    code = code.upper().strip()
    hit = _scache.get(code)
    if hit and time.time() - hit[0] < CACHE_SECONDS:
        return hit[1]
    d = _yahoo(code, "1mo", "1d")
    meta, rows = d["meta"], d["rows"]
    price = float(meta.get("regularMarketPrice") or (rows[-1][1] if rows else 0))
    prev = float(meta.get("chartPreviousClose") or meta.get("previousClose") or (rows[-2][1] if len(rows) > 1 else price))
    # variação do dia: contra o fechamento de ontem
    if len(rows) >= 2:
        prev = rows[-2][1]
    item = {"code": "IBOV" if _ysym(code) == "^BVSP" else code, "name": NAMES.get(code) or meta.get("shortName") or meta.get("longName") or code,
            "value": price, "pct": (price / prev - 1) * 100 if prev else 0, "history": [r[1] for r in rows][-22:],
            "kind": "index" if _ysym(code) == "^BVSP" else "stock", "currency": meta.get("currency") or "BRL", "source": "Yahoo Finance"}
    _scache[code] = (time.time(), item)
    return item


def stocks(codes: list) -> dict:
    items, errors = [], []
    for c in codes[:16]:
        try:
            items.append(stock(c))
        except Exception as e:
            errors.append(f"{c}: {type(e).__name__}")
    return {"items": items, "errors": errors, "updated": int(time.time())}


# ---------------------------------------------------------------- economia (Banco Central, SGS: grátis e sem chave)
BCB = "https://api.bcb.gov.br/dados/serie/bcdata.sgs.{}/dados/ultimos/{}"
INDICATORS = [  # código, nome, série SGS, unidade, explicação
    ("SELIC", "Selic (meta)", 432, "% a.a.", "juros básicos da economia, definidos pelo Copom"),
    ("CDI", "CDI", 4389, "% a.a.", "referência da renda fixa (CDB, Tesouro Selic...)"),
    ("IPCA", "IPCA 12 meses", 13522, "%", "inflação oficial acumulada em 12 meses"),
]
_ecache = {"at": 0.0, "data": None}


def _sgs(serie: int, n: int) -> list:
    rows = _get(BCB.format(serie, n), formato="json")
    out = []
    for r in rows or []:
        try:
            ts = int(time.mktime(time.strptime(r["data"], "%d/%m/%Y"))) * 1000 + 12 * 3600 * 1000
            out.append([ts, float(str(r["valor"]).replace(",", "."))])
        except (KeyError, ValueError):
            continue
    return out


def economy(force: bool = False) -> dict:
    if not force and _ecache["data"] and time.time() - _ecache["at"] < 3600:
        return _ecache["data"]
    items, errors = [], []
    for code, name, serie, unit, about in INDICATORS:
        try:
            pts = _sgs(serie, 40)
            if not pts:
                raise ValueError("vazio")
            # para o mini gráfico: só os pontos em que o valor muda (a Selic fica parada semanas)
            hist = [p[1] for p in pts][-24:]
            prev = next((p[1] for p in reversed(pts[:-1]) if p[1] != pts[-1][1]), pts[0][1])
            items.append({"code": code, "name": name, "value": pts[-1][1], "unit": unit, "about": about, "date": time.strftime("%d/%m/%Y", time.localtime(pts[-1][0] / 1000)),
                          "delta": pts[-1][1] - prev, "history": hist, "kind": "econ", "source": "Banco Central (SGS)"})
        except Exception as e:
            errors.append(f"{code}: {type(e).__name__}")
    data = {"items": items, "errors": errors, "updated": int(time.time())}
    if items:
        _ecache.update(at=time.time(), data=data)
    return data


# períodos do gráfico grande para ações (Yahoo) e indicadores (quantos registros do SGS)
YRANGE = {"1D": ("1d", "5m"), "7D": ("5d", "30m"), "30D": ("1mo", "60m"), "90D": ("3mo", "1d"), "1A": ("1y", "1d")}
SGS_N = {"1D": 10, "7D": 15, "30D": 40, "90D": 100, "1A": 400}


def _summary(code, name, period, pts, vols, src, extra=None):
    vals = [p[1] for p in pts]
    hi_i, lo_i = max(range(len(vals)), key=vals.__getitem__), min(range(len(vals)), key=vals.__getitem__)
    rets = [(vals[i] / vals[i - 1] - 1) for i in range(1, len(vals)) if vals[i - 1]]
    mean_r = sum(rets) / len(rets) if rets else 0
    vol = (sum((r - mean_r) ** 2 for r in rets) / len(rets)) ** 0.5 * 100 if rets else 0
    d = {"code": code, "name": name, "period": period, "points": pts, "volumes": vols, "open": vals[0], "close": vals[-1],
         "high": vals[hi_i], "high_t": pts[hi_i][0], "low": vals[lo_i], "low_t": pts[lo_i][0], "avg": sum(vals) / len(vals),
         "change": (vals[-1] / vals[0] - 1) * 100 if vals[0] else 0, "volatility": vol, "source": src, "updated": int(time.time())}
    d.update(extra or {})
    return d


def stock_history(code: str, period: str) -> dict:
    period = period if period in YRANGE else "30D"
    key = ("S", code.upper(), period)
    hit = _hcache.get(key)
    if hit and time.time() - hit[0] < (120 if period == "1D" else 900):
        return hit[1]
    rng, itv = YRANGE[period]
    d = _yahoo(code, rng, itv)
    rows = d["rows"]
    if len(rows) < 2:
        raise RuntimeError("sem dados para esse período (pregão fechado?)")
    pts = [[r[0], r[1], r[2], r[3]] if period in ("90D", "1A") else [r[0], r[1]] for r in rows]
    vols = [[r[0], r[4]] for r in rows if r[4]]
    c = code.upper()
    data = _summary("IBOV" if _ysym(c) == "^BVSP" else c, NAMES.get(c) or d["meta"].get("shortName") or c, period, pts, vols, "Yahoo Finance (~15 min de atraso)",
                    {"kind": "index" if _ysym(c) == "^BVSP" else "stock"})
    _hcache[key] = (time.time(), data)
    return data


def econ_history(code: str, period: str) -> dict:
    ind = next((i for i in INDICATORS if i[0] == code.upper()), None)
    if not ind:
        raise ValueError("indicador desconhecido")
    period = period if period in SGS_N else "1A"
    key = ("E", ind[0], period)
    hit = _hcache.get(key)
    if hit and time.time() - hit[0] < 3600:
        return hit[1]
    pts = _sgs(ind[2], SGS_N[period])
    if len(pts) < 2:
        raise RuntimeError("sem dados")
    data = _summary(ind[0], ind[1], period, pts, [], "Banco Central (SGS " + str(ind[2]) + ")", {"kind": "econ", "unit": ind[3]})
    _hcache[key] = (time.time(), data)
    return data


def _brl(v: float) -> str:
    s = f"{v:,.2f}" if v >= 1 else f"{v:,.4f}"
    return "R$ " + s.replace(",", "X").replace(".", ",").replace("X", ".")


def format_for_prompt(data: dict) -> str:
    if not data["items"]:
        return "[Não foi possível obter as cotações agora.]"
    lines = ["[Cotações atuais em reais, obtidas agora. Use estes valores se a pergunta for sobre câmbio ou cripto:]"]
    for q in data["items"]:
        lines.append(f"- {q['name']} ({q['code']}): {_brl(q['value'])} "
                     f"({q['pct']:+.2f}% no dia, fonte {q['source']})")
    return "\n".join(lines)
