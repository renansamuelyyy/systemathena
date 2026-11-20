"""
A Athena puxando assunto (a "Athena tagarela").

Ela fala com o Senhor sem ele pedir, POR VOZ (nada vai para o chat), quando tem um motivo de verdade:
  alertas    chuva chegando, o PC sofrendo (CPU/memória/disco)          → a partir de "Atenta"
  companhia  o Senhor voltou, a música acabou, bom dia / boa noite,
             continuar um assunto, as tarefas, os hábitos              → a partir de "Companheira"
  papo       comentário, curiosidade, piada, notícia, a música tocando → só na "Tagarela"

Quem decide QUANDO é este módulo (níveis, intervalos, horário de silêncio, assuntos ligados, "fica quieta").
Quem escreve O QUE dizer é a IA, com o motivo e os dados na mão. Ela pode responder NADA quando não vale a pena:
aí a Athena fica quieta. Nunca fala com o Senhor digitando, falando, com ela respondendo ou no horário de silêncio.
Se ele não responde, ela espera cada vez mais até a próxima (e para de puxar papo depois de 3 sem resposta).

Configuração em dados/tagarela.json (Configurações → Jeito da Athena).
"""
from __future__ import annotations

import difflib
import json
import os
import random
import re
import threading
import time
import uuid
from datetime import datetime

import caminhos

ARQ = os.path.join(caminhos.DADOS, "tagarela.json")
NIVEIS = ("quieta", "atenta", "companheira", "tagarela")
ASSUNTOS = {
    "clima": "Clima e chuva",
    "musica": "Música",
    "tarefas": "Tarefas",
    "habitos": "Hábitos",
    "noticias": "Notícias",
    "sistema": "O PC",
    "papo": "Papo livre",
}
ASSUNTOS_DICA = {
    "clima": "Avisa a chuva chegando e comenta o tempo no bom dia",
    "musica": "Comenta a música tocando e oferece mais quando a fila acaba",
    "tarefas": "Lembra o que falta na lista de tarefas (uma vez por dia)",
    "habitos": "Usa o que ela aprendeu do Senhor (o que costuma ouvir, os assuntos)",
    "noticias": "Comenta uma manchete do dia, de vez em quando",
    "sistema": "Avisa quando a CPU, a memória ou o disco do PC estão no limite",
    "papo": "Curiosidades, perguntas sobre o dia, opiniões e piadas",
}
PADRAO = {"nivel": "tagarela", "silencio": {"ligado": True, "de": "23:00", "ate": "07:00"},
          "assuntos": {k: True for k in ASSUNTOS}, "pausada": False}

# por nível: intervalo mínimo entre conversas puxadas (s) e quanto tempo o Senhor tem que estar quieto antes (s)
RITMO = {"companheira": {"intervalo": 20 * 60, "quieto": 60}, "tagarela": {"intervalo": 6 * 60, "quieto": 20}}
ALERTA_REPETE = {"chuva": 3 * 3600, "cpu": 30 * 60, "ram": 30 * 60, "disco": 6 * 3600}
VOLTOU_MIN = 20 * 60          # ficou fora pelo menos isso para contar como "voltou"
SEM_RESPOSTA_MAX = 3          # depois de 3 conversas puxadas sem resposta: só alertas até ele falar de novo

_lock = threading.RLock()
_st = {"ult": 0.0, "ult_alerta": {}, "sem_resposta": 0, "recentes": [], "pendentes": {}, "dia_bom_dia": "", "dia_boa_noite": "",
       "dia_tarefas": "", "musica_comentada": "", "ult_noticia": 0.0, "ult_tipo": {}}


# ---------------------------------------------------------------- configuração
def config() -> dict:
    try:
        with open(ARQ, encoding="utf-8") as f:
            c = json.load(f)
    except (OSError, ValueError):
        c = {}
    out = json.loads(json.dumps(PADRAO))
    if c.get("nivel") in NIVEIS:
        out["nivel"] = c["nivel"]
    s = c.get("silencio") or {}
    for k in ("ligado", "de", "ate"):
        if k in s:
            out["silencio"][k] = bool(s[k]) if k == "ligado" else (s[k] if re.fullmatch(r"\d{1,2}:\d{2}", str(s[k])) else out["silencio"][k])
    for k in ASSUNTOS:
        if k in (c.get("assuntos") or {}):
            out["assuntos"][k] = bool(c["assuntos"][k])
    out["pausada"] = bool(c.get("pausada"))
    return out


def salvar(novo: dict) -> dict:
    c = config()
    if novo.get("nivel") in NIVEIS:
        c["nivel"] = novo["nivel"]
        if novo["nivel"] != "quieta":
            c["pausada"] = False
    if isinstance(novo.get("silencio"), dict):
        for k in ("ligado", "de", "ate"):
            if k in novo["silencio"]:
                v = novo["silencio"][k]
                if k == "ligado":
                    c["silencio"]["ligado"] = bool(v)
                elif re.fullmatch(r"\d{1,2}:\d{2}", str(v)):
                    c["silencio"][k] = str(v).zfill(5)
    if isinstance(novo.get("assuntos"), dict):
        for k, v in novo["assuntos"].items():
            if k in ASSUNTOS:
                c["assuntos"][k] = bool(v)
    if "pausada" in novo:
        c["pausada"] = bool(novo["pausada"])
    os.makedirs(os.path.dirname(ARQ), exist_ok=True)
    tmp = ARQ + ".tmp"
    with open(tmp, "w", encoding="utf-8") as f:
        json.dump(c, f, ensure_ascii=False, indent=1)
    os.replace(tmp, ARQ)
    return c


def _min(hhmm: str) -> int:
    h, m = hhmm.split(":")
    return int(h) * 60 + int(m)


def em_silencio(c: dict | None = None, agora: datetime | None = None) -> bool:
    c = c or config()
    s = c["silencio"]
    if not s["ligado"]:
        return False
    agora = agora or datetime.now()
    m, de, ate = agora.hour * 60 + agora.minute, _min(s["de"]), _min(s["ate"])
    return (de <= m < ate) if de < ate else (m >= de or m < ate)


# ---------------------------------------------------------------- o Senhor respondeu / ela falou
def senhor_falou() -> None:
    """Qualquer mensagem do Senhor: zera o "sem resposta" (ela volta a puxar assunto no ritmo normal)."""
    with _lock:
        _st["sem_resposta"] = 0


def confirmar(fid: str) -> dict | None:
    """A página tocou a fala: conta no ritmo e volta o que guardar no histórico."""
    with _lock:
        p = _st["pendentes"].pop(fid, None)
        if not p:
            return None
        agora = time.time()
        if p["alerta"]:
            _st["ult_alerta"][p["motivo"]] = agora
        else:
            _st["ult"] = agora
            _st["sem_resposta"] += 1
        _st["ult_tipo"][p["motivo"]] = agora
        _st["recentes"] = (_st["recentes"] + [p["fala"]])[-12:]
        for k, v in (p.get("marca") or {}).items():
            _st[k] = v
        return p


# ---------------------------------------------------------------- motivos
def _parte(h: int) -> str:
    return "madrugada" if h < 5 else "manhã" if h < 12 else "tarde" if h < 18 else "noite"


def _ok(c: dict, nivel_min: str, assunto: str) -> bool:
    return NIVEIS.index(c["nivel"]) >= NIVEIS.index(nivel_min) and c["assuntos"].get(assunto, True)


def motivos(c: dict, pg: dict, anon: bool, fontes: dict) -> list[dict]:
    """Os motivos que existem AGORA, do mais importante para o menos. Cada um: {motivo, alerta, assunto, dados, marca?}."""
    agora, hoje = time.time(), datetime.now().strftime("%Y-%m-%d")
    h = datetime.now().hour
    out: list[dict] = []
    ua = _st["ult_alerta"]

    # ---- alertas (Atenta)
    if _ok(c, "atenta", "clima"):
        try:
            r = fontes["chuva"]() if fontes.get("chuva") else None
        except Exception:
            r = None
        if r and r.get("starts_in") is not None and r["starts_in"] <= 60 and agora - ua.get("chuva", 0) > ALERTA_REPETE["chuva"]:
            out.append({"motivo": "chuva", "alerta": True, "assunto": "clima",
                        "dados": f"Vai começar a chover em uns {max(5, r['starts_in'])} minutos na cidade do Senhor"
                                 f" (chuva {r.get('level') or 'fraca'}{', com raios' if r.get('storm') else ''})."})
    if _ok(c, "atenta", "sistema"):
        cpu, ram, disco = pg.get("cpu"), pg.get("ram"), pg.get("disco")
        if isinstance(cpu, (int, float)) and cpu >= 92 and pg.get("cpu_alto_s", 0) >= 45 and agora - ua.get("cpu", 0) > ALERTA_REPETE["cpu"]:
            out.append({"motivo": "cpu", "alerta": True, "assunto": "sistema",
                        "dados": f"O processador do PC está em {round(cpu)}% há mais de {int(pg['cpu_alto_s'])} segundos."
                                 + (f" O que mais gasta: {pg['cpu_top']}." if pg.get("cpu_top") else "")})
        if isinstance(ram, (int, float)) and ram >= 93 and agora - ua.get("ram", 0) > ALERTA_REPETE["ram"]:
            out.append({"motivo": "ram", "alerta": True, "assunto": "sistema", "dados": f"A memória RAM do PC está em {round(ram)}%."})
        if isinstance(disco, (int, float)) and disco >= 95 and agora - ua.get("disco", 0) > ALERTA_REPETE["disco"]:
            out.append({"motivo": "disco", "alerta": True, "assunto": "sistema", "dados": f"O disco do PC está {round(disco)}% cheio."})

    if anon:                          # no anônimo: só alertas, nada pessoal
        return out

    # ---- companhia (Companheira)
    if _ok(c, "companheira", "papo") and pg.get("voltou_s", 0) >= VOLTOU_MIN:
        fora = int(pg["voltou_s"] // 60)
        out.append({"motivo": "voltou", "alerta": False, "assunto": "papo", "forca": True,
                    "dados": f"O Senhor acabou de voltar para o computador depois de uns {fora} minutos fora"
                             f" (agora é {_parte(h)}, {datetime.now().strftime('%H:%M')})."})
    if _ok(c, "companheira", "musica") and pg.get("musica_acabou"):
        out.append({"motivo": "musica_acabou", "alerta": False, "assunto": "musica", "forca": True,
                    "dados": f"A música acabou e o player parou" + (f" (a última foi \"{pg['musica_acabou']}\")." if isinstance(pg["musica_acabou"], str) else ".")
                             + (" " + fontes["gosto"]() if fontes.get("gosto") else "")})
    if _ok(c, "companheira", "papo") and 5 <= h < 12 and _st["dia_bom_dia"] != hoje and pg.get("primeira_do_dia"):
        clima_txt = ""
        if c["assuntos"].get("clima") and fontes.get("clima_hoje"):
            try:
                clima_txt = " Clima de hoje: " + fontes["clima_hoje"]()
            except Exception:
                clima_txt = ""
        out.append({"motivo": "bom_dia", "alerta": False, "assunto": "papo", "forca": True, "marca": {"dia_bom_dia": hoje},
                    "dados": f"É a primeira vez que o Senhor aparece hoje; são {datetime.now().strftime('%H:%M')} da manhã.{clima_txt}"})
    if _ok(c, "companheira", "papo") and h >= 22 and _st["dia_boa_noite"] != hoje and pg.get("ocioso_s", 0) >= 60:
        out.append({"motivo": "tarde_da_noite", "alerta": False, "assunto": "papo", "marca": {"dia_boa_noite": hoje},
                    "dados": f"Já são {datetime.now().strftime('%H:%M')} e o Senhor continua no computador."})
    if _ok(c, "companheira", "tarefas") and _st["dia_tarefas"] != hoje and fontes.get("tarefas"):
        pend = fontes["tarefas"]()
        if pend:
            out.append({"motivo": "tarefas", "alerta": False, "assunto": "tarefas", "marca": {"dia_tarefas": hoje},
                        "dados": f"Na lista de tarefas do Senhor ainda falta: {'; '.join(pend[:4])}" + (f" (e mais {len(pend) - 4})" if len(pend) > 4 else "") + "."})
    if _ok(c, "companheira", "papo") and fontes.get("conversa"):
        conv = fontes["conversa"]()
        if conv:
            out.append({"motivo": "continuar", "alerta": False, "assunto": "papo",
                        "dados": "A conversa recente com o Senhor (continue um assunto dela de um jeito natural, se fizer sentido):\n" + conv})
    if _ok(c, "companheira", "habitos") and fontes.get("habitos"):
        hab = fontes["habitos"]()
        if hab:
            out.append({"motivo": "habitos", "alerta": False, "assunto": "habitos", "dados": hab})

    # ---- papo (Tagarela)
    if _ok(c, "tagarela", "musica") and pg.get("musica_tocando") and pg["musica_tocando"] != _st["musica_comentada"]:
        out.append({"motivo": "musica_tocando", "alerta": False, "assunto": "musica", "marca": {"musica_comentada": pg["musica_tocando"]},
                    "dados": f"Está tocando agora: \"{pg['musica_tocando']}\". Um comentário curto sobre ela (ou o artista), como quem curte junto."})
    if _ok(c, "tagarela", "noticias") and fontes.get("noticia") and agora - _st["ult_noticia"] > 90 * 60:
        n = fontes["noticia"]()
        if n:
            out.append({"motivo": "noticia", "alerta": False, "assunto": "noticias", "marca": {"ult_noticia": agora},
                        "dados": f"Manchete de agora: \"{n}\". Comente com o Senhor, curto, do seu jeito."})
    if _ok(c, "tagarela", "papo"):
        out.append({"motivo": "papo", "alerta": False, "assunto": "papo",
                    "dados": f"Momento tranquilo ({_parte(h)}, {datetime.now().strftime('%H:%M')}). Puxe um papo leve com o Senhor: "
                             "uma curiosidade, uma pergunta sobre o dia ou o que ele está fazendo, uma opinião ou uma piada — "
                             "de preferência ligada ao que você sabe dele."})
    return out


def escolher(c: dict, pg: dict, anon: bool, fontes: dict) -> tuple[dict | None, str]:
    """O motivo da vez (ou None) e o porquê de não falar."""
    if c["nivel"] == "quieta":
        return None, "nível Quieta"
    if c.get("pausada"):
        return None, "o Senhor pediu para ela ficar quieta"
    for k, porque in (("digitando", "o Senhor está digitando"), ("ouvindo", "o microfone está ouvindo"),
                      ("falando", "ela está falando"), ("respondendo", "ela está respondendo")):
        if pg.get(k):
            return None, porque
    if em_silencio(c):
        return None, "horário de silêncio"
    agora = time.time()
    ms = motivos(c, pg, anon, fontes)
    alertas = [m for m in ms if m["alerta"]]
    if alertas:
        return alertas[0], ""
    if c["nivel"] == "atenta":
        return None, "sem alerta (nível Atenta)"
    if _st["sem_resposta"] >= SEM_RESPOSTA_MAX:
        return None, f"{_st['sem_resposta']} conversas sem resposta: espera o Senhor falar"
    r = RITMO[c["nivel"]]
    espera = r["intervalo"] * (2 ** min(3, _st["sem_resposta"]))
    fortes = [m for m in ms if m.get("forca")]           # voltou, música acabou, bom dia: valem na hora (intervalo menor)
    if fortes and agora - _st["ult"] > min(espera, 3 * 60):
        return fortes[0], ""
    if agora - _st["ult"] < espera:
        return None, f"intervalo ({int((espera - (agora - _st['ult'])) // 60)} min para a próxima)"
    if pg.get("ocioso_s", 0) < r["quieto"]:
        return None, "o Senhor mexeu há pouco"
    resto = [m for m in ms if not m.get("forca")]
    if not resto:
        return None, "nenhum motivo agora"
    # varia: tira o tipo usado por último e sorteia entre os melhores, com peso para os primeiros (mais concretos)
    ult = _st["ult_tipo"]
    resto.sort(key=lambda m: ult.get(m["motivo"], 0))
    pesos = [3 if m["motivo"] not in ("papo",) else 1 for m in resto]
    return random.choices(resto, weights=pesos, k=1)[0], ""


# ---------------------------------------------------------------- a IA escreve a fala
REGRAS = """## Agora você vai PUXAR ASSUNTO com o Senhor, por voz, sem ele ter pedido
Você está ao lado dele, como uma pessoa de verdade. Diga UMA coisa curta (1 ou 2 frases, até umas 35 palavras) por causa
do motivo abaixo.
- Fala natural de gente, em português do Brasil, do seu jeito (o seu modo atual). Sem listas, emojis, links, aspas ou @@.
- Faça sentido com o motivo e os dados; não invente fatos que não estão aqui.
- Não comece sempre com "Senhor": varie. Não repita nem pareça com o que você disse há pouco.
- Se não houver nada que valha a pena dizer agora, responda só: NADA"""


def similar(a: str, b: str) -> float:
    return difflib.SequenceMatcher(None, a.lower(), b.lower()).ratio()


def escrever(llm, sistema: str, m: dict, memoria_txt: str = "", conversa: str = "") -> str:
    recentes = _st["recentes"][-6:]
    partes = [f"MOTIVO: {m['motivo']}", f"DADOS: {m['dados']}", f"AGORA: {datetime.now().strftime('%A, %d/%m %H:%M')}"]
    if memoria_txt:
        partes.append(memoria_txt)
    if conversa and m["motivo"] != "continuar":
        partes.append("Conversa recente (para não repetir e manter o fio):\n" + conversa)
    if recentes:
        partes.append("Você já disse há pouco (NÃO repita): " + " | ".join(f'"{r}"' for r in recentes))
    r = llm.chat([{"role": "system", "content": sistema + "\n\n" + REGRAS},
                  {"role": "user", "content": "\n\n".join(partes) + "\n\nA sua fala:"}], temperature=0.95)
    return limpar(r.get("content") or "", recentes)


def limpar(t: str, recentes: list[str] | None = None) -> str:
    t = re.sub(r"(?is)<think>.*?</think>", "", t or "")
    t = re.sub(r"^\s*@@\s*fala\s*:?\s*", "", t.strip(), flags=re.I)
    t = t.replace("@@", "").strip().strip('"“”*`').strip()
    t = re.sub(r"\s+", " ", t)
    if not t or re.fullmatch(r"(?i)nada[.!]?", t) or t.upper().startswith("NADA"):
        return ""
    frases = re.findall(r"[^.!?…]+[.!?…]*", t)
    if len(t) > 240 and frases:
        t = "".join(frases[:2]).strip()
    if len(t) > 300:
        return ""
    for r in recentes or []:
        if similar(t, r) > 0.72:
            return ""
    return t


def registrar_pendente(m: dict, fala: str) -> str:
    fid = uuid.uuid4().hex[:10]
    with _lock:
        _st["pendentes"][fid] = {"fala": fala, "motivo": m["motivo"], "alerta": m["alerta"], "marca": m.get("marca"), "t": time.time()}
        for k in [k for k, v in _st["pendentes"].items() if time.time() - v["t"] > 600]:
            _st["pendentes"].pop(k, None)
    return fid


def estado() -> dict:
    with _lock:
        return {"sem_resposta": _st["sem_resposta"], "ultima": _st["ult"], "recentes": list(_st["recentes"][-5:])}


def _reset_teste() -> None:
    with _lock:
        _st.update({"ult": 0.0, "ult_alerta": {}, "sem_resposta": 0, "recentes": [], "pendentes": {}, "dia_bom_dia": "", "dia_boa_noite": "",
                    "dia_tarefas": "", "musica_comentada": "", "ult_noticia": 0.0, "ult_tipo": {}})
