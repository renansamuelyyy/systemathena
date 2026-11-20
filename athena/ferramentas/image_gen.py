"""
Geração de imagens: primeiro pelos Spaces gratuitos da Hugging Face (Z-Image Turbo,
FLUX e Qwen-Image, ver hf_spaces.py; o preferido é escolhido nas Configurações); se eles estiverem lotados ou sem cota, pelo Pollinations
(image.pollinations.ai). Nenhum dos dois exige chave.

Como funciona:
1. detect() percebe quando a mensagem pede para criar/gerar/desenhar uma imagem;
2. o modelo de linguagem escreve uma descrição detalhada em inglês numa linha
   [[IMAGEM: ...]] no fim da resposta (instruction() pede isso);
3. extract() tira essa linha da resposta e monta o endereço /api/image da
   própria Athena; quando o navegador abre esse endereço, generate() produz a
   imagem (Hugging Face → Pollinations) e guarda as últimas na memória.

Limites do Pollinations sem chave: cerca de uma imagem a cada 15 segundos, e
as imagens podem vir com uma pequena marca d'água.
"""
import random
import re
import threading
from collections import OrderedDict
from urllib.parse import quote, urlencode

import requests

import hf_spaces

BASE = "https://image.pollinations.ai/prompt/"

INTENT_RE = re.compile(
    r"(\b(cri[ae]r?|ger[ae]r?|fa[çz]a|fazer|fa[zç]|desenh[ae]r?|imagin[ae]r?|produz[ai]r?|mont[ae]r?|"
    r"pint[ae]r?|ilustr[ae]r?|render[ie]z[ae]r?|create|generate|draw|make)\b"
    r".{0,40}?\b(imagem|imagens|fotos?|desenhos?|ilustra\w*|artes?|wallpapers?|papel de parede|logos?|logotipo|"
    r"pinturas?|retratos?|p[ôo]ster|avatar|figuras?|image|picture|drawing)\b)"
    r"|^\s*desenh[ae]\b",
    re.I)
TAG_RE = re.compile(r"\[\[\s*IMA?GEM\s*:\s*(.+?)\s*\]\]", re.I | re.S)

WIDE_RE = re.compile(r"wallpaper|papel de parede|paisage\w*|banner|capa|panor[âa]mic\w*|16:9|horizontal|desktop|youtube", re.I)
TALL_RE = re.compile(r"retrato|celular|vertical|story|stories|9:16|p[ôo]ster|tela de bloqueio", re.I)


QUESTION_RE = re.compile(r"^\s*(como|onde|qual|quais|por ?que|o que|quanto)\b", re.I)


# "faz um PDF com imagens", "cria um logo em SVG", "monta uma apresentação com fotos": é um ARQUIVO, não uma imagem gerada
ARQUIVO_RE = re.compile(r"\b(svg|pdf|docx|word|planilha|excel|xlsx|csv|pptx|powerpoint|slides?|apresenta[çc][ãa]o|html|zip|"
                        r"arquivo|documento|p[áa]gina web|site)\b", re.I)


def detect(text: str) -> bool:
    # "como criar uma imagem no Canva?" é uma pergunta, não um pedido de imagem
    return bool(INTENT_RE.search(text)) and not QUESTION_RE.search(text) and not ARQUIVO_RE.search(text)


def instruction() -> str:
    return ("\n\n[Instrução da interface: o usuário pediu para gerar uma imagem e a interface consegue "
            "gerá-la. Responda com 1 ou 2 frases curtas, no seu tom de personalidade, dizendo o que vai "
            "criar, e termine com uma linha separada exatamente neste formato:\n"
            "[[IMAGEM: descrição detalhada da imagem em inglês, com assunto, estilo, iluminação, cores e "
            "composição]]\nNão diga que não consegue gerar imagens.]")


def size_for(text: str) -> tuple[int, int]:
    if WIDE_RE.search(text):
        return 1280, 720
    if TALL_RE.search(text):
        return 768, 1152
    return 1024, 1024


def build(prompt: str, user_text: str) -> dict:
    w, h = size_for(user_text)
    seed = random.randint(1, 2_000_000_000)
    prompt = " ".join(prompt.split())[:900]
    url = "/api/image?" + urlencode({"prompt": prompt, "w": w, "h": h, "seed": seed})
    return {"src": url, "prompt": prompt, "width": w, "height": h, "seed": seed}


def pollinations_url(prompt: str, w: int, h: int, seed: int) -> str:
    return f"{BASE}{quote(prompt, safe='')}?width={w}&height={h}&seed={seed}&nologo=true&model=flux"


# ---------------------------------------------------------------- o gerador preferido (Configurações → Imagens)
def _arq() -> str:
    import caminhos
    return caminhos.dados("imagens.json")


def preferido() -> str:
    import json
    try:
        with open(_arq(), encoding="utf-8") as f:
            g = json.load(f).get("gerador", "auto")
        return g if g in hf_spaces.GERADORES or g == "auto" else "auto"
    except (OSError, ValueError):
        return "auto"


def ajustar(gerador: str) -> str:
    import json
    import os
    g = gerador if gerador in hf_spaces.GERADORES or gerador == "auto" else "auto"
    os.makedirs(os.path.dirname(_arq()), exist_ok=True)
    with open(_arq(), "w", encoding="utf-8") as f:
        json.dump({"gerador": g}, f)
    return g


def opcoes() -> list[dict]:
    return [{"id": "auto", "nome": "Automático", "desc": "Z-Image Turbo primeiro; se ele estiver lotado ou sem cota, FLUX e Qwen-Image."}] + \
           [{"id": k, **v} for k, v in hf_spaces.GERADORES.items()]


# ---------------------------------------------------------------- geração
_cache: "OrderedDict[tuple, tuple]" = OrderedDict()   # últimas imagens (abrir/salvar não gera de novo)
_locks: dict[tuple, threading.Lock] = {}
_guard = threading.Lock()
CACHE_SIZE = 12


def generate(prompt: str, w: int, h: int, seed: int) -> dict:
    """Gera a imagem. Devolve {"data", "mime", "source", "notes"}; erro se tudo falhar."""
    key = (prompt, w, h, seed)
    with _guard:
        if key in _cache:
            _cache.move_to_end(key)
            return _cache[key]
        lock = _locks.setdefault(key, threading.Lock())
    with lock:   # dois pedidos iguais ao mesmo tempo geram uma vez só
        if key in _cache:
            return _cache[key]
        notes = []
        result = None
        if hf_spaces.enabled():
            try:
                pref = preferido()
                data, mime, space, notes = hf_spaces.generate(prompt, w, h, seed, "" if pref == "auto" else pref)
                result = {"data": data, "mime": mime, "source": f"HUGGING FACE // {space}", "notes": notes}
            except hf_spaces.SpaceError as e:
                notes = str(e).split("; ")
        if result is None:
            r = requests.get(pollinations_url(prompt, w, h, seed), timeout=120)
            if not r.ok or not r.headers.get("Content-Type", "").startswith("image/"):
                raise RuntimeError("; ".join(notes + [f"Pollinations: HTTP {r.status_code} (limite de ~1 imagem a cada 15 s)"]))
            result = {"data": r.content, "mime": r.headers["Content-Type"].split(";")[0],
                      "source": "POLLINATIONS // FLUX", "notes": notes}
        with _guard:
            _cache[key] = result
            while len(_cache) > CACHE_SIZE:
                _cache.popitem(last=False)
            _locks.pop(key, None)
        return result


def extract(reply: str, user_text: str) -> tuple[str, dict]:
    """Tira a linha [[IMAGEM: ...]] da resposta e devolve (resposta_limpa, imagem)."""
    m = TAG_RE.search(reply)
    if m:
        prompt = m.group(1)
        clean = (reply[:m.start()] + reply[m.end():]).strip()
    else:
        # o modelo não seguiu o formato: usa o próprio pedido como descrição
        prompt = INTENT_RE.sub(" ", user_text).strip(" ,.:;-")
        prompt = re.sub(r"^(de|do|da|dos|das|um|uma|com)\s+", "", prompt, flags=re.I) or user_text
        clean = reply.strip()
    return clean, build(prompt, user_text)
