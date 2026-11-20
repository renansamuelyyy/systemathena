"""
Modo anônimo: a Athena conversa sem entregar NADA do que sabe sobre o Senhor.

Com ele ligado:
- a memória (fatos, hábitos, padrões) não vai para a IA e não aprende nada novo;
- o aprendiz da memória e o observador dos padrões ficam pausados (eles mandariam dados para a IA);
- a cidade do Senhor não entra no mapa ("a X km da sua casa");
- a conversa anônima tem um histórico só dela, que é apagado ao ligar e ao desligar;
- o áudio das respostas não fica guardado em cache e as imagens geradas não vão para a galeria;
- as chamadas à IA vão só para o provedor escolhido para o anônimo.

O provedor próprio do anônimo (ex.: BeaverAI) é configurado no .env e NUNCA entra na corrente normal:
    ANONIMO_API_BASE=https://.../v1
    ANONIMO_API_KEY=...
    ANONIMO_MODELS=modelo1,modelo2
"""
from __future__ import annotations

import json
import os
import threading
from urllib.parse import urlparse

import caminhos

_lock = threading.Lock()
_estado = {"ativo": False}
INICIAR = ("desligado", "ligado", "lembrar")


def _arq() -> str:
    return caminhos.dados("anonimo.json")


def config() -> dict:
    c = {"provedor": "anonimo", "iniciar": "desligado", "ultimo": False}
    try:
        with open(_arq(), encoding="utf-8") as f:
            d = json.load(f)
        if isinstance(d, dict):
            c.update({k: d[k] for k in c if k in d})
    except (OSError, ValueError):
        pass
    if c["iniciar"] not in INICIAR:
        c["iniciar"] = "desligado"
    return c


def _salvar(c: dict) -> None:
    tmp = _arq() + ".tmp"
    with open(tmp, "w", encoding="utf-8") as f:
        json.dump(c, f, ensure_ascii=False, indent=1)
    os.replace(tmp, _arq())


def iniciar() -> None:
    """Ao ligar a Athena: começa ligado ou desligado conforme a escolha do Senhor."""
    c = config()
    _estado["ativo"] = c["iniciar"] == "ligado" or (c["iniciar"] == "lembrar" and bool(c["ultimo"]))


def ativo() -> bool:
    return bool(_estado["ativo"])


def ligar(on: bool) -> bool:
    with _lock:
        _estado["ativo"] = bool(on)
        c = config()
        c["ultimo"] = bool(on)
        try:
            _salvar(c)
        except OSError:
            pass
    return ativo()


def ajustar(provedor: str | None = None, iniciar_como: str | None = None) -> dict:
    with _lock:
        c = config()
        if provedor is not None:
            c["provedor"] = str(provedor)[:40] or "anonimo"
        if iniciar_como in INICIAR:
            c["iniciar"] = iniciar_como
        _salvar(c)
    return c


# ------------------------------------------------------------------ provedor do anônimo
def dedicado_cfg() -> dict | None:
    base = os.environ.get("ANONIMO_API_BASE", "").strip()
    models = [m.strip() for m in os.environ.get("ANONIMO_MODELS", os.environ.get("ANONIMO_MODEL", "")).split(",") if m.strip()]
    if not base or not models:
        return None
    return {"base": base, "key": os.environ.get("ANONIMO_API_KEY", "").strip(), "models": models,
            "vision": os.environ.get("ANONIMO_VISION", "0").strip().lower() in ("1", "sim", "true", "yes")}


def opcoes(llm) -> list[dict]:
    """O que dá para escolher como cérebro do modo anônimo."""
    ded = dedicado_cfg()
    out = [{"id": "anonimo", "rotulo": "Provedor próprio do anônimo" + (f" · {urlparse(ded['base']).hostname}" if ded else ""),
            "ok": bool(ded), "nota": ", ".join(ded["models"][:3]) if ded else "configure ANONIMO_API_BASE e ANONIMO_MODELS no .env"}]
    out.append({"id": "corrente", "rotulo": "A corrente normal (" + " → ".join(p.name for p in llm.providers) + ")", "ok": True, "nota": ""})
    for p in llm.providers:
        out.append({"id": p.name, "rotulo": f"Só o {p.name}", "ok": True, "nota": ", ".join(p.models[:2])})
    return out


class SemProvedor(RuntimeError):
    pass


_cache: dict = {}


def cliente(llm):
    """O cliente de IA do anônimo, já restrito ao provedor escolhido. Nunca cai em silêncio para outro."""
    from llm_client import Provider
    esc = config()["provedor"]
    if esc == "anonimo":
        ded = dedicado_cfg()
        if not ded:
            raise SemProvedor("o provedor próprio do modo anônimo não está configurado (ANONIMO_API_BASE e "
                              "ANONIMO_MODELS no .env). Escolha outro nas configurações do modo anônimo.")
        chave = (ded["base"], ded["key"], tuple(ded["models"]))
        if _cache.get("ded_k") != chave:
            _cache["ded_k"] = chave
            _cache["ded_p"] = Provider("anonimo", ded["base"], ded["key"], ded["models"], ded["vision"])
        provs = [_cache["ded_p"]]
    elif esc == "corrente":
        provs = list(llm.providers)
    else:
        provs = [p for p in llm.providers if p.name == esc]
        if not provs:
            raise SemProvedor(f"o provedor \"{esc}\" escolhido para o modo anônimo não está configurado.")
    return llm.restrito(provs, anonimo=True)
