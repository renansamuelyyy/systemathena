"""
Busca na web sem precisar de chave de API, usando a biblioteca `ddgs`
(DuckDuckGo e outros buscadores). Devolve resultados de texto (título,
link e trecho) e imagens para os pop-ups da interface.

Para as imagens virem com sentido:
- a pergunta é "limpa" (tiram-se palavras vazias como "me fala sobre",
  "esse", "vem") antes de pesquisar;
- só se buscam imagens quando a pergunta é visual ou sobre algo concreto;
- cada imagem só aparece se o título/endereço dela citar os termos
  principais da pesquisa.
"""
import math
import os
import re
import unicodedata

REGION = os.environ.get("SEARCH_REGION", "br-pt")

STOPWORDS = set("""
a o as os um uma uns umas de do da dos das no na nos nas em num numa ao aos à às
pelo pela pelos pelas por para pra pro pras pros com sem sob sobre entre até ate
e ou mas que se como qual quais quem onde quando quanto quanta quantos quantas
porque porquê por que é eh são sao ser foi foram era eram está esta estão estao
estava tem têm tinha ter há ha vai vão vao vem vêm veio vir indo vou iria
eu tu ele ela nós nos vós eles elas você voce vocês voces meu minha meus minhas
seu sua seus suas nosso nossa dele dela deles delas isso isto aquilo esse essa
esses essas este estes estas aquele aquela lhe me te mim ti comigo
muito muita muitos muitas pouco mais menos já ja ainda também tambem só so
agora hoje ontem amanhã amanha ano anos mês mes dia dias semana vez vezes
algum alguma alguns algumas todo toda todos todas outro outra outros outras
sim não nao né ne aí ai lá la aqui ali então entao tipo coisa coisas
me fala fale falar diz diga dizer conta conte contar explica explique explicar
mostra mostre mostrar quero queria gostaria preciso poderia pode podes consegue
pesquisa pesquise pesquisar busca busque buscar procura procure procurar acha ache achar
sabe saber saberia informações informacoes informação informacao sobre
tá ta tô to tava tão tao funciona funcionam acontece aconteceu existe existem
the of and or to in on for is are what who how why where when about me show
""".split())

# Palavras que pedem imagem, mas não descrevem o assunto (não contam na relevância)
IMAGE_WORDS = set("""
foto fotos imagem imagens figura figuras wallpaper wallpapers papel parede desenho desenhos
ilustracao ilustracoes logo logos logotipo picture pictures photo photos image images hd 4k
""".split())

# Palavras que dizem "quero ver algo"
VISUAL_RE = re.compile(
    r"\b(fotos?|imagens?|imagem|figuras?|wallpapers?|papel de parede|desenhos?|"
    r"ilustra\w*|logos?|logotipo|mostr[ae]\w*|como [ée]|aparência|aparencia|visual|"
    r"rosto|cara de|look|roupas?|mapa|onde fica|paisage\w*|vista|pictures?|photos?|images?)\b",
    re.I)
# Perguntas em que imagens não ajudam
NONVISUAL_RE = re.compile(
    r"\b(quanto|quantos|quantas|quando|por ?que|porque|como (fazer|faço|faco|funciona|usar|instal\w*|configur\w*|resolv\w*)|"
    r"hor[áa]rio|pre[çc]o|custa|cota[çc][ãa]o|d[óo]lar|euro|bitcoin|c[âa]mbio|placar|resultado|"
    r"significa\w*|defini\w*|diferen[çc]a|calcul\w*|f[óo]rmula|c[óo]digo|erro|bug|tradu\w*|"
    r"not[íi]cias?|data|prazo|lista de|passo a passo|tutorial|resum\w*|explic\w*)\b",
    re.I)


def _norm(text: str) -> str:
    t = unicodedata.normalize("NFKD", text.lower())
    t = "".join(c for c in t if not unicodedata.combining(c))
    return re.sub(r"[^a-z0-9]+", " ", t).strip()


_STOP_N: set[str] = set()


def _stop() -> set[str]:
    if not _STOP_N:
        _STOP_N.update(_norm(w) for w in STOPWORDS)
    return _STOP_N


def clean_query(text: str) -> str:
    """Remove palavras vazias, mantendo nomes e termos importantes."""
    words = re.findall(r"[\wÀ-ÿ'-]+", text)
    keep = [w for w in words if _norm(w) not in _stop() and len(_norm(w)) > 1]
    q = " ".join(keep).strip()
    return q if len(q) >= 2 else text.strip()


def keywords(query: str) -> list[str]:
    return [w for w in _norm(query).split() if len(w) >= 3 and w not in _stop() and w not in IMAGE_WORDS]


def wants_images(text: str) -> bool:
    if VISUAL_RE.search(text):
        return True
    if NONVISUAL_RE.search(text):
        return False
    return True  # pessoas, lugares, objetos: imagens costumam ajudar


def _relevance(img: dict, kws: list[str]) -> float:
    hay = " " + _norm(" ".join([img.get("title", ""), img.get("page", ""), img.get("src", "")])) + " "
    if not kws:
        return 1.0
    hits = sum(1 for k in kws if f" {k}" in hay or k in hay.replace(" ", ""))
    return hits / len(kws)


def _client():
    try:
        from ddgs import DDGS
    except ImportError:  # nome antigo da biblioteca
        from duckduckgo_search import DDGS
    return DDGS()


def search(user_text: str, max_text: int = 6, max_images: int = 6) -> dict:
    """Retorna {"query", "results", "images", "errors", "image_note"}."""
    query = clean_query(user_text)
    out = {"query": query, "results": [], "images": [], "errors": [], "image_note": ""}
    ddgs = _client()

    try:
        for r in ddgs.text(query, region=REGION, max_results=max_text) or []:
            out["results"].append({
                "title": (r.get("title") or "").strip(),
                "url": r.get("href") or r.get("url") or "",
                "snippet": (r.get("body") or "").strip(),
            })
    except Exception as e:
        out["errors"].append(f"texto: {e}")

    if not max_images:
        return out
    if not wants_images(user_text):
        out["image_note"] = "pergunta não visual, imagens puladas"
        return out

    kws = keywords(query)
    need = max(1, math.ceil(len(kws) * 0.5))
    try:
        candidates = []
        for r in ddgs.images(query, region=REGION, max_results=max_images * 3) or []:
            img = r.get("image") or r.get("thumbnail")
            if not img:
                continue
            item = {
                "src": img,
                "thumb": r.get("thumbnail") or img,
                "title": (r.get("title") or "").strip(),
                "page": r.get("url") or "",
                "source": r.get("source") or "",
                "width": r.get("width"),
                "height": r.get("height"),
            }
            score = _relevance(item, kws)
            if score * len(kws or [1]) >= need or not kws:
                candidates.append((score, len(candidates), item))
        candidates.sort(key=lambda c: (-c[0], c[1]))  # mais relevantes primeiro, mantendo a ordem do buscador
        out["images"] = [c[2] for c in candidates[:max_images]]
        out["image_note"] = f"{len(out['images'])} imagem(ns) relevante(s) para \"{query}\""
    except Exception as e:
        out["errors"].append(f"imagens: {e}")

    return out


def format_for_prompt(query: str, results: list[dict]) -> str:
    """Monta o bloco de contexto que vai junto com a pergunta."""
    if not results:
        return f'[Busca na web por "{query}" não retornou resultados.]'
    lines = [f'[Resultados de uma busca na web por "{query}". Use-os para '
             "responder e cite as fontes pelo número, ex: [1].]"]
    for i, r in enumerate(results, 1):
        lines.append(f"[{i}] {r['title']}\n{r['url']}\n{r['snippet']}")
    return "\n\n".join(lines)
