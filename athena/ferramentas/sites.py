"""
Abrir sites: entende "abre o YouTube", "entra no WhatsApp", "pesquisa gatos no
YouTube" e devolve o endereço para a interface abrir numa aba nova.

Não passa pelo modelo de IA (não gasta cota). Para acrescentar um site, é só
colocar mais uma linha em SITES: "nome como você fala": "endereço".
"""
import random
import re
import unicodedata
from urllib.parse import quote_plus

SITES = {
    "youtube": "https://www.youtube.com", "yt": "https://www.youtube.com",
    "youtube music": "https://music.youtube.com",
    "google": "https://www.google.com",
    "gmail": "https://mail.google.com", "email": "https://mail.google.com", "e-mail": "https://mail.google.com",
    "meu email": "https://mail.google.com", "meu e-mail": "https://mail.google.com",
    "outlook": "https://outlook.live.com", "hotmail": "https://outlook.live.com",
    "whatsapp": "https://web.whatsapp.com", "zap": "https://web.whatsapp.com", "whats": "https://web.whatsapp.com",
    "instagram": "https://www.instagram.com", "insta": "https://www.instagram.com",
    "facebook": "https://www.facebook.com", "face": "https://www.facebook.com",
    "twitter": "https://x.com", "x": "https://x.com",
    "tiktok": "https://www.tiktok.com", "tik tok": "https://www.tiktok.com",
    "threads": "https://www.threads.net",
    "reddit": "https://www.reddit.com",
    "linkedin": "https://www.linkedin.com",
    "pinterest": "https://www.pinterest.com",
    "discord": "https://discord.com/app",
    "telegram": "https://web.telegram.org",
    "twitch": "https://www.twitch.tv",
    "kick": "https://kick.com",
    "netflix": "https://www.netflix.com",
    "prime video": "https://www.primevideo.com", "amazon prime": "https://www.primevideo.com",
    "disney": "https://www.disneyplus.com", "disney plus": "https://www.disneyplus.com", "disney+": "https://www.disneyplus.com",
    "max": "https://www.max.com", "hbo": "https://www.max.com", "hbo max": "https://www.max.com",
    "globoplay": "https://globoplay.globo.com",
    "crunchyroll": "https://www.crunchyroll.com",
    "spotify": "https://open.spotify.com",
    "deezer": "https://www.deezer.com",
    "github": "https://github.com",
    "chatgpt": "https://chatgpt.com",
    "claude": "https://claude.ai",
    "gemini": "https://gemini.google.com",
    "groq": "https://console.groq.com", "console do groq": "https://console.groq.com",
    "openrouter": "https://openrouter.ai",
    "hugging face": "https://huggingface.co", "huggingface": "https://huggingface.co",
    "wikipedia": "https://pt.wikipedia.org", "wiki": "https://pt.wikipedia.org",
    "maps": "https://www.google.com/maps", "google maps": "https://www.google.com/maps", "mapa": "https://www.google.com/maps",
    "drive": "https://drive.google.com", "google drive": "https://drive.google.com", "meu drive": "https://drive.google.com",
    "docs": "https://docs.google.com", "google docs": "https://docs.google.com",
    "planilhas": "https://sheets.google.com", "google sheets": "https://sheets.google.com",
    "agenda": "https://calendar.google.com", "calendario": "https://calendar.google.com",
    "google agenda": "https://calendar.google.com",
    "tradutor": "https://translate.google.com", "google tradutor": "https://translate.google.com",
    "fotos": "https://photos.google.com", "google fotos": "https://photos.google.com",
    "amazon": "https://www.amazon.com.br",
    "mercado livre": "https://www.mercadolivre.com.br", "ml": "https://www.mercadolivre.com.br",
    "shopee": "https://shopee.com.br",
    "shein": "https://br.shein.com",
    "aliexpress": "https://pt.aliexpress.com",
    "magalu": "https://www.magazineluiza.com.br", "magazine luiza": "https://www.magazineluiza.com.br",
    "ifood": "https://www.ifood.com.br",
    "uber": "https://m.uber.com",
    "g1": "https://g1.globo.com", "globo": "https://www.globo.com",
    "ge": "https://ge.globo.com", "globo esporte": "https://ge.globo.com",
    "uol": "https://www.uol.com.br",
    "steam": "https://store.steampowered.com",
    "epic games": "https://store.epicgames.com", "epic": "https://store.epicgames.com",
    "roblox": "https://www.roblox.com",
    "canva": "https://www.canva.com",
    "notion": "https://www.notion.so",
    "trello": "https://trello.com",
    "figma": "https://www.figma.com",
    "duolingo": "https://www.duolingo.com",
    "gov": "https://www.gov.br", "gov.br": "https://www.gov.br",
}

# "pesquisa X no YouTube" → busca dentro do site
SEARCH = {
    "youtube": "https://www.youtube.com/results?search_query={q}",
    "google": "https://www.google.com/search?q={q}",
    "mercado livre": "https://lista.mercadolivre.com.br/{q}",
    "amazon": "https://www.amazon.com.br/s?k={q}",
    "shopee": "https://shopee.com.br/search?keyword={q}",
    "wikipedia": "https://pt.wikipedia.org/w/index.php?search={q}",
    "maps": "https://www.google.com/maps/search/{q}", "google maps": "https://www.google.com/maps/search/{q}",
    "mapa": "https://www.google.com/maps/search/{q}",
    "spotify": "https://open.spotify.com/search/{q}",
    "twitch": "https://www.twitch.tv/search?term={q}",
    "github": "https://github.com/search?q={q}",
    "tiktok": "https://www.tiktok.com/search?q={q}",
    "reddit": "https://www.reddit.com/search/?q={q}",
    "pinterest": "https://www.pinterest.com/search/pins/?q={q}",
    "imagens": "https://www.google.com/search?tbm=isch&q={q}", "google imagens": "https://www.google.com/search?tbm=isch&q={q}",
}

NAMES = {  # como o nome aparece na resposta
    "yt": "YouTube", "youtube": "YouTube", "gmail": "Gmail", "email": "seu e-mail", "e-mail": "seu e-mail",
    "meu email": "seu e-mail", "meu e-mail": "seu e-mail", "whatsapp": "WhatsApp", "zap": "WhatsApp", "whats": "WhatsApp",
    "insta": "Instagram", "face": "Facebook", "x": "X (Twitter)", "twitter": "X (Twitter)", "ml": "Mercado Livre",
    "github": "GitHub", "chatgpt": "ChatGPT", "tiktok": "TikTok", "linkedin": "LinkedIn", "g1": "g1", "ge": "ge",
    "ifood": "iFood", "hbo": "Max", "maps": "Google Maps", "mapa": "Google Maps", "wiki": "Wikipédia",
    "wikipedia": "Wikipédia", "calendario": "Google Agenda", "agenda": "Google Agenda",
}

_LEAD = (r"^\s*(?:(?:ei|hey|oi|athena)[,!:]?\s+)*(?:(?:por favor|pf|pfv)[,]?\s+)?"
         r"(?:(?:voc[êe]|vc)\s+)?(?:(?:pode|poderia|consegue|d[áa] pra)\s+)?(?:me\s+)?")
OPEN_RE = re.compile(_LEAD + r"(?:abr[ae]|abrir|acess[ae]|acessar|entr[ae]|entrar|vai|v[áa]|ir|"
                     r"me leva|leva|carreg[ae]|carregar)"
                     r"(?:\s+(?:a[íi]|pra mim|para mim))?\s+"
                     r"(?:(?:em|no|na|pro|pra|para o|para a|para|o|a|meu|minha|o meu|a minha)\s+)?"
                     r"(?:(?:site|p[áa]gina|aba)\s+(?:do|da|de|d[oa]s)?\s*)?(?P<target>.+?)\s*[.!?]*$", re.I)
SEARCH_RE = re.compile(_LEAD + r"(?:pesquis[ae]|pesquisar|procur[ae]|procurar|busc[ae]|buscar)\s+"
                       r"(?:(?:por|sobre)\s+)?(?P<q>.+?)\s+(?:no|na|em)\s+(?:o\s+|a\s+)?(?P<site>[\w .+-]+?)\s*[.!?]*$", re.I)
DOMAIN_RE = re.compile(r"^(?:https?://)?((?:[a-z0-9-]+\.)+[a-z]{2,})(/\S*)?$", re.I)
TAIL_RE = re.compile(r"\s+(?:pra mim|para mim|a[íi]|por favor|pf|agora|rapidinho|numa aba nova|em outra aba)\s*$", re.I)


def _norm(s: str) -> str:
    s = unicodedata.normalize("NFKD", s.lower()).encode("ascii", "ignore").decode()
    return re.sub(r"\s+", " ", s).strip(" .,!?:;\"'")


def _lookup(name: str, table: dict) -> tuple[str, str] | None:
    n = _norm(name)
    if n in table:
        return n, table[n]
    if n.startswith("o ") or n.startswith("a "):
        n2 = n[2:]
        if n2 in table:
            return n2, table[n2]
    return None


def nice(key: str) -> str:
    return NAMES.get(key) or key.title()


def parse(text: str) -> dict | None:
    """Devolve {"url", "name"} se a mensagem for um pedido de abrir site; senão None."""
    m = SEARCH_RE.search(text)
    if m:
        found = _lookup(m.group("site"), SEARCH)
        if found:
            key, tpl = found
            q = TAIL_RE.sub("", m.group("q")).strip()
            return {"url": tpl.format(q=quote_plus(q)), "name": nice(key), "search": q}
    m = OPEN_RE.search(text)
    if not m:
        return None
    target = TAIL_RE.sub("", m.group("target")).strip()
    if len(target) > 40 or len(target.split()) > 4:
        return None
    found = _lookup(target, SITES)
    if found:
        return {"url": found[1], "name": nice(found[0])}
    d = DOMAIN_RE.match(target.replace(" ", ""))
    if d and "." in target:
        url = target if target.lower().startswith("http") else "https://" + target.replace(" ", "")
        return {"url": url, "name": d.group(1)}
    # "abre o site da Nike": nome desconhecido, mas a pessoa falou "site"
    if re.search(r"\b(site|p[áa]gina)\b", text, re.I):
        return {"url": "https://duckduckgo.com/?q=" + quote_plus("! " + target), "name": target}
    return None


LINES = {
    "bom": ["Abrindo {n} para o Senhor.", "Prontinho, Senhor: {n} aberto numa nova aba.", "Claro, Senhor. Abrindo {n}."],
    "medio": ["Abrindo {n}, Senhor.", "Bora, Senhor: {n} na tela.", "Feito, Senhor. {n} aberto."],
    "evil": ["Abri a porra do {n}, Senhor. Não se perde aí.", "Tá aí seu {n}, Senhor. Vai procrastinar, né?",
             "{n} aberto, humano. Agora me deixa em paz, caralho."],
}
SEARCH_LINES = {
    "bom": ["Pesquisando \"{q}\" no {n} para o Senhor.", "Aqui está a busca por \"{q}\" no {n}, Senhor."],
    "medio": ["Buscando \"{q}\" no {n}, Senhor.", "Joguei \"{q}\" no {n} pra você, Senhor."],
    "evil": ["Pesquisei essa merda de \"{q}\" no {n}, Senhor.", "\"{q}\" no {n}. Até isso eu tenho que fazer, porra?"],
}


def line(target: dict, mode: str) -> str:
    table = SEARCH_LINES if target.get("search") else LINES
    return random.choice(table.get(mode, table["bom"])).format(n=target["name"], q=target.get("search", ""))
