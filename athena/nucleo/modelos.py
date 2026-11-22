"""
Seletor de modelo: quais cérebros o Senhor pode escolher na hora, por modo.

- "Automático" = a corrente normal (Groq → Gemini → OpenRouter…), que troca sozinha quando um falha.
  É o padrão SEMPRE que a Athena abre.
- Cada modelo da corrente também aparece sozinho (ex.: "GPT-OSS 120B · Groq").
- BeaverAI (rede comunitária, uma chave só — BEAVERAI_API_KEY no .env):
    · Gemma 4 31B e Nemotron 3.5 Super → todos os modos;
    · DeepSeek V4.1 Flash e MeroMero 26B → EXCLUSIVOS do modo Evil, e ligam o modo anônimo sozinhos.
- Modelo escolhido que falha → a Athena avisa (não troca escondido por outro).
- "Estrito" (DeepSeek): as regras do servidor dele limitam o tamanho e exigem cache alto;
  a Athena se ajusta (agent.py) e as tarefas de fundo nunca usam esse modelo.
"""
from __future__ import annotations

import os
import re

from llm_client import Provider, Vista

BEAVER_BASE_PADRAO = "https://net.beaverai.org/v1"

# ---------------------------------------------------------------- BeaverAI
BEAVER = [
    {"id": "beaver:gemma4", "nome": "Gemma 4 31B", "modelo": "drummer/google/gemma-4-31b-it",
     "desc": "O Gemma 4 do Google · confiável e bom em português", "tags": ["BeaverAI", "lê imagens"],
     "modos": ["bom", "medio", "evil"], "visao": True, "esforco": False, "anon": False, "estrito": False},
    {"id": "beaver:nemotron", "nome": "Nemotron 3.5 Super", "modelo": "serranoprime1/nvidia/nemotron-3.5-super-vl:free",
     "desc": "NVIDIA · lê imagens e aguenta conversas enormes", "tags": ["BeaverAI", "lê imagens"],
     "modos": ["bom", "medio", "evil"], "visao": True, "esforco": False, "anon": False, "estrito": False},
    {"id": "beaver:deepseek", "nome": "DeepSeek V4.1 Flash", "modelo": "blue/dealignai/DeepSeek-V4.1-Flash-1017-UNCENSORED-FP8",
     "desc": "O mais inteligente do BeaverAI · sem censura", "tags": ["só no Evil", "sem censura", "lê imagens"],
     "modos": ["evil"], "visao": True, "esforco": True, "anon": True, "estrito": True},
    {"id": "beaver:meromero", "nome": "MeroMero 26B", "modelo": "Sheer/MeroMero-26B-A4B-Uncensored-Q8--zerofata+llmfan46",
     "desc": "Feito para conversa e histórias · sem censura", "tags": ["só no Evil", "sem censura"],
     "modos": ["evil"], "visao": False, "esforco": False, "anon": True, "estrito": False},
]
_POR_ID = {m["id"]: m for m in BEAVER}

# nomes bonitos para os modelos da corrente
_NOMES = [
    (r"gpt-oss-120b", "GPT-OSS 120B", "O mais forte do Groq · rápido"),
    (r"gpt-oss-20b", "GPT-OSS 20B", "Leve e muito rápido"),
    (r"qwen3[.\d]*-?(\d+b)", None, "Qwen · bom em raciocínio"),
    (r"gemma-4-31b", "Gemma 4 31B", "O Gemma 4 do Google"),
    (r"gemini-flash-lite", "Gemini Flash Lite", "Gemini leve e rápido"),
    (r"gemini-flash", "Gemini Flash", "Gemini rápido · lê imagens"),
    (r"gemini.*pro", "Gemini Pro", "O Gemini mais caprichado"),
    (r"^openrouter/free$", "Sorteio grátis", "O OpenRouter escolhe um modelo grátis"),
    (r"llama", None, "Llama · da Meta"),
]
class _Nomes(dict):
    """Nome bonito do provedor; os que o Senhor cadastrou ("Outro") usam o nome que ele deu."""
    def get(self, k, padrao=None):
        if k in self:
            return self[k]
        import os
        return os.environ.get(f"{str(k).upper()}_NOME") or padrao


_PROV = _Nomes({"groq": "Groq", "gemini": "Gemini", "openrouter": "OpenRouter", "principal": "Principal", "anonimo": "Anônimo",
                "mistral": "Mistral", "cerebras": "Cerebras", "nvidia": "NVIDIA", "sambanova": "SambaNova", "cohere": "Cohere",
                "deepseek": "DeepSeek", "openai": "OpenAI", "anthropic": "Claude", "xai": "Grok"})


def _bonito(modelo: str) -> tuple[str, str]:
    for pad, nome, desc in _NOMES:
        m = re.search(pad, modelo, re.I)
        if m:
            if nome is None:
                base = modelo.split("/")[-1].replace("-", " ").replace("_", " ")
                nome = re.sub(r"\b(\w)", lambda x: x.group(1).upper(), base)
                nome = re.sub(r"(\d+)b\b", r"\1B", nome, flags=re.I)
            return nome, desc
    base = modelo.split("/")[-1].split(":")[0]
    return base, ""


def beaver_cfg() -> dict | None:
    """Endereço e chave do BeaverAI (BEAVERAI_API_KEY, ou a do modo anônimo se ele já apontar para o BeaverAI)."""
    base = os.environ.get("BEAVERAI_API_BASE", "").strip() or BEAVER_BASE_PADRAO
    key = os.environ.get("BEAVERAI_API_KEY", "").strip()
    if not key and "beaverai" in os.environ.get("ANONIMO_API_BASE", "").lower():
        key = os.environ.get("ANONIMO_API_KEY", "").strip()
    return {"base": base, "key": key} if key else None


_beaver_prov: dict = {}


def _provedor_beaver() -> Provider | None:
    cfg = beaver_cfg()
    if not cfg:
        return None
    k = (cfg["base"], cfg["key"])
    if _beaver_prov.get("k") != k:   # um objeto só: as pausas por cota valem para todos os modelos dele
        _beaver_prov["k"] = k
        _beaver_prov["p"] = Provider("beaverai", cfg["base"], cfg["key"], [m["modelo"] for m in BEAVER], True)
    return _beaver_prov["p"]


def _modo_ok(info: dict, modo: str) -> bool:
    return modo in info.get("modos", ["bom", "medio", "evil"])


def lista(llm, modo: str) -> list[dict]:
    """O que aparece no seletor para este modo (o primeiro é sempre o Automático)."""
    out = [{"id": "auto", "nome": "Automático", "desc": "A corrente: " + " → ".join(_PROV.get(p.name, p.name) for p in llm.providers)
            + " · troca sozinho se um falhar", "tags": [], "ok": True, "esforco": True, "anon": False, "visao": True, "grupo": "auto"}]
    for p in llm.providers:
        for m in p.models:
            nome, desc = _bonito(m)
            tags = [_PROV.get(p.name, p.name)]
            if p.vision:
                tags.append("lê imagens")
            out.append({"id": f"{p.name}:{m}", "nome": nome, "desc": desc or f"{_PROV.get(p.name, p.name)} · {m}", "tags": tags,
                        "ok": True, "esforco": bool(re.search(r"gpt-oss|gemini", m, re.I)), "anon": False,
                        "visao": p.vision, "grupo": "corrente", "modelo": m})
    tem_chave = beaver_cfg() is not None
    for info in BEAVER:
        if not _modo_ok(info, modo):
            continue
        out.append({**{k: info[k] for k in ("id", "nome", "desc", "tags", "esforco", "anon", "visao", "estrito", "modelo")},
                    "ok": tem_chave, "grupo": "beaver", "nota": "" if tem_chave else "coloque BEAVERAI_API_KEY no .env"})
    return out


class Escolha(Exception):
    """A escolha não vale (modelo só do Evil, chave faltando…). A mensagem vai para o Senhor."""


def info(escolha: str) -> dict:
    return _POR_ID.get(escolha or "", {})


def cliente(llm, escolha: str, modo: str, esforco: str = ""):
    """O cliente da IA para esta escolha. Automático = a corrente de sempre."""
    esf = {"baixo": "low", "medio": "medium", "alto": "high"}.get(esforco or "", "")
    if not escolha or escolha == "auto":
        c = llm.restrito(llm.providers, anonimo=llm.anonimo)
    elif escolha in _POR_ID:
        inf = _POR_ID[escolha]
        if not _modo_ok(inf, modo):
            raise Escolha(f"o {inf['nome']} é exclusivo do modo Evil.")
        p = _provedor_beaver()
        if p is None:
            raise Escolha("o BeaverAI não está configurado: coloque BEAVERAI_API_KEY no .env.")
        c = llm.restrito([Vista(p, [inf["modelo"]])], anonimo=inf["anon"] or llm.anonimo)
    else:
        nome, _, modelo = escolha.partition(":")
        prov = next((p for p in llm.providers if p.name == nome and modelo in p.models), None)
        if prov is None:
            raise Escolha(f"o modelo \"{escolha}\" não está mais configurado.")
        c = llm.restrito([Vista(prov, [modelo])], anonimo=llm.anonimo)
    c.esforco = esf
    c.escolhido = "" if escolha in ("", "auto") else escolha
    return c


def sem_estritos(llm):
    """Para tarefas de fundo (Gerente, Diretor, holograma): tira os modelos "estritos" (DeepSeek).
    None = não sobrou nenhum (a tarefa segue sem IA)."""
    if llm is None:
        return None
    estritos = {m["modelo"] for m in BEAVER if m["estrito"]}
    provs = []
    for p in llm.providers:
        ms = [m for m in p.models if m not in estritos]
        if ms:
            provs.append(p if ms == list(p.models) else Vista(p, ms))
    if not provs:
        return None
    c = llm.restrito(provs, anonimo=llm.anonimo)
    c.esforco = ""
    return c


def estrito(llm) -> bool:
    """Este cliente vai falar com um modelo "estrito" (regras de tamanho e cache do DeepSeek)?"""
    estritos = {m["modelo"] for m in BEAVER if m["estrito"]}
    return bool(llm) and any(m in estritos for p in llm.providers for m in p.models[:1])


# ---------------------------------------------------------------- quem escreve os prompts de imagem
ESCRITOR_SYS = {
    "gerar": ("You write prompts for an image generation model (Z-Image / Qwen-Image / FLUX). Turn the user's request "
              "(any language) into ONE detailed English prompt: subject, setting, style, lighting, colors, camera and "
              "composition. Keep everything the user asked for, add nothing they did not imply, no refusals, no warnings. "
              "Answer with the prompt only, in one paragraph, under 120 words."),
    "editar": ("Translate the user's photo-edit request (any language) into ONE short, literal English instruction for an "
               "image EDITING model. Rules: say ONLY the change the user asked for, nothing more; do not add style, mood, "
               "lighting, background or quality words they did not ask for; do not merge it with any other instruction; "
               "max 25 words; imperative (e.g. 'Change the shirt color to red.'). Answer with the instruction only."),
}


def escritor_prompt(llm, modo: str, anon: bool):
    """Quem escreve o prompt de imagem: no modo Evil, o DeepSeek (BeaverAI, sem censura) — só quando ele está
    configurado e o anônimo está desligado (o anônimo fala só com o provedor dele). Nos outros casos, o modelo
    pequeno da corrente normal. Desligue o DeepSeek com EVIL_PROMPT_DEEPSEEK=off."""
    if modo == "evil" and not anon and beaver_cfg() and os.environ.get("EVIL_PROMPT_DEEPSEEK", "on").lower() not in ("off", "false", "0"):
        try:
            return cliente(llm, "beaver:deepseek", "evil", ""), "DeepSeek"
        except Exception:
            pass
    if anon:
        return llm, ""
    try:
        return llm.auxiliar(), ""
    except Exception:
        return llm, ""


def escrever_prompt(llm, tipo: str, pedido: str, modo: str, anon: bool, base: str = "", limite: float = 25.0) -> tuple[str, str]:
    """(prompt em inglês, quem escreveu). Vazio se não deu a tempo — quem chamou segue com o que tinha."""
    import threading
    c, quem = escritor_prompt(llm, modo, anon)
    if c is None:
        return "", ""
    msg = f"User request: {pedido}"      # na edição, só o pedido: misturar com a instrução do estilo fazia o editor mexer no cenário
    out: dict = {}

    def vai():
        try:
            r = c.chat([{"role": "system", "content": ESCRITOR_SYS[tipo]}, {"role": "user", "content": msg[:3000]}], temperature=0.6)
            out["t"] = (r.get("content") or "").strip()
        except Exception as e:
            out["e"] = e

    t = threading.Thread(target=vai, daemon=True)
    t.start()
    t.join(limite)
    txt = out.get("t") or ""
    txt = txt.split("</think>")[-1].strip().strip('"“”').strip()
    if txt.lower().startswith(("prompt:", "instruction:")):
        txt = txt.split(":", 1)[1].strip()
    return (" ".join(txt.split())[:900], quem) if len(txt) > 8 else ("", "")
