"""
Athena System · fase 4: o que as Configurações novas precisam e ainda não existia.

- .env: gravar/apagar variáveis (chaves de IA, cidade, chave do GitHub) sem nunca devolver o valor;
- IA e chaves: a corrente de provedores, os modelos de cada um, testar, trocar a chave, a ordem;
- atualização: procura a versão nova no GitHub (repositório privado: chave só de leitura no .env)
  e instala com /usr/local/bin/athena-atualizar (root). Dá para voltar à versão anterior;
- backup da memória toda noite (~/.local/share/athena-backup, guarda 7 dias);
- armazenamento, data/hora/idioma, Wi‑Fi (desconectar, rede escondida, detalhes);
- Protocolo Guardiã: confere os pontos onde um programa ruim se esconderia;
- voltar ao Windows (se o PC tiver Windows no menu de inicialização).

ATHENA_SISTEMA_SIMULA=1 (testes): nada roda de verdade.
"""
from __future__ import annotations

import datetime
import json
import os
import re
import shutil
import subprocess
import tarfile
import threading
import time

import athena_os
import sistema

REPO = "renansamuelyyy/systemathena"   # a casa da Athena (as atualizações vêm das Releases daqui)
VERSAO_ARQ = "/usr/share/athena-os/versao"
_RAIZ = {"dir": os.path.dirname(os.path.dirname(os.path.abspath(__file__)))}
_TRAVA = threading.Lock()


def raiz() -> str:
    return _RAIZ["dir"]


def _simula() -> bool:
    return sistema._simula()


# ============================================================ .env
_VAR = re.compile(r"^[A-Z][A-Z0-9_]{1,40}$")


def env_grava(pares: dict) -> None:
    """Grava (valor) ou apaga (None) variáveis no .env. O arquivo fica só para o dono (600)."""
    env = os.path.join(raiz(), ".env")
    for k, v in pares.items():
        if not _VAR.match(k) or (v is not None and ("\n" in str(v) or "\r" in str(v))):
            raise ValueError("variável inválida")
    with _TRAVA:
        linhas = []
        if os.path.exists(env):
            with open(env, encoding="utf-8") as f:
                linhas = f.read().splitlines()
        nomes = set(pares)
        linhas = [x for x in linhas if not any(re.match(rf"^\s*{k}\s*=", x) for k in nomes)]
        for k, v in pares.items():
            if v is not None:
                linhas.append(f"{k}={v}")
        tmp = env + ".tmp"
        with open(tmp, "w", encoding="utf-8") as f:
            f.write("\n".join(linhas) + "\n")
        os.chmod(tmp, 0o600)
        os.replace(tmp, env)
    for k, v in pares.items():
        if v is None:
            os.environ.pop(k, None)
        else:
            os.environ[k] = str(v)


def _final(v: str) -> str:
    v = (v or "").strip()
    return v[-4:] if len(v) >= 8 else ""


# ============================================================ opções da fase 4 (~/.config/athena-os/ajustes.json)
_PADRAO = {"atualizar": "auto", "backup": True, "ultimo_backup": "", "ultima_busca": 0}


def opcoes() -> dict:
    return athena_os._le("ajustes.json", _PADRAO)


def mudar(**k) -> dict:
    d = opcoes()
    if k.get("atualizar") in ("auto", "avisar"):
        d["atualizar"] = k["atualizar"]
    if "backup" in k:
        d["backup"] = bool(k["backup"])
    for n in ("ultimo_backup", "ultima_busca"):
        if n in k:
            d[n] = k[n]
    athena_os._grava("ajustes.json", d)
    return d


# ============================================================ IA e chaves
NOMES = {"groq": "Groq", "gemini": "Gemini", "openrouter": "OpenRouter", "principal": "Principal", "mistral": "Mistral",
         "cerebras": "Cerebras", "nvidia": "NVIDIA", "sambanova": "SambaNova", "cohere": "Cohere", "deepseek": "DeepSeek",
         "openai": "OpenAI (ChatGPT)", "anthropic": "Anthropic (Claude)", "xai": "xAI (Grok)"}
DICAS = {"groq": "grátis · rápido · uns 1.000 pedidos por dia", "gemini": "grátis · Google AI Studio · enxerga imagens",
         "openrouter": "grátis · vários modelos · uns 50 pedidos por dia", "mistral": "grátis (plano Experiment) · europeu · enxerga imagens",
         "nvidia": "grátis · catálogo da NVIDIA (créditos que renovam)", "sambanova": "grátis · poucos pedidos por dia",
         "cohere": "grátis para testar (chave trial, poucos pedidos por mês)", "cerebras": "muito rápido · pede cartão para liberar",
         "deepseek": "pago, mas bem barato · muito bom de raciocínio", "openai": "pago · os modelos do ChatGPT",
         "anthropic": "pago · os modelos do Claude", "xai": "pago · os modelos do Grok"}
ONDE = {"groq": "https://console.groq.com/keys", "gemini": "https://aistudio.google.com/apikey",
        "openrouter": "https://openrouter.ai/keys", "mistral": "https://console.mistral.ai/api-keys",
        "nvidia": "https://build.nvidia.com/settings/api-keys", "sambanova": "https://cloud.sambanova.ai/apis",
        "cohere": "https://dashboard.cohere.com/api-keys", "cerebras": "https://cloud.cerebras.ai",
        "deepseek": "https://platform.deepseek.com/api_keys", "openai": "https://platform.openai.com/api-keys",
        "anthropic": "https://console.anthropic.com/settings/keys", "xai": "https://console.x.ai"}
PAGOS = {"deepseek", "openai", "anthropic", "xai", "cerebras"}
# o que não é modelo de conversa (a lista de modelos dos provedores mistura tudo)
_NAO_CHAT = re.compile(r"embed|whisper|tts|speech|audio|transcri|image|dall-?e|imagen|moderation|rerank|guard|vision-preview|"
                       r"realtime|search|ocr|clip|bge|e5-|sdxl|flux|stable|instruct-?embed|-ada|babbage|davinci|veo|lyria", re.I)
_MODELO = re.compile(r"^[\w./:@\-]{1,120}$")
_LISTAS: dict[str, list[str]] = {}       # modelos que o provedor oferece (cache de "Ver os modelos")


def _known():
    import llm_client
    return llm_client.KNOWN


def _tags(nome: str, m: str, i: int, visao: bool) -> list[str]:
    t = []
    if i == 0:
        t.append("padrão")
    if visao and not re.search(r"gpt-oss|qwen|llama|deepseek|kimi", m, re.I):
        t.append("visão")
    if re.search(r"\bpro\b|-pro|thinking|reason|r1\b|120b|405b", m, re.I):
        t.append("pensa mais")
    if re.search(r"lite|instant|mini|flash-8b|8b|nano|20b", m, re.I):
        t.append("rápido")
    if re.search(r"gemma", m, re.I) and "visão" not in t:
        t.append("texto")
    return t


def _status(p) -> dict:
    if p.available():
        return {"st": "ok", "txt": "funcionando"}
    motivo = p.cooldown_reason or ""
    if re.search(r"401|403|invalid|inválid|recus|unauthori|api key", motivo, re.I):
        return {"st": "invalida", "txt": "chave inválida", "motivo": "a chave foi recusada · clique para trocar"}
    volta = time.strftime("%H:%M", time.localtime(p.cooldown_until))
    return {"st": "pausado", "txt": "pausado", "motivo": f"limite grátis de hoje acabou · volta sozinho às {volta}"}


def ia_estado(llm) -> dict:
    known = _known()
    provs = []
    for p in llm.providers:
        cfg = known.get(p.name, {})
        chave = p.key or os.environ.get(cfg.get("key_env", "LLM_API_KEY"), "")
        ativos = list(p.models)
        padrao = [m for m in (cfg.get("models") or "").split(",") if m]
        todos = list(dict.fromkeys(ativos + padrao + _LISTAS.get(p.name, [])))
        provs.append({
            "id": p.name, "nome": NOMES.get(p.name) or os.environ.get(f"{p.name.upper()}_NOME") or p.name.title(), "final": _final(chave),
            "conhecido": p.name in known or p.name in _extras(),
            "visao": bool(p.vision), "hoje": p.pedidos_hoje(), **_status(p),
            "modelos": [{"id": m, "ativo": m in ativos, "tags": _tags(p.name, m, ativos.index(m) if m in ativos else 9, p.vision)} for m in todos],
            "total": len(_LISTAS.get(p.name, [])) or None, "padrao": [m for m in padrao if m],
        })
    tem = [p["id"] for p in provs]
    faltam = [{"id": k, "nome": NOMES.get(k, k), "dica": DICAS.get(k, ""), "onde": ONDE.get(k, ""), "pago": k in PAGOS}
              for k in known if k not in tem]
    faltam.sort(key=lambda f: f["pago"])          # os grátis primeiro
    faltam.append({"id": "outro", "nome": "Outro", "dica": "qualquer serviço compatível com a OpenAI, ou um modelo no seu PC (Ollama, LM Studio)",
                   "onde": "", "pago": False, "outro": True})
    return {"provedores": provs, "faltam": faltam}


def ia_recarrega(llm) -> None:
    import llm_client
    velhos = {p.name: p for p in llm.providers}
    novos = llm_client.load_providers()
    for p in novos:                      # os pedidos de hoje e as pausas continuam valendo
        v = velhos.get(p.name)
        if v:
            p.hoje, p.cooldown_until, p.cooldown_reason, p.model_pauses = v.hoje, v.cooldown_until, v.cooldown_reason, v.model_pauses
            if p.key != v.key:           # chave nova: tira a pausa de "chave recusada"
                p.cooldown_until, p.cooldown_reason = 0.0, ""
    llm.providers = novos


def _extras() -> list[str]:
    return [x.strip().lower() for x in os.environ.get("LLM_EXTRAS", "").split(",") if x.strip()]


def _base_ok(base: str) -> str | None:
    """Endereço de um provedor do Senhor: https (a chave não pode viajar aberta), ou http só no próprio PC."""
    base = str(base or "").strip().rstrip("/")
    base = re.sub(r"/chat/completions$", "", base)
    m = re.match(r"^(https?)://([^/\s:]+|\[[0-9a-fA-F:]+\])(:\d{1,5})?(/[\w./%~-]*)?$", base)
    if not m:
        return None
    if m.group(1) == "http" and m.group(2) not in ("localhost", "127.0.0.1", "[::1]"):
        return None
    return base


def _escolhe_modelos(ids: list[str], preferidos: list[str]) -> list[str]:
    """Dos modelos que o provedor tem, os que valem para conversar (os padrão, se existirem; senão os melhores nomes)."""
    ids = [m for m in ids if _MODELO.match(m) and not _NAO_CHAT.search(m)]
    bons = [m for m in preferidos if m in ids]
    if bons:
        return bons[:3]
    def nota(m):
        n = 0
        for pad, v in ((r"gpt-oss-120b|gpt-5|claude.*sonnet|grok-4|deepseek-(chat|v3)|command-a|mistral-(medium|large)|llama-3\.3-70b|qwen3?.*(235|72|32)b", 5),
                       (r"instruct|chat|latest|turbo|flash|mini|small|haiku", 2), (r"preview|beta|test|exp", -2), (r"\d{4}-\d{2}-\d{2}", -1)):
            if re.search(pad, m, re.I):
                n += v
        return -n
    return sorted(ids, key=lambda m: (nota(m), len(m)))[:2]


def _sonda(base: str, chave: str, preferidos: list[str]) -> dict:
    """Confere a chave ANTES de salvar: pergunta os modelos ao provedor (e, se ele não listar, faz um pedido mínimo).
    {"ok", "modelos", "erro"} — chave recusada não é salva."""
    if _simula():
        if "recusa" in chave:
            return {"ok": False, "erro": "o provedor recusou essa chave (confira se copiou inteira)"}
        return {"ok": True, "modelos": preferidos or ["modelo-de-teste"]}
    import requests
    h = {"User-Agent": "Athena/1.0", "Content-Type": "application/json"}
    if chave:
        h["Authorization"] = f"Bearer {chave}"
    ids = []
    try:
        r = requests.get(f"{base}/models", headers=h, timeout=15)
        if r.ok:
            dados = r.json()
            lst = dados.get("data") if isinstance(dados, dict) else dados
            ids = [str(m.get("id", "")).replace("models/", "") for m in (lst or []) if isinstance(m, dict)]
        elif r.status_code not in (401, 403, 404, 405):
            return {"ok": True, "modelos": preferidos, "aviso": f"o provedor respondeu {r.status_code}; salvei assim mesmo"}
    except Exception as e:  # noqa: BLE001
        return {"ok": False, "erro": f"não consegui falar com o provedor ({e.__class__.__name__}): confira o endereço e a internet"}
    if ids:
        return {"ok": True, "modelos": _escolhe_modelos(ids, preferidos) or preferidos}
    # não listou: um pedido mínimo com o modelo padrão decide se a chave vale
    if not preferidos:
        return {"ok": False, "erro": "o provedor não disse quais modelos tem: escreva o nome de um modelo"}
    try:
        r = requests.post(f"{base}/chat/completions", headers=h, timeout=30,
                          json={"model": preferidos[0], "messages": [{"role": "user", "content": "ok"}], "max_tokens": 3})
        if r.status_code in (401, 403):
            return {"ok": False, "erro": "o provedor recusou essa chave (confira se copiou inteira)"}
        return {"ok": True, "modelos": preferidos}
    except Exception as e:  # noqa: BLE001
        return {"ok": False, "erro": f"não consegui falar com o provedor ({e.__class__.__name__})"}


def ia_acao(llm, b: dict) -> dict:
    known = _known()
    acao = str(b.get("acao") or "")
    nome = str(b.get("provedor") or "").lower()
    if acao == "chave" and nome == "outro":           # um provedor do Senhor (compatível com a OpenAI)
        rotulo = re.sub(r"[^\w .()-]", "", str(b.get("nome") or "")).strip()[:30]
        base = _base_ok(str(b.get("base") or ""))
        chave = str(b.get("chave") or "").strip()
        modelo = str(b.get("modelo") or "").strip()
        if not rotulo:
            return {"ok": False, "erro": "dê um nome para o provedor"}
        if not base:
            return {"ok": False, "erro": "endereço inválido: use https://… (ou http://localhost… para um modelo no PC)"}
        if chave and not re.fullmatch(r"[A-Za-z0-9_\-.:/+=]{8,400}", chave):
            return {"ok": False, "erro": "isso não parece uma chave"}
        if modelo and not _MODELO.match(modelo):
            return {"ok": False, "erro": "nome de modelo inválido"}
        pid = re.sub(r"[^a-z0-9]", "", rotulo.lower().translate(str.maketrans("áàâãéêíóôõúç", "aaaaeeiooouc")))[:14] or "outro"
        if not pid[0].isalpha():
            pid = "p" + pid
        while pid in known or pid == "principal" or (pid in _extras() and os.environ.get(f"{pid.upper()}_API_BASE", "") != base):
            pid = pid[:12] + str(int(time.time()) % 97)
        teste = _sonda(base, chave, [modelo] if modelo else [])
        if not teste["ok"]:
            return {**ia_estado(llm), "ok": False, "erro": teste["erro"]}
        up = pid.upper()
        env_grava({f"{up}_API_BASE": base, f"{up}_API_KEY": chave or None, f"{up}_MODELS": ",".join(teste["modelos"]),
                   f"{up}_NOME": rotulo, f"{up}_VISAO": "1" if b.get("visao") else None,
                   "LLM_EXTRAS": ",".join(dict.fromkeys(_extras() + [pid]))})
        if os.environ.get("LLM_PROVIDERS") and pid not in os.environ["LLM_PROVIDERS"].split(","):
            env_grava({"LLM_PROVIDERS": os.environ["LLM_PROVIDERS"] + "," + pid})
        ia_recarrega(llm)
        return {**ia_estado(llm), "ok": True, "final": chave[-4:] if chave else "", "modelos": teste["modelos"], "aviso": teste.get("aviso", "")}
    if acao == "chave":
        if nome not in known:
            return {"ok": False, "erro": "provedor desconhecido"}
        chave = str(b.get("chave") or "").strip()
        if not re.fullmatch(r"[A-Za-z0-9_\-.:/+=]{16,400}", chave):
            return {"ok": False, "erro": "isso não parece uma chave"}
        cfg = known[nome]
        atuais = [m for m in os.environ.get(f"{nome.upper()}_MODELS", "").split(",") if m] or [m for m in cfg["models"].split(",") if m]
        teste = _sonda(cfg["base"], chave, atuais)
        if not teste["ok"]:
            return {**ia_estado(llm), "ok": False, "erro": teste["erro"]}
        par = {cfg["key_env"]: chave}
        if teste.get("modelos") and teste["modelos"] != atuais:
            par[f"{nome.upper()}_MODELS"] = ",".join(teste["modelos"])     # os padrão mudaram no provedor: os que existem hoje
        env_grava(par)
        if nome not in [p.name for p in llm.providers] and os.environ.get("LLM_PROVIDERS"):
            env_grava({"LLM_PROVIDERS": os.environ["LLM_PROVIDERS"] + "," + nome})
        ia_recarrega(llm)
        return {**ia_estado(llm), "ok": True, "final": chave[-4:], "modelos": teste.get("modelos", []), "aviso": teste.get("aviso", "")}
    if acao == "remover":
        if nome in _extras():
            up = nome.upper()
            env_grava({f"{up}_API_BASE": None, f"{up}_API_KEY": None, f"{up}_MODELS": None, f"{up}_NOME": None, f"{up}_VISAO": None,
                       "LLM_EXTRAS": ",".join(x for x in _extras() if x != nome) or None})
            ia_recarrega(llm)
            return {**ia_estado(llm), "ok": True}
        if nome not in known:
            return {"ok": False, "erro": "esse provedor vem do formato antigo do .env: remova por lá"}
        env_grava({known[nome]["key_env"]: None, f"{nome.upper()}_MODELS": None})
        ia_recarrega(llm)
        return {"ok": True}
    if acao == "modelos":
        p = next((x for x in llm.providers if x.name == nome), None)
        lista = [str(m) for m in (b.get("modelos") or []) if _MODELO.match(str(m))][:20]
        if not p or not lista:
            return {"ok": False, "erro": "deixe pelo menos um modelo ligado"}
        if nome in known or nome in _extras():
            env_grava({f"{nome.upper()}_MODELS": ",".join(lista)})
        p.models = lista
        return {"ok": True}
    if acao == "ordem":
        ordem = [str(x) for x in (b.get("ordem") or []) if str(x) in [p.name for p in llm.providers]]
        if not ordem:
            return {"ok": False, "erro": "ordem inválida"}
        env_grava({"LLM_PROVIDERS": ",".join(ordem)})
        ia_recarrega(llm)
        return {"ok": True}
    if acao == "testar":
        p = next((x for x in llm.providers if x.name == nome), None)
        if not p:
            return {"ok": False, "erro": "provedor não encontrado"}
        if _simula():
            return {"ok": True, "ms": 420, "modelo": p.models[0]}
        t0 = time.time()
        try:
            llm._post(p, {"model": p.models[0], "messages": [{"role": "user", "content": "Responda só: ok"}], "max_tokens": 5})
            return {"ok": True, "ms": int((time.time() - t0) * 1000), "modelo": p.models[0]}
        except Exception as e:  # noqa: BLE001
            return {"ok": False, "erro": str(e)[:160]}
    if acao == "listar":
        p = next((x for x in llm.providers if x.name == nome), None)
        if not p:
            return {"ok": False, "erro": "provedor não encontrado"}
        if _simula():
            _LISTAS[nome] = p.models + ["modelo-extra-1", "modelo-extra-2"]
            return {"ok": True}
        import requests
        try:
            r = requests.get(f"{p.base}/models", headers={"Authorization": f"Bearer {p.key}", "User-Agent": "Athena/1.0"}, timeout=12)
            ids = [str(m.get("id", "")).replace("models/", "") for m in (r.json().get("data") or [])]
            if nome == "openrouter":
                ids = [m for m in ids if m.endswith(":free")] or ids
            _LISTAS[nome] = sorted({m for m in ids if _MODELO.match(m) and not _NAO_CHAT.search(m)})[:200]
            return {"ok": True}
        except Exception as e:  # noqa: BLE001
            return {"ok": False, "erro": "não consegui ver os modelos (" + e.__class__.__name__ + ")"}
    return {"ok": False, "erro": "ação desconhecida"}


# ============================================================ versão e atualização
_ATU = {"fase": "", "progresso": 0, "texto": "", "erro": "", "nova": "", "notas": "", "rodando": False}


def versao() -> str:
    try:
        with open(VERSAO_ARQ, encoding="utf-8") as f:
            return f.read().strip()[:20] or "dev"
    except OSError:
        return "v16" if _simula() else "dev"


def _token() -> str:
    return os.environ.get("ATHENA_GITHUB_TOKEN", "").strip()


def guardar_token(t: str) -> dict:
    t = str(t or "").strip()
    if t == "":
        env_grava({"ATHENA_GITHUB_TOKEN": None})
        return {"ok": True}
    if not re.fullmatch(r"(github_pat_|ghp_)[A-Za-z0-9_]{20,250}", t):
        return {"ok": False, "erro": "isso não parece uma chave do GitHub (começa com github_pat_)"}
    env_grava({"ATHENA_GITHUB_TOKEN": t})
    _ATU["erro"] = ""
    return buscar()


def _num(tag: str) -> int:
    m = re.search(r"(\d+)", tag or "")
    return int(m.group(1)) if m else 0


def buscar() -> dict:
    """Pergunta ao GitHub qual é a última versão (sem baixar nada)."""
    mudar(ultima_busca=int(time.time()))
    if _simula():
        _ATU["nova"], _ATU["notas"] = ("v17", "Configurações novas") if _token() else ("", "")
        return {"ok": True, "nova": _ATU["nova"]}
    if not _token():
        return {"ok": False, "erro": "sem a chave do GitHub"}
    import requests
    try:
        r = requests.get(f"https://api.github.com/repos/{REPO}/releases/latest", timeout=12,
                         headers={"Authorization": f"Bearer {_token()}", "Accept": "application/vnd.github+json", "User-Agent": "Athena"})
        if r.status_code in (401, 403, 404):
            _ATU["erro"] = "a chave do GitHub foi recusada (ou não tem acesso ao athena-os)"
            return {"ok": False, "erro": _ATU["erro"]}
        d = r.json()
        tag = str(d.get("tag_name") or "")
        tem = any(a.get("name") == "athena-atualizacao.tar.gz" for a in d.get("assets") or [])
        _ATU["nova"] = tag if tem and _num(tag) > _num(versao()) else ""
        _ATU["notas"] = str(d.get("name") or "")[:120]
        _ATU["erro"] = ""
        return {"ok": True, "nova": _ATU["nova"]}
    except Exception as e:  # noqa: BLE001
        return {"ok": False, "erro": "sem internet (" + e.__class__.__name__ + ")"}


def atualizacao() -> dict:
    o = opcoes()
    anterior = os.path.exists("/var/lib/athena-os/anterior.tar.gz") or (_simula() and bool(_ATU.get("feito")))
    return {"versao": versao(), "instalado": sistema.guarda(), "token": bool(_token()), "modo": o["atualizar"],
            "nova": _ATU["nova"], "notas": _ATU["notas"], "fase": _ATU["fase"], "progresso": _ATU["progresso"],
            "texto": _ATU["texto"], "erro": _ATU["erro"], "rodando": _ATU["rodando"], "anterior": anterior,
            "ultima_busca": o.get("ultima_busca", 0), "backup": backup_info()}


def sincroniza_casa() -> None:
    """Depois de atualizar: o código novo vai para ~/athena (a memória, o .env e a pasta dados/ ficam)."""
    src, dst = "/usr/share/athena", raiz()
    if _simula() or not os.path.isdir(src) or os.path.realpath(src) == os.path.realpath(dst):
        return
    fica = {"dados", ".env", ".venv", "__pycache__"}
    for nome in os.listdir(src):
        if nome in fica:
            continue
        a, b = os.path.join(src, nome), os.path.join(dst, nome)
        if os.path.isdir(a):
            shutil.copytree(a, b, dirs_exist_ok=True, ignore=shutil.ignore_patterns("__pycache__", "*.pyc"))
        else:
            shutil.copy2(a, b)


def _roda_root(args: list[str], entrada: str = "") -> None:
    _ATU.update(rodando=True, erro="", progresso=0, fase="baixando", texto="Começando…")
    ok = False
    try:
        if _simula():
            for pct, txt in ((15, "Baixando a versão nova"), (55, "Guardando a versão de agora (para voltar atrás)"),
                             (80, "Instalando"), (100, "Pronto")):
                time.sleep(0.6)
                _ATU.update(progresso=pct, texto=txt)
            ok, _ATU["feito"] = True, True
        else:
            p = subprocess.Popen(["sudo", "-n", "/usr/local/bin/athena-atualizar", *args], stdin=subprocess.PIPE,
                                 stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True)
            p.stdin.write(entrada + "\n")
            p.stdin.close()
            for ln in p.stdout:
                m = re.match(r"PASSO (\d+) (.*)", ln.strip())
                if m:
                    _ATU.update(progresso=int(m.group(1)), texto=m.group(2)[:120])
                elif ln.startswith("ERRO "):
                    _ATU["erro"] = ln[5:].strip()[:200]
            ok = p.wait() == 0 and not _ATU["erro"]
        if ok:
            sincroniza_casa()
            _ATU.update(fase="pronto", texto="Pronto: reiniciando a Athena", progresso=100, nova="")
            if not _simula():
                threading.Timer(2.0, lambda: os._exit(0)).start()      # o athena-servidor liga de novo, já na versão nova
        else:
            _ATU.update(fase="erro", erro=_ATU["erro"] or "não consegui atualizar (nada foi mudado)")
    except Exception as e:  # noqa: BLE001
        _ATU.update(fase="erro", erro=str(e)[:200])
    finally:
        _ATU["rodando"] = False


def atualizar() -> dict:
    if _ATU["rodando"]:
        return {"ok": True}
    if not sistema.guarda():
        return {"ok": False, "erro": "no pendrive sem persistência não dá: ligue \"Guardar tudo no pendrive\" (ou baixe o ISO novo)"}
    if not _token():
        return {"ok": False, "erro": "falta a chave do GitHub"}
    backup_agora()                       # antes de mexer: a memória de hoje fica guardada
    threading.Thread(target=_roda_root, args=([], _token()), daemon=True).start()
    return {"ok": True}


def voltar() -> dict:
    if _ATU["rodando"]:
        return {"ok": False, "erro": "espere terminar"}
    threading.Thread(target=_roda_root, args=(["--voltar"], ""), daemon=True).start()
    return {"ok": True}


# ============================================================ backup da memória
def _backup_dir() -> str:
    return os.path.join(os.path.expanduser("~"), ".local", "share", "athena-backup")


def backup_agora() -> dict:
    """Guarda a memória (os arquivos de dados/, sem mapas, vozes e downloads) num .tar.gz do dia."""
    dados = os.path.join(raiz(), "dados")
    if not os.path.isdir(dados):
        return {"ok": False, "erro": "ainda não há memória para guardar"}
    os.makedirs(_backup_dir(), mode=0o700, exist_ok=True)
    nome = os.path.join(_backup_dir(), datetime.date.today().isoformat() + ".tar.gz")
    pesados = {"mapas", "tor", "vozes", "kokoro", "cache", "galeria", "uploads", "downloads", "modelos", "holo"}
    try:
        with tarfile.open(nome + ".tmp", "w:gz") as t:
            for n in sorted(os.listdir(dados)):
                c = os.path.join(dados, n)
                if n in pesados or n.startswith("."):
                    continue
                if os.path.isfile(c) and os.path.getsize(c) < 60_000_000:
                    t.add(c, arcname="dados/" + n)
                elif os.path.isdir(c) and _tamanho(c, 80_000_000) < 80_000_000:
                    t.add(c, arcname="dados/" + n)
        os.chmod(nome + ".tmp", 0o600)
        os.replace(nome + ".tmp", nome)
    except Exception as e:  # noqa: BLE001
        return {"ok": False, "erro": str(e)[:160]}
    velhos = sorted(f for f in os.listdir(_backup_dir()) if f.endswith(".tar.gz"))
    for f in velhos[:-7]:
        try:
            os.remove(os.path.join(_backup_dir(), f))
        except OSError:
            pass
    mudar(ultimo_backup=datetime.datetime.now().isoformat(timespec="minutes"))
    return {"ok": True, **backup_info()}


def backup_info() -> dict:
    try:
        fs = sorted(f for f in os.listdir(_backup_dir()) if f.endswith(".tar.gz"))
    except OSError:
        fs = []
    return {"quantos": len(fs), "ultimo": opcoes().get("ultimo_backup", ""), "pasta": "~/.local/share/athena-backup"}


def _tamanho(pasta: str, teto: int = 0) -> int:
    t = 0
    for base, _, fs in os.walk(pasta):
        for f in fs:
            try:
                t += os.lstat(os.path.join(base, f)).st_size
            except OSError:
                pass
        if teto and t >= teto:
            break
    return t


# ============================================================ vigia: backup toda noite, procura e instala de madrugada
def _vigia():
    while True:
        time.sleep(600)
        try:
            o = opcoes()
            agora = datetime.datetime.now()
            if o.get("backup", True) and not str(o.get("ultimo_backup", "")).startswith(agora.date().isoformat()) and agora.hour >= 2:
                backup_agora()
            if sistema.guarda() and _token():
                if time.time() - float(o.get("ultima_busca", 0) or 0) > 6 * 3600:
                    buscar()
                ocioso = athena_os.ocioso_seg() or 0
                if o.get("atualizar") == "auto" and _ATU["nova"] and 3 <= agora.hour < 6 and ocioso > 900 and not _ATU["rodando"]:
                    atualizar()
        except Exception:  # noqa: BLE001
            pass


def liga_vigia() -> None:
    if sistema.ativo():
        threading.Thread(target=_vigia, daemon=True, name="athena-vigia").start()


# ============================================================ armazenamento
_ARM = {"t": 0.0, "d": None}


def armazenamento() -> dict:
    casa = os.path.expanduser("~")
    try:
        u = shutil.disk_usage(casa)
        total, usado = u.total, u.used
    except OSError:
        total = usado = 0
    if _simula():
        total, usado = 128 * 1024 ** 3, 31 * 1024 ** 3
    gb = lambda b: round(b / 1024 ** 3, 1)  # noqa: E731
    if time.time() - _ARM["t"] > 600 or _ARM["d"] is None:
        dados = os.path.join(raiz(), "dados")
        mapas = _tamanho(os.path.join(dados, "mapas")) if os.path.isdir(os.path.join(dados, "mapas")) else 0
        athena = _tamanho(raiz(), 0) - mapas
        seus = 0
        for n in ("Documentos", "Downloads", "Imagens", "Música", "Músicas", "Vídeos", "Área de trabalho", "Documents", "Pictures", "Music", "Videos", "Desktop"):
            c = os.path.join(casa, n)
            if os.path.isdir(c):
                seus += _tamanho(c, 50 * 1024 ** 3)
        _ARM.update(t=time.time(), d={"athena": gb(athena), "mapas": gb(mapas), "seus": gb(seus)})
    d = _ARM["d"]
    sis = max(0.0, gb(usado) - d["athena"] - d["mapas"] - d["seus"])
    return {"total": gb(total), "usado": gb(usado), "pct": round(usado / total * 100) if total else 0,
            "partes": [{"nome": "Sistema", "gb": round(sis, 1)}, {"nome": "Athena e vozes", "gb": d["athena"]},
                       {"nome": "Mapa offline", "gb": d["mapas"]}, {"nome": "Seus arquivos", "gb": d["seus"]}]}


# ============================================================ data, hora e idioma
def data_hora() -> dict:
    fuso = ""
    if not _simula():
        try:
            fuso = subprocess.run(["timedatectl", "show", "-p", "Timezone", "--value"], capture_output=True, text=True, timeout=4).stdout.strip()
        except Exception:  # noqa: BLE001
            fuso = ""
    if not fuso:
        try:
            fuso = open("/etc/timezone", encoding="utf-8").read().strip()
        except OSError:
            fuso = "America/Sao_Paulo"
    t = athena_os.opcoes().get("teclado", "br")
    return {"cidade": os.environ.get("WEATHER_CITY", "").strip(), "fuso": fuso, "idioma": "Português do Brasil",
            "teclado": t, "teclado_nome": {"br": "ABNT2 (Brasil)", "us-intl": "Americano internacional"}.get(t, t)}


def mudar_cidade(c: str) -> dict:
    c = re.sub(r"\s+", " ", str(c or "")).strip()
    if not re.fullmatch(r"[\wÀ-ÿ' ,.\-]{2,60}", c):
        return {"ok": False, "erro": "nome de cidade inválido"}
    env_grava({"WEATHER_CITY": c})
    return {"ok": True, "cidade": c}


# ============================================================ Wi‑Fi: o que o painel rápido não tinha
def wifi_detalhe() -> dict:
    if _simula():
        w = athena_os.wifi_atual()
        return {"ok": True, "atual": w and {**w, "faixa": "5 GHz", "segura": True}}
    c, s = athena_os._nmcli(["-t", "-f", "IN-USE,SSID,SIGNAL,FREQ,SECURITY", "device", "wifi", "list", "--rescan", "no"], tempo=6)
    for ln in s.splitlines():
        f = athena_os._campos(ln)
        if len(f) >= 5 and f[0] == "*":
            mhz = int(re.sub(r"\D", "", f[3]) or 0)
            return {"ok": True, "atual": {"ssid": f[1], "sinal": int(f[2]) if f[2].isdigit() else 0,
                                          "faixa": "5 GHz" if mhz >= 4900 else "2,4 GHz" if mhz else "", "segura": bool(f[4].strip())}}
    w = athena_os.wifi_atual()
    return {"ok": True, "atual": w}


def wifi_desconectar() -> dict:
    if _simula():
        athena_os._SIM["wifi"] = ""
        return {"ok": True}
    c, s = athena_os._nmcli(["-t", "-f", "DEVICE,TYPE,STATE", "device"], tempo=6)
    for ln in s.splitlines():
        f = athena_os._campos(ln)
        if len(f) >= 3 and f[1] == "wifi" and f[2].startswith("connected"):
            c, s = athena_os._nmcli(["device", "disconnect", f[0]], tempo=15)
            return {"ok": c == 0} if c == 0 else {"ok": False, "erro": "não consegui desconectar"}
    return {"ok": True}


def wifi_escondida(ssid: str, senha: str) -> dict:
    ssid = str(ssid or "").strip()
    if not ssid or len(ssid) > 64:
        return {"ok": False, "erro": "nome de rede inválido"}
    if _simula():
        return {"ok": False, "erro": "rede não encontrada"}
    c, s = athena_os._nmcli(["--ask", "--wait", "25", "device", "wifi", "connect", ssid, "hidden", "yes"],
                            entrada=(senha + "\n") if senha else "\n", tempo=40)
    if c == 0:
        return {"ok": True, "ssid": ssid}
    if re.search(r"secrets were required|password|psk", s, re.I):
        athena_os._nmcli(["connection", "delete", "id", ssid])
        return {"ok": False, "erro": "senha errada", "pede_senha": True}
    return {"ok": False, "erro": "não achei essa rede"}


# ============================================================ voltar ao Windows
def windows() -> dict:
    if _simula():
        return {"tem": False}
    try:
        txt = open("/boot/grub/grub.cfg", encoding="utf-8", errors="ignore").read()
    except OSError:
        return {"tem": False}
    m = re.search(r"menuentry\s+'([^']*Windows[^']*)'", txt)
    return {"tem": bool(m), "nome": m.group(1) if m else ""}


def voltar_windows() -> dict:
    if not windows()["tem"]:
        return {"ok": False, "erro": "não achei o Windows neste PC"}
    r = subprocess.run(["sudo", "-n", "/usr/local/bin/athena-windows"], capture_output=True, text=True, timeout=20)
    return {"ok": r.returncode == 0} if r.returncode == 0 else {"ok": False, "erro": "não consegui (" + (r.stdout + r.stderr).strip()[:120] + ")"}


# ============================================================ Protocolo Guardiã
_GUARDIA = {"quando": "", "olhados": 0, "achados": [], "rodando": False}
_SUDOERS_OK = {"athena-ao-vivo", "athena-apps", "README", "live"}
_PORTAS_OK = {8093, 53, 631, 5353, 9050, 9150, 9051}
_SUSPEITO = re.compile(r"(curl|wget)[^\n|]*\|\s*(ba)?sh|nc\s+-e|/dev/tcp/|base64\s+-d[^\n]*\|\s*(ba)?sh|python3?\s+-c\s+['\"]import\s+socket", re.I)


def guardia_estado() -> dict:
    return dict(_GUARDIA)


def guardia() -> dict:
    """Confere os lugares onde um programa ruim se esconde para ligar sozinho, e o que está ouvindo a rede."""
    if _GUARDIA["rodando"]:
        return guardia_estado()
    _GUARDIA["rodando"] = True
    achados, n = [], 0
    casa = os.path.expanduser("~")
    try:
        if _simula():
            time.sleep(0.8)
            n = 18402
        else:
            # 1) programas que ligam sozinhos
            for pasta in (os.path.join(casa, ".config/autostart"), "/etc/xdg/autostart", os.path.join(casa, ".config/systemd/user")):
                if os.path.isdir(pasta):
                    for f in os.listdir(pasta):
                        n += 1
                        c = os.path.join(pasta, f)
                        try:
                            if os.path.isfile(c) and _SUSPEITO.search(open(c, encoding="utf-8", errors="ignore").read()):
                                achados.append(f"comando estranho em {c.replace(casa, '~')}")
                        except OSError:
                            pass
            # 2) arquivos de início do terminal
            for f in (".bashrc", ".profile", ".bash_profile", ".xprofile", ".xsessionrc"):
                c = os.path.join(casa, f)
                if os.path.isfile(c):
                    n += 1
                    if _SUSPEITO.search(open(c, encoding="utf-8", errors="ignore").read()):
                        achados.append(f"comando estranho em ~/{f}")
            # 3) tarefas agendadas
            try:
                r = subprocess.run(["crontab", "-l"], capture_output=True, text=True, timeout=4)
                linhas = [x for x in r.stdout.splitlines() if x.strip() and not x.startswith("#")]
                n += 1
                if linhas:
                    achados.append(f"{len(linhas)} tarefa(s) agendada(s) no crontab do Senhor")
            except Exception:  # noqa: BLE001
                pass
            # 4) permissões de administrador
            if os.path.isdir("/etc/sudoers.d"):
                for f in os.listdir("/etc/sudoers.d"):
                    n += 1
                    if f not in _SUDOERS_OK:
                        achados.append(f"permissão de administrador desconhecida: /etc/sudoers.d/{f}")
            # 5) programas com poder de administrador dentro da pasta do Senhor
            for base, ds, fs in os.walk(casa):
                ds[:] = [d for d in ds if d not in (".cache", "node_modules", ".venv", "mapas", ".mozilla")]
                for f in fs:
                    n += 1
                    try:
                        st = os.lstat(os.path.join(base, f))
                        if st.st_mode & 0o4000 or st.st_mode & 0o2000:
                            achados.append(f"arquivo com poder de administrador: {os.path.join(base, f).replace(casa, '~')}")
                    except OSError:
                        pass
                if n > 400000:
                    break
            # 6) quem está ouvindo a rede
            try:
                r = subprocess.run(["ss", "-ltnH"], capture_output=True, text=True, timeout=4)
                for ln in r.stdout.splitlines():
                    m = re.search(r"\s(\S+):(\d+)\s", ln)
                    if m:
                        n += 1
                        end, porta = m.group(1), int(m.group(2))
                        if porta not in _PORTAS_OK and not end.startswith(("127.", "[::1]", "::1")):
                            achados.append(f"um programa está aceitando conexões de fora na porta {porta}")
            except Exception:  # noqa: BLE001
                pass
        _GUARDIA.update(quando=datetime.datetime.now().isoformat(timespec="minutes"), olhados=n, achados=achados[:20])
    finally:
        _GUARDIA["rodando"] = False
    return guardia_estado()


# ============================================================ tudo da página Geral
def geral() -> dict:
    return {"atualizacao": atualizacao(), "armazenamento": armazenamento(), "data_hora": data_hora(),
            "windows": windows(), "ao_vivo": sistema.ao_vivo(), "persistente": sistema.persistente(), "allow_shell": os.environ.get("ALLOW_SHELL", "").lower() in ("1", "true", "sim", "yes")}


# ============================================================ guardar tudo no pendrive (persistência)
_PER = {"rodando": False, "progresso": 0, "texto": "", "erro": "", "pronto": False}
_SIM_PER = {"criado": False}


def pendrive() -> dict:
    """Estado do pendrive: dá para ligar a persistência? quanto espaço livre? já está ligada?"""
    base = {k: _PER[k] for k in _PER}
    if _simula():
        if not sistema.ao_vivo():
            return {"ok": True, "ao_vivo": False, **base}
        return {"ok": True, "ao_vivo": True, "pendrive": True, "persistente": sistema.persistente(), "dispositivo": "/dev/sdb",
                "modelo": "SanDisk Ultra", "tamanho_gb": 32.0, "livre_gb": 29.8, "ja_tem": _SIM_PER["criado"],
                "motivo": "o pendrive já tem a partição de persistência: reinicie para ela entrar" if _SIM_PER["criado"] else "", **base}
    if not sistema.ao_vivo():
        return {"ok": True, "ao_vivo": False, **base}
    try:
        r = subprocess.run(["sudo", "-n", "/usr/local/bin/athena-persistencia", "estado"], capture_output=True, text=True, timeout=30)
        d = json.loads(r.stdout.strip().splitlines()[-1])
    except Exception:  # noqa: BLE001
        d = {"pendrive": False, "motivo": "não consegui ler o pendrive (sistema antigo? baixe o ISO novo)"}
    return {"ok": True, "ao_vivo": True, **d, **base}


def _per_trabalho(tam: str) -> None:
    _PER.update(rodando=True, progresso=2, texto="Começando…", erro="", pronto=False)
    try:
        if _simula():
            for pct, t in ((10, "Criando o espaço da memória no pendrive"), (40, "Preparando o espaço (ext4)"), (85, "Gravando a configuração"),
                           (100, "Pronto: reinicie para começar a guardar tudo")):
                time.sleep(0.6)
                _PER.update(progresso=pct, texto=t)
            _SIM_PER["criado"] = True
            _PER["pronto"] = True
            return
        p = subprocess.Popen(["sudo", "-n", "/usr/local/bin/athena-persistencia", "criar", tam], stdout=subprocess.PIPE,
                             stderr=subprocess.STDOUT, text=True)
        for ln in p.stdout:
            m = re.match(r"PASSO (\d+) (.*)", ln.strip())
            if m:
                _PER.update(progresso=int(m.group(1)), texto=m.group(2)[:140])
            elif ln.startswith("ERRO "):
                _PER["erro"] = ln[5:].strip()[:200]
        ok = p.wait() == 0 and not _PER["erro"]
        _PER["pronto"] = ok
        if not ok and not _PER["erro"]:
            _PER["erro"] = "não deu certo (nada no pendrive foi apagado)"
    except Exception as e:  # noqa: BLE001
        _PER["erro"] = str(e)[:160]
    finally:
        _PER["rodando"] = False


def pendrive_criar(tam: str) -> dict:
    tam = str(tam or "")
    if not re.fullmatch(r"tudo|\d{3,7}", tam):
        return {"ok": False, "erro": "tamanho inválido"}
    if _PER["rodando"]:
        return {"ok": True}
    if not sistema.ao_vivo():
        return {"ok": False, "erro": "só no pendrive"}
    threading.Thread(target=_per_trabalho, args=(tam,), daemon=True).start()
    return {"ok": True}
