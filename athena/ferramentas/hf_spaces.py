"""
Geração de imagens pelos Spaces gratuitos da Hugging Face (páginas de
demonstração que rodam Z-Image Turbo, Qwen-Image e FLUX em GPUs "ZeroGPU").

Os parâmetros de cada Space são lidos da própria API dele (/gradio_api/info), então
Spaces diferentes funcionam sem código novo: é só pôr o nome em HF_SPACES.

Como funciona: o servidor da Athena chama a API pública do Gradio de cada
Space da lista, espera a imagem ficar pronta e baixa o arquivo. Se um Space
estiver lotado, fora do ar ou sem cota, tenta o próximo. Se todos falharem,
quem decide o que fazer é o image_gen.py (cai no Pollinations).

Cota: os Spaces com ZeroGPU têm um limite diário de tempo de GPU por pessoa.
Sem chave, o limite é bem pequeno (conta por IP). Com HF_TOKEN no .env (um
token de leitura gratuito, em huggingface.co/settings/tokens), o limite é o
da sua conta, que é maior.
"""
import json
import os
import re
import time

import requests

# Como chamar cada Space conhecido: nome da função e a ordem dos parâmetros.
# Spaces fora desta lista são chamados no formato do FLUX.1-schnell.
PRESETS = {
    "black-forest-labs/FLUX.1-schnell": {
        "fn": "infer",
        "args": lambda p, seed, w, h: [p, seed, False, w, h, 4],
    },
    "black-forest-labs/FLUX.1-dev": {
        "fn": "infer",
        "args": lambda p, seed, w, h: [p, seed, False, w, h, 3.5, 28],
    },
}
DEFAULT_SPACES = "Tongyi-MAI/Z-Image-Turbo,black-forest-labs/FLUX.1-schnell,Qwen/Qwen-Image,black-forest-labs/FLUX.1-dev"

# Os geradores que o Senhor escolhe nas Configurações (o escolhido vai primeiro; os outros ficam de reserva)
GERADORES = {
    "zimage": {"nome": "Z-Image Turbo", "space": "Tongyi-MAI/Z-Image-Turbo",
               "desc": "Alibaba, 2025. Foto realista, texto dentro da imagem e rápido (9 passos)."},
    "qwen": {"nome": "Qwen-Image", "space": "Qwen/Qwen-Image",
             "desc": "Alibaba. Ótimo com texto e cenas complexas; mais lento e gasta mais cota."},
    "flux": {"nome": "FLUX.1", "space": "black-forest-labs/FLUX.1-schnell",
             "desc": "Black Forest Labs. O de sempre: rápido e confiável."},
}
# Ajustes por Space (o resto é lido da própria API do Space)
AJUSTES = {
    "Tongyi-MAI/Z-Image-Turbo": {"steps": 9},
    "Qwen/Qwen-Image": {"steps": 30},     # 50 é o padrão dele: 30 quase não muda a qualidade e gasta bem menos cota
}

QUOTA_RE = re.compile(r"quota|zerogpu|exceeded|gpu limit|too many", re.I)
TIMEOUT = 120          # segundos máximos esperando cada Space
_hosts: dict[str, str] = {}


class SpaceError(Exception):
    pass


def spaces() -> list[str]:
    raw = os.environ.get("HF_SPACES", "").strip() or DEFAULT_SPACES
    return [s.strip() for s in raw.split(",") if s.strip()]


def _headers() -> dict:
    token = os.environ.get("HF_TOKEN", "").strip()
    return {"Authorization": f"Bearer {token}"} if token else {}


def _host(space: str) -> str:
    """Endereço do Space (ex: https://black-forest-labs-flux-1-schnell.hf.space)."""
    if space.startswith("http"):
        return space.rstrip("/")
    if space in _hosts:
        return _hosts[space]
    try:
        r = requests.get(f"https://huggingface.co/api/spaces/{space}/host", headers=_headers(), timeout=10)
        if r.ok and r.json().get("host"):
            _hosts[space] = r.json()["host"].rstrip("/")
            return _hosts[space]
    except (requests.RequestException, ValueError):
        pass
    sub = re.sub(r"[^a-z0-9]+", "-", space.lower()).strip("-")
    return f"https://{sub}.hf.space"


def _read_sse(resp) -> list:
    """Lê o fluxo de eventos do Gradio até 'complete' (ou erro)."""
    event = None
    for raw in resp.iter_lines(decode_unicode=True):
        if raw is None:
            continue
        line = raw.strip()
        if line.startswith("event:"):
            event = line[6:].strip()
        elif line.startswith("data:"):
            data = line[5:].strip()
            if event == "complete":
                return json.loads(data)
            if event == "error":
                msg = data
                try:
                    parsed = json.loads(data)
                    if isinstance(parsed, dict):
                        msg = parsed.get("message") or parsed.get("error") or data
                    elif parsed:
                        msg = str(parsed)
                except ValueError:
                    pass
                if not msg or msg == "null":
                    msg = "o Space recusou o pedido (provavelmente lotado ou sem cota)"
                raise SpaceError(msg)
    raise SpaceError("o Space encerrou sem devolver a imagem")


def _call(base: str, fn: str, args: list) -> list:
    last = None
    for prefix in ("/gradio_api/call/", "/call/"):   # Gradio 5 e Gradio 4
        r = requests.post(f"{base}{prefix}{fn}", json={"data": args}, headers=_headers(), timeout=20)
        if r.status_code == 404:
            last = "função não encontrada"
            continue
        if not r.ok:
            raise SpaceError(f"HTTP {r.status_code}: {r.text[:160]}")
        event_id = r.json().get("event_id")
        if not event_id:
            raise SpaceError("o Space não aceitou o pedido")
        with requests.get(f"{base}{prefix}{fn}/{event_id}", headers=_headers(), stream=True,
                          timeout=(10, TIMEOUT)) as res:
            if not res.ok:
                raise SpaceError(f"HTTP {res.status_code}")
            return _read_sse(res)
    raise SpaceError(last or "Space sem API")


# ---------------------------------------------------------------- API do Space (o que ele aceita)
_infos: dict[str, tuple[float, dict]] = {}
_configs: dict[str, tuple[float, dict]] = {}


def info(base: str) -> dict | None:
    """As funções públicas do Space e os parâmetros de cada uma (cache de 1 h)."""
    hit = _infos.get(base)
    if hit and time.time() - hit[0] < 3600:
        return hit[1]
    for path in ("/gradio_api/info", "/info"):
        try:
            r = requests.get(base + path, headers=_headers(), timeout=15)
            if r.ok:
                d = r.json()
                if isinstance(d, dict) and "named_endpoints" in d:
                    _infos[base] = (time.time(), d)
                    return d
        except (requests.RequestException, ValueError):
            continue
    return None


def _config(base: str) -> dict | None:
    hit = _configs.get(base)
    if hit and time.time() - hit[0] < 3600:
        return hit[1]
    for path in ("/config", "/gradio_api/config"):
        try:
            r = requests.get(base + path, headers=_headers(), timeout=15)
            if r.ok:
                d = r.json()
                if isinstance(d, dict) and d.get("dependencies"):
                    _configs[base] = (time.time(), d)
                    return d
        except (requests.RequestException, ValueError):
            continue
    return None


def _fn_index(base: str, fn: str):
    cfg = _config(base)
    if not cfg:
        return None
    for i, dep in enumerate(cfg.get("dependencies") or []):
        if str(dep.get("api_name") or "").strip("/") == fn.strip("/"):
            return dep.get("id", i) if isinstance(dep.get("id", i), int) else i
    return None


def chamar(base: str, fn: str, args: list, progresso=None, cancelado=None) -> list:
    """Chama a função do Space. Com `progresso`, usa a FILA do Gradio (a mesma da página do Space), que conta
    a posição na fila e os passos da geração: progresso({"fase": "fila"|"rodando", "pos", "tamanho", "eta", "passo", "total"}).
    Se a fila não estiver disponível, cai na chamada simples (/call), que não dá o andamento."""
    avisa = progresso or (lambda d: None)
    idx = _fn_index(base, fn) if progresso else None
    if idx is not None:
        import uuid
        sess = uuid.uuid4().hex[:11]
        corpo = {"data": args, "event_data": None, "fn_index": idx, "trigger_id": None, "session_hash": sess}
        entrou = None
        for prefix in ("/gradio_api", ""):
            try:
                r = requests.post(f"{base}{prefix}/queue/join", json=corpo, headers=_headers(), timeout=30)
            except requests.RequestException:
                continue
            if r.status_code in (404, 405, 422):
                continue
            if not r.ok:
                raise SpaceError(f"HTTP {r.status_code}: {r.text[:160]}")
            entrou = (prefix, (r.json() or {}).get("event_id"))
            break
        if entrou:
            prefix, ev = entrou
            avisa({"fase": "fila"})
            with requests.get(f"{base}{prefix}/queue/data", params={"session_hash": sess}, headers=_headers(),
                              stream=True, timeout=(10, TIMEOUT + 60)) as res:
                if not res.ok:
                    raise SpaceError(f"HTTP {res.status_code} ao acompanhar a fila")
                for raw in res.iter_lines(decode_unicode=True):
                    if cancelado and cancelado():
                        try:
                            requests.post(f"{base}{prefix}/cancel", json={"event_id": ev, "session_hash": sess, "fn_index": idx},
                                          headers=_headers(), timeout=8)
                        except requests.RequestException:
                            pass
                        raise SpaceError("cancelada")
                    if not raw or not raw.startswith("data:"):
                        continue
                    try:
                        m = json.loads(raw[5:].strip())
                    except ValueError:
                        continue
                    if ev and m.get("event_id") not in (None, ev):
                        continue
                    k = m.get("msg")
                    if k == "estimation":
                        rank = m.get("rank")
                        avisa({"fase": "fila", "pos": (rank + 1) if isinstance(rank, int) else None,
                               "tamanho": m.get("queue_size"), "eta": m.get("rank_eta")})
                    elif k == "process_starts":
                        avisa({"fase": "rodando", "eta": m.get("eta")})
                    elif k == "progress":
                        pd = [x for x in (m.get("progress_data") or []) if isinstance(x, dict)]
                        if pd:
                            x = pd[-1]
                            avisa({"fase": "rodando", "passo": x.get("index"), "total": x.get("length")})
                    elif k == "process_completed":
                        out = m.get("output") or {}
                        if m.get("success") is False or out.get("error"):
                            msg = out.get("error") or out.get("title") or "o Space recusou o pedido"
                            raise SpaceError(str(msg) if msg not in (None, "None") else "o Space recusou o pedido (provavelmente lotado ou sem cota)")
                        return out.get("data") or []
                    elif k == "unexpected_error":
                        raise SpaceError(str(m.get("message") or "erro inesperado no Space"))
                    elif k == "close_stream":
                        break
            raise SpaceError("o Space encerrou sem devolver a imagem")
    avisa({"fase": "rodando"})
    return _call(base, fn, args)


def _download(base: str, item) -> tuple[bytes, str]:
    if isinstance(item, list) and item:
        item = item[0]
    if isinstance(item, dict) and "image" in item and isinstance(item["image"], (dict, str)):
        item = item["image"]
    if isinstance(item, str) and item.startswith("data:image"):
        import base64
        cab, _, b64 = item.partition(",")
        return base64.b64decode(b64), cab[5:].split(";")[0] or "image/png"
    if isinstance(item, dict):
        url = item.get("url") or f"{base}/gradio_api/file={item.get('path')}"
    elif isinstance(item, str):
        url = item if item.startswith("http") else f"{base}/gradio_api/file={item}"
    else:
        raise SpaceError("resposta sem imagem")
    r = requests.get(url, headers=_headers(), timeout=60)
    if not r.ok or not r.content:
        raise SpaceError(f"não consegui baixar a imagem (HTTP {r.status_code})")
    mime = r.headers.get("Content-Type", "image/webp").split(";")[0]
    if not mime.startswith("image/"):
        mime = "image/webp"
    return r.content, mime


_RES = re.compile(r"(\d{3,4})\s*[x×*]\s*(\d{3,4})")
_RATIO = re.compile(r"(\d{1,2})\s*:\s*(\d{1,2})")


def _mais_perto(opcoes: list, w: int, h: int, rx) -> str | None:
    alvo = w / h
    melhor = None
    for o in opcoes:
        m = rx.search(str(o))
        if not m:
            continue
        a, b = int(m.group(1)), int(m.group(2))
        if not a or not b:
            continue
        d = abs((a / b) - alvo) + (abs(a * b - w * h) / (w * h) * 0.05 if rx is _RES else 0)
        if melhor is None or d < melhor[0]:
            melhor = (d, o)
    return melhor[1] if melhor else None


def _ponto_geracao(base: str):
    """(nome da função, parâmetros) do Space de geração, lidos da API dele."""
    d = info(base)
    if not d:
        return None
    melhor = None
    for nome, ep in (d.get("named_endpoints") or {}).items():
        ps = ep.get("parameters") or []
        if any(p.get("component") in ("Image", "Gallery", "ImageEditor") and "gallery" not in str(p.get("parameter_name")) for p in ps):
            continue
        if not any(("prompt" in str(p.get("parameter_name") or p.get("label") or "").lower()) for p in ps):
            continue
        n = nome.strip("/")
        nota = {"infer": 5, "generate": 5, "generate_image": 4, "run": 3, "predict": 2}.get(n, 0) + min(len(ps), 8) / 10
        if not melhor or nota > melhor[0]:
            melhor = (nota, n, ps)
    return (melhor[1], melhor[2]) if melhor else None


def _args_geracao(space: str, ps: list, prompt: str, seed: int, w: int, h: int) -> list:
    aj = AJUSTES.get(space, {})
    out = []
    for p in ps:
        nome = str(p.get("parameter_name") or p.get("label") or "").lower()
        padrao = p.get("parameter_default") if p.get("parameter_has_default") else p.get("example_input")
        enum = (p.get("type") or {}).get("enum") or []
        if "negative" in nome:
            out.append(padrao if padrao is not None else " ")
        elif "prompt" in nome and "enhance" not in nome and "rewrite" not in nome:
            out.append(prompt)
        elif "random" in nome:
            out.append(False)
        elif "seed" in nome:
            out.append(seed % 1_000_000 if "Z-Image" in space else seed % 2_147_483_647)
        elif nome in ("width", "largura"):
            out.append(w)
        elif nome in ("height", "altura"):
            out.append(h)
        elif "resolution" in nome or "resolucao" in nome or "size" in nome:
            out.append(_mais_perto(enum, w, h, _RES) or padrao)
        elif "aspect" in nome or "ratio" in nome or "proporc" in nome:
            out.append(_mais_perto(enum, w, h, _RATIO) or padrao)
        elif "step" in nome:
            out.append(aj.get("steps", padrao))
        elif "enhance" in nome or "rewrite" in nome:
            out.append(False)          # melhorar o prompt usa uma API paga do dono do Space: desligado
        elif "gallery" in nome:
            out.append([])
        else:
            out.append(padrao)
    return out


def ordem(preferido: str = "") -> list[str]:
    """A lista de Spaces de geração, com o gerador preferido do Senhor na frente."""
    lista = spaces()
    g = GERADORES.get(preferido or "")
    if g:
        lista = [g["space"]] + [s for s in lista if s != g["space"]]
    return lista


def nome_space(space: str) -> str:
    for g in GERADORES.values():
        if space == g["space"]:
            return g["nome"]
    return space.split("/")[-1] if not space.startswith("http") else space


def generate(prompt: str, width: int, height: int, seed: int, preferido: str = "") -> tuple[bytes, str, str, list[str]]:
    """Tenta cada Space em ordem (o preferido primeiro). Devolve (bytes, mime, nome_do_space, avisos)."""
    notes = []
    # os modelos dos Spaces só aceitam lados múltiplos de 32 e até 2048
    w = min(2048, max(256, round(width / 32) * 32))
    h = min(2048, max(256, round(height / 32) * 32))
    for space in ordem(preferido):
        name = nome_space(space)
        t0 = time.time()
        try:
            base = _host(space)
            pt = None if space in PRESETS else _ponto_geracao(base)
            if pt:
                fn, ps = pt
                args = _args_geracao(space, ps, prompt, seed, w, h)
            else:
                preset = PRESETS.get(space, PRESETS["black-forest-labs/FLUX.1-schnell"])
                fn, args = preset["fn"], preset["args"](prompt, seed % 2_147_483_647, w, h)
            out = _call(base, fn, args)
            data, mime = _download(base, out[0] if out else None)
            return data, mime, name, notes
        except requests.Timeout:
            notes.append(f"{name}: demorou demais (fila cheia)")
        except requests.RequestException as e:
            notes.append(f"{name}: sem conexão ({type(e).__name__})")
        except SpaceError as e:
            msg = str(e)
            if QUOTA_RE.search(msg):
                msg = "cota diária de GPU gratuita esgotada" + ("" if _headers() else " (coloque HF_TOKEN no .env para ter mais)")
            notes.append(f"{name}: {msg[:140]}")
        except Exception as e:  # resposta num formato inesperado
            notes.append(f"{name}: {type(e).__name__}: {str(e)[:100]}")
        notes[-1] += f" [{round(time.time() - t0, 1)}s]"
    raise SpaceError("; ".join(notes) or "nenhum Space configurado")


def enabled() -> bool:
    return os.environ.get("HF_SPACES_ENABLED", "true").strip().lower() != "false"
