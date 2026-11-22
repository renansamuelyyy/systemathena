"""
Cliente de LLM com "corrente de provedores".

A Athena pode usar vários provedores gratuitos, cada um com seu próprio
limite. Ela tenta o primeiro da lista; se ele estiver sem cota, fora do ar
ou recusar o pedido, passa sozinha para o próximo.

Provedores prontos (basta colocar a chave no .env):
- groq        → GROQ_API_KEY        (rápido, ~1.000 pedidos/dia)
- gemini      → GEMINI_API_KEY      (Google AI Studio, enxerga imagens)
- openrouter  → OPENROUTER_API_KEY  (~50 pedidos/dia sem créditos)

Também funciona o formato antigo (LLM_API_BASE / LLM_API_KEY / LLM_MODEL /
LLM_FALLBACK_MODELS), que vira um provedor chamado "principal". Assim dá
para usar qualquer outro serviço compatível com a OpenAI, ou um modelo local
(Ollama, LM Studio...).

A ordem vem de LLM_PROVIDERS (ex: groq,gemini,openrouter). Os modelos de cada
provedor podem ser trocados com GROQ_MODELS, GEMINI_MODELS e OPENROUTER_MODELS.
"""
import json
import os
import re
import time

import requests

# Provedores conhecidos: endereço, modelos padrão e se enxergam imagens.
KNOWN = {
    "groq": {
        "base": "https://api.groq.com/openai/v1",
        "key_env": "GROQ_API_KEY",
        "models": "openai/gpt-oss-120b,qwen/qwen3.8-27b",
        "vision": False,
    },
    "gemini": {
        "base": "https://generativelanguage.googleapis.com/v1beta/openai",
        "key_env": "GEMINI_API_KEY",
        "models": "gemini-flash-lite-latest,gemini-flash-latest",
        "vision": True,
    },
    "openrouter": {
        "base": "https://openrouter.ai/api/v1",
        "key_env": "OPENROUTER_API_KEY",
        "models": "google/gemma-4-31b-it:free,openrouter/free",
        "vision": True,
    },
    # mais provedores (Configurações → IA e chaves → + Adicionar provedor). Os modelos padrão são só um ponto de
    # partida: ao colocar a chave, a Athena pergunta ao provedor quais modelos existem e escolhe os que valem.
    "mistral": {"base": "https://api.mistral.ai/v1", "key_env": "MISTRAL_API_KEY",
                "models": "mistral-small-latest,mistral-medium-latest", "vision": True},
    "cerebras": {"base": "https://api.cerebras.ai/v1", "key_env": "CEREBRAS_API_KEY", "models": "gpt-oss-120b", "vision": False},
    "nvidia": {"base": "https://integrate.api.nvidia.com/v1", "key_env": "NVIDIA_API_KEY",
               "models": "openai/gpt-oss-120b,meta/llama-3.3-70b-instruct", "vision": False},
    "sambanova": {"base": "https://api.sambanova.ai/v1", "key_env": "SAMBANOVA_API_KEY",
                  "models": "Meta-Llama-3.3-70B-Instruct", "vision": False},
    "cohere": {"base": "https://api.cohere.ai/compatibility/v1", "key_env": "COHERE_API_KEY", "models": "command-a-03-2025", "vision": False},
    "deepseek": {"base": "https://api.deepseek.com/v1", "key_env": "DEEPSEEK_API_KEY", "models": "deepseek-chat,deepseek-reasoner", "vision": False},
    "openai": {"base": "https://api.openai.com/v1", "key_env": "OPENAI_API_KEY", "models": "gpt-5-mini,gpt-4.1-mini", "vision": True},
    "anthropic": {"base": "https://api.anthropic.com/v1", "key_env": "ANTHROPIC_API_KEY", "models": "claude-haiku-5-5,claude-sonnet-5-5", "vision": True},
    "xai": {"base": "https://api.x.ai/v1", "key_env": "XAI_API_KEY", "models": "grok-4-fast,grok-3-mini", "vision": True},
}
# provedores que o Senhor mesmo cadastra (qualquer serviço compatível com a OpenAI, ou um modelo no próprio PC):
# LLM_EXTRAS=meuprov,outro  e, para cada um, MEUPROV_API_BASE, MEUPROV_API_KEY, MEUPROV_MODELS, MEUPROV_NOME, MEUPROV_VISAO=1
EXTRA_ID = re.compile(r"^[a-z][a-z0-9]{1,19}$")
DEFAULT_ORDER = ["groq", "gemini", "openrouter", "principal"]
# Modelos pequenos para as tarefas de bastidor (cota separada da do modelo da conversa)
AUX_PADRAO = {"groq": ["openai/gpt-oss-20b", "llama-3.1-8b-instant"], "gemini": ["gemini-flash-lite-latest"]}

# Mensagens que indicam cota do dia/mês esgotada (não adianta insistir hoje)
QUOTA_RE = re.compile(r"per[- ]?day|daily|quota|exceeded your current|resource[_ ]exhausted|"
                      r"free-models-per|credits|billing|limit.*(day|month)", re.I)
TEMPORARY = {429, 500, 502, 503, 504, 529}


class LLMError(requests.exceptions.RequestException):
    """Erro do provedor de LLM, já com a mensagem que ele devolveu."""

    def __init__(self, message: str, status: int | None = None):
        super().__init__(message)
        self.status = status


class Provider:
    def __init__(self, name, base, key, models, vision):
        self.name = name
        self.base = base.rstrip("/")
        self.key = key
        self.models = models
        self.vision = vision
        self.is_openrouter = "openrouter.ai" in self.base
        self.cooldown_until = 0.0     # provedor inteiro pausado (ex: chave recusada)
        self.cooldown_reason = ""
        # Pausas por modelo: no Groq e no Gemini a cota é de cada modelo, então
        # quando um esgota os outros do mesmo provedor continuam valendo.
        self.model_pauses: dict[str, tuple[float, str]] = {}
        self.hoje = ("", 0)            # (dia, pedidos enviados nesse dia) → Configurações · IA e chaves

    def conta(self):
        dia = time.strftime("%Y-%m-%d")
        self.hoje = (dia, (self.hoje[1] if self.hoje[0] == dia else 0) + 1)

    def pedidos_hoje(self) -> int:
        return self.hoje[1] if self.hoje[0] == time.strftime("%Y-%m-%d") else 0

    def available(self) -> bool:
        return time.time() >= self.cooldown_until

    def pause(self, seconds: float, reason: str):
        self.cooldown_until = time.time() + seconds
        self.cooldown_reason = reason

    def model_available(self, key: str) -> bool:
        until, _ = self.model_pauses.get(key, (0.0, ""))
        return time.time() >= until

    def pause_model(self, key: str, seconds: float, reason: str):
        self.model_pauses[key] = (time.time() + seconds, reason)


class Vista:
    """Um provedor olhando só para alguns modelos (o seletor de modelo). As pausas por cota são as do
    provedor original — pausar aqui pausa lá também."""
    def __init__(self, p: "Provider", models: list[str]):
        self._p = p
        self.models = list(models)

    def __getattr__(self, k):
        return getattr(self._p, k)


# "Esforço" (quanto o modelo pensa antes de responder): só vai para os modelos que entendem.
ESFORCO_RE = re.compile(r"gpt-oss|gemini|deepseek", re.I)
_SEM_ESFORCO: set[str] = set()    # modelos que recusaram o parâmetro (não manda de novo)


def _split(value: str) -> list[str]:
    return [m.strip() for m in (value or "").split(",") if m.strip()]


def load_providers() -> list[Provider]:
    found = {}
    for name, cfg in KNOWN.items():
        key = os.environ.get(cfg["key_env"], "").strip()
        if key:
            models = _split(os.environ.get(f"{name.upper()}_MODELS", "")) or _split(cfg["models"])
            found[name] = Provider(name, cfg["base"], key, models, cfg["vision"])

    for name in _split(os.environ.get("LLM_EXTRAS", "")):
        name = name.lower()
        if not EXTRA_ID.match(name) or name in KNOWN or name == "principal":
            continue
        up = name.upper()
        base = os.environ.get(f"{up}_API_BASE", "").strip()
        models = _split(os.environ.get(f"{up}_MODELS", ""))
        if base and models:
            found[name] = Provider(name, base, os.environ.get(f"{up}_API_KEY", "").strip(), models,
                                   os.environ.get(f"{up}_VISAO", "") == "1")

    # formato antigo do .env → provedor "principal"
    base = os.environ.get("LLM_API_BASE", "").strip()
    model = os.environ.get("LLM_MODEL", "").strip()
    if base and model:
        key = os.environ.get("LLM_API_KEY", "").strip()
        models = [model] + [m for m in _split(os.environ.get("LLM_FALLBACK_MODELS", "")) if m != model]
        # se for o OpenRouter e já existir a chave nova, não duplica
        if not ("openrouter.ai" in base and "openrouter" in found):
            found["principal"] = Provider("principal", base, key, models, True)

    order = _split(os.environ.get("LLM_PROVIDERS", "")) or DEFAULT_ORDER
    providers = [found[n] for n in order if n in found]
    providers += [p for n, p in found.items() if p not in providers]  # os que ficaram fora da ordem
    return providers


class LLMClient:
    anonimo = False   # True = cliente do modo anônimo (só o provedor escolhido para ele)
    esforco = ""      # "low" | "medium" | "high" | "" (o padrão do modelo)
    escolhido = ""    # id do seletor de modelo ("" = Automático)

    def _payload(self, p, models: list[str], messages: list[dict], temperature: float) -> dict:
        payload = {"messages": messages, "temperature": temperature}
        if len(models) > 1:
            payload["models"] = models
        else:
            payload["model"] = models[0]
        m = models[0]
        if self.esforco and ESFORCO_RE.search(m) and f"{p.name}/{m}" not in _SEM_ESFORCO:
            if p.is_openrouter:
                payload["reasoning"] = {"effort": self.esforco}
            else:
                payload["reasoning_effort"] = self.esforco
        return payload

    @staticmethod
    def _tira_esforco(p, payload: dict, e: "LLMError") -> bool:
        """O modelo recusou o "esforço"? Tira, lembra e tenta de novo sem ele."""
        if e.status in (400, 422) and ("reasoning_effort" in payload or "reasoning" in payload):
            payload.pop("reasoning_effort", None)
            payload.pop("reasoning", None)
            _SEM_ESFORCO.add(f"{p.name}/{payload.get('model') or '+'.join(payload.get('models', []))}")
            return True
        return False

    def restrito(self, providers: list, anonimo: bool = False) -> "LLMClient":
        """Uma cópia que só usa estes provedores (as pausas por cota continuam valendo, são os mesmos objetos)."""
        import copy
        c = copy.copy(self)
        c.providers = list(providers)
        c.anonimo = anonimo
        return c

    def auxiliar(self) -> "LLMClient":
        """Cliente para as tarefas de bastidor (aprender com a conversa, resumir o histórico, relatórios):
        modelos PEQUENOS primeiro, que têm cota própria e sobram — a cota do modelo grande fica para a conversa.
        Se os pequenos falharem, cai na corrente normal. Troque com AUX_MODELS=groq:modelo1,modelo2;gemini:modelo"""
        import copy
        if self.anonimo:
            return self
        conf = dict(AUX_PADRAO)
        for part in os.environ.get("AUX_MODELS", "").split(";"):
            if ":" in part:
                nome, ms = part.split(":", 1)
                conf[nome.strip().lower()] = _split(ms)
        vistas = [Vista(p, conf[p.name]) for p in self.providers if conf.get(p.name)]
        c = copy.copy(self)
        c.providers = vistas + list(self.providers)
        c.esforco = "low"
        return c

    def __init__(self):
        self.providers = load_providers()
        if not self.providers and os.environ.get("ATHENA_SISTEMA") != "1":
            raise RuntimeError(
                "Nenhum provedor de IA configurado. Coloque pelo menos uma chave no .env "
                "(GROQ_API_KEY, GEMINI_API_KEY ou OPENROUTER_API_KEY).")

    # compatibilidade com partes antigas do código
    @property
    def model(self) -> str:
        p = self.providers[0]
        return f"{p.name}/{p.models[0]}"

    def describe(self) -> list[dict]:
        now = time.time()
        return [{"name": p.name, "models": p.models, "vision": p.vision,
                 "paused": not p.available(), "reason": p.cooldown_reason,
                 "paused_models": {k: r for k, (t, r) in p.model_pauses.items() if t > now}}
                for p in self.providers]

    # ---------------------------------------------------------------- HTTP
    def _post(self, p: Provider, payload: dict) -> dict:
        headers = {
            "Content-Type": "application/json",
            "Accept": "application/json",
            # alguns provedores recusam (403) o identificador padrão do requests
            "User-Agent": "Athena/1.0",
        }
        if p.key:
            headers["Authorization"] = f"Bearer {p.key}"
        try:
            p.conta()
            resp = requests.post(f"{p.base}/chat/completions", headers=headers, json=payload, timeout=120)
        except requests.exceptions.RequestException as e:
            raise LLMError(f"sem conexão ({e.__class__.__name__})", status=503)

        if resp.ok:
            data = resp.json()
            if not data.get("error") and data.get("choices"):
                return data
            err = data.get("error") or {}
            msg = err.get("message") if isinstance(err, dict) else str(err) or "resposta vazia"
            code = err.get("code") if isinstance(err, dict) else None
            raise LLMError(f"{msg}", status=code if isinstance(code, int) else 502)

        detail = ""
        try:
            body = resp.json()
            if isinstance(body, list) and body:  # o Gemini às vezes devolve uma lista
                body = body[0]
            err = body.get("error", body)
            detail = err.get("message") if isinstance(err, dict) else str(err)
        except ValueError:
            detail = resp.text[:300].strip()
        raise LLMError(f"{resp.status_code} {resp.reason} — {detail or 'sem detalhes'}", status=resp.status_code)

    # ---------------------------------------------------------------- chat
    def chat(self, messages: list[dict], temperature: float = 0.7, vision: bool = False) -> dict:
        """Tenta os provedores em ordem. Retorna
        {"content", "usage", "model", "provider", "attempts": [mensagens do que falhou]}."""
        attempts: list[str] = []
        last_error: LLMError | None = None

        candidates = [p for p in self.providers if (p.vision or not vision)]
        if not self.providers:
            raise LLMError("nenhuma chave de IA configurada ainda (coloque uma na primeira vez ou em Ajustes)", status=400)
        if not candidates:
            raise LLMError("nenhum provedor configurado enxerga imagens", status=400)

        for p in candidates:
            if not p.available():
                attempts.append(f"{p.name}: pausado ({p.cooldown_reason})")
                continue

            # No OpenRouter, todos os modelos vão num pedido só e ele troca sozinho.
            batches = [p.models] if p.is_openrouter and len(p.models) > 1 else [[m] for m in p.models]
            for models in batches:
                mkey = "+".join(models)
                if not p.model_available(mkey):
                    attempts.append(f"{p.name}/{mkey}: pausado ({p.model_pauses[mkey][1]})")
                    continue
                payload = self._payload(p, models, messages, temperature)

                for retry in range(3):  # no máximo 1 nova tentativa por modelo (+1 se recusar o "esforço")
                    try:
                        data = self._post(p, payload)
                        msg = data["choices"][0]["message"]
                        return {
                            "content": msg.get("content") or "",
                            "usage": data.get("usage") or {},
                            "model": data.get("model") or models[0],
                            "provider": p.name,
                            "attempts": attempts,
                        }
                    except LLMError as e:
                        last_error = e
                        text = str(e)
                        if self._tira_esforco(p, payload, e):
                            continue
                        if e.status in (401, 403):
                            p.pause(30 * 60, "chave recusada")
                            attempts.append(f"{p.name}: chave recusada ({text[:90]})")
                            break
                        if e.status == 429 and QUOTA_RE.search(text):
                            # só este modelo fica pausado; os outros do provedor seguem valendo
                            p.pause_model(mkey, 60 * 60, "cota do dia esgotada")
                            attempts.append(f"{p.name}/{mkey}: cota esgotada, pausado por 1h")
                            break
                        if e.status == 404:   # o modelo saiu do catálogo do provedor: não insiste por 6 h
                            p.pause_model(mkey, 6 * 3600, "modelo indisponível")
                            attempts.append(f"{p.name}/{mkey}: modelo indisponível (404), pausado por 6h")
                            break
                        if e.status in TEMPORARY and retry == 0:
                            time.sleep(1.5)
                            continue
                        attempts.append(f"{p.name}/{mkey}: {text[:90]}")
                        if e.status == 429:  # limite por minuto deste modelo
                            p.pause_model(mkey, 60, "limite por minuto")
                        elif e.status in TEMPORARY:  # provedor fora do ar: pula os outros modelos dele
                            p.pause(60, "fora do ar")
                        break
                if not p.available():
                    break  # provedor pausado: não adianta tentar os outros modelos dele

        msg = "todos os provedores falharam"
        if attempts:
            msg += ": " + " | ".join(attempts[-4:])
        raise LLMError(msg, status=getattr(last_error, "status", 502))

    # ---------------------------------------------------------------- streaming
    def _open_stream(self, p: Provider, payload: dict):
        headers = {"Content-Type": "application/json", "Accept": "text/event-stream", "User-Agent": "Athena/1.0"}
        if p.key:
            headers["Authorization"] = f"Bearer {p.key}"
        p.conta()
        try:
            resp = requests.post(f"{p.base}/chat/completions", headers=headers,
                                 json={**payload, "stream": True}, timeout=(15, 120), stream=True)
        except requests.exceptions.RequestException as e:
            raise LLMError(f"sem conexão ({e.__class__.__name__})", status=503)
        if not resp.ok:
            detail = ""
            try:
                body = resp.json()
                if isinstance(body, list) and body:
                    body = body[0]
                err = body.get("error", body)
                detail = err.get("message") if isinstance(err, dict) else str(err)
            except ValueError:
                detail = resp.text[:300].strip()
            resp.close()
            raise LLMError(f"{resp.status_code} {resp.reason} — {detail or 'sem detalhes'}", status=resp.status_code)
        resp.encoding = "utf-8"   # sem isso, acentos chegam embaralhados
        return resp

    @staticmethod
    def _iter_sse(resp):
        """Lê o fluxo "data: {...}" do formato da OpenAI."""
        for raw in resp.iter_lines(decode_unicode=True):
            if not raw or raw.startswith(":"):     # linhas vazias e comentários (ex: "processando")
                continue
            if not raw.startswith("data:"):
                continue
            data = raw[5:].strip()
            if data == "[DONE]":
                return
            try:
                yield json.loads(data)
            except ValueError:
                continue

    def chat_stream(self, messages: list[dict], temperature: float = 0.7, vision: bool = False):
        """Igual ao chat(), mas entrega o texto aos pedaços. Gera:
        ("start", {"provider", "model"}) quando um provedor começa a responder,
        ("skip", "motivo") para cada provedor pulado,
        ("token", "texto"),
        ("done", {"usage", "model", "provider", "content"}).
        Se um provedor falhar ANTES do primeiro pedaço, passa para o próximo.
        Se falhar no meio da resposta, levanta LLMError."""
        last_error: LLMError | None = None
        candidates = [p for p in self.providers if (p.vision or not vision)]
        if not self.providers:
            raise LLMError("nenhuma chave de IA configurada ainda (coloque uma na primeira vez ou em Ajustes)", status=400)
        if not candidates:
            raise LLMError("nenhum provedor configurado enxerga imagens", status=400)

        for p in candidates:
            if not p.available():
                yield ("skip", f"{p.name}: pausado ({p.cooldown_reason})")
                continue
            batches = [p.models] if p.is_openrouter and len(p.models) > 1 else [[m] for m in p.models]
            for models in batches:
                mkey = "+".join(models)
                if not p.model_available(mkey):
                    yield ("skip", f"{p.name}/{mkey}: pausado ({p.model_pauses[mkey][1]})")
                    continue
                payload = self._payload(p, models, messages, temperature)

                try:
                    try:
                        resp = self._open_stream(p, payload)
                    except LLMError as e0:
                        if not self._tira_esforco(p, payload, e0):
                            raise
                        resp = self._open_stream(p, payload)
                except LLMError as e:
                    last_error = e
                    text = str(e)
                    if e.status in (401, 403):
                        p.pause(30 * 60, "chave recusada")
                        yield ("skip", f"{p.name}: chave recusada ({text[:90]})")
                        break
                    if e.status == 429 and QUOTA_RE.search(text):
                        p.pause_model(mkey, 60 * 60, "cota do dia esgotada")
                        yield ("skip", f"{p.name}/{mkey}: cota esgotada, pausado por 1h")
                        continue
                    yield ("skip", f"{p.name}/{mkey}: {text[:90]}")
                    if e.status == 404:
                        p.pause_model(mkey, 6 * 3600, "modelo indisponível")
                    if e.status == 429:
                        p.pause_model(mkey, 60, "limite por minuto")
                    elif e.status in TEMPORARY:
                        p.pause(60, "fora do ar")
                        break
                    continue

                # conectou: lê os pedaços
                started, parts, usage, model, fim = False, [], {}, models[0], ""
                try:
                    for obj in self._iter_sse(resp):
                        if obj.get("error"):
                            err = obj["error"]
                            msg = err.get("message") if isinstance(err, dict) else str(err)
                            code = err.get("code") if isinstance(err, dict) else None
                            raise LLMError(msg or "erro do provedor", status=code if isinstance(code, int) else 502)
                        model = obj.get("model") or model
                        u = obj.get("usage") or (obj.get("x_groq") or {}).get("usage")
                        if u:
                            usage = u
                        for ch in obj.get("choices") or []:
                            fim = ch.get("finish_reason") or fim
                            piece = (ch.get("delta") or {}).get("content")
                            if piece:
                                if not started:
                                    started = True
                                    yield ("start", {"provider": p.name, "model": model})
                                parts.append(piece)
                                yield ("token", piece)
                except LLMError as e:
                    resp.close()
                    if started:
                        raise LLMError(f"a resposta foi interrompida no meio: {e}", status=e.status)
                    last_error = e
                    if e.status == 429 and QUOTA_RE.search(str(e)):
                        p.pause_model(mkey, 60 * 60, "cota do dia esgotada")
                    yield ("skip", f"{p.name}/{mkey}: {str(e)[:90]}")
                    continue
                except requests.exceptions.RequestException as e:
                    resp.close()
                    if started:
                        raise LLMError(f"a conexão caiu no meio da resposta ({e.__class__.__name__})", status=503)
                    last_error = LLMError(str(e), status=503)
                    yield ("skip", f"{p.name}/{mkey}: conexão caiu")
                    continue
                resp.close()
                if not started:
                    last_error = LLMError("resposta vazia", status=502)
                    yield ("skip", f"{p.name}/{mkey}: resposta vazia")
                    continue
                yield ("done", {"usage": usage, "model": model, "provider": p.name, "content": "".join(parts), "fim": fim})
                return

        raise LLMError("todos os provedores falharam" + (f" (último erro: {last_error})" if last_error else ""),
                       status=getattr(last_error, "status", 502))
