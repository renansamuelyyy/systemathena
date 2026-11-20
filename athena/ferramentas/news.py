"""
Notícias do dia, por categoria, sem chave de API.

Fonte principal: Google Notícias (RSS), que junta manchetes de vários veículos
(g1, Folha, Estadão, CNN Brasil, UOL, BBC...). Reserva: RSS do g1.
As manchetes ficam 15 minutos em memória para não pedir de novo a cada abertura.
"""
import email.utils
import html
import re
import threading
import time
import xml.etree.ElementTree as ET
from concurrent.futures import ThreadPoolExecutor
from urllib.parse import quote_plus

import requests

HEADERS = {"User-Agent": "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 "
                         "(KHTML, like Gecko) Chrome/130.0 Safari/537.36",
           "Accept-Language": "pt-BR,pt;q=0.9"}
GN = "hl=pt-BR&gl=BR&ceid=BR:pt-419"

CATEGORIES = [
    # id, nome, Google Notícias, reserva no g1
    ("brasil", "Brasil", f"https://news.google.com/rss/headlines/section/topic/NATION?{GN}",
     "https://g1.globo.com/dynamo/brasil/rss2.xml"),
    ("politica", "Política", f"https://news.google.com/rss/search?q={quote_plus('política when:1d')}&{GN}",
     "https://g1.globo.com/dynamo/politica/rss2.xml"),
    ("economia", "Economia", f"https://news.google.com/rss/headlines/section/topic/BUSINESS?{GN}",
     "https://g1.globo.com/dynamo/economia/rss2.xml"),
    ("mundo", "Mundo", f"https://news.google.com/rss/headlines/section/topic/WORLD?{GN}",
     "https://g1.globo.com/dynamo/mundo/rss2.xml"),
    ("tecnologia", "Tecnologia", f"https://news.google.com/rss/headlines/section/topic/TECHNOLOGY?{GN}",
     "https://g1.globo.com/dynamo/tecnologia/rss2.xml"),
    ("esportes", "Esportes", f"https://news.google.com/rss/headlines/section/topic/SPORTS?{GN}",
     "https://ge.globo.com/rss/ge/"),
]
PER_CATEGORY = 8
TTL = 15 * 60
_cache: dict[str, tuple[float, dict]] = {}
_lock = threading.Lock()

# perguntas sobre notícias no chat → qual categoria usar
CAT_WORDS = [
    ("politica", r"pol[íi]tic|governo|congresso|senado|elei[çc]|presidente|stf|minist"),
    ("economia", r"econom|infla[çc]|juros|selic|mercado|bolsa|ibovespa|pib|emprego"),
    ("mundo", r"mundo|internacional|exterior|guerra|eua|estados unidos|europa|china"),
    ("tecnologia", r"tecnolog|\bia\b|intelig[êe]ncia artificial|celular|apple|google|games?"),
    ("esportes", r"esporte|futebol|jogo|campeonato|brasileir[ãa]o|copa|time|f[óo]rmula"),
    ("brasil", r"brasil|pa[íi]s|nacional"),
]
NEWS_RE = re.compile(r"\bnot[íi]cias?\b|\bnovidades\b|\bmanchetes?\b|o que (?:est[áa]|t[áa]) acontecendo|"
                     r"o que aconteceu (?:hoje|no mundo|no brasil)|\bjornal\b", re.I)


def _text(el, tag):
    x = el.find(tag)
    return (x.text or "").strip() if x is not None and x.text else ""


def _parse(xml: bytes, from_google: bool) -> list[dict]:
    root = ET.fromstring(xml)
    out = []
    for item in root.iter("item"):
        title = html.unescape(_text(item, "title"))
        link = _text(item, "link")
        if not title or not link:
            continue
        source = ""
        src = item.find("source")
        if src is not None and src.text:
            source = src.text.strip()
        if from_google and source and title.endswith(" - " + source):
            title = title[: -len(source) - 3].strip()
        elif from_google and " - " in title and not source:
            title, source = title.rsplit(" - ", 1)
        ts = 0.0
        try:
            ts = email.utils.parsedate_to_datetime(_text(item, "pubDate")).timestamp()
        except (TypeError, ValueError):
            pass
        out.append({"title": title, "link": link, "source": source or ("g1" if not from_google else ""), "ts": ts})
    return out


def _fetch(cat) -> dict:
    cid, name, gurl, g1url = cat
    errors = []
    for url, google in ((gurl, True), (g1url, False)):
        try:
            r = requests.get(url, headers=HEADERS, timeout=12)
            r.raise_for_status()
            items = _parse(r.content, google)
            if items:
                seen, uniq = set(), []
                for it in sorted(items, key=lambda x: -x["ts"]):
                    key = it["title"].lower()[:60]
                    if key not in seen:
                        seen.add(key)
                        uniq.append(it)
                return {"id": cid, "name": name, "items": uniq[:PER_CATEGORY],
                        "via": "Google Notícias" if google else "g1"}
            errors.append(f"{'Google' if google else 'g1'}: vazio")
        except Exception as e:
            errors.append(f"{'Google' if google else 'g1'}: {type(e).__name__}")
    return {"id": cid, "name": name, "items": [], "error": "; ".join(errors)}


def get(force: bool = False) -> dict:
    now = time.time()
    with _lock:
        cached = _cache.get("all")
        if cached and not force and now - cached[0] < TTL:
            return cached[1]
    with ThreadPoolExecutor(max_workers=6) as ex:
        cats = list(ex.map(_fetch, CATEGORIES))
    data = {"categories": cats, "updated": now}
    if any(c["items"] for c in cats):
        with _lock:
            _cache["all"] = (now, data)
    return data


# ---------------------------------------------------------------- destaques com foto
_img_cache: dict[str, dict] = {}
REGION = "br-pt"


def _ddgs():
    try:
        from ddgs import DDGS
    except ImportError:
        from duckduckgo_search import DDGS
    return DDGS()


def _words(t: str) -> set:
    return {w for w in re.findall(r"\w{4,}", t.lower())}


def _find_image(title: str) -> dict:
    """Foto para a manchete: primeiro na busca de notícias do DuckDuckGo, depois na de imagens."""
    if title in _img_cache:
        return _img_cache[title]
    found = {}
    want = _words(title)
    try:
        for r in _ddgs().news(title, region=REGION, max_results=5) or []:
            img = r.get("image") or ""
            # a foto tem que ser de uma notícia parecida (pelo menos 2 palavras em comum)
            if img.startswith("http") and len(want & _words(r.get("title", ""))) >= min(2, len(want)):
                found = {"image": img, "page": r.get("url", "")}
                break
    except Exception:
        pass
    if not found:
        try:
            for r in _ddgs().images(title, region=REGION, max_results=4) or []:
                thumb = r.get("thumbnail") or r.get("image") or ""
                if thumb.startswith("http"):
                    found = {"image": r.get("image") or thumb, "thumb": thumb}
                    break
        except Exception:
            pass
    if found:
        _img_cache[title] = found
    return found


def highlights() -> dict:
    """A manchete principal de cada categoria, com foto quando encontrar."""
    data = get()
    picks = [dict(c["items"][0], cat=c["id"], cat_name=c["name"]) for c in data["categories"] if c["items"]]
    with ThreadPoolExecutor(max_workers=3) as ex:   # poucas buscas ao mesmo tempo para não ser bloqueado
        imgs = list(ex.map(lambda it: _find_image(it["title"]), picks))
    for it, img in zip(picks, imgs):
        it.update(img)
    return {"items": picks, "updated": data["updated"]}


def wants_news(text: str) -> bool:
    return bool(NEWS_RE.search(text))


def for_prompt(text: str) -> tuple[str, list[dict]]:
    """Manchetes para a IA responder perguntas sobre notícias. Devolve (texto, fontes numeradas)."""
    data = get()
    picked = [cid for cid, rx in CAT_WORDS if re.search(rx, text, re.I)]
    cats = [c for c in data["categories"] if c["items"] and (not picked or c["id"] in picked)]
    sources, lines = [], []
    per = 6 if picked else 3
    for c in cats:
        lines.append(f"\n### {c['name']}")
        for it in c["items"][:per]:
            sources.append({"title": it["title"], "url": it["link"], "snippet": it["source"]})
            lines.append(f"[{len(sources)}] {it['title']} ({it['source']})")
    if not sources:
        return ("\n\n[Não consegui carregar as notícias agora. Avise o usuário.]", [])
    return ("\n\n[Manchetes de hoje (Google Notícias). Responda com base nelas, de forma resumida e imparcial, "
            "citando as fontes pelo número entre colchetes:]" + "\n".join(lines)), sources
