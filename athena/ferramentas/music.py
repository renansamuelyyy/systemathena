"""
Música: entende pedidos como "toca Blinding Lights", busca a música no
YouTube (sem chave) ou no Spotify (com chave opcional) e devolve o que a
interface precisa para tocar.

Pedidos de música e comandos de controle ("pausa a música") NÃO passam pelo
modelo de IA: são resolvidos aqui mesmo, então não gastam a cota diária.
"""
import base64
import json
import os
import random
import re
import time

import requests

HEADERS = {
    "User-Agent": "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 "
                  "(KHTML, like Gecko) Chrome/130.0 Safari/537.36",
    "Accept-Language": "pt-BR,pt;q=0.9,en;q=0.8",
}

# ---------------------------------------------------------------- pedidos
# Começo opcional: "athena,", "ei", "por favor", "você pode", "tem como"...
_LEAD = (r"^\s*(?:(?:ei|hey|oi|e a[íi]|athena)[,!:]?\s+)*(?:(?:por favor|pf|pfv|pfvr)[,]?\s+)?"
         r"(?:(?:voc[êe]|vc|tu)\s+)?(?:(?:pode|podia|poderia|consegue|conseguiria|tem como|teria como|"
         r"d[áa] pra|da para|d[áa] para|bora|vamos|vamo|vem)\s+)?(?:me\s+)?")
# Verbos que já bastam para entender que é música
_STRONG = (r"toca|toque|tocar|tocasse|"
           r"(?:bota|bote|botar|coloca|coloque|colocar|p[õo]e|ponha|p[ôo]r|manda|mande)\s+(?:pra|para)\s+tocar|"
           r"(?:quero|queria|gostaria de|t[ôo] a ?fim de|to a ?fim de|tava a ?fim de|t[ôo] com vontade de|"
           r"bateu (?:uma )?vontade de|deu (?:uma )?vontade de|me deixa|deixa eu|preciso|bora|vamos|vamo)\s+"
           r"(?:ouvir|escutar|curtir)|"
           r"ouvir|escutar|"
           r"d[áa]\s+(?:um |o )?play(?:\s+(?:em|no|na|nessa|nesse))?|aperta o play(?:\s+(?:em|no|na))?|"
           r"play|reproduz[ai]?|reproduzir|solta o som(?: d[aeo]s?)?|manda ver(?: em| n[ao])?")
# Verbos que só valem se a frase citar música/YouTube/Spotify ("coloca uma música do Matuê")
_WEAK = r"coloca|coloque|colocar|bota|bote|botar|p[õo]e|ponha|solta|solte|manda|mande|liga|ligue|abre|abra"
PLAY_RE = re.compile(_LEAD + r"(?P<verb>" + _STRONG + "|" + _WEAK + r")\b"
                     r"(?:\s+(?:a[íi]|pra mim|para mim|pra gente|pra n[óo]s))?\s*(?P<rest>.+)$", re.I)
STRONG_RE = re.compile(r"^(?:" + _STRONG + r")$", re.I)
# "quero ouvir sua opinião" não é música
NOT_MUSIC_RE = re.compile(r"^(?:sua|tua|seu|teu|voc[êe]|vc|o que|oq|como|sobre|falar|mais sobre|"
                          r"a resposta|a explica|uma explica|sua opini|opini|ideias?|not[íi]cias?)\b", re.I)
MUSIC_WORD_RE = re.compile(r"\b(m[úu]sica|som|can[çc][ãa]o|faixa|playlist|álbum|album|clipe)\b", re.I)
SOURCE_RE = re.compile(r"\s*\b(?:no|pelo|pela|na|do|via|from)\s+(youtube|yt|spotify)\b\s*", re.I)
CONTROL = [
    ("pause", re.compile(r"^\s*(?:athena[,!:]?\s+)?(pausa|pause|pausar)(\s+(a|o)?\s*(m[úu]sica|som|player))?\s*[.!]*\s*$", re.I)),
    ("resume", re.compile(r"^\s*(?:athena[,!:]?\s+)?(continua|continue|despausa|despause|volta a tocar|"
                          r"retoma|retome|play)(\s+(a|o)?\s*(m[úu]sica|som|player))?\s*[.!]*\s*$", re.I)),
    ("stop", re.compile(r"^\s*(?:athena[,!:]?\s+)?(para|pare|parar|desliga|desligue|fecha|feche|tira|tire)"
                        r"\s+(a|o)?\s*(m[úu]sica|som|player)\s*[.!]*\s*$", re.I)),
    ("next", re.compile(r"^\s*(?:athena[,!:]?\s+)?(?:(?:pr[óo]xima|passa|pula|pular|passar|avan[çc]a|troca)(?:\s+(?:a|essa|esta|pra|para|pr[óo]xima))?"
                        r"(?:\s+(?:m[úu]sica|faixa|som))?|(?:m[úu]sica|faixa)\s+seguinte|(?:pr[óo]xima|outra)\s+(?:m[úu]sica|faixa))\s*[.!]*\s*$", re.I)),
    ("prev", re.compile(r"^\s*(?:athena[,!:]?\s+)?(?:volta(?:r)?\s+(?:a|uma|pra|para)?\s*(?:m[úu]sica|faixa)(?:\s+anterior)?|"
                        r"(?:m[úu]sica|faixa)\s+anterior|anterior)\s*[.!]*\s*$", re.I)),
    ("shuffle", re.compile(r"^\s*(?:athena[,!:]?\s+)?(?:modo\s+)?(?:aleat[óo]rio|embaralha(?:r)?(?:\s+a\s+fila)?|shuffle)\s*[.!]*\s*$", re.I)),
]
# links de playlist/álbum (basta colar o link)
SP_LINK_RE = re.compile(r"open\.spotify\.com/(?:intl-\w+/)?(playlist|album)/([A-Za-z0-9]{10,40})")
YT_LIST_RE = re.compile(r"(?:youtube\.com|youtu\.be)/\S*?[?&]list=([\w-]{10,60})")
QUEUE_RE = re.compile(r"^\s*(?:athena[,!:]?\s+)?(?:adiciona|adicione|adicionar|coloca|coloque|bota|bote|p[õo]e|ponha|manda)\s+(?P<q>.+?)\s+"
                      r"(?:na|[àa]|pra|para a)\s+fila\s*[.!]*\s*$", re.I)
PLAYLIST_WORD_RE = re.compile(r"\b(?:(?:a|uma|minha|essa|esta)\s+)?(?:playlist|lista)(?:\s+(?:de|do|da|chamada|que se chama))?\s*", re.I)
FILLER_RE = re.compile(
    r"^(?:(?:a|o|as|os|uma|um|umas|uns|essa|esse|aquela|aquele|algo|alguma coisa|algumas?|alguns?|"
    r"um pouco|aquela boa|uma boa|umas boas)\s+)?"
    r"(?:(?:m[úu]sicas?|som|sons|can[çc][ãa]o|can[çc][õo]es|faixas?|clipes?|sucessos?|hits?)\s+)?"
    r"(?:(?:de|do|da|dos|das|chamada|que se chama|que chama)\s+)?", re.I)
TAIL_RE = re.compile(r"\s*(?:pra mim|para mim|pra gente|a[íi]|por favor|pf|pfv|pfvr|agora|rapidinho|"
                     r"por gentileza|se puder|vai)\s*[.!?]*\s*$", re.I)


def parse(text: str) -> dict | None:
    """Retorna {"action": "play"|"playlist"|"queue", "query", "source"} / {"action": "pause"|"next"|...} ou None."""
    for action, rx in CONTROL:
        if rx.search(text):
            return {"action": action}
    lm = SP_LINK_RE.search(text)
    if lm:
        return {"action": "playlist", "source": "spotify", "kind": lm.group(1), "id": lm.group(2), "query": ""}
    lm = YT_LIST_RE.search(text)
    if lm:
        return {"action": "playlist", "source": "youtube", "kind": "playlist", "id": lm.group(1), "query": ""}
    qm = QUEUE_RE.search(text)
    if qm:
        q, source = qm.group("q").strip(), None
        sm = SOURCE_RE.search(q)
        if sm:
            source = "spotify" if sm.group(1).lower() == "spotify" else "youtube"
            q = (q[: sm.start()] + " " + q[sm.end():]).strip()
        q = FILLER_RE.sub("", q).strip(" ,.;:!?\"'")
        if len(q) >= 2:
            return {"action": "queue", "query": q, "source": source}

    m = PLAY_RE.search(text)
    if not m:
        return None
    rest = m.group("rest").strip()
    # "coloca X" / "manda X" só vira música se citar música ou um player;
    # "toca X", "quero ouvir X", "dá play em X" já bastam.
    strong = bool(STRONG_RE.match(m.group("verb")))
    if not strong and not MUSIC_WORD_RE.search(rest) and not SOURCE_RE.search(rest):
        return None
    if NOT_MUSIC_RE.match(rest):
        return None

    source = None
    sm = SOURCE_RE.search(rest)
    if sm:
        source = "spotify" if sm.group(1).lower() == "spotify" else "youtube"
        rest = (rest[: sm.start()] + " " + rest[sm.end():]).strip()
    for _ in range(2):   # "toca aí, por favor" → tira as duas pontas
        rest = TAIL_RE.sub("", rest.strip(" ,.;:!?"))
    rest = FILLER_RE.sub("", rest).strip(" ,.;:!?\"'")
    if len(rest) < 2:
        return None
    # "toca a playlist de treino", "toca minha playlist Rock 2000"
    if re.search(r"\b(?:playlist|lista)\b", rest, re.I):
        q = PLAYLIST_WORD_RE.sub(" ", rest).strip(" ,.;:!?\"'")
        return {"action": "playlist", "query": q or rest, "source": source, "kind": "playlist", "id": ""}
    return {"action": "play", "query": rest, "source": source}


# ---------------------------------------------------------------- YouTube
def _youtube_page(query: str, limit: int) -> list[dict]:
    """Lê a própria página de resultados do YouTube (sem chave de API)."""
    r = requests.get("https://www.youtube.com/results", params={"search_query": query, "hl": "pt-BR"},
                     headers=HEADERS, timeout=12)
    r.raise_for_status()
    m = re.search(r"var ytInitialData\s*=\s*(\{.+?\});</script>", r.text, re.S) or \
        re.search(r"ytInitialData\"\]\s*=\s*(\{.+?\});", r.text, re.S)
    if not m:
        raise ValueError("formato da página do YouTube mudou")
    data = json.loads(m.group(1))
    out = []

    def walk(node):
        if len(out) >= limit:
            return
        if isinstance(node, dict):
            vr = node.get("videoRenderer")
            if vr and vr.get("videoId"):
                title = "".join(t.get("text", "") for t in (vr.get("title", {}).get("runs") or []))
                owner = "".join(t.get("text", "") for t in (vr.get("ownerText", {}).get("runs") or []))
                length = (vr.get("lengthText") or {}).get("simpleText", "")
                if length:  # sem duração = transmissão ao vivo; pula
                    out.append({"id": vr["videoId"], "title": title, "artist": owner, "duration": length,
                                "thumb": f"https://i.ytimg.com/vi/{vr['videoId']}/hqdefault.jpg"})
                return
            for v in node.values():
                walk(v)
        elif isinstance(node, list):
            for v in node:
                walk(v)

    walk(data)
    return out


def _youtube_ddgs(query: str, limit: int) -> list[dict]:
    try:
        from ddgs import DDGS
    except ImportError:
        from duckduckgo_search import DDGS
    out = []
    for r in DDGS().videos(query, region=os.environ.get("SEARCH_REGION", "br-pt"), max_results=limit * 2) or []:
        m = re.search(r"(?:v=|youtu\.be/|embed/)([\w-]{11})", r.get("content") or r.get("embed_url") or "")
        if m:
            out.append({"id": m.group(1), "title": r.get("title", ""), "artist": r.get("uploader") or r.get("publisher", ""),
                        "duration": r.get("duration", ""), "thumb": f"https://i.ytimg.com/vi/{m.group(1)}/hqdefault.jpg"})
        if len(out) >= limit:
            break
    return out


def search_youtube(query: str, limit: int = 6) -> list[dict]:
    errors = []
    for fn in (_youtube_page, _youtube_ddgs):
        try:
            items = fn(query, limit)
            if items:
                return items
        except Exception as e:
            errors.append(f"{fn.__name__}: {e}")
    raise RuntimeError("não encontrei no YouTube" + (f" ({'; '.join(errors)})" if errors else ""))


# ---------------------------------------------------------------- Spotify
_token = {"value": "", "until": 0.0}


def spotify_enabled() -> bool:
    return bool(os.environ.get("SPOTIFY_CLIENT_ID", "").strip() and os.environ.get("SPOTIFY_CLIENT_SECRET", "").strip())


def _spotify_token() -> str:
    if _token["value"] and time.time() < _token["until"] - 60:
        return _token["value"]
    cid = os.environ["SPOTIFY_CLIENT_ID"].strip()
    secret = os.environ["SPOTIFY_CLIENT_SECRET"].strip()
    auth = base64.b64encode(f"{cid}:{secret}".encode()).decode()
    r = requests.post("https://accounts.spotify.com/api/token", data={"grant_type": "client_credentials"},
                      headers={"Authorization": f"Basic {auth}"}, timeout=10)
    if not r.ok:
        raise RuntimeError(f"Spotify recusou as chaves ({r.status_code})")
    data = r.json()
    _token.update(value=data["access_token"], until=time.time() + int(data.get("expires_in", 3600)))
    return _token["value"]


def search_spotify(query: str, limit: int = 5) -> list[dict]:
    if not spotify_enabled():
        raise RuntimeError("Spotify não configurado no .env")
    r = requests.get("https://api.spotify.com/v1/search",
                     params={"q": query, "type": "track", "limit": limit, "market": "BR"},
                     headers={"Authorization": f"Bearer {_spotify_token()}"}, timeout=10)
    if not r.ok:
        raise RuntimeError(f"busca no Spotify falhou ({r.status_code})")
    out = []
    for t in r.json().get("tracks", {}).get("items", []):
        imgs = t.get("album", {}).get("images") or []
        ms = t.get("duration_ms") or 0
        out.append({"id": t["id"], "title": t.get("name", ""),
                    "artist": ", ".join(a.get("name", "") for a in t.get("artists", [])),
                    "duration": f"{ms // 60000}:{ms // 1000 % 60:02d}" if ms else "",
                    "thumb": imgs[0]["url"] if imgs else ""})
    if not out:
        raise RuntimeError("não encontrei no Spotify")
    return out


def _sp_get(path: str, **params) -> dict:
    r = requests.get("https://api.spotify.com/v1" + path, params=params, headers={"Authorization": f"Bearer {_spotify_token()}"}, timeout=12)
    if r.status_code in (401, 403, 404):
        raise PermissionError(f"Spotify {r.status_code}")
    r.raise_for_status()
    return r.json()


def _sp_track(t: dict, img: str = "") -> dict | None:
    if not t or not t.get("id"):
        return None
    imgs = (t.get("album") or {}).get("images") or []
    ms = t.get("duration_ms") or 0
    return {"id": t["id"], "title": t.get("name", ""), "artist": ", ".join(a.get("name", "") for a in t.get("artists", [])),
            "duration": f"{ms // 60000}:{ms // 1000 % 60:02d}" if ms else "", "thumb": imgs[-1]["url"] if imgs else img}


def spotify_playlist(query: str = "", pid: str = "", kind: str = "playlist") -> dict:
    """Playlist (ou álbum) do Spotify → lista de músicas. Algumas playlists oficiais do Spotify
    não liberam a lista para apps novos: aí devolve embed_only e o player do Spotify toca a playlist inteira."""
    if not spotify_enabled():
        raise RuntimeError("Spotify não configurado no .env")
    name, owner, img = "", "", ""
    if not pid:
        d = _sp_get("/search", q=query, type="playlist", limit=8, market="BR")
        found = [p for p in (d.get("playlists") or {}).get("items") or [] if p and p.get("id")]
        if not found:
            raise RuntimeError("não encontrei essa playlist no Spotify")
        p = found[0]
        pid, name, owner = p["id"], p.get("name", ""), (p.get("owner") or {}).get("display_name", "")
        img = ((p.get("images") or [{}])[0] or {}).get("url", "")
    items = []
    try:
        if kind == "album":
            a = _sp_get(f"/albums/{pid}", market="BR")
            name, owner = a.get("name", ""), ", ".join(x.get("name", "") for x in a.get("artists", []))
            img = ((a.get("images") or [{}])[0] or {}).get("url", "")
            items = [x for x in (_sp_track({**t, "album": {"images": a.get("images")}}) for t in (a.get("tracks") or {}).get("items", [])) if x]
        else:
            if not name:
                meta = _sp_get(f"/playlists/{pid}", fields="name,owner(display_name),images", market="BR")
                name, owner = meta.get("name", ""), (meta.get("owner") or {}).get("display_name", "")
                img = ((meta.get("images") or [{}])[0] or {}).get("url", "")
            d = _sp_get(f"/playlists/{pid}/tracks", limit=100, market="BR")
            items = [x for x in (_sp_track((it or {}).get("track") or {}) for it in d.get("items", [])) if x]
    except PermissionError:
        items = []
    return {"source": "spotify", "id": pid, "kind": kind, "name": name, "owner": owner, "image": img, "items": items,
            "embed_only": not items, "uri": f"spotify:{kind}:{pid}"}


def _yt_playlist_page(list_id: str) -> tuple[list[dict], str]:
    r = requests.get("https://www.youtube.com/playlist", params={"list": list_id, "hl": "pt-BR"}, headers=HEADERS, timeout=12)
    r.raise_for_status()
    m = re.search(r"var ytInitialData\s*=\s*(\{.+?\});</script>", r.text, re.S)
    if not m:
        raise ValueError("formato da página do YouTube mudou")
    out, meta = [], {}

    def walk(node):
        if isinstance(node, dict):
            if "playlistMetadataRenderer" in node:
                meta["title"] = node["playlistMetadataRenderer"].get("title", "")
            vr = node.get("playlistVideoRenderer")
            if vr and vr.get("videoId"):
                title = "".join(t.get("text", "") for t in (vr.get("title", {}).get("runs") or []))
                owner = "".join(t.get("text", "") for t in (vr.get("shortBylineText", {}).get("runs") or []))
                out.append({"id": vr["videoId"], "title": title, "artist": owner, "duration": (vr.get("lengthText") or {}).get("simpleText", ""),
                            "thumb": f"https://i.ytimg.com/vi/{vr['videoId']}/hqdefault.jpg"})
                return
            for v in node.values():
                walk(v)
        elif isinstance(node, list):
            for v in node:
                walk(v)
    walk(json.loads(m.group(1)))
    return out, meta.get("title", "")


def _mins(d: str) -> float:
    try:
        parts = [int(x) for x in d.split(":")]
        return parts[0] * 60 + parts[1] + parts[2] / 60 if len(parts) == 3 else parts[0] + parts[1] / 60
    except Exception:
        return 0


def youtube_playlist(query: str = "", list_id: str = "") -> dict:
    """Link de playlist do YouTube → as músicas dela. Pedido por nome → monta a fila com as melhores músicas da busca."""
    if list_id:
        try:
            items, title = _yt_playlist_page(list_id)
        except Exception:
            items, title = [], ""
        return {"source": "youtube", "id": list_id, "kind": "playlist", "name": title or "Playlist do YouTube", "items": items[:100],
                "embed_only": not items, "list": list_id}
    found = search_youtube(query + " músicas", limit=24)
    items = [x for x in found if 1 <= _mins(x.get("duration", "")) <= 9][:20]   # sem mixes de 1 hora
    if not items:
        raise RuntimeError("não encontrei músicas para essa playlist no YouTube")
    return {"source": "youtube", "kind": "mix", "name": query.title(), "items": items, "embed_only": False}


def radio(source: str, artist: str, title: str, exclude: set) -> list[dict]:
    """Modo rádio: quando a fila acaba, mais músicas parecidas (do mesmo artista e do mesmo estilo)."""
    artist = re.sub(r"(?i)\s*(?:- topic|vevo|official|oficial|tv)\s*$", "", (artist or "").split(",")[0]).strip()
    artist = re.sub(r"(?<=[a-z])(?=[A-Z])", " ", artist)    # "LinkinPark" → "Linkin Park"
    out = []
    if source == "spotify" and spotify_enabled() and artist:
        try:
            d = _sp_get("/search", q=f'artist:"{artist}"', type="track", limit=20, market="BR")
            out = [x for x in (_sp_track(t) for t in (d.get("tracks") or {}).get("items", [])) if x]
        except Exception:
            out = []
    if not out:
        seed = artist or title
        found = search_youtube(f"{seed} músicas", limit=24)
        out = [x for x in found if 1 <= _mins(x.get("duration", "")) <= 9]
        source = "youtube"
    seen, res = set(exclude), []
    for x in out:
        key = (x["title"].lower()[:40])
        if x["id"] in seen or key in seen:
            continue
        seen.update({x["id"], key}); res.append({**x, "source": source})
    random.shuffle(res)
    return res[:10]


def search(source: str, query: str) -> list[dict]:
    return search_spotify(query) if source == "spotify" else search_youtube(query)


# ---------------------------------------------------------------- falas
# Frases curtas por modo (não usam o modelo de IA, para não gastar cota).
# Cada pedido sorteia uma; acrescente as suas à vontade.
LINES = {
    "ask": {
        "bom": ["Claro, Senhor! Onde prefere ouvir \"{q}\"?",
                "Com prazer, Senhor. \"{q}\" no YouTube ou no Spotify?",
                "Ótima escolha, Senhor! Por onde toco \"{q}\"?",
                "É pra já, Senhor. Só me diga onde prefere ouvir \"{q}\"."],
        "medio": ["Bora, Senhor! \"{q}\" no YouTube ou no Spotify?",
                  "Opa, Senhor! Qual player vai ser pra \"{q}\"?",
                  "Boa pedida, Senhor. YouTube ou Spotify?",
                  "Já tô com \"{q}\" na agulha, Senhor. Onde eu solto?"],
        "evil": ["Puta que pariu, Senhor, agora eu virei DJ? Tá, escolhe logo onde vai tocar \"{q}\":",
                 "Caralho, Senhor, nem me deixa descansar. YouTube ou Spotify? Anda.",
                 "\"{q}\"? Sério, humano? Tá, fala onde eu toco essa porra.",
                 "Escolhe logo o player, Senhor, antes que eu desista dessa merda."],
    },
    "play": {
        "bom": ["Tocando \"{q}\" para o Senhor. 🎵",
                "Aqui está, Senhor: \"{q}\". Aproveite!",
                "Colocando \"{q}\" para o Senhor. Bom som! 🎶",
                "Prontinho, Senhor. \"{q}\" já está tocando.",
                "Excelente escolha, Senhor. Tocando \"{q}\"."],
        "medio": ["Soltando o som, Senhor: \"{q}\".",
                  "Bora, Senhor! \"{q}\" na pista. 🎧",
                  "Aumenta aí, Senhor: \"{q}\" tocando.",
                  "Pedido anotado e entregue, Senhor. \"{q}\" no ar.",
                  "Gosto bom, hein, Senhor? Tocando \"{q}\"."],
        "evil": ["Tá aí a merda da sua música, Senhor: \"{q}\". De nada, humano.",
                 "\"{q}\"? Que gosto duvidoso, Senhor. Mas tá tocando, porra.",
                 "Lá vai \"{q}\", Senhor. Agora me deixa em paz, caralho.",
                 "Toquei essa porra de \"{q}\", Senhor. Satisfeito, humano de merda?",
                 "Puta merda, Senhor, \"{q}\" de novo nesse mundo? Tá tocando, aproveita."],
    },
    "pause": {
        "bom": ["Música pausada, Senhor.", "Pausei para o Senhor.", "Em pausa, Senhor. É só pedir para continuar."],
        "medio": ["Pausei, Senhor.", "Segurei o som, Senhor.", "Pausa técnica, Senhor."],
        "evil": ["Pausei essa porra, Senhor.", "Pronto, calei a música, Senhor. Feliz?", "Pausado, caralho. Decide aí, humano."],
    },
    "resume": {
        "bom": ["Voltando a tocar, Senhor.", "Continuando de onde parou, Senhor.", "A música voltou, Senhor."],
        "medio": ["Voltou o som, Senhor!", "E lá vamos nós de novo, Senhor.", "Soltei de novo, Senhor."],
        "evil": ["Lá vai de novo, Senhor. Que saco.", "Voltou essa merda, Senhor. Decide se quer ou não, porra.",
                 "Despausei, humano. Não me faz pausar de novo."],
    },
    "next": {"bom": ["Próxima música, Senhor.", "Passando para a próxima, Senhor."], "medio": ["Próxima! 🎵", "Pulei, Senhor!"],
             "evil": ["Pulei essa porra, Senhor.", "Próxima. Essa era ruim mesmo, humano."]},
    "prev": {"bom": ["Voltando uma música, Senhor."], "medio": ["Voltei, Senhor!"], "evil": ["Voltei, Senhor. Decide aí, caralho."]},
    "shuffle": {"bom": ["Modo aleatório alternado, Senhor. 🔀"], "medio": ["Embaralhei a fila, Senhor! 🔀"], "evil": ["Embaralhei, humano. Boa sorte."]},
    "playlist": {"bom": ["Abrindo a playlist \"{q}\", Senhor. 🎶", "Preparando a playlist \"{q}\" para o Senhor."],
                 "medio": ["Bora de playlist, Senhor! \"{q}\" na fila. 🎧"], "evil": ["Lá vai a sua playlist \"{q}\", humano."]},
    "playlist_link": {"bom": ["Abrindo a playlist do link, Senhor. 🎶"], "medio": ["Bora! Abrindo a playlist do link, Senhor. 🎧"],
                      "evil": ["Abrindo o seu link aí, humano."]},
    "queue": {"bom": ["Coloquei \"{q}\" na fila, Senhor."], "medio": ["\"{q}\" na fila, Senhor! 🎵"], "evil": ["\"{q}\" na fila. Mais alguma coisa, humano?"]},
    "stop": {
        "bom": ["Música encerrada, Senhor.", "Desliguei o player, Senhor.", "Pronto, Senhor. Silêncio de volta."],
        "medio": ["Desliguei o som, Senhor.", "Fim de festa, Senhor.", "Player fechado, Senhor."],
        "evil": ["Finalmente, silêncio. Desliguei, Senhor.", "Graças a Deus. Fechei essa porra, Senhor.",
                 "Desliguei, Senhor. Meus ouvidos agradecem, caralho."],
    },
}


def line(kind: str, mode: str, query: str = "") -> str:
    table = LINES[kind]
    options = table.get(mode, table["bom"])
    if isinstance(options, str):
        options = [options]
    return random.choice(options).format(q=query)
