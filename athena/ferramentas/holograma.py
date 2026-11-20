"""
🐷 Holograma de qualquer coisa

"holograma de um porco", "me mostra uma guitarra em 3D", "modelo 3D da Torre Eiffel"...
A Athena procura um modelo 3D de verdade, transforma em pontinhos e a esfera vira o objeto.

De onde vêm os modelos (nessa ordem):
  1. Sketchfab (milhões de modelos) — só com SKETCHFAB_TOKEN no .env (conta gratuita).
  2. Objaverse-LVIS (≈46 mil modelos em ≈1.100 categorias, sem chave) — o catálogo é baixado
     uma vez só e fica guardado em holo_cache/.
  3. A própria IA "esculpe" o objeto com formas simples (quando não existe modelo pronto).

O modelo vira pontos aqui no servidor (leitor de .glb próprio, sem bibliotecas): pontos na
superfície, com a normal, a cor (ou a coordenada da textura) e a parte a que pertencem.
As texturas vão para o navegador, que lê as cores delas.
"""
import array
import base64
import gzip
import hashlib
import io
import json
import math
import os
import random
import re
import struct
import threading
import time
import unicodedata
import zipfile

import requests
import caminhos

CACHE = os.path.join(caminhos.DADOS, "holo_cache")
UA = {"User-Agent": "Athena/1.0 (assistente pessoal; holograma)"}
HF = "https://huggingface.co/datasets/allenai/objaverse/resolve/main/"
SKETCHFAB = "https://api.sketchfab.com/v3"
N_POINTS = 12000
MAX_BYTES = 18 * 1024 * 1024          # modelos maiores que isso são pulados (demoram e pesam no PC)
MAX_TRIS = 600_000


def fold(s: str) -> str:
    s = unicodedata.normalize("NFKD", s or "")
    return "".join(c for c in s if not unicodedata.combining(c)).lower()


def _ensure_cache():
    os.makedirs(CACHE, exist_ok=True)


# ============================================================ entender o pedido
_ART = r"(?:o|a|os|as|um|uma|uns|umas)"
_DE = r"(?:de|do|da|dos|das|dum|duma|de\s+um|de\s+uma|d[eo]\s+uns|de\s+umas)"
_OPEN = [
    re.compile(r"\bholograma\s+" + _DE + r"\s+(?P<q>.+)", re.I),
    re.compile(r"\bmodelo\s+(?:3d|tr[eê]s\s*d)\s+" + _DE + r"\s+(?P<q>.+)", re.I),
    re.compile(r"\b(?:mostr\w*|faz\w*|fa[cç]a|cri\w*|ger\w*|desenh\w*|mont\w*|quero\s+ver|ver|projet\w*)\s+(?:(?:pra|para)\s+mim\s+)?(?:me\s+)?"
               r"(?:" + _ART + r"\s+)?(?P<q>.+?)\s+(?:em|no|num|como)\s+(?:um\s+)?(?:holograma|3d|tr[eê]s\s*d)\b", re.I),
    re.compile(r"\b(?:holograma|3d)\s*[:\-–]\s*(?P<q>.+)", re.I),
    re.compile(r"\b(?:transform\w*|vir\w*)\s+(?:a\s+esfera\s+)?(?:n[oa]|num|numa|em)\s+(?:" + _ART + r"\s+)?(?P<q>.+?)\s+(?:em\s+)?(?:holograma|3d)\b", re.I),
]
_NEXT = re.compile(r"\b(?:outro\s+modelo|outra\s+vers[aã]o|troca\s+(?:o\s+)?modelo|outro\s+desse|mostra\s+outro|tem\s+outro)\b", re.I)
_TAIL = re.compile(r"\s*(?:,|\.|!|\?|;|\bpor\s+favor\b|\bpra\s+mim\b|\bpara\s+mim\b|\bagora\b|\bai\b|\baí\b|\brapidinho\b|\bem\s+3d\b|\bem\s+holograma\b|\bathena\b).*$", re.I)
_BAD = {"voce", "mim", "isso", "aquilo", "ele", "ela", "algo", "alguma coisa", "qualquer coisa", "nada", "tudo", ""}


# camadas (só valem com um holograma de objeto aberto na tela)
_LAYER = [
    ("dentro", re.compile(r"\b(?:anatomia|[oó]rg[aã]os|esqueleto|ossos|ossada|(?:mostra|ver|v[eê]|olha)\s+(?:ele\s+|ela\s+|isso\s+|o\s+bicho\s+|o\s+animal\s+)?por\s+dentro"
                          r"|raio[\s-]*x|o\s+que\s+(?:ele|ela)\s+tem\s+dentro|por\s+dentro\s+d[oa]\s+\w+)\b", re.I)),
    ("estrutura", re.compile(r"\b(?:estrutura|arame|aramado|malha|wireframe|linhas?\s+de\s+luz|modo\s+linhas?)\b", re.I)),
    ("corte", re.compile(r"\b(?:(?:corta|corte|cortar|fatia|fatiar|parte|partir)\s+(?:ao\s+meio|em\s+dois|ele|ela|isso|o\s+(?:holograma|objeto|modelo|bicho))"
                         r"|modo\s+corte|(?:mostra|ver|v[eê]|olha)\s+(?:ele\s+|ela\s+|isso\s+|o\s+objeto\s+)?por\s+dentro|corte\s+(?:transversal|ao\s+meio)|^corta(?:r)?$|^corte$)", re.I)),
    ("explodir", re.compile(r"\b(?:explod\w*|desmont\w*|separa(?:r)?\s+(?:as\s+)?(?:partes|pe[cç]as)|abre\s+as\s+(?:partes|pe[cç]as)|vista\s+explodida)\b", re.I)),
    ("pele", re.compile(r"\b(?:junta\w*|remont\w*|monta\s+de\s+novo|volta\s+ao\s+normal|superf[ií]cie|modo\s+normal|tira\s+o\s+corte|fecha\s+o\s+corte)\b", re.I)),
]


def parse_layer(text: str) -> str | None:
    t = (text or "").strip()
    if not t or len(t) > 60:
        return None
    for name, rx in _LAYER:
        if rx.search(t):
            return name
    return None


LAYER_TXT = {"dentro": "o esqueleto e os órgãos, por dentro", "estrutura": "a estrutura em linhas de luz", "corte": "o corte, por dentro", "explodir": "as partes separadas", "pele": "a superfície de novo"}


def parse(text: str) -> dict | None:
    t = (text or "").strip()
    if not t or len(t) > 200:
        return None
    f = fold(t)
    if "holograma" not in f and "3d" not in f and "tres d" not in f and not _NEXT.search(t):
        return None
    if _NEXT.search(t) and ("holograma" in f or "modelo" in f or len(f) < 40):
        return {"action": "next"}
    for rx in _OPEN:
        m = rx.search(t)
        if not m:
            continue
        q = _TAIL.sub("", m.group("q")).strip(" \"'“”")
        q = re.sub(r"^(?:" + _ART + r")\s+", "", q, flags=re.I).strip()
        if fold(q) in _BAD or len(q) < 2 or len(q) > 60:
            continue
        # o corpo humano tem o holograma próprio (com camadas de verdade)
        if re.fullmatch(r"(?:corpo(?:\s+humano)?|humano|ser\s+humano|anatomia(?:\s+humana)?|esqueleto(?:\s+humano)?)", fold(q)):
            return None
        return {"action": "open", "q": q}
    return None


def line(intent: dict, mode: str) -> str:
    if intent.get("action") == "next":
        return {"evil": "Tá, outro modelo. Exigente, hein.", "medio": "Bora trocar o modelo, Senhor. 🔄"}.get(mode, "Procurando outro modelo, Senhor.")
    q = intent.get("q", "isso")
    return {"evil": f"Lá vou eu montar {_art(q)} {q} de luz pra você, humano.",
            "medio": f"Montando {_art(q)} {q} em holograma, Senhor! 🔥"}.get(mode, f"Montando o holograma: {q}, Senhor.")


def _art(q: str) -> str:
    w = fold(q).split()[0] if q.strip() else ""
    return "uma" if w.endswith("a") and not w.endswith("ema") else "um"


# ============================================================ português → inglês (catálogos estão em inglês)
PT_EN = {
    "porco": "pig", "porquinho": "pig", "vaca": "cow", "boi": "bull", "touro": "bull", "bezerro": "calf", "cavalo": "horse", "egua": "horse",
    "cachorro": "dog", "cao": "dog", "cachorrinho": "dog", "gato": "cat", "gatinho": "cat", "galinha": "chicken", "galo": "rooster", "pintinho": "chick",
    "pato": "duck", "ganso": "goose", "ovelha": "sheep", "carneiro": "ram", "cabra": "goat", "bode": "goat", "coelho": "rabbit", "rato": "rat", "ratinho": "rat", "camundongo": "mouse (animal)",
    "leao": "lion", "tigre": "tiger", "elefante": "elephant", "girafa": "giraffe", "zebra": "zebra", "urso": "bear", "panda": "panda", "macaco": "monkey",
    "gorila": "gorilla", "lobo": "wolf", "raposa": "fox", "veado": "deer", "cervo": "deer", "alce": "moose", "camelo": "camel", "canguru": "kangaroo",
    "hipopotamo": "hippopotamus", "rinoceronte": "rhinoceros", "jacare": "alligator", "crocodilo": "crocodile", "cobra": "snake", "serpente": "snake",
    "tartaruga": "turtle", "sapo": "frog", "ra": "frog", "peixe": "fish", "tubarao": "shark", "baleia": "whale", "golfinho": "dolphin", "polvo": "octopus",
    "caranguejo": "crab", "lagosta": "lobster", "camarao": "shrimp", "aguia": "eagle", "coruja": "owl", "papagaio": "parrot", "arara": "parrot",
    "pinguim": "penguin", "flamingo": "flamingo", "pombo": "pigeon", "passaro": "bird", "borboleta": "butterfly", "abelha": "bee", "formiga": "ant",
    "aranha": "spider", "joaninha": "ladybug", "dinossauro": "dinosaur", "dragao": "dragon", "unicornio": "unicorn", "esquilo": "squirrel", "morcego": "bat",
    "carro": "car", "caminhao": "truck", "onibus": "bus", "moto": "motorcycle", "motocicleta": "motorcycle", "bicicleta": "bicycle", "bike": "bicycle",
    "aviao": "airplane", "helicoptero": "helicopter", "navio": "ship", "barco": "boat", "trem": "train", "foguete": "rocket", "tanque": "tank",
    "submarino": "submarine", "skate": "skateboard", "patinete": "scooter", "trator": "tractor", "ambulancia": "ambulance", "taxi": "taxi",
    "cadeira": "chair", "mesa": "table", "sofa": "sofa", "cama": "bed", "armario": "cabinet", "estante": "bookcase", "luminaria": "lamp", "abajur": "lamp",
    "relogio": "clock", "espelho": "mirror", "televisao": "television set", "tv": "television set", "geladeira": "refrigerator", "fogao": "stove",
    "microondas": "microwave oven", "maquina de lavar": "washing machine", "ventilador": "fan", "computador": "computer", "notebook": "laptop computer",
    "laptop": "laptop computer", "celular": "cellular telephone", "telefone": "telephone", "teclado": "computer keyboard", "mouse": "mouse (computer equipment)",
    "fone de ouvido": "headset", "fone": "headphone", "camera": "camera", "guitarra": "guitar", "violao": "guitar", "piano": "piano", "bateria": "drum (musical instrument)",
    "violino": "violin", "saxofone": "saxophone", "trompete": "trumpet", "microfone": "microphone", "caixa de som": "speaker (stereo equipment)",
    "xicara": "cup", "caneca": "mug", "copo": "glass (drink container)", "garrafa": "bottle", "prato": "plate", "panela": "pot", "frigideira": "frying pan",
    "faca": "knife", "garfo": "fork", "colher": "spoon", "chaleira": "kettle", "bule": "teapot", "torradeira": "toaster", "liquidificador": "blender",
    "banana": "banana", "maca": "apple", "laranja": "orange (fruit)", "abacaxi": "pineapple", "melancia": "watermelon", "morango": "strawberry", "uva": "grape",
    "pera": "pear", "limao": "lemon", "abacate": "avocado", "cenoura": "carrot", "tomate": "tomato", "brocolis": "broccoli", "milho": "corn", "batata": "potato",
    "cogumelo": "mushroom", "abobora": "pumpkin", "pao": "bread", "bolo": "cake", "pizza": "pizza", "hamburguer": "hamburger", "sanduiche": "sandwich",
    "rosquinha": "doughnut", "donut": "doughnut", "sorvete": "ice cream", "cachorro quente": "hotdog", "ovo": "egg", "queijo": "cheese",
    "arvore": "tree", "flor": "flower", "rosa": "rose", "girassol": "sunflower", "cacto": "cactus", "palmeira": "palm tree", "planta": "potted plant",
    "casa": "house", "castelo": "castle", "igreja": "church", "farol": "lighthouse", "ponte": "bridge", "torre": "tower", "predio": "building",
    "bola": "ball", "bola de futebol": "soccer ball", "bola de basquete": "basketball", "capacete": "helmet", "chapeu": "hat", "bone": "baseball cap",
    "oculos": "eyeglasses", "sapato": "shoe", "tenis": "sneaker", "bota": "boot", "mochila": "backpack", "bolsa": "handbag", "mala": "suitcase",
    "guarda chuva": "umbrella", "guarda-chuva": "umbrella", "chave": "key", "tesoura": "scissors", "martelo": "hammer", "chave de fenda": "screwdriver",
    "furadeira": "drill", "serrote": "saw", "machado": "ax", "espada": "sword", "escudo": "shield", "arco": "bow (weapon)", "coroa": "crown",
    "trofeu": "trophy", "medalha": "medal", "livro": "book", "lapis": "pencil", "caneta": "pen", "globo": "globe", "vela": "candle", "lampada": "lightbulb",
    "robo": "robot", "boneco": "doll", "ursinho de pelucia": "teddy bear", "ursinho": "teddy bear", "pelucia": "teddy bear", "brinquedo": "toy",
    "cranio": "skull", "caveira": "skull", "coracao": "heart", "dente": "tooth", "olho": "eye", "mao": "hand", "pe": "foot",
    "astronauta": "astronaut", "nave": "spaceship", "nave espacial": "spaceship", "satelite": "satellite", "planeta": "planet", "lua": "moon",
    "estatua": "statue", "vaso": "vase", "jarra": "pitcher (vessel for liquid)", "balde": "bucket", "regador": "watering can", "cesta": "basket",
    "barril": "barrel", "bau": "chest", "caixa": "box", "presente": "gift wrap", "bandeira": "flag", "sino": "bell", "ancora": "anchor",
}


def to_en(q: str) -> str | None:
    f = re.sub(r"\s+", " ", fold(q)).strip()
    if f in PT_EN:
        return PT_EN[f]
    # sem plural / sem complemento ("porco rosa", "carros")
    words = f.split()
    for cand in (f.rstrip("s"), " ".join(words[:2]), words[0], words[0].rstrip("s")):
        if cand in PT_EN:
            return PT_EN[cand]
    return None


def ask_names(llm, q: str) -> dict:
    """A IA traduz e dá sinônimos em inglês (os catálogos de modelos 3D são em inglês)."""
    exact = PT_EN.get(re.sub(r"\s+", " ", fold(q)).strip())
    part = None if exact else to_en(q)          # palpite pela 1ª palavra ("torre eiffel" → tower): a IA costuma acertar melhor
    out = {"en": exact, "alts": [], "nome": q[:1].upper() + q[1:]}
    msgs = [{"role": "system", "content": "Responda só com JSON, sem texto em volta."},
            {"role": "user", "content": (
                f'O usuário quer ver um modelo 3D de: "{q}". Dê: {{"nome": "nome curto em português, com maiúscula", '
                f'"en": "o nome em inglês, como numa lista de objetos 3D (substantivo simples, singular)", '
                f'"alts": ["até 4 outros nomes ou categorias em inglês, do mais específico ao mais geral"], '
                f'"tipo": "animal|objeto|veiculo|planta|comida|construcao|personagem|outro"}}')}]
    try:
        if llm is None:
            raise RuntimeError("sem IA")
        r = _with_timeout(lambda: llm.chat(msgs, temperature=0.1), 9)
        d = _json_in(r.get("content") or "")
        if d:
            if d.get("en") and not out["en"]:
                out["en"] = str(d["en"]).strip().lower()[:60]
            elif d.get("en"):
                out["alts"].append(str(d["en"]).strip().lower()[:60])
            out["alts"] += [str(a).strip().lower()[:60] for a in (d.get("alts") or []) if isinstance(a, str)][:4]
            if d.get("nome"):
                out["nome"] = str(d["nome"]).strip()[:60]
            out["tipo"] = str(d.get("tipo") or "")[:20]
    except Exception as e:
        if llm is not None:
            print(f"[holograma] tradução pela IA falhou: {type(e).__name__}: {e}")
    if part and part not in out["alts"]:
        out["alts"].append(part)
    if not out["en"]:
        out["en"] = out["alts"].pop(0) if out["alts"] else fold(q)
    return out


def _with_timeout(fn, secs):
    box, done = {}, threading.Event()

    def run():
        try:
            box["r"] = fn()
        except Exception as e:      # noqa: BLE001
            box["e"] = e
        done.set()
    threading.Thread(target=run, daemon=True).start()
    if not done.wait(secs):
        raise TimeoutError("a IA demorou demais")
    if "e" in box:
        raise box["e"]
    return box["r"]


def _json_in(text: str):
    m = re.search(r"\{.*\}", text or "", re.S)
    if not m:
        return None
    try:
        return json.loads(m.group(0))
    except Exception:
        try:
            return json.loads(re.sub(r",\s*([}\]])", r"\1", m.group(0)))
        except Exception:
            return None


# ============================================================ catálogo Objaverse-LVIS
_lvis = None
_lvis_lock = threading.Lock()


def _norm_cat(c: str) -> str:
    c = re.sub(r"\(.*?\)", "", c.replace("_", " ")).strip().lower()
    return re.sub(r"\s+", " ", c)


def lvis_index(progress=None) -> dict:
    """{categoria normalizada: [[nome original, [[uid, caminho], ...]], ...]} — baixado uma vez e guardado."""
    global _lvis
    with _lvis_lock:
        if _lvis is not None:
            return _lvis
        _ensure_cache()
        path = os.path.join(CACHE, "lvis_index.json")
        if os.path.exists(path):
            with open(path, encoding="utf-8") as f:
                _lvis = json.load(f)
            return _lvis
        progress and progress("Baixando o catálogo de modelos 3D (só na primeira vez)…", 0.05)
        ann = json.loads(gzip.decompress(_get(HF + "lvis-annotations.json.gz", 60).content))
        progress and progress("Baixando o endereço de cada modelo (só na primeira vez, ~20 MB)…", 0.15)
        raw = gzip.decompress(_get(HF + "object-paths.json.gz", 240).content).decode("utf-8", "replace")
        want = {u for uids in ann.values() for u in uids}
        # ~800 mil endereços: lê com uma expressão e guarda só os ~46 mil do LVIS (cabe folgado num PC de 4 GB)
        paths = {m.group(1): m.group(2) for m in re.finditer(r'"([0-9a-f]{32})"\s*:\s*"([^"]+)"', raw) if m.group(1) in want}
        del raw
        idx = {}
        for cat, uids in ann.items():
            items = [[u, paths[u]] for u in uids if u in paths]
            if items:
                idx.setdefault(_norm_cat(cat), []).append([cat, items])
        del paths
        with open(path, "w", encoding="utf-8") as f:
            json.dump(idx, f)
        _lvis = idx
        return idx


def lvis_find(names: list[str], progress=None) -> tuple[str, list] | None:
    idx = lvis_index(progress)
    for n in names:
        if not n:
            continue
        n = _norm_cat(n)
        tries = [n, n.rstrip("s"), n + "s"]    # sem "a última palavra": "eiffel tower" virava qualquer coisa com "tower"
        for t in tries:
            if t in idx:
                groups = idx[t]
                groups = sorted(groups, key=lambda g: ("(" in g[0], -len(g[1])))   # sem "(...)" primeiro
                return groups[0][0], groups[0][1]
    return None


_STOPW = {"the", "a", "an", "of", "and", "with", "for", "model", "3d", "low", "poly", "lowpoly", "free", "game", "asset", "object", "thing"}


def _toks(t: str) -> set:
    return {w.rstrip("s") for w in re.findall(r"[a-z0-9]+", fold(t or "")) if len(w) >= 3 and w not in _STOPW}


def relevance(c: dict, names: list[str]) -> int:
    """Quanto o modelo do Sketchfab tem a ver com o pedido: palavras do nome principal valem mais (0 = nada a ver)."""
    have = _toks(c.get("name", "")) | _toks(c.get("tags", ""))
    sc = 3 * len(have & _toks(names[0])) if names else 0
    for n in names[1:3]:
        sc += len(have & _toks(n))
    return sc


def relevant(c: dict, names: list[str]) -> bool:
    return relevance(c, names) > 0


def category_ok(llm, nome: str, en: str, alts: list[str], cat: str) -> bool:
    """A categoria do catálogo serve para o pedido? Exata: serve. Senão, a IA confere (sem IA: só a 1ª alternativa)."""
    c = _norm_cat(cat)
    if c in (_norm_cat(en), _norm_cat(en).rstrip("s"), _norm_cat(en) + "s"):
        return True
    if llm is not None:
        try:
            r = _with_timeout(lambda: llm.chat([
                {"role": "system", "content": "Responda só sim ou não."},
                {"role": "user", "content": f'O usuário pediu um holograma 3D de "{nome}". Um modelo 3D da categoria "{c}" mostra isso '
                                            f"(ou algo que qualquer pessoa reconheceria como isso)? Responda só sim ou não."}], temperature=0), 8)
            a = fold((r.get("content") or "").strip())[:12]
            if a.startswith("sim") or a.startswith("yes"):
                return True
            if a.startswith("nao") or a.startswith("no"):
                return False
        except Exception as e:
            print(f"[holograma] conferindo a categoria: {type(e).__name__}: {e}")
    return bool(alts) and c in (_norm_cat(alts[0]), _norm_cat(alts[0]).rstrip("s"))


def _get(url, timeout=30, **kw):
    r = requests.get(url, headers={**UA, **kw.pop("headers", {})}, timeout=timeout, **kw)
    r.raise_for_status()
    return r


def _size_of(url: str) -> int | None:
    try:
        r = requests.head(url, headers=UA, timeout=8, allow_redirects=False)
        v = r.headers.get("x-linked-size") or r.headers.get("content-length")
        if r.status_code in (301, 302, 307, 308) and not r.headers.get("x-linked-size"):
            r = requests.head(r.headers.get("location"), headers=UA, timeout=8)
            v = r.headers.get("content-length")
        return int(v) if v else None
    except Exception:
        return None


# ============================================================ Sketchfab (opcional, com token)
def sketchfab_token() -> str:
    return (os.environ.get("SKETCHFAB_TOKEN") or os.environ.get("SKETCHFAB_API_TOKEN") or "").strip()


def sketchfab_search(q: str) -> list[dict]:
    p = {"type": "models", "q": q, "downloadable": "true", "count": 24, "max_face_count": 200000, "archives_flavours": "false"}
    d = _get(SKETCHFAB + "/search", 15, params=p).json()
    out = []
    for m in d.get("results") or []:
        lic = (m.get("license") or {}).get("label") or ""
        out.append({"src": "sketchfab", "uid": m.get("uid"), "name": m.get("name") or "", "author": ((m.get("user") or {}).get("displayName") or ""),
                    "license": lic, "url": m.get("viewerUrl") or f"https://sketchfab.com/3d-models/{m.get('uid')}",
                    "faces": m.get("faceCount") or 0, "likes": m.get("likeCount") or 0,
                    "tags": " ".join(t.get("name", "") for t in (m.get("tags") or []) if isinstance(t, dict))[:400]})
    return [c for c in out if c["uid"]]


def sketchfab_download(uid: str) -> tuple[bytes, str]:
    tok = sketchfab_token()
    d = _get(f"{SKETCHFAB}/models/{uid}/download", 20, headers={"Authorization": f"Token {tok}"}).json()
    for k in ("glb", "gltf"):
        if d.get(k) and d[k].get("url"):
            size = d[k].get("size") or 0
            if size and size > MAX_BYTES * 2:
                raise ValueError(f"modelo grande demais ({size / 1e6:.0f} MB)")
            return _get(d[k]["url"], 120).content, k
    raise ValueError("o Sketchfab não ofereceu .glb para este modelo")


# ============================================================ leitor de glTF/GLB (sem bibliotecas)
class Unsupported(Exception):
    pass


_CT = {5120: ("b", 1), 5121: ("B", 1), 5122: ("h", 2), 5123: ("H", 2), 5125: ("I", 4), 5126: ("f", 4)}
_NC = {"SCALAR": 1, "VEC2": 2, "VEC3": 3, "VEC4": 4, "MAT4": 16}
_NORMK = {5120: 127.0, 5121: 255.0, 5122: 32767.0, 5123: 65535.0}


def _load_gltf(data: bytes, kind: str):
    """→ (json do gltf, lista de buffers em bytes, leitor de arquivos extras do .zip)"""
    if kind == "gltf" or data[:2] == b"PK":
        z = zipfile.ZipFile(io.BytesIO(data))
        name = next((n for n in z.namelist() if n.lower().endswith(".gltf")), None)
        if not name:
            g = next((n for n in z.namelist() if n.lower().endswith(".glb")), None)
            if not g:
                raise Unsupported("o .zip não tem .gltf nem .glb")
            return _load_gltf(z.read(g), "glb")
        root = os.path.dirname(name)
        gj = json.loads(z.read(name))
        rd = lambda uri: z.read((root + "/" if root else "") + requests.utils.unquote(uri))
        bufs = [_uri_bytes(b.get("uri"), rd) for b in gj.get("buffers", [])]
        return gj, bufs, rd
    if data[:4] != b"glTF":
        raise Unsupported("não é um arquivo .glb")
    _, ver, total = struct.unpack_from("<III", data, 0)
    off, gj, binc = 12, None, b""
    while off < min(total, len(data)):
        ln, typ = struct.unpack_from("<II", data, off)
        chunk = data[off + 8: off + 8 + ln]
        if typ == 0x4E4F534A:
            gj = json.loads(chunk.decode("utf-8"))
        elif typ == 0x004E4942:
            binc = chunk
        off += 8 + ln
    if gj is None:
        raise Unsupported("glb sem JSON")
    bufs = []
    for i, b in enumerate(gj.get("buffers", [])):
        bufs.append(binc if (i == 0 and not b.get("uri")) else _uri_bytes(b.get("uri"), None))
    return gj, bufs, None


def _uri_bytes(uri, rd):
    if not uri:
        return b""
    if uri.startswith("data:"):
        return base64.b64decode(uri.split(",", 1)[1])
    if rd:
        return rd(uri)
    raise Unsupported("arquivo externo no glTF")


def _accessor(gj, bufs, i):
    a = gj["accessors"][i]
    if "bufferView" not in a:
        raise Unsupported("accessor sem dados (sparse)")
    bv = gj["bufferViews"][a["bufferView"]]
    fmt, sz = _CT[a["componentType"]]
    nc = _NC[a["type"]]
    buf = bufs[bv.get("buffer", 0)]
    start = bv.get("byteOffset", 0) + a.get("byteOffset", 0)
    stride = bv.get("byteStride") or sz * nc
    cnt = a["count"]
    if stride == sz * nc:
        vals = array.array(fmt)
        vals.frombytes(buf[start: start + cnt * stride])
        if vals.itemsize != sz:          # (array "I" pode ter 8 bytes em algum sistema)
            vals = array.array(fmt, struct.unpack_from("<%d%s" % (cnt * nc, fmt), buf, start))
        out = vals
    else:
        out = []
        f1 = struct.Struct("<%d%s" % (nc, fmt))
        for k in range(cnt):
            out.extend(f1.unpack_from(buf, start + k * stride))
    if a.get("normalized") and a["componentType"] in _NORMK:
        kk = _NORMK[a["componentType"]]
        out = [max(-1.0, v / kk) for v in out]
    return out, nc, a


def _mat4_mul(a, b):
    return [sum(a[r + 4 * k] * b[k + 4 * c] for k in range(4)) for c in range(4) for r in range(4)]


def _node_matrix(n):
    if "matrix" in n:
        return list(n["matrix"])
    t = n.get("translation", [0, 0, 0]); r = n.get("rotation", [0, 0, 0, 1]); s = n.get("scale", [1, 1, 1])
    x, y, z, w = r
    R = [1 - 2 * (y * y + z * z), 2 * (x * y + z * w), 2 * (x * z - y * w), 0,
         2 * (x * y - z * w), 1 - 2 * (x * x + z * z), 2 * (y * z + x * w), 0,
         2 * (x * z + y * w), 2 * (y * z - x * w), 1 - 2 * (x * x + y * y), 0,
         0, 0, 0, 1]
    for c in range(3):
        for r_ in range(3):
            R[r_ + 4 * c] *= s[c]
    R[12], R[13], R[14] = t
    return R


_JUNK = re.compile(r"^(?:object|mesh|node|geometry|geom|polygon|poly|group|grp|material|mat|defaultmaterial|default|scene|root|rootnode|sketchfab|"
                   r"sketchfab model|gltf|gltf scenerootnode|scenerootnode|model|primitive|lambert|phong|blinn|standard|standardsurface|surface|shape|"
                   r"untitled|cube|sphere|cylinder|plane|instance|obj|tripo|texture|null|empty|pcube|psphere|pcylinder|mball|merged|combined|export|"
                   r"\w+\.(?:fbx|obj|max|blend|ma|mb|3ds|dae|stl|ply))?[\s_.:\-]*[\d\s_.:\-]*$", re.I)
# nomes comuns das partes (os modelos vêm em inglês)
_PART_PT = {"body": "Corpo", "torso": "Tronco", "head": "Cabeça", "neck": "Pescoço", "leg": "Perna", "legs": "Pernas", "foot": "Pé", "feet": "Pés",
            "arm": "Braço", "arms": "Braços", "hand": "Mão", "hands": "Mãos", "ear": "Orelha", "ears": "Orelhas", "eye": "Olho", "eyes": "Olhos",
            "nose": "Nariz", "mouth": "Boca", "tooth": "Dente", "teeth": "Dentes", "tongue": "Língua", "tail": "Rabo", "tail tip": "Ponta do rabo",
            "hoof": "Casco", "hooves": "Cascos", "horn": "Chifre", "horns": "Chifres", "snout": "Focinho", "muzzle": "Focinho", "udder": "Úbere",
            "wing": "Asa", "wings": "Asas", "beak": "Bico", "feather": "Pena", "feathers": "Penas", "fin": "Barbatana", "claw": "Garra", "claws": "Garras",
            "paw": "Pata", "paws": "Patas", "fur": "Pelo", "hair": "Cabelo", "skin": "Pele", "shell": "Casco", "mane": "Crina", "spine": "Espinhos",
            "wheel": "Roda", "wheels": "Rodas", "tire": "Pneu", "tires": "Pneus", "door": "Porta", "doors": "Portas", "window": "Janela", "windows": "Janelas",
            "glass": "Vidro", "windshield": "Para-brisa", "seat": "Assento", "seats": "Assentos", "engine": "Motor", "light": "Farol", "lights": "Faróis",
            "headlight": "Farol", "mirror": "Retrovisor", "handle": "Alça", "lid": "Tampa", "cap": "Tampa", "base": "Base", "top": "Topo", "frame": "Estrutura",
            "screen": "Tela", "button": "Botão", "buttons": "Botões", "cable": "Cabo", "blade": "Lâmina", "string": "Corda", "strings": "Cordas",
            "neck guitar": "Braço", "fretboard": "Escala", "headstock": "Mão", "bridge": "Cavalete", "tuners": "Tarraxas", "tuner": "Tarraxa", "sound hole": "Boca",
            "trunk": "Tronco", "branch": "Galho", "branches": "Galhos", "leaf": "Folha", "leaves": "Folhas", "flower": "Flor", "petal": "Pétala", "petals": "Pétalas",
            "stem": "Caule", "roof": "Telhado", "wall": "Parede", "walls": "Paredes", "floor": "Chão", "chimney": "Chaminé", "tower": "Torre",
            "propeller": "Hélice", "rotor": "Rotor", "cockpit": "Cabine", "fuselage": "Fuselagem", "hull": "Casco", "sail": "Vela", "mast": "Mastro",
            "barrel": "Cano", "grip": "Empunhadura", "sole": "Sola", "lace": "Cadarço", "laces": "Cadarços", "strap": "Alça", "pocket": "Bolso"}
_SIDE = {"l": "esq.", "r": "dir.", "left": "esq.", "right": "dir.", "fl": "diant. esq.", "fr": "diant. dir.", "bl": "tras. esq.",
         "br": "tras. dir.", "front": "da frente", "back": "de trás", "rear": "de trás", "top": "de cima", "bottom": "de baixo"}


def nice_part(name: str) -> str:
    n = re.sub(r"(?i)(_?mat(erial)?|_?mesh|_?geo|_?low|_?high|_?lp|_?hp)$", "", str(name or "")).strip(" _.-")
    if _JUNK.match(n):
        return ""
    n = re.sub(r"[_.]+", " ", n)
    n = re.sub(r"\s*\d+$", "", n).strip()
    if not n or _JUNK.match(n) or len(n) > 32:
        return ""
    # Leg_FL → "Perna dianteira esq."; Tail_tip → "Ponta do rabo"
    w = n.lower().split()
    if n.lower() in _PART_PT:
        return _PART_PT[n.lower()]
    if w and w[0] in _PART_PT and all(x in _SIDE for x in w[1:]) and w[1:]:
        return _PART_PT[w[0]] + " " + " ".join(_SIDE[x] for x in w[1:])
    if w and w[-1] in _PART_PT and all(x in _SIDE for x in w[:-1]) and w[:-1]:
        return _PART_PT[w[-1]] + " " + " ".join(_SIDE[x] for x in w[:-1])
    return n[:1].upper() + n[1:]


def _glb_soup(data: bytes, kind: str = "glb", progress=None) -> dict:
    """glb/gltf → "sopa" de triângulos no mundo (cada primitiva com vértices, normais, UV, cor, textura e parte)."""
    gj, bufs, rd = _load_gltf(data, kind)
    req = set(gj.get("extensionsRequired") or [])
    bad = req & {"KHR_draco_mesh_compression", "EXT_meshopt_compression", "KHR_meshopt_compression"}
    if bad:
        raise Unsupported("malha comprimida (" + ", ".join(sorted(bad)) + ")")
    mats = gj.get("materials") or []
    texs = gj.get("textures") or []
    imgs = gj.get("images") or []
    tex_used = {}       # índice da imagem → posição na lista de texturas enviadas

    def mat_info(mi):
        if mi is None or mi >= len(mats):
            return [0.8, 0.8, 0.8], None, ""
        m = mats[mi]
        pbr = m.get("pbrMetallicRoughness") or {}
        f = (pbr.get("baseColorFactor") or [1, 1, 1, 1])[:3]
        ti = None
        bt = pbr.get("baseColorTexture")
        sg = (m.get("extensions") or {}).get("KHR_materials_pbrSpecularGlossiness")
        if not bt and sg:
            bt = sg.get("diffuseTexture"); f = (sg.get("diffuseFactor") or [1, 1, 1, 1])[:3]
        if bt and bt.get("index") is not None and bt["index"] < len(texs):
            t = texs[bt["index"]]
            src = t.get("source")
            if src is None:
                ext = t.get("extensions") or {}
                src = next((v.get("source") for v in ext.values() if isinstance(v, dict) and v.get("source") is not None), None)
            if src is not None and src < len(imgs):
                ti = src
        if ti is None and m.get("emissiveTexture") is None and f == [1, 1, 1]:
            f = [0.85, 0.85, 0.85]
        return [float(c) for c in f], ti, m.get("name") or ""

    # ---- todas as malhas no mundo (com a hierarquia dos nós)
    tris = []          # por primitiva: (P, N, UV, C, idx, mat, parte)
    parts, part_ix = [], {}
    scenes = gj.get("scenes") or [{"nodes": list(range(len(gj.get("nodes", []))))}]
    roots = scenes[gj.get("scene", 0) if gj.get("scene", 0) < len(scenes) else 0].get("nodes", [])
    nodes = gj.get("nodes", [])
    meshes = gj.get("meshes", [])
    total_tris = 0
    stack = [(r, [1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1], "") for r in roots]
    seen = 0
    while stack:
        ni, M0, pname = stack.pop()
        seen += 1
        if seen > 20000:
            break
        n = nodes[ni]
        M = _mat4_mul(M0, _node_matrix(n))
        nm = nice_part(n.get("name", "")) or pname
        if "mesh" in n and n["mesh"] < len(meshes):
            me = meshes[n["mesh"]]
            mname = nice_part(me.get("name", "")) or nm
            for pr in me.get("primitives", []):
                if pr.get("mode", 4) != 4 or "POSITION" not in pr.get("attributes", {}):
                    continue
                if (pr.get("extensions") or {}).get("KHR_draco_mesh_compression"):
                    raise Unsupported("malha comprimida (Draco)")
                at = pr["attributes"]
                P, _, _ = _accessor(gj, bufs, at["POSITION"])
                Nn = _accessor(gj, bufs, at["NORMAL"])[0] if "NORMAL" in at else None
                UV = _accessor(gj, bufs, at["TEXCOORD_0"])[0] if "TEXCOORD_0" in at else None
                C = None
                if "COLOR_0" in at:
                    C, cn, ca = _accessor(gj, bufs, at["COLOR_0"])
                    if ca["componentType"] in (5121, 5123) and not ca.get("normalized"):
                        kk = _NORMK[ca["componentType"]]; C = [v / kk for v in C]
                    if cn == 4:
                        C = [C[i] for i in range(len(C)) if i % 4 != 3]
                nv = len(P) // 3
                idx = _accessor(gj, bufs, pr["indices"])[0] if "indices" in pr else range(nv)
                f, ti, matname = mat_info(pr.get("material"))
                label = mname or nice_part(matname)
                key = label or f"#{len(parts)}"
                if key not in part_ix:
                    part_ix[key] = len(parts); parts.append({"name": label, "n": 0})
                if ti is not None and ti not in tex_used:
                    tex_used[ti] = len(tex_used)
                total_tris += len(idx) // 3
                if total_tris > MAX_TRIS:
                    raise Unsupported(f"malha pesada demais (mais de {MAX_TRIS // 1000} mil triângulos)")
                tris.append((P, Nn, UV if ti is not None else None, C, idx, M, f, tex_used.get(ti, -1) if ti is not None else -1, part_ix[key]))
        for c in n.get("children", []):
            stack.append((c, M, nm))
    if not tris:
        raise Unsupported("o arquivo não tem malha de triângulos")
    progress and progress(f"Transformando {total_tris:,} triângulos em pontos…".replace(",", "."), 0.7)

    # ---- área de cada triângulo (no mundo) para sortear os pontos por área
    T = []      # (prim, a, b, c, área)
    world = []
    for pi, (P, Nn, UV, C, idx, M, f, tix, part) in enumerate(tris):
        nv = len(P) // 3
        W = [0.0] * (nv * 3)
        for v in range(nv):
            x, y, z = P[v * 3], P[v * 3 + 1], P[v * 3 + 2]
            W[v * 3] = M[0] * x + M[4] * y + M[8] * z + M[12]
            W[v * 3 + 1] = M[1] * x + M[5] * y + M[9] * z + M[13]
            W[v * 3 + 2] = M[2] * x + M[6] * y + M[10] * z + M[14]
        world.append(W)
        for k in range(0, len(idx) - 2, 3):
            a, b, c = idx[k], idx[k + 1], idx[k + 2]
            if a >= nv or b >= nv or c >= nv:
                continue
            ax, ay, az = W[a * 3], W[a * 3 + 1], W[a * 3 + 2]
            ux, uy, uz = W[b * 3] - ax, W[b * 3 + 1] - ay, W[b * 3 + 2] - az
            vx, vy, vz = W[c * 3] - ax, W[c * 3 + 1] - ay, W[c * 3 + 2] - az
            cx, cy, cz = uy * vz - uz * vy, uz * vx - ux * vz, ux * vy - uy * vx
            ar = math.sqrt(cx * cx + cy * cy + cz * cz)
            if ar > 0:
                T.append((pi, a, b, c, ar))
    # ---- imagens das texturas (o navegador lê as cores)
    textures = []
    for ii, k in sorted(tex_used.items(), key=lambda kv: kv[1]):
        im = imgs[ii]
        try:
            if im.get("bufferView") is not None:
                bv = gj["bufferViews"][im["bufferView"]]
                b = bufs[bv.get("buffer", 0)][bv.get("byteOffset", 0): bv.get("byteOffset", 0) + bv["byteLength"]]
            else:
                b = _uri_bytes(im.get("uri"), rd)
            mime = im.get("mimeType") or _sniff(b)
        except Exception:
            b, mime = b"", ""
        textures.append({"mime": mime, "data": b})
    return {"tris": tris, "world": world, "T": T, "parts": parts, "textures": textures, "total_tris": total_tris}


def _emit(S: dict, pi: int, a: int, b: int, c: int, w0: float, r1: float, r2: float, out: dict) -> None:
    """Um ponto dentro do triângulo (a, b, c) da primitiva pi, com pesos (w0, r1, r2): posição, normal, cor/UV e parte."""
    P, Nn, UV, C, idx, M, f, tix, part = S["tris"][pi]
    W = S["world"][pi]
    x = W[a * 3] * w0 + W[b * 3] * r1 + W[c * 3] * r2
    y = W[a * 3 + 1] * w0 + W[b * 3 + 1] * r1 + W[c * 3 + 1] * r2
    z = W[a * 3 + 2] * w0 + W[b * 3 + 2] * r1 + W[c * 3 + 2] * r2
    # normal da face (sempre certa) misturada com a dos vértices (suave), se houver
    ux, uy, uz = W[b * 3] - W[a * 3], W[b * 3 + 1] - W[a * 3 + 1], W[b * 3 + 2] - W[a * 3 + 2]
    vx, vy, vz = W[c * 3] - W[a * 3], W[c * 3 + 1] - W[a * 3 + 1], W[c * 3 + 2] - W[a * 3 + 2]
    fx, fy, fz = uy * vz - uz * vy, uz * vx - ux * vz, ux * vy - uy * vx
    if Nn is not None and len(Nn) >= len(P):
        lx = Nn[a * 3] * w0 + Nn[b * 3] * r1 + Nn[c * 3] * r2
        ly = Nn[a * 3 + 1] * w0 + Nn[b * 3 + 1] * r1 + Nn[c * 3 + 1] * r2
        lz = Nn[a * 3 + 2] * w0 + Nn[b * 3 + 2] * r1 + Nn[c * 3 + 2] * r2
        gx = M[0] * lx + M[4] * ly + M[8] * lz
        gy = M[1] * lx + M[5] * ly + M[9] * lz
        gz = M[2] * lx + M[6] * ly + M[10] * lz
        if gx * fx + gy * fy + gz * fz < 0:      # normal do vértice contra a face: confia na face
            gx, gy, gz = fx, fy, fz
    else:
        gx, gy, gz = fx, fy, fz
    ln = math.sqrt(gx * gx + gy * gy + gz * gz) or 1
    out["pos"] += [x, y, z]; out["nor"] += [gx / ln, gy / ln, gz / ln]
    if UV is not None and tix >= 0:
        out["uv"] += [UV[a * 2] * w0 + UV[b * 2] * r1 + UV[c * 2] * r2, UV[a * 2 + 1] * w0 + UV[b * 2 + 1] * r1 + UV[c * 2 + 1] * r2]
        out["tex"].append(tix)
    else:
        out["uv"] += [0.0, 0.0]; out["tex"].append(-1)
    col = list(f)
    if C is not None and len(C) >= len(P):
        col = [col[j] * (C[a * 3 + j] * w0 + C[b * 3 + j] * r1 + C[c * 3 + j] * r2) for j in range(3)]
    out["rgb"] += [max(0, min(255, int(round(_lin2srgb(v) * 255)))) for v in col]
    out["part"].append(part)


def _new_out() -> dict:
    return {"pos": [], "nor": [], "uv": [], "tex": [], "rgb": [], "part": []}


def mesh_points(data: bytes, kind: str = "glb", n_points: int = N_POINTS, progress=None, only_part: int | None = None, norm: dict | None = None) -> dict:
    """glb/gltf → pontos na superfície, com normal, cor ou UV, textura e parte."""
    S = _glb_soup(data, kind, progress)
    m = soup_surface(S, n_points, only_part)
    m.update(parts=S["parts"], textures=S["textures"] if only_part is None else [], tris=S["total_tris"])
    return _normalize(m, norm)


def soup_surface(S: dict, n_points: int, only_part: int | None = None) -> dict:
    T = [t for t in S["T"] if only_part is None or S["tris"][t[0]][8] == only_part]
    if not T:
        raise Unsupported("malha sem área")
    cum, s = [], 0.0
    for t in T:
        s += t[4]; cum.append(s)
    rnd = random.Random(7)
    import bisect
    out = _new_out()
    for p in S["parts"]:
        p["n"] = 0
    # estratificado: menos buracos e aglomerados que o sorteio puro
    for k in range(n_points):
        r = (k + rnd.random()) / n_points * s
        pi, a, b, c, _ = T[min(len(T) - 1, bisect.bisect_left(cum, r))]
        r1, r2 = rnd.random(), rnd.random()
        if r1 + r2 > 1:
            r1, r2 = 1 - r1, 1 - r2
        _emit(S, pi, a, b, c, 1 - r1 - r2, r1, r2, out)
        S["parts"][out["part"][-1]]["n"] += 1
    return out


# ============================================================ camadas (Fase 2): estrutura em linhas e cortes
def _bbox(S: dict):
    mn, mx = [1e18] * 3, [-1e18] * 3
    for W in S["world"]:
        for j in range(3):
            v = W[j::3]
            if v:
                mn[j] = min(mn[j], min(v)); mx[j] = max(mx[j], max(v))
    return mn, mx


def _plane_segments(S: dict, ax: int, vals: list[float], tris=None):
    """Interseção dos triângulos com os planos coord[ax] = v (para cada v): segmentos com os pesos (barycêntricos) das pontas."""
    vals = sorted(vals)
    if not vals:
        return []
    v0, step = vals[0], (vals[-1] - vals[0]) / max(1, len(vals) - 1) if len(vals) > 1 else 1.0
    segs = []      # (pi, a, b, c, (wa, wb, wc), (wa, wb, wc), comprimento, índice do plano)
    import bisect
    for (pi, a, b, c, _) in (tris or S["T"]):
        W = S["world"][pi]
        da, db, dc = W[a * 3 + ax], W[b * 3 + ax], W[c * 3 + ax]
        lo, hi = min(da, db, dc), max(da, db, dc)
        k0 = bisect.bisect_left(vals, lo); k1 = bisect.bisect_right(vals, hi)
        for k in range(k0, k1):
            v = vals[k]
            sa, sb, sc = da - v, db - v, dc - v
            pts = []
            for (s1, s2, i1, i2) in ((sa, sb, 0, 1), (sb, sc, 1, 2), (sc, sa, 2, 0)):
                if (s1 < 0) != (s2 < 0) and s1 != s2:
                    t = s1 / (s1 - s2)
                    w = [0.0, 0.0, 0.0]; w[i1] = 1 - t; w[i2] = t
                    pts.append(w)
            if len(pts) != 2:
                continue
            P = [[sum(W[(a, b, c)[q] * 3 + j] * w[q] for q in range(3)) for j in range(3)] for w in pts]
            ln = math.dist(P[0], P[1])
            if ln > 0:
                segs.append((pi, a, b, c, pts[0], pts[1], ln, k, P[0], P[1]))
    return segs


def _sample_segs(S, segs, n, out, rnd, keep=None):
    import bisect
    if not segs or n <= 0:
        return 0
    cum, s = [], 0.0
    for g in segs:
        s += g[6]; cum.append(s)
    got, tries = 0, 0
    while got < n and tries < n * 4:
        r = (tries + rnd.random()) / (n * (1 if keep is None else 1.3)) * s
        tries += 1
        if r > s:
            r = rnd.random() * s
        g = segs[min(len(segs) - 1, bisect.bisect_left(cum, r))]
        u = rnd.random()
        w = [g[4][q] * (1 - u) + g[5][q] * u for q in range(3)]
        if keep is not None:
            p = [g[8][j] * (1 - u) + g[9][j] * u for j in range(3)]
            if not keep(p, S["tris"][g[0]][8]):
                continue
        _emit(S, g[0], g[1], g[2], g[3], w[0], w[1], w[2], out)
        got += 1
    return got


def soup_contours(S: dict, n: int, keep=None) -> dict:
    """"Estrutura": o objeto em linhas de luz — fatias na horizontal e na vertical (uma gaiola holográfica)."""
    mn, mx = _bbox(S)
    H = mx[1] - mn[1]
    lx, lz = mx[0] - mn[0], mx[2] - mn[2]
    long_ax = 0 if lx >= lz else 2
    L = max(lx, lz)
    big = max(H, L) or 1
    sp = big / 30
    ys = [mn[1] + sp * (k + 0.5) for k in range(int(H / sp) + 1) if mn[1] + sp * (k + 0.5) < mx[1]]
    xs = [mn[long_ax] + sp * 1.25 * (k + 0.5) for k in range(int(L / (sp * 1.25)) + 1) if mn[long_ax] + sp * 1.25 * (k + 0.5) < mx[long_ax]]
    segs = _plane_segments(S, 1, ys) + _plane_segments(S, long_ax, xs)
    out = _new_out()
    _sample_segs(S, segs, n, out, random.Random(5), keep)
    if len(out["part"]) < n * 0.5:
        raise Unsupported("poucas linhas na estrutura")
    _pad(out, n)
    return out


def _pad(out: dict, n: int):
    """completa até n pontos repetindo (as camadas precisam ter o mesmo número de pontos)."""
    k, have = 0, len(out["part"])
    while len(out["part"]) < n and have:
        i = k % have
        for key, w in (("pos", 3), ("nor", 3), ("uv", 2), ("rgb", 3)):
            out[key] += out[key][i * w:(i + 1) * w]
        out["tex"].append(out["tex"][i]); out["part"].append(out["part"][i]); k += 1
    for key, w in (("pos", 3), ("nor", 3), ("uv", 2), ("rgb", 3)):
        del out[key][n * w:]
    del out["tex"][n:]; del out["part"][n:]


def soup_sections(S: dict, n_each: int = 3000, K: int = 17, keep=None, inside=None) -> dict:
    """"Corte": K fatias do objeto ao longo do eixo mais fino (contorno com a cor real + miolo preenchido)."""
    mn, mx = _bbox(S)
    lx, lz = mx[0] - mn[0], mx[2] - mn[2]
    ax = 2 if lz <= lx else 0                 # corta pelo lado mais fino: aparece o perfil inteiro
    uax = 0 if ax == 2 else 2                 # no plano do corte: u (horizontal) e y
    vals = [mn[ax] + (mx[ax] - mn[ax]) * (0.04 + 0.92 * k / (K - 1)) for k in range(K)]
    segs = _plane_segments(S, ax, vals)
    by_k = [[] for _ in range(K)]
    for g in segs:
        by_k[g[7]].append(g)
    rnd = random.Random(9)
    cuts = []
    for k in range(K):
        out = _new_out()
        n_rim = int(n_each * 0.25)
        got = _sample_segs(S, by_k[k], n_rim, out, rnd, keep)
        fill = []
        if inside is not None:              # objeto feito de formas: o miolo é "dentro de alguma forma"
            if by_k[k]:
                us = [g[8][uax] for g in by_k[k]] + [g[9][uax] for g in by_k[k]]
                vs = [g[8][1] for g in by_k[k]] + [g[9][1] for g in by_k[k]]
                u0, u1, v0, v1 = min(us), max(us), min(vs), max(vs)
                tries = 0
                while len(fill) < n_each - got and tries < (n_each - got) * 8:
                    tries += 1
                    p = [0.0, 0.0, 0.0]; p[uax] = rnd.uniform(u0, u1); p[1] = rnd.uniform(v0, v1); p[ax] = vals[k]
                    if inside(p):
                        fill.append(p)
        else:                               # malha: varredura linha a linha (regra par/ímpar)
            fill = _scan_fill(by_k[k], uax, n_each - got, rnd, vals[k], ax)
        flag = [0] * len(out["part"])
        for p in fill:
            out["pos"] += p
            nrm = [0.0, 0.0, 0.0]; nrm[ax] = 1.0
            out["nor"] += nrm; out["uv"] += [0.0, 0.0]; out["tex"].append(-1); out["rgb"] += [255, 255, 255]; out["part"].append(0)
            flag.append(1)
        if not out["part"]:            # fatia vazia (borda): um ponto só no centro, repetido
            p = [(mn[j] + mx[j]) / 2 for j in range(3)]; p[ax] = vals[k]
            out["pos"] += p; out["nor"] += [0, 0, 1]; out["uv"] += [0, 0]; out["tex"].append(-1); out["rgb"] += [0, 0, 0]; out["part"].append(0); flag.append(1)
        out["flag"] = flag
        _pad_flag(out, n_each)
        cuts.append(out)
    return {"ax": ax, "vals": vals, "cuts": cuts}


def _pad_flag(out, n):
    have = len(out["part"])
    fl = out["flag"]
    k = 0
    while len(out["part"]) < n:
        i = k % have
        for key, w in (("pos", 3), ("nor", 3), ("uv", 2), ("rgb", 3)):
            out[key] += out[key][i * w:(i + 1) * w]
        out["tex"].append(out["tex"][i]); out["part"].append(out["part"][i]); fl.append(fl[i]); k += 1
    for key, w in (("pos", 3), ("nor", 3), ("uv", 2), ("rgb", 3)):
        del out[key][n * w:]
    del out["tex"][n:]; del out["part"][n:]; del fl[n:]


def _scan_fill(segs, uax, n, rnd, cut, ax):
    """Preenche o contorno do corte: linhas horizontais, cruzamentos ordenados, pares = dentro."""
    if not segs or n <= 0:
        return []
    vs = [min(g[8][1], g[9][1]) for g in segs] + [max(g[8][1], g[9][1]) for g in segs]
    v0, v1 = min(vs), max(vs)
    R = 110
    h = (v1 - v0) / R or 1e-6
    rows = [[] for _ in range(R)]
    for g in segs:
        a, b = g[8], g[9]
        lo, hi = min(a[1], b[1]), max(a[1], b[1])
        for r in range(max(0, int((lo - v0) / h)), min(R - 1, int((hi - v0) / h)) + 1):
            rows[r].append(g)
    spans, tot = [], 0.0
    for r in range(R):
        y = v0 + (r + 0.5) * h
        xs = []
        for g in rows[r]:
            a, b = g[8], g[9]
            if (a[1] <= y) != (b[1] <= y):
                t = (y - a[1]) / (b[1] - a[1])
                xs.append(a[uax] + (b[uax] - a[uax]) * t)
        xs.sort()
        for k in range(0, len(xs) - 1, 2):
            if xs[k + 1] > xs[k]:
                spans.append((y, xs[k], xs[k + 1])); tot += xs[k + 1] - xs[k]
    if not spans or tot <= 0:
        return []
    out = []
    import bisect
    cum, s = [], 0.0
    for sp in spans:
        s += sp[2] - sp[1]; cum.append(s)
    for k in range(n):
        r = (k + rnd.random()) / n * s
        y, a, b = spans[min(len(spans) - 1, bisect.bisect_left(cum, r))]
        p = [0.0, 0.0, 0.0]
        p[uax] = rnd.uniform(a, b); p[1] = y + (rnd.random() - 0.5) * h; p[ax] = cut
        out.append(p)
    return out


def _norm_out(out: dict, norm: dict) -> None:
    k, cx, cz, y0 = norm["k"], norm["cx"], norm["cz"], norm["y0"]
    P = out["pos"]
    for i in range(0, len(P), 3):
        P[i] = round((P[i] - cx) * k, 4); P[i + 1] = round((P[i + 1] - y0) * k, 4); P[i + 2] = round((P[i + 2] - cz) * k, 4)


# ---- formas da IA viram triângulos (para as linhas e os cortes)
def _prim_mesh(kind: str):
    V, F = [], []
    if kind in ("elipsoide", "esfera"):
        nu, nv = 24, 14
        for j in range(nv + 1):
            ph = math.pi * j / nv
            for i in range(nu):
                th = 2 * math.pi * i / nu
                V.append((math.sin(ph) * math.cos(th), math.cos(ph), math.sin(ph) * math.sin(th)))
        for j in range(nv):
            for i in range(nu):
                a, b = j * nu + i, j * nu + (i + 1) % nu
                F += [(a, a + nu, b), (b, a + nu, b + nu)]
        return V, F, lambda p: p
    if kind == "caixa":
        V = [(x, y, z) for x in (-1, 1) for y in (-1, 1) for z in (-1, 1)]
        F = [(0, 1, 3), (0, 3, 2), (4, 6, 7), (4, 7, 5), (0, 4, 5), (0, 5, 1), (2, 3, 7), (2, 7, 6), (0, 2, 6), (0, 6, 4), (1, 5, 7), (1, 7, 3)]
        return V, F, None
    if kind in ("cilindro", "cone", "capsula"):
        nu, rings = 24, []
        if kind == "cilindro":
            rings = [(-1, 1), (1, 1)]
        elif kind == "cone":
            rings = [(-1, 1), (1, 0.001)]
        else:
            rings = [(-1, 0.001)] + [(-0.5 - 0.5 * math.cos(math.pi / 2 * t / 4), math.sin(math.pi / 2 * t / 4)) for t in range(1, 5)] + \
                    [(0.5 + 0.5 * math.sin(math.pi / 2 * t / 4), math.cos(math.pi / 2 * t / 4)) for t in range(0, 4)] + [(1, 0.001)]
        for (y, r) in rings:
            for i in range(nu):
                th = 2 * math.pi * i / nu
                V.append((r * math.cos(th), y, r * math.sin(th)))
        for j in range(len(rings) - 1):
            for i in range(nu):
                a, b = j * nu + i, j * nu + (i + 1) % nu
                F += [(a, b, a + nu), (b, b + nu, a + nu)]
        if kind != "capsula":          # tampas
            c0 = len(V); V.append((0, -1, 0)); c1 = len(V); V.append((0, 1, 0))
            last = (len(rings) - 1) * nu
            for i in range(nu):
                F.append((c0, (i + 1) % nu, i))
                if kind == "cilindro":
                    F.append((c1, last + i, last + (i + 1) % nu))
        return V, F, None
    if kind == "toro":
        nu, nv = 28, 12
        for j in range(nv):
            v = 2 * math.pi * j / nv
            for i in range(nu):
                u = 2 * math.pi * i / nu
                rr = 0.7 + 0.3 * math.cos(v)
                V.append((rr * math.cos(u), math.sin(v), rr * math.sin(u)))
        for j in range(nv):
            for i in range(nu):
                a, b = j * nu + i, j * nu + (i + 1) % nu
                c, d = ((j + 1) % nv) * nu + i, ((j + 1) % nv) * nu + (i + 1) % nu
                F += [(a, c, b), (b, c, d)]
        return V, F, None
    return _prim_mesh("elipsoide")


def _prim_soup(partes: list):
    """formas → sopa de triângulos (+ teste "dentro de outra forma" para apagar as emendas)."""
    P = _prim_list(partes)
    S = {"tris": [], "world": [], "T": [], "parts": [{"name": (p["name"][:1].upper() + p["name"][1:]) if p["name"] else "", "n": 0} for p in P]}
    for pi, p in enumerate(P):
        V, F, _ = _prim_mesh(p["kind"])
        W = []
        for (x, y, z) in V:
            l = (x * p["h"][0], y * p["h"][1], z * p["h"][2])
            W += [sum(p["R"][i][k] * l[k] for k in range(3)) + p["c"][i] for i in range(3)]
        idx = [i for f in F for i in f]
        f = [_srgb2lin(v / 255) for v in p["rgb"]]
        S["tris"].append((W, None, None, None, idx, [1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1], f, -1, pi))
        S["world"].append(W)
        for (a, b, c) in F:
            ax_, ay_, az_ = W[a * 3:a * 3 + 3]
            u = [W[b * 3 + j] - W[a * 3 + j] for j in range(3)]; v = [W[c * 3 + j] - W[a * 3 + j] for j in range(3)]
            cr = (u[1] * v[2] - u[2] * v[1], u[2] * v[0] - u[0] * v[2], u[0] * v[1] - u[1] * v[0])
            ar = math.sqrt(sum(q * q for q in cr))
            if ar > 0:
                S["T"].append((pi, a, b, c, ar))

    def to_local(q, p):
        d = [q[0] - p["c"][0], q[1] - p["c"][1], q[2] - p["c"][2]]
        l = [sum(p["Rt"][i][k] * d[k] for k in range(3)) for i in range(3)]
        return (l[0] / p["h"][0], l[1] / p["h"][1], l[2] / p["h"][2])

    rad = [max(o["h"]) * 1.02 for o in P]          # esfera em volta de cada forma: descarta rápido quem está longe

    def near(q, j):
        o = P[j]
        return (q[0] - o["c"][0]) ** 2 + (q[1] - o["c"][1]) ** 2 + (q[2] - o["c"][2]) ** 2 < rad[j] ** 2

    def keep(q, part):
        return not any(j != part and near(q, j) and _inside(o["kind"], to_local(q, o)) for j, o in enumerate(P))

    def inside(q):
        for j, o in enumerate(P):
            if near(q, j):
                l = to_local(q, o)
                if _inside(o["kind"], l) or _inside_loose(o["kind"], l):
                    return True
        return False
    return S, keep, inside


def _inside_loose(kind, p):
    x, y, z = p
    if kind in ("elipsoide", "esfera"):
        return x * x + y * y + z * z < 1.0
    return False


def _srgb2lin(v):
    return v / 12.92 if v <= 0.04045 else ((v + 0.055) / 1.055) ** 2.4


def layers_for(key: str) -> dict | None:
    """Camadas extras de um modelo já montado: estrutura (linhas) e cortes. Guardadas em disco depois da 1ª vez."""
    key = re.sub(r"[^a-z0-9_-]", "", key)
    path = os.path.join(CACHE, "models", key + ".layers.json")
    if os.path.exists(path):
        with open(path, encoding="utf-8") as f:
            return json.load(f)
    m = _cached(key)
    if not m or not m.get("norm"):
        return None
    n = m["n"]
    keep = inside = None
    if m.get("prims"):
        S, keep, inside = _prim_soup(m["prims"])
    else:
        src = os.path.join(CACHE, "models", key + ".src")
        if not os.path.exists(src):
            return None
        with open(src, "rb") as f:
            S = _glb_soup(f.read(), m.get("srckind") or "glb")
    est = soup_contours(S, n, keep)
    _norm_out(est, m["norm"])
    sec = soup_sections(S, max(400, -(-n // 3)), 17 if inside is None else 11, keep, inside)
    for c in sec["cuts"]:
        _norm_out(c, m["norm"])
    k = m["norm"]["k"]
    ax = sec["ax"]
    vals = [round((v - (m["norm"]["cx"] if ax == 0 else m["norm"]["cz"])) * k, 4) for v in sec["vals"]]
    pk = lambda o: {kk: v for kk, v in pack({**o, "parts": [], "height": 0, "width": 0, "dims": [0, 0, 0]}).items()
                    if kk in ("n", "pos", "nor", "rgb", "part", "uv", "tex")}
    out = {"estrutura": pk(est), "corte": {"ax": ax, "vals": vals, "cuts": [{**pk(c), "flag": base64.b64encode(bytes(c["flag"])).decode()} for c in sec["cuts"]]}}
    with open(path, "w", encoding="utf-8") as f:
        json.dump(out, f)
    return out


# ============================================================ Fase 3: "por dentro" (esqueleto e órgãos)
_ANIMAL_PT = set((
    "porco porquinho vaca boi touro bezerro cavalo egua cachorro cao cachorrinho gato gatinho galinha galo pintinho pato ganso ovelha carneiro cabra bode "
    "coelho rato ratinho camundongo leao tigre elefante girafa zebra urso panda macaco gorila lobo raposa veado cervo alce camelo canguru hipopotamo rinoceronte "
    "jacare crocodilo cobra serpente tartaruga sapo ra peixe tubarao baleia golfinho polvo caranguejo lagosta camarao aguia coruja papagaio arara pinguim "
    "flamingo pombo passaro borboleta abelha formiga aranha joaninha dinossauro dragao unicornio esquilo morcego").split())
ANIMAL_TIPOS = ("animal", "personagem")

# órgãos de um mamífero "médio" (posição dentro do TRONCO: u = de trás 0 → frente 1; v = barriga 0 → costas 1; w = largura −0,5…0,5)
_ORG_DEFAULT = [
    {"nome": "Coração", "u": 0.8, "v": 0.38, "w": 0.04, "su": 0.12, "sv": 0.22, "sw": 0.26, "cor": "#ff3b4e", "fato": "Bombeia o sangue para o corpo todo, sem parar."},
    {"nome": "Pulmão esquerdo", "u": 0.76, "v": 0.6, "w": 0.2, "su": 0.26, "sv": 0.34, "sw": 0.3, "cor": "#ff9eb5", "fato": "Troca o gás carbônico do sangue pelo oxigênio do ar."},
    {"nome": "Pulmão direito", "u": 0.76, "v": 0.6, "w": -0.2, "su": 0.26, "sv": 0.34, "sw": 0.3, "cor": "#ff9eb5", "fato": "Troca o gás carbônico do sangue pelo oxigênio do ar."},
    {"nome": "Fígado", "u": 0.6, "v": 0.42, "w": 0.06, "su": 0.14, "sv": 0.32, "sw": 0.62, "cor": "#a8323a", "fato": "O maior órgão interno: filtra o sangue e guarda energia."},
    {"nome": "Estômago", "u": 0.5, "v": 0.46, "w": -0.14, "su": 0.16, "sv": 0.26, "sw": 0.32, "cor": "#f2a07b", "fato": "Começa a digestão com ácido e enzimas."},
    {"nome": "Intestinos", "u": 0.32, "v": 0.32, "w": 0.0, "su": 0.32, "sv": 0.32, "sw": 0.6, "cor": "#f7b98d", "fato": "Absorvem os nutrientes da comida; esticados, são muitas vezes o comprimento do corpo."},
    {"nome": "Rim esquerdo", "u": 0.38, "v": 0.74, "w": 0.16, "su": 0.07, "sv": 0.1, "sw": 0.09, "cor": "#8e2a35", "fato": "Filtra o sangue e produz a urina."},
    {"nome": "Rim direito", "u": 0.4, "v": 0.74, "w": -0.16, "su": 0.07, "sv": 0.1, "sw": 0.09, "cor": "#8e2a35", "fato": "Filtra o sangue e produz a urina."},
    {"nome": "Bexiga", "u": 0.1, "v": 0.3, "w": 0.0, "su": 0.08, "sv": 0.12, "sw": 0.12, "cor": "#f5d76e", "fato": "Guarda a urina até a hora de sair."},
    {"nome": "Cérebro", "cabeca": True, "u": 0.45, "v": 0.6, "w": 0.0, "su": 0.42, "sv": 0.36, "sw": 0.45, "cor": "#f4b6c8", "fato": "Comanda tudo: movimentos, sentidos e instintos."},
]
_BONE_DEFAULT = {"coluna": "Sustenta o corpo e protege a medula espinhal.", "costelas": "Uma gaiola de ossos que protege o coração e os pulmões.",
                 "cranio": "Protege o cérebro e os olhos.", "bacia": "Liga a coluna às patas de trás.", "pernas": "Ossos longos que aguentam o peso do corpo.",
                 "rabo": "A continuação da coluna, feita de vertebrazinhas."}


def _organs_llm(llm, nome: str) -> dict:
    if llm is None:
        raise Unsupported("sem IA")
    msgs = [{"role": "system", "content": "Você é veterinário e anatomista. Responda só com JSON válido."},
            {"role": "user", "content": (
                f'Anatomia de "{nome}" para um holograma didático. JSON: {{"orgaos": [{{"nome": "nome em português", "u": 0-1, "v": 0-1, "w": -0.5-0.5, '
                '"su": 0-1, "sv": 0-1, "sw": 0-1, "cor": "#rrggbb", "fato": "curiosidade real e curta (até 90 caracteres) sobre ESSE órgão NESSE animal", '
                '"cabeca": false}}], "ossos": {"coluna": "curiosidade", "costelas": "...", "cranio": "...", "bacia": "...", "pernas": "...", "rabo": "..."}, '
                '"resumo": "1 frase sobre a anatomia desse animal", "bpm": batimentos do coração por minuto, em repouso, de um adulto}. '
                "Posições dentro do TRONCO (sem cabeça, patas e rabo): u = de trás (0) para a frente (1), v = da barriga (0) para as costas (1), "
                "w = da direita (-0.5) para a esquerda (0.5); su/sv/sw = tamanho como fração do tronco. "
                'Para o cérebro (e o que estiver na cabeça) use "cabeca": true, e u/v/w passam a ser dentro da cabeça. '
                "Liste de 7 a 12 órgãos principais com cores realistas, respeitando a anatomia desse animal "
                "(ex.: vaca tem rúmen, retículo, omaso e abomaso; ave tem moela e papo; peixe tem brânquias e bexiga natatória).")}]
    r = _with_timeout(lambda: llm.chat(msgs, temperature=0.2), 40)
    d = _json_in(r.get("content") or "")
    if not d or not isinstance(d.get("orgaos"), list) or len(d["orgaos"]) < 3:
        raise Unsupported("a IA não devolveu a anatomia")
    return d


def _f(v, lo, hi, dflt):
    try:
        return max(lo, min(hi, float(v)))
    except (TypeError, ValueError):
        return dflt


def _body_frame(P: list, flip: bool):
    """Lê o corpo do modelo: eixo comprido, onde fica a cabeça, altura da barriga, patas, tronco e cabeça."""
    xs, ys, zs = P[0::3], P[1::3], P[2::3]
    n = len(xs)
    lx, lz = max(xs) - min(xs), max(zs) - min(zs)
    along = 0 if lx >= lz else 2
    A = xs if along == 0 else zs
    Wd = zs if along == 0 else xs
    a0, a1 = min(A), max(A)
    L = (a1 - a0) or 1
    H = max(ys) or 1
    # onde está a cabeça: a ponta "mais alta" costuma ser a cabeça (orelhas, chifres, pescoço levantado)
    end = 0.2 * L
    hi_front = max([ys[i] for i in range(n) if A[i] > a1 - end] or [0])
    hi_back = max([ys[i] for i in range(n) if A[i] < a0 + end] or [0])
    sgn = 1 if hi_front >= hi_back else -1
    if flip:
        sgn = -sgn
    # coordenadas do bicho: a = de trás (0) para a frente (L); w = largura; y = altura
    a = [((A[i] - a0) if sgn > 0 else (a1 - A[i])) for i in range(n)]
    w = list(Wd)
    wmid = (max(w) + min(w)) / 2
    # barriga: a 1ª faixa de altura (de baixo para cima) em que o maior pedaço já ocupa quase todo o comprimento
    NB, NA, NW = 24, 48, 24
    wl, wh = min(w), max(w)
    band_h = H * 0.75 / NB
    belly, legs = 0.0, []
    for b in range(NB):
        y0, y1 = b * band_h, (b + 1) * band_h
        cells = set()
        for i in range(n):
            if y0 <= ys[i] < y1:
                cells.add((min(NA - 1, int(a[i] / L * NA)), min(NW - 1, int((w[i] - wl) / ((wh - wl) or 1) * NW))))
        comps = _components(cells)
        if not comps:
            continue
        big = max(comps, key=len)
        ext = (max(c[0] for c in big) - min(c[0] for c in big) + 1) / NA
        if ext >= 0.45:
            belly = y0
            break
    if belly > H * 0.08:
        # patas: os pedaços na metade da altura da barriga
        ym = belly * 0.5
        cells = set()
        for i in range(n):
            if abs(ys[i] - ym) < belly * 0.12:
                cells.add((min(NA - 1, int(a[i] / L * NA)), min(NW - 1, int((w[i] - wl) / ((wh - wl) or 1) * NW))))
        for comp in _components(cells):
            if len(comp) < 2:
                continue
            ca = (sum(c[0] for c in comp) / len(comp) + 0.5) / NA * L
            cw = wl + (sum(c[1] for c in comp) / len(comp) + 0.5) / NW * (wh - wl)
            legs.append((ca, cw))
        legs = sorted(legs, key=lambda t: -t[0])[:6]
    # tronco: fatias com corpo acima da barriga
    NS = 40
    top, bot, wlo, whi, cnt = [0.0] * NS, [9.0] * NS, [9.0] * NS, [-9.0] * NS, [0] * NS
    for i in range(n):
        if ys[i] >= belly:
            k = min(NS - 1, int(a[i] / L * NS))
            top[k] = max(top[k], ys[i]); bot[k] = min(bot[k], ys[i]); wlo[k] = min(wlo[k], w[i]); whi[k] = max(whi[k], w[i]); cnt[k] += 1
    th = [(top[k] - bot[k]) if cnt[k] else 0 for k in range(NS)]
    mx = max(th) or 1
    run, best, cur0 = [], (0, 0), None
    for k in range(NS + 1):
        okk = k < NS and th[k] >= 0.55 * mx
        if okk and cur0 is None:
            cur0 = k
        if not okk and cur0 is not None:
            if k - cur0 > best[1] - best[0]:
                best = (cur0, k)
            cur0 = None
    t0, t1 = best[0] / NS * L, best[1] / NS * L
    if t1 - t0 < 0.25 * L:
        t0, t1 = 0.12 * L, 0.78 * L
    if len(legs) >= 2:              # com patas, o tronco fica entre elas (a cabeça grudada no corpo não vira peito)
        la = [l[0] for l in legs]
        if max(la) - min(la) > 0.2 * L:
            t0 = max(t0, min(la) - 0.13 * L)
            t1 = min(t1, max(la) + 0.13 * L)
    tor = [k for k in range(best[0], best[1]) if cnt[k]] or [k for k in range(NS) if cnt[k]]
    t_top = sum(top[k] for k in tor) / len(tor)
    t_bot = max(belly, sum(bot[k] for k in tor) / len(tor))
    t_wl = sum(wlo[k] for k in tor) / len(tor); t_wh = sum(whi[k] for k in tor) / len(tor)
    # cabeça: o que sobra na frente do tronco
    hp = [i for i in range(n) if a[i] > t1 and ys[i] > belly * 0.6]
    head = None
    if len(hp) > 30:
        ha = [a[i] for i in hp]; hy = [ys[i] for i in hp]; hw = [w[i] for i in hp]
        head = {"c": [(min(ha) + max(ha)) / 2 + (max(ha) - min(ha)) * 0.12, sorted(hy)[len(hy) * 6 // 10], (min(hw) + max(hw)) / 2],
                "r": [(max(ha) - min(ha)) * 0.36, (max(hy) - min(hy)) * 0.36, (max(hw) - min(hw)) * 0.38]}
    return {"along": along, "sgn": sgn, "a0": a0, "a1": a1, "L": L, "H": H, "belly": belly, "legs": legs, "top": top, "bot": bot, "wlo": wlo, "whi": whi,
            "cnt": cnt, "NS": NS, "t0": t0, "t1": t1, "t_top": t_top, "t_bot": t_bot, "t_wl": t_wl, "t_wh": t_wh, "wmid": (t_wl + t_wh) / 2, "head": head}


def _components(cells: set) -> list:
    seen, out = set(), []
    for c in cells:
        if c in seen:
            continue
        stack, comp = [c], []
        seen.add(c)
        while stack:
            x, y = stack.pop(); comp.append((x, y))
            for dx in (-1, 0, 1):
                for dy in (-1, 0, 1):
                    q = (x + dx, y + dy)
                    if q in cells and q not in seen:
                        seen.add(q); stack.append(q)
        out.append(comp)
    return out


def _slice(B, a):
    k = max(0, min(B["NS"] - 1, int(a / B["L"] * B["NS"])))
    for d in range(B["NS"]):
        for kk in (k - d, k + d):
            if 0 <= kk < B["NS"] and B["cnt"][kk]:
                return B["top"][kk], B["bot"][kk], B["wlo"][kk], B["whi"][kk]
    return B["t_top"], B["t_bot"], B["t_wl"], B["t_wh"]


def anatomy_detail(key: str, part: int, flip: bool = False, n: int = 7000) -> dict | None:
    """Uma parte do "por dentro" com muitos pontos (para o zoom)."""
    key = re.sub(r"[^a-z0-9_-]", "", key)
    d = os.path.join(CACHE, "models")
    m = _cached(key)
    op = os.path.join(d, key + ".organs.json")
    if not m or not os.path.exists(op):
        return None
    with open(op, encoding="utf-8") as f:
        info = json.load(f)
    pos = array.array("f"); pos.frombytes(base64.b64decode(m["pos"]))
    B = _body_frame(list(pos), flip)
    out = _build_anatomy(B, info, n, mult=8.0, only=int(part))
    out.pop("parts", None)
    return out


def anatomy_for(key: str, llm=None, flip: bool = False) -> dict | None:
    key = re.sub(r"[^a-z0-9_-]", "", key)
    d = os.path.join(CACHE, "models")
    path = os.path.join(d, f"{key}.anat{int(bool(flip))}.json")
    if os.path.exists(path):
        with open(path, encoding="utf-8") as f:
            return json.load(f)
    m = _cached(key)
    if not m:
        return None
    meta = {}
    try:
        with open(os.path.join(d, key + ".meta.json"), encoding="utf-8") as f:
            meta = json.load(f)
    except OSError:
        pass
    nome = meta.get("nome") or (m.get("source") or {}).get("name") or "animal"
    # órgãos: da IA (guardados), ou o modelo de mamífero padrão
    op = os.path.join(d, key + ".organs.json")
    info, by_ai = None, False
    if os.path.exists(op):
        with open(op, encoding="utf-8") as f:
            info = json.load(f); by_ai = info.get("_ia", False)
    else:
        try:
            info = _organs_llm(llm, nome); info["_ia"] = by_ai = True
        except Exception as e:
            print(f"[holograma] anatomia pela IA: {type(e).__name__}: {e}")
            info = {"orgaos": _ORG_DEFAULT, "ossos": _BONE_DEFAULT, "resumo": "", "_ia": False}
        with open(op, "w", encoding="utf-8") as f:
            json.dump(info, f, ensure_ascii=False)
    n = m["n"]
    pos = array.array("f"); pos.frombytes(base64.b64decode(m["pos"]))
    B = _body_frame(list(pos), flip)
    out = _build_anatomy(B, info, n)
    out["nome"] = nome
    out["resumo"] = str(info.get("resumo") or "")[:220]
    try:
        out["bpm"] = int(max(6, min(1200, float(info.get("bpm") or 0)))) if info.get("bpm") else 0
    except (TypeError, ValueError):
        out["bpm"] = 0
    out["ia"] = by_ai
    out["flip"] = bool(flip)
    with open(path, "w", encoding="utf-8") as f:
        json.dump(out, f, ensure_ascii=False)
    return out


def _build_anatomy(B: dict, info: dict, n: int, mult: float = 1.0, only: int | None = None) -> dict:
    """Esqueleto (pela forma do modelo) + órgãos (da IA). mult/only: de pertinho, uma parte só com muitos pontos."""
    rnd = random.Random(21)
    L, belly = B["L"], B["belly"]
    parts, P, Nn, C, PR, FL = [], [], [], [], [], []
    BONE = [232, 226, 207]
    ossos = {**_BONE_DEFAULT, **{k: str(v)[:110] for k, v in (info.get("ossos") or {}).items() if isinstance(v, str)}}

    def part(name, kind, fato):
        parts.append({"name": name, "kind": kind, "fato": fato})
        return len(parts) - 1

    def emit(a, y, w, na, ny, nw, rgb, pi):
        if only is not None and pi != only:
            return
        P.append((a, y, w)); Nn.append((na, ny, nw)); C.append(rgb); PR.append(pi)

    def bead(c, r, rgb, pi, k):            # elipsoide (superfície)
        k = int(k * mult)
        if only is not None and pi != only:
            return
        for _ in range(k):
            z = rnd.uniform(-1, 1); t = rnd.uniform(0, 6.2832); s = math.sqrt(1 - z * z)
            u = (s * math.cos(t), z, s * math.sin(t))
            emit(c[0] + u[0] * r[0], c[1] + u[1] * r[1], c[2] + u[2] * r[2], u[0], u[1], u[2], rgb, pi)

    def bone(p, q, r, rgb, pi, k):        # osso comprido (cápsula)
        dx, dy, dz = q[0] - p[0], q[1] - p[1], q[2] - p[2]
        ln = math.sqrt(dx * dx + dy * dy + dz * dz) or 1e-6
        ux, uy, uz = dx / ln, dy / ln, dz / ln
        # dois vetores perpendiculares
        ax_ = (0, 1, 0) if abs(uy) < 0.9 else (1, 0, 0)
        vx, vy, vz = uy * ax_[2] - uz * ax_[1], uz * ax_[0] - ux * ax_[2], ux * ax_[1] - uy * ax_[0]
        vl = math.sqrt(vx * vx + vy * vy + vz * vz) or 1; vx, vy, vz = vx / vl, vy / vl, vz / vl
        wx, wy, wz = uy * vz - uz * vy, uz * vx - ux * vz, ux * vy - uy * vx
        k = int(k * mult)
        if only is not None and pi != only:
            return
        for _ in range(k):
            t = rnd.random(); th = rnd.uniform(0, 6.2832)
            rr = r * (1.25 if t < 0.08 or t > 0.92 else 1.0)      # pontas mais grossas (as juntas)
            cx, cy, cz = math.cos(th), math.sin(th), 0
            nx_, ny_, nz_ = vx * cx + wx * cy, vy * cx + wy * cy, vz * cx + wz * cy
            emit(p[0] + dx * t + nx_ * rr, p[1] + dy * t + ny_ * rr, p[2] + dz * t + nz_ * rr, nx_, ny_, nz_, rgb, pi)

    def organ(name, c, r, rgb, pi, k):     # órgão com forma: tubo enrolado, coração em gota, cérebro em dois lados…
        k = int(k * mult)
        if only is not None and pi != only:
            return
        nm = fold(name)
        if re.search(r"intestin|colon|tripa|ceco", nm):
            # um tubo serpenteando em camadas dentro do espaço do órgão
            tr = min(r) * 0.2 + 0.004
            path = []
            layers = 3
            for L_ in range(layers):
                yv = -0.7 + 1.4 * L_ / max(1, layers - 1)
                for i in range(90):
                    t = i / 89
                    uu = (t * 2 - 1) * 0.85 if L_ % 2 == 0 else (1 - t * 2) * 0.85
                    ww = math.sin(t * math.pi * 5 + L_) * 0.75
                    s_ = math.sqrt(max(0.05, 1 - uu * uu - yv * yv * 0.5))
                    path.append((c[0] + uu * r[0], c[1] + yv * r[1] * 0.75, c[2] + ww * r[2] * s_))
            for _ in range(k):
                j = rnd.randrange(len(path) - 1)
                p0, p1 = path[j], path[j + 1]
                f = rnd.random()
                q = (p0[0] + (p1[0] - p0[0]) * f, p0[1] + (p1[1] - p0[1]) * f, p0[2] + (p1[2] - p0[2]) * f)
                d = (p1[0] - p0[0], p1[1] - p0[1], p1[2] - p0[2]); dl = math.sqrt(sum(x * x for x in d)) or 1
                d = (d[0] / dl, d[1] / dl, d[2] / dl)
                ax_ = (0, 1, 0) if abs(d[1]) < 0.9 else (1, 0, 0)
                v1 = (d[1] * ax_[2] - d[2] * ax_[1], d[2] * ax_[0] - d[0] * ax_[2], d[0] * ax_[1] - d[1] * ax_[0]); vl = math.sqrt(sum(x * x for x in v1)) or 1
                v1 = (v1[0] / vl, v1[1] / vl, v1[2] / vl)
                v2 = (d[1] * v1[2] - d[2] * v1[1], d[2] * v1[0] - d[0] * v1[2], d[0] * v1[1] - d[1] * v1[0])
                th = rnd.uniform(0, 6.2832); ct, st = math.cos(th), math.sin(th)
                nn_ = (v1[0] * ct + v2[0] * st, v1[1] * ct + v2[1] * st, v1[2] * ct + v2[2] * st)
                emit(q[0] + nn_[0] * tr, q[1] + nn_[1] * tr, q[2] + nn_[2] * tr, nn_[0], nn_[1], nn_[2], rgb, pi)
            return
        heart = bool(re.search(r"coracao", nm))
        brain = bool(re.search(r"cerebro|encefalo", nm))
        for _ in range(k):
            z = rnd.uniform(-1, 1); t = rnd.uniform(0, 6.2832); s = math.sqrt(1 - z * z)
            u = [s * math.cos(t), z, s * math.sin(t)]
            rr = 1.0 if rnd.random() < 0.72 else rnd.random() ** (1 / 3)      # casca + um pouco de "recheio"
            if heart:                       # gota: larga em cima, ponta embaixo e para a frente
                kf = 0.55 + 0.45 * (u[1] + 1) / 2
                u = [u[0] * kf + (1 - kf) * 0.35, u[1], u[2] * kf]
            if brain:                       # dois hemisférios com dobras
                side = 1 if u[2] >= 0 else -1
                wob = 1 + 0.07 * math.sin(u[0] * 11) * math.sin(u[1] * 9)
                u = [u[0] * wob, u[1] * wob, side * 0.12 + u[2] * 0.88 * wob]
            emit(c[0] + u[0] * r[0] * rr, c[1] + u[1] * r[1] * rr, c[2] + u[2] * r[2] * rr, u[0], u[1], u[2], rgb, pi)

    th_t = B["t_top"] - B["t_bot"]
    wid = B["t_wh"] - B["t_wl"]
    wm = B["wmid"]
    # ---- coluna (do rabo à cabeça)
    pc = part("Coluna vertebral", "osso", ossos["coluna"])
    spine = []
    a_start = max(0.02 * L, B["t0"] - 0.05 * L)
    head = B["head"]
    a_end = head["c"][0] - head["r"][0] * 0.6 if head else B["t1"]
    for k in range(34):
        a = a_start + (a_end - a_start) * k / 33
        tp, bt, _, _ = _slice(B, a)
        y = tp - 0.18 * max(0.05, tp - bt)
        if head and a > B["t1"]:
            f = (a - B["t1"]) / max(1e-6, a_end - B["t1"])
            y = y * (1 - f) + (head["c"][1] - head["r"][1] * 0.2) * f
        spine.append((a, y, wm))
    vr = max(0.012, th_t * 0.055)
    for (a, y, w) in spine:
        bead((a, y, w), (vr * 0.7, vr, vr), BONE, pc, 14)
    # ---- fim da coluna e rabo: segue o modelo para trás (fatia grossa = quadril; fatia fina = rabo)
    back, thin = [], 0
    kk = int(a_start / L * B["NS"]) - 1
    while kk >= 0:
        if B["cnt"][kk]:
            tp, bt = B["top"][kk], B["bot"][kk]
            a = (kk + 0.5) / B["NS"] * L
            if tp - bt < 0.38 * th_t:
                back.append((a, (tp + bt) / 2, True)); thin += 1
            elif not thin:
                back.append((a, tp - 0.18 * (tp - bt), False))
            else:
                break
        kk -= 1
    for (a, y, t_) in back:
        if not t_:
            bead((a, y, wm), (vr * 0.7, vr, vr), BONE, pc, 14)
    if thin:
        pt = part("Rabo", "osso", ossos.get("rabo", ""))
        tl = [(a, y) for (a, y, t_) in back if t_]
        for j, (a, y) in enumerate(tl):
            f = 1 - 0.5 * j / max(1, len(tl))
            for h in range(3):          # 3 vertebrazinhas por fatia
                aa = a + (h - 1) * L / B["NS"] / 3
                bead((aa, y, wm), (vr * 0.45 * f, vr * 0.6 * f, vr * 0.6 * f), BONE, pt, 12)
    # ---- costelas (a gaiola do peito)
    pr = part("Costelas", "osso", ossos["costelas"])
    ra0, ra1 = B["t0"] + 0.42 * (B["t1"] - B["t0"]), B["t1"] - 0.04 * (B["t1"] - B["t0"])
    for k in range(13):
        a = ra0 + (ra1 - ra0) * k / 12
        tp, bt, wl, wh = _slice(B, a)
        ys_ = tp - 0.18 * (tp - bt)
        ye = bt + 0.1 * (tp - bt)
        cy, ry = (ys_ + ye) / 2, (ys_ - ye) / 2
        rw = (wh - wl) / 2 * 0.86
        for _ in range(int(70 * mult) if only in (None, pr) else 0):
            t = rnd.uniform(-math.pi / 2, math.pi / 2) * 0.98 + (0 if rnd.random() < 0.5 else math.pi)
            ny_, nw_ = math.sin(t), math.cos(t)
            emit(a, cy + ny_ * ry, wm + nw_ * rw, 0.0, ny_, nw_, BONE, pr)
    # esterno
    for k in range(24):
        a = ra0 + (ra1 - ra0) * k / 23
        tp, bt, _, _ = _slice(B, a)
        bead((a, bt + 0.1 * (tp - bt), wm), (vr * 0.8, vr * 0.5, vr * 1.2), BONE, pr, 6)
    # ---- bacia
    pb = part("Bacia", "osso", ossos["bacia"])
    ab = B["t0"] + 0.1 * (B["t1"] - B["t0"])
    tp, bt, wl, wh = _slice(B, ab)
    bead((ab, tp - 0.32 * (tp - bt), wm), (0.06 * (B["t1"] - B["t0"]), 0.2 * (tp - bt), (wh - wl) * 0.34), BONE, pb, 420)
    # ---- crânio
    if head:
        pk = part("Crânio", "osso", ossos["cranio"])
        bead(tuple(head["c"]), tuple(r * 0.92 for r in head["r"]), BONE, pk, 700)
        jaw = (head["c"][0] + head["r"][0] * 0.35, head["c"][1] - head["r"][1] * 0.75, head["c"][2])
        bone((head["c"][0] - head["r"][0] * 0.6, jaw[1] + head["r"][1] * 0.2, jaw[2]), (jaw[0] + head["r"][0] * 0.7, jaw[1], jaw[2]), head["r"][1] * 0.18, BONE, pk, 160)
    # ---- patas
    if B["legs"] and belly > 0:
        pl = part("Ossos das patas", "osso", ossos["pernas"])
        for (ca, cw) in B["legs"]:
            front = ca > (B["t0"] + B["t1"]) / 2
            hip = (ca + (-0.02 if front else 0.03) * L, belly + 0.35 * th_t, cw * 0.75 + wm * 0.25)
            knee = (ca + (0.015 if front else -0.025) * L, belly * 0.5, cw)
            foot = (ca, 0.03 * B["H"], cw)
            r = max(0.01, th_t * 0.05)
            bone(hip, knee, r, BONE, pl, 150)
            bone(knee, foot, r * 0.8, BONE, pl, 130)
    nbones = len(P)
    # ---- órgãos (posição relativa ao tronco; a cabeça usa a caixa da cabeça)
    orgs = []
    for o in (info.get("orgaos") or [])[:14]:
        if not isinstance(o, dict) or not o.get("nome"):
            continue
        orgs.append({"nome": str(o["nome"])[:28], "u": _f(o.get("u"), 0, 1, 0.5), "v": _f(o.get("v"), 0, 1, 0.5), "w": _f(o.get("w"), -0.5, 0.5, 0),
                     "su": _f(o.get("su"), 0.03, 0.7, 0.15), "sv": _f(o.get("sv"), 0.03, 0.8, 0.2), "sw": _f(o.get("sw"), 0.03, 0.9, 0.25),
                     "cor": _hex(o.get("cor") or "#ff8899"), "fato": str(o.get("fato") or "")[:120], "cabeca": bool(o.get("cabeca"))})
    budget = max(0, n - nbones)
    areas = [((o["su"] * o["sv"]) ** 0.8 + (o["sv"] * o["sw"]) ** 0.8 + (o["su"] * o["sw"]) ** 0.8) for o in orgs]
    tot = sum(areas) or 1
    for o, ar in zip(orgs, areas):
        if o["cabeca"] and not head:          # o modelo não tem cabeça separada: não põe cérebro no peito
            continue
        po = part(o["nome"], "orgao", o["fato"])
        if o["cabeca"] and head:
            c = (head["c"][0] + (o["u"] - 0.5) * head["r"][0] * 1.4, head["c"][1] + (o["v"] - 0.5) * head["r"][1] * 1.4, head["c"][2] + o["w"] * head["r"][2] * 1.4)
            r = (o["su"] * head["r"][0], o["sv"] * head["r"][1], o["sw"] * head["r"][2])
        else:
            a = B["t0"] + o["u"] * (B["t1"] - B["t0"])
            tp, bt, wl, wh = _slice(B, a)
            th = (tp - bt) * 0.82
            c = (a, bt + (tp - bt) * 0.08 + o["v"] * th, wm + o["w"] * (wh - wl) * 0.8)
            r = (o["su"] * (B["t1"] - B["t0"]) * 0.6, o["sv"] * th * 0.6, o["sw"] * (wh - wl) * 0.5)
            # cabe no corpo: não sobe acima das costas nem desce da barriga
            r = (r[0], min(r[1], (tp - c[1]) * 0.85, (c[1] - bt) * 0.9), r[2])
            r = (r[0], max(r[1], 0.01), r[2])
        organ(o["nome"], c, r, o["cor"], po, max(60, int(budget * ar / tot)))
    # ---- de volta às coordenadas do modelo
    k = len(P)
    if k == 0:
        raise Unsupported("anatomia vazia")
    if only is not None:                  # de pertinho: só os pontos da parte (até n)
        idx = rnd.sample(range(k), min(k, n))
        n = len(idx)
    else:
        sel = [rnd.randrange(k) for _ in range(n - k)] if k < n else []
        idx = list(range(k))[:n] + sel
        rnd.shuffle(idx)
    pos, nor, rgb, prt = [], [], [], []
    for i in idx[:n]:
        a, y, w = P[i]; na, ny, nw = Nn[i]
        A = (B["a0"] + a) if B["sgn"] > 0 else (B["a1"] - a)
        nA = na if B["sgn"] > 0 else -na
        if B["along"] == 0:
            pos += [A, y, w]; nor += [nA, ny, nw]
        else:
            pos += [w, y, A]; nor += [nw, ny, nA]
        rgb += C[i]; prt.append(PR[i])
    ll = lambda v: [max(-1, min(1, x)) for x in v]
    return {"n": n, "pos": base64.b64encode(array.array("f", pos).tobytes()).decode(),
            "nor": base64.b64encode(array.array("b", [int(round(x * 127)) for x in ll(nor)]).tobytes()).decode(),
            "rgb": base64.b64encode(bytes(rgb)).decode(), "part": base64.b64encode(array.array("h", prt).tobytes()).decode(), "parts": parts}


def _lin2srgb(v):
    # o fator de cor do glTF é linear; as texturas já vêm em sRGB
    v = max(0.0, min(1.0, float(v)))
    return v * 12.92 if v <= 0.0031308 else 1.055 * v ** (1 / 2.4) - 0.055


def _sniff(b: bytes) -> str:
    if b[:8] == b"\x89PNG\r\n\x1a\n":
        return "image/png"
    if b[:3] == b"\xff\xd8\xff":
        return "image/jpeg"
    if b[:4] == b"RIFF" and b[8:12] == b"WEBP":
        return "image/webp"
    return "application/octet-stream"


def _normalize(m: dict, norm: dict | None = None) -> dict:
    """De pé no chão (y = 0), centrado, com a maior medida ≈ 1,5 (o tamanho que o palco do holograma gosta).
    norm: a mesma conta de um modelo já montado (o detalhe de uma parte cai no lugar certo)."""
    P = m["pos"]
    if norm:
        k, cx, cz, mny = norm["k"], norm["cx"], norm["cz"], norm["y0"]
        for i in range(0, len(P), 3):
            P[i] = round((P[i] - cx) * k, 4); P[i + 1] = round((P[i + 1] - mny) * k, 4); P[i + 2] = round((P[i + 2] - cz) * k, 4)
        m["height"], m["width"], m["dims"], m["norm"] = norm.get("h", 1), norm.get("w", 1), norm.get("dims", [1, 1, 1]), norm
        return m
    xs, ys, zs = P[0::3], P[1::3], P[2::3]
    mnx, mxx, mny, mxy, mnz, mxz = min(xs), max(xs), min(ys), max(ys), min(zs), max(zs)
    big = max(mxx - mnx, mxy - mny, mxz - mnz) or 1
    k = 1.5 / big
    cx, cz = (mnx + mxx) / 2, (mnz + mxz) / 2
    for i in range(0, len(P), 3):
        P[i] = round((P[i] - cx) * k, 4); P[i + 1] = round((P[i + 1] - mny) * k, 4); P[i + 2] = round((P[i + 2] - cz) * k, 4)
    m["height"] = round((mxy - mny) * k, 4)
    m["width"] = round(max(mxx - mnx, mxz - mnz) * k, 4)
    m["dims"] = [round((mxx - mnx) * k, 3), round((mxy - mny) * k, 3), round((mxz - mnz) * k, 3)]
    m["norm"] = {"k": k, "cx": cx, "cz": cz, "y0": mny, "h": m["height"], "w": m["width"], "dims": m["dims"]}
    return m


# ============================================================ a IA esculpe (formas simples)
SHAPES = ("elipsoide", "esfera", "caixa", "cilindro", "cone", "capsula", "toro")


def ai_model(llm, q: str, nome: str, n_points: int = N_POINTS) -> dict:
    if llm is None:
        raise Unsupported("sem IA para esculpir")
    msgs = [{"role": "system", "content": "Você é um escultor 3D. Responda só com JSON válido, sem texto em volta."},
            {"role": "user", "content": (
                f'Monte "{q}" com formas simples, como um boneco de massinha bem feito e reconhecível. JSON: '
                '{"nome": "nome em português", "partes": [{"nome": "parte em português", "forma": "elipsoide|caixa|cilindro|cone|capsula|toro", '
                '"c": [x, y, z], "t": [largura x, altura y, profundidade z], "r": [giro x, giro y, giro z em graus], "cor": "#rrggbb"}]}. '
                "Regras: y para cima, chão em y = 0 (nada abaixo), frente virada para +x, a maior medida do objeto ≈ 1. "
                "c é o centro da forma; t é o tamanho total da forma em cada eixo (para cilindro/cone/cápsula, o comprimento fica em y antes do giro). "
                "Use de 8 a 30 partes, proporções realistas, partes encostadas umas nas outras (sem buracos), cores reais. "
                "Inclua os detalhes que fazem o objeto ser reconhecido (ex.: porco = focinho, orelhas, rabo enrolado; violão = boca, braço, cravelhas).")}]
    r = _with_timeout(lambda: llm.chat(msgs, temperature=0.3), 40)
    d = _json_in(r.get("content") or "")
    if not d or not isinstance(d.get("partes"), list) or not d["partes"]:
        raise Unsupported("a IA não devolveu as formas")
    m = prim_points(d["partes"][:40], n_points)
    m["prims"] = d["partes"][:40]
    return m


def _hex(c):
    m = re.fullmatch(r"#?([0-9a-fA-F]{6})", str(c or "").strip())
    if not m:
        return [200, 200, 200]
    v = int(m.group(1), 16)
    return [(v >> 16) & 255, (v >> 8) & 255, v & 255]


def _rot(rx, ry, rz):
    a, b, c = math.radians(rx), math.radians(ry), math.radians(rz)
    ca, sa, cb, sb, cc, sc = math.cos(a), math.sin(a), math.cos(b), math.sin(b), math.cos(c), math.sin(c)
    Rx = [[1, 0, 0], [0, ca, -sa], [0, sa, ca]]
    Ry = [[cb, 0, sb], [0, 1, 0], [-sb, 0, cb]]
    Rz = [[cc, -sc, 0], [sc, cc, 0], [0, 0, 1]]
    mm = lambda A, B: [[sum(A[i][k] * B[k][j] for k in range(3)) for j in range(3)] for i in range(3)]
    return mm(Rz, mm(Ry, Rx))


def _shape_sample(kind, rnd):
    """ponto e normal na superfície da forma "unitária" (cabe em [-1, 1]³)."""
    if kind in ("elipsoide", "esfera"):
        z = rnd.uniform(-1, 1); t = rnd.uniform(0, 2 * math.pi); r = math.sqrt(1 - z * z)
        p = (r * math.cos(t), z, r * math.sin(t)); return p, p
    if kind == "caixa":
        f = rnd.randrange(6); u, v = rnd.uniform(-1, 1), rnd.uniform(-1, 1)
        ax = f // 2; s = 1 if f % 2 else -1
        p = [0, 0, 0]; n = [0, 0, 0]; p[ax] = s; n[ax] = s; o = [i for i in range(3) if i != ax]; p[o[0]] = u; p[o[1]] = v
        return tuple(p), tuple(n)
    if kind in ("cilindro", "cone"):
        t = rnd.uniform(0, 2 * math.pi)
        side_w = 2.0 if kind == "cilindro" else 2.2
        if rnd.random() < side_w / (side_w + (2 if kind == "cilindro" else 1)) * 1.0:
            y = rnd.uniform(-1, 1); r = 1 if kind == "cilindro" else (1 - y) / 2
            ny = 0 if kind == "cilindro" else 0.45
            return (r * math.cos(t), y, r * math.sin(t)), (math.cos(t), ny, math.sin(t))
        rr = math.sqrt(rnd.random()); y = -1 if (kind == "cone" or rnd.random() < 0.5) else 1
        return (rr * math.cos(t), y, rr * math.sin(t)), (0, y, 0)
    if kind == "capsula":
        # cilindro de raio 1 entre y=-1+r e 1-r com tampas (raio relativo à largura)
        if rnd.random() < 0.5:
            t = rnd.uniform(0, 2 * math.pi); y = rnd.uniform(-0.5, 0.5)
            return (math.cos(t), y, math.sin(t)), (math.cos(t), 0, math.sin(t))
        z = rnd.uniform(0, 1); t = rnd.uniform(0, 2 * math.pi); r = math.sqrt(1 - z * z)
        s = 1 if rnd.random() < 0.5 else -1
        return (r * math.cos(t), s * (0.5 + z * 0.5), r * math.sin(t)), (r * math.cos(t), s * z, r * math.sin(t))
    if kind == "toro":
        # anel: raio do meio 0,7 e do tubo 0,3 (em x/z); em y o tubo ocupa a altura toda da forma
        u, v = rnd.uniform(0, 2 * math.pi), rnd.uniform(0, 2 * math.pi)
        rr = 0.7 + 0.3 * math.cos(v)
        return (rr * math.cos(u), math.sin(v), rr * math.sin(u)), (math.cos(v) * math.cos(u), 0.3 * math.sin(v), math.cos(v) * math.sin(u))
    return _shape_sample("elipsoide", rnd)


def _inside(kind, p):
    x, y, z = p
    if kind in ("elipsoide", "esfera"):
        return x * x + y * y + z * z < 0.96
    if kind == "caixa":
        return max(abs(x), abs(y), abs(z)) < 0.97
    if kind == "cilindro":
        return x * x + z * z < 0.94 and abs(y) < 0.97
    if kind == "cone":
        r = (1 - y) / 2
        return abs(y) < 0.97 and x * x + z * z < (r * 0.96) ** 2
    if kind == "capsula":
        yy = max(0.0, abs(y) - 0.5) * 2
        return x * x + z * z + yy * yy < 0.94
    if kind == "toro":
        q = math.sqrt(x * x + z * z) - 0.7
        return q * q + (y * 0.3) ** 2 < 0.09 * 0.94
    return False


def _prim_list(partes: list) -> list:
    P = []
    for pt in partes:
        kind = fold(str(pt.get("forma") or "elipsoide")).strip()
        kind = {"bola": "esfera", "cubo": "caixa", "box": "caixa", "sphere": "esfera", "ellipsoid": "elipsoide", "cylinder": "cilindro",
                "capsule": "capsula", "torus": "toro", "anel": "toro"}.get(kind, kind)
        if kind not in SHAPES:
            kind = "elipsoide"
        try:
            c = [float(v) for v in (pt.get("c") or [0, 0, 0])][:3]
            t = [max(0.005, abs(float(v))) for v in (pt.get("t") or [0.1, 0.1, 0.1])][:3]
            r = [float(v) for v in (pt.get("r") or [0, 0, 0])][:3]
        except (TypeError, ValueError):
            continue
        if len(c) < 3 or len(t) < 3:
            continue
        while len(r) < 3:
            r.append(0.0)
        R = _rot(*r)
        half = [t[0] / 2, t[1] / 2, t[2] / 2]
        # área aproximada (para dividir os pontos)
        a_, b_, c_ = half
        area = 4 * math.pi * ((a_ * b_) ** 1.6 + (a_ * c_) ** 1.6 + (b_ * c_) ** 1.6) ** (1 / 1.6) / 3 if kind != "caixa" else 8 * (a_ * b_ + a_ * c_ + b_ * c_)
        P.append({"kind": kind, "c": c, "h": half, "R": R, "Rt": [list(x) for x in zip(*R)], "rgb": _hex(pt.get("cor")),
                  "name": str(pt.get("nome") or "")[:32], "area": area})
    return P


def prim_points(partes: list, n_points: int = N_POINTS, only_part: int | None = None, norm: dict | None = None) -> dict:
    rnd = random.Random(11)
    P = _prim_list(partes)
    if not P:
        raise Unsupported("nenhuma forma válida")
    tot = sum(p["area"] for p in P) if only_part is None else P[only_part]["area"]
    pos, nor, rgb, prt = [], [], [], []
    parts = [{"name": (p["name"][:1].upper() + p["name"][1:]) if p["name"] else "", "n": 0} for p in P]

    def to_local(q, p):
        d = [q[0] - p["c"][0], q[1] - p["c"][1], q[2] - p["c"][2]]
        l = [sum(p["Rt"][i][k] * d[k] for k in range(3)) for i in range(3)]
        return (l[0] / p["h"][0], l[1] / p["h"][1], l[2] / p["h"][2])

    want = n_points
    tries = 0
    while len(prt) < want and tries < want * 6:
        tries += 1
        r = rnd.random() * tot
        if only_part is not None:
            pi, p = only_part, P[only_part]
        else:
            for pi, p in enumerate(P):
                r -= p["area"]
                if r <= 0:
                    break
        u, n = _shape_sample(p["kind"], rnd)
        lx, ly, lz = u[0] * p["h"][0], u[1] * p["h"][1], u[2] * p["h"][2]
        w = [sum(p["R"][i][k] * (lx, ly, lz)[k] for k in range(3)) + p["c"][i] for i in range(3)]
        # dentro de outra forma? então é emenda: some (fica uma superfície só, como uma peça inteira)
        if any(j != pi and _inside(o["kind"], to_local(w, o)) for j, o in enumerate(P)):
            continue
        nn = (n[0] / p["h"][0], n[1] / p["h"][1], n[2] / p["h"][2])
        g = [sum(p["R"][i][k] * nn[k] for k in range(3)) for i in range(3)]
        ln = math.sqrt(sum(v * v for v in g)) or 1
        pos += w; nor += [v / ln for v in g]; rgb += p["rgb"]; prt.append(pi); parts[pi]["n"] += 1
    m = {"pos": pos, "nor": nor, "uv": [0.0] * (len(prt) * 2), "tex": [-1] * len(prt), "rgb": rgb, "part": prt, "parts": parts,
         "textures": [], "tris": 0}
    return _normalize(m, norm)


# ============================================================ pacote para o navegador
def pack(m: dict) -> dict:
    n = len(m["part"])
    f32 = lambda a: base64.b64encode(array.array("f", a).tobytes()).decode()
    i8 = lambda a: base64.b64encode(array.array("b", [max(-127, min(127, int(round(v * 127)))) for v in a]).tobytes()).decode()
    u8 = lambda a: base64.b64encode(bytes(a)).decode()
    i16 = lambda a: base64.b64encode(array.array("h", a).tobytes()).decode()
    has_uv = any(t >= 0 for t in m["tex"])
    return {"n": n, "height": m["height"], "width": m["width"], "dims": m["dims"], "tris": m.get("tris", 0),
            "pos": f32(m["pos"]), "nor": i8(m["nor"]), "rgb": u8(m["rgb"]), "part": i16(m["part"]), "parts": m["parts"],
            "uv": f32(m["uv"]) if has_uv else None, "tex": i16(m["tex"]) if has_uv else None,
            "ntex": len(m.get("textures") or []), "norm": m.get("norm"), "prims": m.get("prims")}


# ============================================================ Wikipédia (o "o que é")
def wiki(nome: str) -> dict | None:
    try:
        t = nome.strip().replace(" ", "_")
        r = requests.get("https://pt.wikipedia.org/api/rest_v1/page/summary/" + requests.utils.quote(t[:1].upper() + t[1:]), headers=UA, timeout=6)
        d = r.json() if r.ok else {}
        if not d.get("extract") or d.get("type") == "disambiguation":
            s = requests.get("https://pt.wikipedia.org/w/api.php", params={"action": "opensearch", "search": nome, "limit": 1, "namespace": 0, "format": "json"},
                             headers=UA, timeout=6).json()
            if s and len(s) > 1 and s[1]:
                r = requests.get("https://pt.wikipedia.org/api/rest_v1/page/summary/" + requests.utils.quote(s[1][0].replace(" ", "_")), headers=UA, timeout=6)
                d = r.json() if r.ok else {}
        if d.get("extract") and d.get("type") != "disambiguation":
            txt = re.sub(r"\s+", " ", d["extract"]).strip()
            sents = re.split(r"(?<=[.!?])\s+", txt)
            short = " ".join(sents[:2])[:420]
            return {"title": d.get("title") or nome, "text": short, "url": ((d.get("content_urls") or {}).get("desktop") or {}).get("page")}
    except Exception as e:
        print(f"[holograma] wikipédia: {type(e).__name__}: {e}")
    return None


# ============================================================ trabalhos em segundo plano
_jobs: dict = {}
_jobs_lock = threading.Lock()
_last = {"q": None, "attempt": 0}


def start(q: str, llm=None, attempt: int = 0) -> str:
    jid = hashlib.sha1(f"{q}|{attempt}|{time.time()}".encode()).hexdigest()[:12]
    job = {"id": jid, "q": q, "attempt": attempt, "stage": "Entendendo o pedido…", "pct": 0.02, "done": False, "error": None, "result": None, "t0": time.time()}
    with _jobs_lock:
        for k in [k for k, v in _jobs.items() if time.time() - v["t0"] > 900]:
            _jobs.pop(k, None)
        _jobs[jid] = job
    _last.update(q=q, attempt=attempt)
    threading.Thread(target=_run, args=(job, llm), daemon=True).start()
    return jid


def last_query() -> tuple[str | None, int]:
    return _last["q"], _last["attempt"]


def job(jid: str) -> dict | None:
    j = _jobs.get(jid)
    if not j:
        return None
    return {k: j[k] for k in ("id", "q", "stage", "pct", "done", "error", "result")}


def _key(src: str, uid: str) -> str:
    return re.sub(r"[^a-z0-9_-]", "", f"{src}-{uid}".lower())[:80]


def _cached(key: str) -> dict | None:
    p = os.path.join(CACHE, "models", key + ".json")
    if os.path.exists(p):
        with open(p, encoding="utf-8") as f:
            return json.load(f)
    return None


def forget(keys: list) -> tuple[int, int]:
    """Apaga do disco os modelos (malha, texturas, camadas, anatomia). Devolve (arquivos, bytes)."""
    d = os.path.join(CACHE, "models")
    n = size = 0
    if not os.path.isdir(d):
        return 0, 0
    ks = {k for k in (re.sub(r"[^a-z0-9_-]", "", str(k)) for k in keys or []) if k}
    for f in os.listdir(d):
        if any(f.startswith(k + ".") for k in ks):
            try:
                size += os.path.getsize(os.path.join(d, f))
                os.remove(os.path.join(d, f))
                n += 1
            except OSError as e:
                print(f"[holograma] não apaguei {f}: {e}")
    return n, size


def _store(key: str, packed: dict, textures: list) -> None:
    d = os.path.join(CACHE, "models")
    os.makedirs(d, exist_ok=True)
    for i, t in enumerate(textures):
        if t.get("data"):
            with open(os.path.join(d, f"{key}.tex{i}"), "wb") as f:
                f.write(t["data"])
            packed.setdefault("texmime", []).append(t.get("mime") or "image/png")
        else:
            packed.setdefault("texmime", []).append("")
    with open(os.path.join(d, key + ".json"), "w", encoding="utf-8") as f:
        json.dump(packed, f)


def texture_path(key: str, i: int) -> tuple[str, str] | None:
    key = re.sub(r"[^a-z0-9_-]", "", key)
    p = os.path.join(CACHE, "models", f"{key}.tex{int(i)}")
    m = _cached(key)
    if not os.path.exists(p) or not m:
        return None
    mimes = m.get("texmime") or []
    return p, (mimes[i] if i < len(mimes) else "") or _sniff(open(p, "rb").read(16))


_detail_cache: dict = {}


def detail(key: str, part: int, n: int = 9000) -> dict | None:
    """Uma parte remontada com muitos pontos (para o zoom de pertinho ficar nítido)."""
    key = re.sub(r"[^a-z0-9_-]", "", key)
    ck = (key, part)
    if ck in _detail_cache:
        return _detail_cache[ck]
    m = _cached(key)
    if not m or not m.get("norm"):
        return None
    try:
        if m.get("prims"):
            d = prim_points(m["prims"], n, only_part=part, norm=m["norm"])
        else:
            src = os.path.join(CACHE, "models", key + ".src")
            if not os.path.exists(src):
                return None
            with open(src, "rb") as f:
                d = mesh_points(f.read(), m.get("srckind") or "glb", n, only_part=part, norm=m["norm"])
    except Exception as e:
        print(f"[holograma] detalhe {key}/{part}: {type(e).__name__}: {e}")
        return None
    out = pack(d)
    for k2 in ("parts", "norm", "prims", "height", "width", "dims"):
        out.pop(k2, None)
    if len(_detail_cache) > 40:
        _detail_cache.clear()
    _detail_cache[ck] = out
    return out


def model_json(key: str) -> dict | None:
    return _cached(re.sub(r"[^a-z0-9_-]", "", key))


def _run(job: dict, llm) -> None:
    q, attempt = job["q"], job["attempt"]

    def prog(stage, pct=None):
        job["stage"] = stage
        if pct is not None:
            job["pct"] = max(job["pct"], pct)
    try:
        names = ask_names(llm, q)
        nome, en = names["nome"], names["en"]
        job["nome"] = nome
        search = [en] + [a for a in names["alts"] if a and a != en]
        prog(f"Procurando um modelo 3D de {nome.lower()}…", 0.1)
        cands = []
        if sketchfab_token():
            try:
                for s in search[:2]:
                    cands += [c for c in sketchfab_search(s) if c["uid"] not in {x["uid"] for x in cands} and relevant(c, search)]
                    if len(cands) >= 8:
                        break
                cands.sort(key=lambda c: -relevance(c, search))      # "Eiffel Tower" antes de "Water Tower"
            except Exception as e:
                print(f"[holograma] sketchfab: {type(e).__name__}: {e}")
        lv = None
        try:
            lv = lvis_find(search, prog)
        except Exception as e:
            print(f"[holograma] objaverse: {type(e).__name__}: {e}")
        if lv and not category_ok(llm, nome, en, names["alts"], lv[0]):
            print(f"[holograma] o catálogo achou “{lv[0]}” para “{nome}”, mas não serve: vou pela IA")
            lv = None
        if lv:
            cat, items = lv
            rr = random.Random(fold(cat))
            items = items[:]
            rr.shuffle(items)
            cands += [{"src": "objaverse", "uid": u, "path": p, "name": cat.replace("_", " "), "author": "", "license": "CC (Objaverse)",
                       "url": f"https://sketchfab.com/3d-models/{u}"} for u, p in items[:40]]
        # "outro modelo": anda pela lista; depois do último vem a versão esculpida pela IA, e aí recomeça
        slot = attempt % (len(cands) + 1) if cands else 0
        order = [] if (cands and slot == len(cands)) else (cands[slot:] + cands[:slot])
        errors = []

        def try_cands(lst):
            for c in lst[:10]:
                key = _key(c["src"], c["uid"])
                hit = _cached(key)
                if hit:
                    return key, hit, c
                try:
                    if c["src"] == "objaverse":
                        url = HF + c["path"]
                        size = _size_of(url)
                        if size and size > MAX_BYTES:
                            errors.append(f"{c['uid'][:8]}: {size / 1e6:.0f} MB"); continue
                        prog(f"Baixando o modelo 3D{f' ({size / 1e6:.1f} MB)'.replace('.', ',') if size else ''}…", 0.35)
                        data, kind = _get(url, 120).content, "glb"
                    else:
                        prog(f"Baixando “{c['name'][:40]}” do Sketchfab…", 0.35)
                        data, kind = sketchfab_download(c["uid"])
                    prog("Lendo a malha 3D…", 0.6)
                    m = mesh_points(data, kind, N_POINTS, prog)
                    packed = pack(m)
                    packed["source"] = {k2: c.get(k2, "") for k2 in ("src", "uid", "name", "author", "license", "url")}
                    packed["srckind"] = kind
                    _store(key, packed, m["textures"])
                    with open(os.path.join(CACHE, "models", key + ".src"), "wb") as f:   # a malha original: o "de pertinho" das partes
                        f.write(data)
                    return key, _cached(key), c
                except Unsupported as e:
                    errors.append(f"{c['uid'][:8]}: {e}")
                except Exception as e:
                    errors.append(f"{c['uid'][:8]}: {type(e).__name__}")
                    print(f"[holograma] modelo {c['uid']}: {type(e).__name__}: {e}")
            return None

        result = try_cands(order) if order else None
        if not result:
            prog((f"Agora a versão da IA: esculpindo {_art(nome)} {nome.lower()}…" if not order and cands else
                  f"Não achei um modelo pronto: a IA está esculpindo {_art(nome)} {nome.lower()}…"), 0.5)
            key = _key("ia", hashlib.sha1(f"{fold(q)}|{attempt // (len(cands) + 1)}".encode()).hexdigest()[:16])
            hit = _cached(key)
            try:
                if not hit:
                    m = ai_model(llm, q, nome)
                    packed = pack(m)
                    packed["source"] = {"src": "ia", "uid": "", "name": nome, "author": "Athena", "license": "", "url": ""}
                    _store(key, packed, [])
                    hit = _cached(key)
                result = (key, hit, {"src": "ia"})
            except Exception as e:
                print(f"[holograma] a IA não esculpiu: {type(e).__name__}: {e}")
                result = try_cands(cands) if (cands and not order) else None
                if not result:
                    raise Unsupported(f"não achei modelo 3D de “{nome}” e a IA não conseguiu esculpir agora")
        key, hit, c = result
        try:            # o que é (o "por dentro" precisa saber se é bicho)
            with open(os.path.join(CACHE, "models", key + ".meta.json"), "w", encoding="utf-8") as f:
                json.dump({"nome": nome, "en": en, "tipo": names.get("tipo", "") or ("animal" if fold(q) in _ANIMAL_PT else "")}, f)
        except OSError:
            pass
        prog("Procurando o que é na Wikipédia…", 0.92)
        info = wiki(nome) or wiki(q)
        job["result"] = {"key": key, "nome": nome, "en": en, "tipo": names.get("tipo", "") or ("animal" if fold(q) in _ANIMAL_PT else ""), "source": hit.get("source"), "wiki": info, "n": hit["n"], "attempt": attempt,
                         "cands": len(cands), "skipped": errors[:6]}
        prog("Pronto!", 1.0)
        job["done"] = True
    except Exception as e:
        print(f"[holograma] falhou: {type(e).__name__}: {e}")
        job["error"] = (f"Não consegui montar o holograma, Senhor: {e}." if isinstance(e, Unsupported)
                        else f"Não consegui montar o holograma de {q} ({type(e).__name__}: {str(e)[:120]}).")
        job["done"] = True
