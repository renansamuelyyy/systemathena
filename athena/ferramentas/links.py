"""
Leitura de links: encontra URLs na mensagem do usuário, baixa a página e
extrai o texto principal para o modelo ler e resumir.
"""
import re

import requests
from bs4 import BeautifulSoup

URL_RE = re.compile(r"https?://[^\s<>\"')\]]+")
MAX_LINKS = 3
MAX_CHARS = 15_000
MAX_BYTES = 3 * 1024 * 1024
HEADERS = {
    "User-Agent": "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 "
                  "(KHTML, like Gecko) Chrome/130.0 Safari/537.36",
    "Accept-Language": "pt-BR,pt;q=0.9,en;q=0.8",
}


def find_urls(text: str) -> list[str]:
    seen, out = set(), []
    for u in URL_RE.findall(text):
        u = u.rstrip(".,;:!?")
        if u not in seen:
            seen.add(u)
            out.append(u)
    return out[:MAX_LINKS]


def fetch(url: str) -> dict:
    """Retorna {"url", "title", "text", "truncated"} ou levanta exceção."""
    with requests.get(url, headers=HEADERS, timeout=15, stream=True) as r:
        r.raise_for_status()
        ctype = r.headers.get("Content-Type", "")
        if "html" not in ctype and "text" not in ctype:
            raise ValueError(f"não é uma página de texto ({ctype.split(';')[0] or 'tipo desconhecido'})")
        raw = r.raw.read(MAX_BYTES, decode_content=True)
        encoding = r.encoding or "utf-8"

    if "html" not in ctype:
        text, title = raw.decode(encoding, errors="replace"), url
    else:
        soup = BeautifulSoup(raw, "html.parser", from_encoding=encoding if r.encoding else None)
        title = (soup.title.string or "").strip() if soup.title and soup.title.string else url
        for tag in soup(["script", "style", "noscript", "svg", "nav", "footer", "header",
                         "aside", "form", "iframe", "button"]):
            tag.decompose()
        root = soup.find("article") or soup.find("main") or soup.body or soup
        blocks = []
        for el in root.find_all(["h1", "h2", "h3", "h4", "p", "li", "td", "pre", "blockquote"]):
            t = " ".join(el.get_text(" ", strip=True).split())
            if len(t) > 1 and (el.name != "li" or len(t) > 20):
                blocks.append(("## " + t) if el.name in ("h1", "h2", "h3", "h4") else t)
        text = "\n".join(dict.fromkeys(blocks))  # remove repetidos mantendo a ordem
        if len(text) < 200:  # página sem estrutura clara: pega o texto todo
            text = " ".join(root.get_text(" ", strip=True).split())

    text = text.strip()
    if not text:
        raise ValueError("a página não tem texto legível (pode depender de JavaScript)")
    truncated = len(text) > MAX_CHARS
    return {"url": url, "title": title[:200], "text": text[:MAX_CHARS], "truncated": truncated}


def format_for_prompt(page: dict) -> str:
    note = " (cortado no limite de tamanho)" if page["truncated"] else ""
    return (f"\n\n[Conteúdo do link {page['url']} — título: \"{page['title']}\"{note}. "
            f"Use para responder; se o usuário só mandou o link, resuma a página.]\n"
            f"```\n{page['text']}\n```")
