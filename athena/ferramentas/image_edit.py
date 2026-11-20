"""
Edição de fotos pelo Space gratuito da Hugging Face
"prithivMLmods/Qwen-Image-Edit-2509-LoRAs-Fast" (Qwen Image Edit + 11 estilos LoRA).

Como funciona:
1. A foto chega de três jeitos: pelo painel de edição (o Senhor escolhe o estilo), pelo chat
   ("deixa essa foto estilo anime": a IA escolhe o estilo e escreve a instrução) ou de outra
   edição/da galeria ("editar de novo").
2. criar() guarda a foto e começa a edição NA HORA, em segundo plano. A página acompanha por
   /api/edicao/<id> (fila, passos, erro) e busca o resultado quando fica pronto.
3. O Space novo tem a função "edit_image" (foto em base64 → foto em base64). Se um dia ele voltar
   ao formato antigo (upload + "infer"), o caminho antigo continua aqui.

Modo Evil: todos os estilos. Outros modos: só "Melhorar nitidez" e "Ampliar 2K".

Cota: usa o tempo diário de GPU gratuita da Hugging Face (o mesmo da geração de imagens).
Com HF_TOKEN no .env a cota é a da conta do Senhor (maior).
"""
import base64
import io
import json
import os
import random
import re
import struct
import threading
import time
import uuid
from collections import OrderedDict

import requests

import hf_spaces

DEFAULT_SPACE = "prithivMLmods/Qwen-Image-Edit-2509-LoRAs-Fast"

# ---------------------------------------------------------------- os estilos
# id = nome do LoRA no Space · livre = vale fora do modo Evil · prompt = instrução padrão (em inglês)
ESTILOS = [
    {"id": "Photo-to-Anime", "nome": "Anime", "desc": "Vira desenho no estilo anime",
     "prompt": "Transform into anime."},
    {"id": "Multiple-Angles", "nome": "Outro ângulo", "desc": "Gira a câmera e mostra a cena de outro lado",
     "prompt": "Rotate the camera 45 degrees to the left."},
    {"id": "Light-Restoration", "nome": "Restaurar luz", "desc": "Tira sombras e clareia foto escura",
     "prompt": "Remove shadows and relight the image using soft lighting."},
    {"id": "Relight", "nome": "Nova iluminação", "desc": "Troca a luz da cena: pôr do sol, neon, estúdio",
     "prompt": "Relight the image with soft, warm natural window light."},
    {"id": "Multi-Angle-Lighting", "nome": "Luz direcional", "desc": "Escolhe de que lado vem a luz",
     "prompt": "Light source from the left side."},
    {"id": "Edit-Skin", "nome": "Pele", "desc": "Pele com textura nítida e natural",
     "prompt": "Make the skin details more prominent and natural, with realistic texture."},
    {"id": "Next-Scene", "nome": "Próxima cena", "desc": "Continua a foto como a cena seguinte de um filme",
     "prompt": "Next Scene: the camera pulls back to reveal the wider surroundings."},
    {"id": "Flat-Log", "nome": "Cor de cinema", "desc": "Cor neutra (log) para tratar depois",
     "prompt": "Convert to a flat log color profile with low contrast and desaturated colors."},
    {"id": "Upscale-Image", "nome": "Melhorar nitidez", "desc": "Mais detalhe, menos borrão", "livre": True,
     "prompt": "Upscale the image and enhance the fine details."},
    {"id": "Upscale2K", "nome": "Ampliar 2K", "desc": "Mais resolução e definição", "livre": True,
     "prompt": "Upscale this picture to 2K resolution."},
    {"id": "Dotted-Illustration", "nome": "Pontilhado", "desc": "Vira ilustração feita de pontinhos",
     "prompt": "Transform into a dotted illustration."},
]
_POR_ID = {e["id"]: e for e in ESTILOS}
PADRAO = "Photo-to-Anime"

# Pedidos de edição (só valem com imagem anexada)
EDIT_RE = re.compile(
    r"\b(edit[ae]r?|edi[çc][ãa]o|transform[ae]r?|deix[ae]r?|mud[ae]r?|troc[ae]r?|convert[ae]r?|vir[ae]r?|"
    r"coloc[ae]r?|adicion[ae]r?|bot[ae]r?|p[õo]e|tir[ae]r?|remov[ae]r?|apag[ae]r?|melhor[ae]r?|aument[ae]r?|amplia\w*|"
    r"restaur[ae]r?|ilumin[ae]r?|clarei[ae]r?|clare[ae]r?|escurec[ae]r?|recolor\w*|pint[ae]r?|redesenh[ae]r?|"
    r"refa[zç]a?|fa[zç]a?\s+(?:ela|ele|isso|essa|esse|a foto|a imagem)|"
    r"anime|upscale|realista|outro [âa]ngulo|[âa]ngulo diferente|estilo|nitidez|n[íi]tid[ao]|2k)\b",
    re.I)
QUESTION_RE = re.compile(r"^\s*(o que|oq|qual|quais|quem|onde|quando|quanto|por ?qu[eê]|descrev\w*|analis\w*|"
                         r"explica\w*|l[êe]|leia|traduz\w*|me diz|me diga|isso [ée])\b", re.I)
TAG_RE = re.compile(r"\[\[\s*EDITAR\s*:\s*(.+?)\s*\]\]", re.I | re.S)

# Palavras do pedido → estilo (usado se o modelo não escolher um estilo válido)
STYLE_HINTS = [
    (r"anime|mang[áa]|desenho japon", "Photo-to-Anime"),
    (r"pontilh|dotted|pontinhos", "Dotted-Illustration"),
    (r"pr[óo]xima cena|cena seguinte|next scene", "Next-Scene"),
    (r"de que lado|luz (?:vindo|vinda|da esquerda|da direita|de cima|de tr[áa]s)|dire[çc][ãa]o da luz", "Multi-Angle-Lighting"),
    (r"[âa]ngulo|vis[ãa]o de cima|vista lateral|de lado|girar a c[âa]mera|gira a c[âa]mera", "Multiple-Angles"),
    (r"pele|espinha|rugas?|acne|poros", "Edit-Skin"),
    (r"\b2k\b|alta resolu|mais resolu|amplia", "Upscale2K"),
    (r"upscale|qualidade|nitidez|n[íi]tid|borrad|desfoca|melhora a foto|melhorar a foto", "Upscale-Image"),
    (r"restaur|foto escura|clarei|clarear|tira a sombra|sem sombra", "Light-Restoration"),
    (r"ilumina|luz|relight|p[ôo]r do sol|neon|est[úu]dio", "Relight"),
    (r"\blog\b|cor de cinema|flat|dessatur", "Flat-Log"),
]

LOCKED = {
    "bom": ["Desculpe, Senhor: no modo Bom eu só melhoro a nitidez ou amplio para 2K. Os outros estilos de edição são do modo Evil.",
            "Senhor, aqui no modo Bom dá para melhorar a nitidez ou ampliar para 2K. Para os outros estilos, troque para o Evil."],
    "medio": ["Ih, Senhor: no modo Médio eu só deixo mais nítida ou amplio pra 2K. O resto é coisa do Evil!",
              "Essa edição aí é da minha versão Evil, Senhor. Aqui eu faço nitidez e 2K."],
}


def locked_line(mode: str) -> str:
    return random.choice(LOCKED.get(mode, LOCKED["bom"]))


def detect(text: str) -> bool:
    return bool(EDIT_RE.search(text)) and not QUESTION_RE.search(text)


def space() -> str:
    return os.environ.get("HF_EDIT_SPACE", "").strip() or DEFAULT_SPACE


def permitido(estilo: str, modo: str) -> bool:
    return modo == "evil" or bool((_POR_ID.get(estilo) or {}).get("livre"))


def nome(estilo: str) -> str:
    return (_POR_ID.get(estilo) or {}).get("nome") or estilo or "padrão"


def estilo_do_texto(texto: str) -> str | None:
    for rx, key in STYLE_HINTS:
        if re.search(rx, texto or "", re.I):
            return key
    return None


# ---------------------------------------------------------------- o que o Space oferece hoje
_cfg = {"v": None, "ate": 0.0}


def _loras_do_space() -> list[str]:
    """A lista de estilos que o Space anuncia em /api/config (cache de 1 h; vazia se não der para ler)."""
    if _cfg["v"] is not None and time.time() < _cfg["ate"]:
        return _cfg["v"]
    out: list[str] = []
    try:
        r = requests.get(hf_spaces._host(space()) + "/api/config", headers=hf_spaces._headers(), timeout=10)
        if r.ok:
            for x in (r.json() or {}).get("loras") or []:
                n = x if isinstance(x, str) else (x.get("name") or x.get("id") or x.get("value")) if isinstance(x, dict) else None
                if n:
                    out.append(str(n))
    except (requests.RequestException, ValueError):
        pass
    _cfg.update(v=out, ate=time.time() + (3600 if out else 300))
    return out


def catalogo(modo: str) -> list[dict]:
    """Os estilos para o painel: os conhecidos (com nome em português) e os que o Space tiver a mais."""
    lista = [dict(e) for e in ESTILOS]
    for extra in _loras_do_space():
        if extra not in _POR_ID:
            lista.append({"id": extra, "nome": extra.replace("-", " "), "desc": "Estilo novo do editor",
                          "prompt": "Apply the " + extra.replace("-", " ") + " style."})
    for e in lista:
        e["bloqueado"] = not permitido(e["id"], modo)
        e["livre"] = bool(e.get("livre"))
    return lista


def styles() -> list[str]:
    return [e["id"] for e in ESTILOS] + [x for x in _loras_do_space() if x not in _POR_ID]


def pick_style(chosen: str, user_text: str, modo: str = "evil") -> str:
    """Valida o estilo escolhido pela IA; se for inválido (ou proibido no modo), deduz pelas palavras do pedido."""
    norm = lambda s: re.sub(r"[^a-z0-9]", "", (s or "").lower())
    opts = styles()
    for o in opts:
        if chosen and norm(o) == norm(chosen) and permitido(o, modo):
            return o
    pista = estilo_do_texto(user_text)
    if pista and permitido(pista, modo):
        return pista
    return PADRAO if modo == "evil" else "Upscale-Image"


def instruction(modo: str = "evil") -> str:
    opts = [e for e in ESTILOS if permitido(e["id"], modo)]
    lista = "; ".join(f"{e['id']} ({e['desc'].lower()})" for e in opts)
    return ("\n\n[Instrução da interface: o usuário anexou uma foto e pediu para editá-la; a interface faz a "
            "edição com um modelo de imagem (você não vê a foto e não precisa vê-la). Responda com 1 ou 2 frases "
            "curtas, no seu tom de personalidade, dizendo o que vai fazer, e termine com uma linha separada "
            "exatamente neste formato:\n[[EDITAR: instrução curta e literal em inglês com SÓ a mudança que o usuário pediu (sem acrescentar nada) | estilo]]\n"
            f"Estilos disponíveis (escolha exatamente um, pelo id): {lista}\n"
            "Não diga que não consegue editar imagens e não diga que já editou: a edição começa agora.]")


# Estilos que mudam a imagem inteira de propósito (desenho, câmera, cena): a trava só pede para manter o conteúdo.
_GLOBAIS = {"Photo-to-Anime", "Dotted-Illustration", "Multiple-Angles", "Next-Scene", "Flat-Log"}
TRAVA_LOCAL = " Change nothing else: keep the rest of the image exactly as it is."
TRAVA_GLOBAL = " Keep the same people, objects and composition."


def trava(prompt: str, estilo: str, pediu: bool = True) -> str:
    """Acrescenta 'o resto continua igual'. Quando o Senhor escreveu o que quer mudar, vale SÓ isso, em qualquer estilo.
    A trava mais solta (mesmas pessoas e composição) fica só para quando ele escolhe um estilo de imagem inteira
    (Anime, Pontilhado…) sem escrever nada: aí mudar o desenho todo É o pedido."""
    p = " ".join((prompt or "").split()).rstrip(".") + "."
    if re.search(r"keep (?:everything|the rest|all else|the same)|unchanged|change nothing else", p, re.I):
        return p
    return p + (TRAVA_GLOBAL if (estilo in _GLOBAIS and not pediu) else TRAVA_LOCAL)


def extract(reply: str, user_text: str, modo: str = "evil") -> tuple[str, str, str]:
    """Tira a linha [[EDITAR: ...]] da resposta. Devolve (resposta_limpa, instrução, estilo)."""
    m = TAG_RE.search(reply)
    if m:
        body = m.group(1)
        prompt, _, chosen = body.partition("|")
        clean = (reply[:m.start()] + reply[m.end():]).strip()
    else:
        prompt, chosen, clean = "", "", reply.strip()
    estilo = pick_style(chosen.strip(), user_text + " " + chosen, modo)
    prompt = " ".join(prompt.split())[:600] or _POR_ID.get(estilo, {}).get("prompt") or user_text
    # pelo chat o Senhor sempre escreve o pedido; só "deixa estilo anime" (nada além do estilo) é pedido de imagem inteira
    so_estilo = bool(re.fullmatch(r"\W*(?:deix\w*|transform\w*|coloc\w*|faz\w*|p[õo]e|vir\w*)?\s*(?:essa|esta|a)?\s*(?:foto|imagem)?\s*(?:em|no|num|de|estilo|tipo|como)*\s*"
                                 r"(?:estilo\s+)?(?:anime|mang[áa]|desenho|pontilh\w*|ilustra\w*)\W*", user_text or "", re.I))
    return clean, trava(prompt, estilo, pediu=not so_estilo), estilo


# ---------------------------------------------------------------- tamanho da foto
def image_size(data: bytes) -> tuple[int, int]:
    """Lê largura e altura do cabeçalho (PNG, JPEG, GIF, WebP) sem bibliotecas extras."""
    try:
        if data[:8] == b"\x89PNG\r\n\x1a\n":
            return struct.unpack(">II", data[16:24])
        if data[:6] in (b"GIF87a", b"GIF89a"):
            return struct.unpack("<HH", data[6:10])
        if data[:4] == b"RIFF" and data[8:12] == b"WEBP":
            kind = data[12:16]
            if kind == b"VP8X":
                return 1 + int.from_bytes(data[24:27], "little"), 1 + int.from_bytes(data[27:30], "little")
            if kind == b"VP8 ":
                w, h = struct.unpack("<HH", data[26:30])
                return w & 0x3FFF, h & 0x3FFF
            if kind == b"VP8L":
                b = data[21:25]
                return 1 + (((b[1] & 0x3F) << 8) | b[0]), 1 + (((b[3] & 0xF) << 10) | (b[2] << 2) | ((b[1] & 0xC0) >> 6))
        if data[:2] == b"\xff\xd8":
            i = 2
            while i < len(data) - 9:
                if data[i] != 0xFF:
                    i += 1
                    continue
                marker = data[i + 1]
                if marker in (0xC0, 0xC1, 0xC2, 0xC3, 0xC5, 0xC6, 0xC7, 0xC9, 0xCA, 0xCB, 0xCD, 0xCE, 0xCF):
                    h, w = struct.unpack(">HH", data[i + 5:i + 9])
                    return w, h
                i += 2 + struct.unpack(">H", data[i + 2:i + 4])[0]
    except (struct.error, IndexError):
        pass
    return 1024, 1024


ENVIO_MAX = 1536    # o editor trabalha com o lado maior em 1024: mandar mais que isso só gasta internet


def _prepara(data: bytes, mime: str) -> tuple[bytes, str]:
    """Foto grande demais (celular manda 4000 px / 8 MB) é reduzida antes de subir. Sem Pillow, vai como está."""
    w, h = image_size(data)
    if max(w, h) <= ENVIO_MAX and len(data) <= 3_000_000 and mime in ("image/png", "image/jpeg", "image/webp"):
        return data, mime
    try:
        from PIL import Image, ImageOps
        im = ImageOps.exif_transpose(Image.open(io.BytesIO(data)))
        im.thumbnail((ENVIO_MAX, ENVIO_MAX))
        if im.mode not in ("RGB", "L"):
            fundo = Image.new("RGB", im.size, (255, 255, 255))
            fundo.paste(im, mask=im.convert("RGBA").split()[-1])
            im = fundo
        b = io.BytesIO()
        im.convert("RGB").save(b, "JPEG", quality=93)
        return b.getvalue(), "image/jpeg"
    except Exception:
        return data, mime


# ---------------------------------------------------------------- chamada ao Space
def _args_novo(ps: list, data_url: str, prompt: str, estilo: str, seed: int) -> list:
    """Parâmetros da função edit_image, pelo nome (a ordem vem do próprio Space)."""
    out = []
    for p in ps:
        n = str(p.get("parameter_name") or p.get("label") or "").lower()
        if "image" in n:
            out.append(data_url)
        elif "prompt" in n:
            out.append(prompt)
        elif "lora" in n or "style" in n or "adapter" in n or "estilo" in n:
            out.append(estilo)
        elif "random" in n:
            out.append(False)
        elif "seed" in n:
            out.append(seed)
        elif "guidance" in n or "cfg" in n:
            out.append(p.get("parameter_default") if p.get("parameter_has_default") else 1.0)
        elif "step" in n:
            out.append(p.get("parameter_default") if p.get("parameter_has_default") else 4)
        else:
            out.append(p.get("parameter_default") if p.get("parameter_has_default") else None)
    return out


def _resultado(out, base: str) -> tuple[bytes, str, int | None]:
    first = out[0] if isinstance(out, list) and out else out
    if isinstance(first, str) and first.strip().startswith("{"):
        try:
            first = json.loads(first)
        except ValueError:
            pass
    seed = first.get("seed") if isinstance(first, dict) else None
    data, mime = hf_spaces._download(base, first)
    return data, mime, seed


IMAGE_INPUTS = ("Image", "Gallery", "ImageEditor", "Imageeditor", "ImageSlider", "Imageslider")


def _legado(base: str, d: dict | None, data: bytes, mime: str, prompt: str, estilo: str, seed: int, prog, cancel):
    """O formato antigo do Space (Gradio Blocks: upload do arquivo + função "infer")."""
    if not d:
        raise hf_spaces.SpaceError("não consegui ler a API do Space (fora do ar ou dormindo)")
    best = None
    for name, ep in (d.get("named_endpoints") or {}).items():
        params = ep.get("parameters") or []
        if any(p.get("component") in IMAGE_INPUTS for p in params):
            score = (name.strip("/") == "infer") * 10 + len(params)
            if not best or score > best[0]:
                best = (score, name.strip("/"), params, ep.get("returns") or [])
    if not best:
        raise hf_spaces.SpaceError("o Space não tem uma função que recebe imagem")
    _, fn, params, returns = best
    ext = {"image/png": "png", "image/jpeg": "jpg", "image/webp": "webp"}.get(mime, "png")
    path = None
    for p in ("/gradio_api/upload", "/upload"):
        r = requests.post(base + p, files={"files": (f"foto.{ext}", data, mime)}, headers=hf_spaces._headers(), timeout=60)
        if r.status_code == 404:
            continue
        if not r.ok:
            raise hf_spaces.SpaceError(f"upload recusado (HTTP {r.status_code})")
        path = r.json()[0]
        break
    if not path:
        raise hf_spaces.SpaceError("o Space não aceita upload")
    fd = {"path": path, "meta": {"_type": "gradio.FileData"}}
    args = []
    for p in params:
        comp = p.get("component")
        n = (p.get("parameter_name") or p.get("label") or "").lower()
        default = p.get("parameter_default") if p.get("parameter_has_default") else p.get("example_input")
        if comp == "Image":
            args.append(fd)
        elif comp == "Gallery":
            args.append([{"image": fd, "caption": None}])
        elif comp in ("ImageEditor", "Imageeditor"):
            args.append({"background": fd, "layers": [], "composite": fd})
        elif comp in ("ImageSlider", "Imageslider"):
            args.append([fd, fd])
        elif comp in ("Dropdown", "Radio"):
            args.append(estilo or default)
        elif comp in ("Textbox", "Text") or "prompt" in n:
            args.append(prompt)
        elif "randomize" in n:
            args.append(False)
        elif "seed" in n:
            args.append(seed)
        else:
            args.append(default)
    out = hf_spaces.chamar(base, fn, args, prog, cancel)
    first = out[0] if out else None
    ret = str((returns[0] or {}).get("component") if returns else "")
    if "slider" in ret.lower() and isinstance(first, (list, tuple)) and len(first) == 2:
        first = first[1]
    data2, mime2 = hf_spaces._download(base, first)
    return data2, mime2, None


def _editar(data: bytes, mime: str, prompt: str, estilo: str, seed: int, prog, cancel) -> tuple[bytes, str, int | None]:
    base = hf_spaces._host(space())
    d = hf_spaces.info(base)
    eps = (d or {}).get("named_endpoints") or {}
    novo = eps.get("/edit_image") or eps.get("edit_image")
    if novo or not d:
        envio, tipo = _prepara(data, mime)
        data_url = f"data:{tipo};base64," + base64.b64encode(envio).decode()
        ps = (novo or {}).get("parameters") or [{"parameter_name": n} for n in
                                                 ("image_b64", "prompt", "lora_adapter", "seed", "randomize_seed", "guidance_scale", "steps")]
        try:
            out = hf_spaces.chamar(base, "edit_image", _args_novo(ps, data_url, prompt, estilo, seed), prog, cancel)
            return _resultado(out, base)
        except hf_spaces.SpaceError as e:
            if novo or "não encontrada" not in str(e):
                raise
            d = hf_spaces.info(base)    # sem a função nova: tenta o formato antigo
    return _legado(base, d, data, mime, prompt, estilo, seed, prog, cancel)


# ---------------------------------------------------------------- as edições (rodam em segundo plano)
_jobs: "OrderedDict[str, dict]" = OrderedDict()
_guard = threading.Lock()
MAX_JOBS = 24
ao_pronto = None          # web_ui pendura aqui o "salvar na galeria"
escritor = None           # web_ui pendura aqui quem traduz o pedido do Senhor para a instrução em inglês


def _publico(j: dict) -> dict:
    e = j["estado"]
    agora = e.get("fim") or time.time()
    return {"id": j["id"], "fase": e["fase"], "pos": e.get("pos"), "tamanho": e.get("tamanho"), "eta": e.get("eta"),
            "passo": e.get("passo"), "total": e.get("total"), "erro": e.get("erro"), "fonte": e.get("fonte", ""),
            "decorrido": round(agora - j["criada"], 1), "estilo": j["estilo"], "estilo_nome": nome(j["estilo"]),
            "prompt": j["prompt"], "pedido": j["pedido"], "w": j["w"], "h": j["h"], "rw": j.get("rw"), "rh": j.get("rh"),
            "seed": j.get("seed_final") or j["seed"], "galeria": j.get("galeria"), "de": j.get("de")}


def criar(data: bytes, mime: str, estilo: str, prompt: str = "", pedido: str = "", modo: str = "evil",
          anon: bool = False, de: str | None = None) -> dict:
    """Começa uma edição agora (em segundo plano). Devolve o item que a página mostra."""
    w, h = image_size(data)
    jid = uuid.uuid4().hex[:12]
    j = {"id": jid, "data": data, "mime": mime, "w": w, "h": h, "estilo": estilo, "prompt": prompt, "pedido": pedido,
         "modo": modo, "anon": anon, "de": de, "seed": random.randint(1, 2_147_483_646), "criada": time.time(),
         "cancelar": False, "estado": {"fase": "preparando"}, "res": None}
    with _guard:
        _jobs[jid] = j
        while len(_jobs) > MAX_JOBS:
            _jobs.popitem(last=False)
    threading.Thread(target=_rodar, args=(j,), daemon=True).start()
    return item(jid)


def item(jid: str) -> dict:
    j = _jobs[jid]
    return {"kind": "edit", "job": jid, "src": f"/api/edicao/{jid}/imagem", "original": f"/api/edicao/{jid}/original",
            "prompt": j["prompt"] or j["pedido"], "pedido": j["pedido"], "style": j["estilo"], "estilo_nome": nome(j["estilo"]),
            "width": j["w"], "height": j["h"], "seed": j["seed"]}


def _rodar(j: dict) -> None:
    e = j["estado"]
    try:
        if not j["prompt"]:
            e.update(fase="preparando", nota="escrevendo a instrução")
            base = (_POR_ID.get(j["estilo"]) or {}).get("prompt") or "Apply the selected style."
            texto = ""
            if j["pedido"] and escritor:
                try:
                    texto = escritor(j["estilo"], base, j["pedido"], j["modo"], j["anon"]) or ""
                except Exception as ex:
                    print(f"[edição] instrução: {ex}")
            # com pedido: vai SÓ o pedido do Senhor (traduzido ao pé da letra); sem pedido: a instrução padrão do estilo.
            # E sempre a trava "o resto fica igual" — é o que impede o editor de redesenhar o cenário.
            j["prompt"] = (texto.strip() or j["pedido"].strip()) if j["pedido"] else base
            j["prompt"] = trava(j["prompt"], j["estilo"], pediu=bool(j["pedido"].strip()))
        if j["cancelar"]:
            raise hf_spaces.SpaceError("cancelada")
        e.update(fase="fila")
        t0 = time.time()

        def prog(d):
            fase = {"fila": "fila", "rodando": "editando"}.get(d.get("fase"), e["fase"])
            e.update(fase=fase, **{k: v for k, v in d.items() if k != "fase" and v is not None})

        data, mime, seed = _editar(j["data"], j["mime"], j["prompt"], j["estilo"], j["seed"], prog, lambda: j["cancelar"])
        j["res"] = (data, mime)
        j["rw"], j["rh"] = image_size(data)
        j["seed_final"] = seed
        e.update(fase="pronta", fim=time.time(), fonte=f"HUGGING FACE // QWEN EDIT · {nome(j['estilo'])}".upper(),
                 tempo=round(time.time() - t0, 1))
        if ao_pronto and not j["anon"]:
            try:
                j["galeria"] = ao_pronto(j)
            except Exception as ex:
                print(f"[galeria] não salvou: {ex}")
    except Exception as ex:
        msg = str(ex)
        if isinstance(ex, requests.Timeout):
            msg = "demorou demais (a fila do editor está cheia)"
        elif isinstance(ex, requests.RequestException):
            msg = f"sem conexão com o editor ({type(ex).__name__})"
        elif hf_spaces.QUOTA_RE.search(msg):
            volta = re.search(r"try again in\s*(\d+):(\d+):(\d+)", msg, re.I)
            quando = ""
            if volta:
                h, m = int(volta.group(1)), int(volta.group(2))
                quando = f" · volta em ~{h} h" + (f" {m:02d} min" if h < 3 else "") if h else f" · volta em ~{max(1, m)} min"
            msg = "a cota diária de GPU gratuita da Hugging Face acabou" + quando + (
                "" if hf_spaces._headers() else " (coloque HF_TOKEN no .env para ter mais)")
        elif not isinstance(ex, hf_spaces.SpaceError):
            msg = f"{type(ex).__name__}: {msg}"
        e.update(fase="cancelada" if j["cancelar"] else "falhou", erro=msg[:300], fim=time.time())


def estado(jid: str) -> dict | None:
    j = _jobs.get(jid)
    return _publico(j) if j else None


def cancelar(jid: str) -> bool:
    j = _jobs.get(jid)
    if not j or j["estado"]["fase"] in ("pronta", "falhou", "cancelada"):
        return False
    j["cancelar"] = True
    return True


def imagem(jid: str, qual: str = "resultado") -> tuple[bytes, str] | None:
    j = _jobs.get(jid)
    if not j:
        return None
    if qual == "original":
        return j["data"], j["mime"]
    return j["res"]


def fonte(jid: str) -> tuple[bytes, str] | None:
    """A foto que uma edição produziu (para "editar de novo"); se ainda não ficou pronta, a original dela."""
    j = _jobs.get(jid)
    if not j:
        return None
    return j["res"] or (j["data"], j["mime"])


def esperar(jid: str, limite: float = 300) -> dict:
    """Compatível com o endereço antigo /api/edit/<id>: espera a edição acabar e devolve o resultado."""
    j = _jobs.get(jid)
    if not j:
        raise hf_spaces.SpaceError("essa foto não está mais na memória (o servidor foi reiniciado?); anexe de novo")
    t0 = time.time()
    while j["estado"]["fase"] not in ("pronta", "falhou", "cancelada") and time.time() - t0 < limite:
        time.sleep(0.4)
    if j["estado"]["fase"] != "pronta":
        raise hf_spaces.SpaceError(j["estado"].get("erro") or "a edição não terminou")
    data, mime = j["res"]
    return {"data": data, "mime": mime, "source": j["estado"]["fonte"], "notes": []}
