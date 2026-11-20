"""
Memória da Athena — Fase 2: o que o Senhor FAZ.

A Athena observa como o Senhor usa ela e monta, com o tempo, o retrato dos hábitos dele:
  🎵 música   o que toca, ouve até o fim, repete, pula, "gostei" / "odeio essa" (por hora do dia)
  📍 GPS      para onde vai, a pé ou de carro, em que horário
  📰 notícias as categorias que ele abre
  💬 assuntos sobre o que ele puxa conversa
  ⚡ recursos o que ele mais usa (hologramas, voos, ISS, Cérebro…)
  🕒 horário  quando ele usa a Athena (dia da semana × hora)

Com isso: "toca qualquer coisa" escolhe do gosto dele (e nunca o que ele odeia), e a IA recebe um resumo curto
dos hábitos que têm a ver com o pedido. Tudo em memoria/habitos.json, no PC dele.
"""
from __future__ import annotations

import json
import math
import os
import random
import re
import threading
import time
import unicodedata
from datetime import datetime

import anonimo
import memoria

_lock = threading.RLock()
LIMITE = 6000          # eventos guardados um a um; os mais antigos viram só contagem (sem perder o gosto)
TIPOS = ("musica", "gps", "noticia", "assunto", "recurso", "uso")
CLIMA = {"chuva": None, "t": 0}   # atualizado pelo módulo de padrões (está chovendo agora na cidade do Senhor?)


def _arq() -> str:
    return os.path.join(memoria.PASTA, "habitos.json")


def _ler() -> dict:
    try:
        with open(_arq(), encoding="utf-8") as f:
            d = json.load(f)
            if isinstance(d, dict):
                d.setdefault("eventos", [])
                d.setdefault("antigos", {})
                return d
    except (OSError, ValueError):
        pass
    return {"eventos": [], "antigos": {}}


def _gravar(d: dict) -> None:
    os.makedirs(memoria.PASTA, exist_ok=True)
    tmp = _arq() + ".tmp"
    with open(tmp, "w", encoding="utf-8") as f:
        json.dump(d, f, ensure_ascii=False, separators=(",", ":"))
    os.replace(tmp, _arq())


def _norm(s: str) -> str:
    s = unicodedata.normalize("NFD", (s or "").lower())
    return "".join(c for c in s if unicodedata.category(c) != "Mn").strip()


# ------------------------------------------------------------------ música: quem é o artista
_RUIDO = re.compile(r"\s*[\(\[][^)\]]*(official|oficial|video|v[ií]deo|clipe|lyric|letra|audio|[áa]udio|hd|4k|remaster|ao vivo|live)[^)\]]*[\)\]]", re.I)


def artista_de(titulo: str, artista: str = "") -> str:
    """O YouTube chama o canal de 'HozierVEVO' e o título de 'Hozier - Take Me To Church (Official Video)'.
    Aqui sai só 'Hozier'."""
    t = _RUIDO.sub("", titulo or "")
    canal = re.sub(r"(?i)\s*(vevo|official|oficial|- topic|topic|music|tv|channel|records)\s*$", "", artista or "").strip(" -–—|")
    m = re.match(r"^\s*([^-–—|]{2,60}?)\s*[-–—|]\s+(.{2,})$", t)
    if m:
        a = m.group(1)
        # "Numb - Linkin Park": quando o canal bate com o lado direito, o artista é o da direita
        if canal and _norm(canal) and _norm(canal) in _norm(m.group(2)) and _norm(canal) not in _norm(m.group(1)):
            a = m.group(2)
    else:
        a = canal or artista or ""
    a = re.sub(r"(?i)\s*(vevo|official|oficial|- topic|topic|music|tv|channel|records)\s*$", "", a).strip(" -–—|")
    a = re.split(r"(?i)\s+(?:feat\.?|ft\.?|part\.?|x|&|,)\s+", a)[0]
    return a.strip()[:60]


def musica_de(titulo: str, artista: str = "") -> str:
    t = _RUIDO.sub("", titulo or "")
    m = re.match(r"^\s*([^-–—|]{2,60}?)\s*[-–—|]\s+(.{2,80})$", t)
    if not m:
        return t.strip()[:80]
    ar = artista_de(titulo, artista)
    return (m.group(1) if _norm(ar) and _norm(ar) in _norm(m.group(2)) and _norm(ar) not in _norm(m.group(1)) else m.group(2)).strip()[:80]


# ------------------------------------------------------------------ registrar
def registrar(tipo: str, dados: dict | None = None) -> None:
    if tipo not in TIPOS or anonimo.ativo() or not memoria.estado().get("aprender", True):   # anônimo: não registra
        return
    dados = {k: (str(v)[:120] if isinstance(v, str) else v) for k, v in (dados or {}).items() if v is not None}
    ev = {"t": int(time.time()), "k": tipo, **dados}
    if tipo == "musica":
        ev["ar"] = artista_de(dados.get("titulo", ""), dados.get("artista", ""))
        ev["mu"] = musica_de(dados.get("titulo", ""), dados.get("artista", ""))
        if CLIMA.get("chuva") is not None and time.time() - CLIMA.get("t", 0) < 1800:
            ev["chuva"] = bool(CLIMA["chuva"])   # Fase 3: o que o Senhor ouve quando chove
    with _lock:
        d = _ler()
        d["eventos"].append(ev)
        if len(d["eventos"]) > LIMITE:
            velhos, d["eventos"] = d["eventos"][:1000], d["eventos"][1000:]
            for e in velhos:
                _acumula(d["antigos"], e)
        _gravar(d)


def _acumula(acc: dict, e: dict) -> None:
    """Resume um evento antigo em contagens (o detalhe some, o gosto fica)."""
    k = e.get("k")
    if k == "musica" and e.get("ar"):
        m = acc.setdefault("musica", {})
        m[e["ar"]] = round(m.get(e["ar"], 0) + _peso_musica(e.get("acao")), 2)
    elif k == "gps" and e.get("destino"):
        g = acc.setdefault("gps", {})
        g[e["destino"]] = g.get(e["destino"], 0) + 1
    elif k in ("noticia", "assunto", "recurso"):
        key = e.get("categoria") or e.get("assunto") or e.get("nome")
        if key:
            g = acc.setdefault(k, {})
            g[key] = g.get(key, 0) + 1
    h = acc.setdefault("grade", [[0] * 24 for _ in range(7)])
    dt = datetime.fromtimestamp(e.get("t", 0))
    h[dt.weekday()][dt.hour] += 1


def _peso_musica(acao: str | None) -> float:
    return {"tocou": 1.0, "terminou": 2.0, "repetiu": 3.0, "gostei": 6.0, "pulou": -1.5, "odeio": -12.0}.get(acao or "", 0.0)


# ------------------------------------------------------------------ assuntos das conversas (sem IA: regras simples)
ASSUNTOS = [
    ("programação", r"\b(c[oó]digo|python|javascript|html|css|programa|script|bug|api|site|deploy|github|flask)"),
    ("inteligência artificial", r"\b(ia\b|intelig[eê]ncia artificial|chatgpt|claude|gemini|groq|llm|modelo de ia|gateia)"),
    ("espaço e astronomia", r"\b(iss|esta[cç][aã]o espacial|planeta|nasa|gal[aá]xia|estrela|lua\b|sat[eé]lite|foguete|astronom|universo|buraco negro)"),
    ("games", r"\b(jogo|game|ps5|playstation|xbox|gta|minecraft|fortnite|free fire|valorant|steam|nintendo)"),
    ("futebol", r"\b(futebol|gol\b|campeonato|brasileir[aã]o|time\b|sport\b|n[aá]utico|santa cruz|flamengo|corinthians|copa)"),
    ("música", r"\b(m[uú]sica|cantor|banda|[aá]lbum|show\b|spotify|playlist|hozier)"),
    ("estudos", r"\b(escola|prova|mat[eé]ria|estudar|li[cç][aã]o|professor|enem|vestibular|f[ií]sica|qu[ií]mica|matem[aá]tica|biologia|hist[oó]ria)"),
    ("clima", r"\b(chuva|tempo\b|previs[aã]o|temperatura|calor|frio|sol\b)"),
    ("dinheiro", r"\b(dinheiro|pre[cç]o|d[oó]lar|cota[cç][aã]o|bitcoin|pix|sal[aá]rio|vender|lucro|juntar)"),
    ("negócios", r"\b(cliente|neg[oó]cio|empresa|esquadro|or[cç]amento|venda|marketing|whatsapp business)"),
    ("saúde e corpo", r"\b(sa[uú]de|dor\b|m[eé]dico|rem[eé]dio|sono|dormir|treino|academia|dieta|corpo humano|[oó]rg[aã]o)"),
    ("filmes e séries", r"\b(filme|s[eé]rie|netflix|anime|marvel|cinema|temporada|epis[oó]dio)"),
    ("história e geografia", r"\b(guerra|imp[eé]rio|pa[ií]s|capital|continente|mapa|onde fica|hist[oó]ria do)"),
    ("tecnologia", r"\b(pc\b|computador|celular|notebook|placa de v[ií]deo|windows|chrome|ram\b|processador|internet)"),
    ("comida", r"\b(comida|receita|lanche|pizza|hamb[uú]rguer|caf[eé]|a[cç]a[ií]|almo[cç]o|jantar)"),
]
_ASS_RX = [(n, re.compile(r, re.I)) for n, r in ASSUNTOS]


def assuntos_de(texto: str) -> list[str]:
    return [n for n, rx in _ASS_RX if rx.search(texto or "")][:3]


def observar_conversa(texto: str) -> None:
    for a in assuntos_de(texto):
        registrar("assunto", {"assunto": a})
    registrar("uso", {})


# ------------------------------------------------------------------ perfil
PARTES = (("madrugada", 0, 5), ("manhã", 5, 12), ("tarde", 12, 18), ("noite", 18, 24))


def parte_do_dia(h: int | None = None) -> str:
    h = datetime.now().hour if h is None else h
    return next(n for n, a, b in PARTES if a <= h < b)


def perfil() -> dict:
    with _lock:
        d = _ler()
    ev, acc = d["eventos"], d["antigos"]
    agora = time.time()

    def rec(e):   # o que é recente pesa mais (meia-vida de ~60 dias)
        return 0.5 ** ((agora - e.get("t", agora)) / (60 * 86400))

    # 🎵 música
    art, por_parte, faixas, odeio, pulos = {}, {n: {} for n, _, _ in PARTES}, {}, {}, {}
    for a, v in (acc.get("musica") or {}).items():
        art[a] = art.get(a, 0) + v * 0.5
    for e in ev:
        if e["k"] != "musica" or not e.get("ar"):
            continue
        w = _peso_musica(e.get("acao")) * rec(e)
        art[e["ar"]] = art.get(e["ar"], 0) + w
        p = parte_do_dia(datetime.fromtimestamp(e["t"]).hour)
        por_parte[p][e["ar"]] = por_parte[p].get(e["ar"], 0) + w
        key = (e["ar"] + " — " + e.get("mu", "")).strip(" —")
        f = faixas.setdefault(key, {"artista": e["ar"], "musica": e.get("mu", ""), "score": 0.0, "n": 0})
        f["score"] += w
        f["n"] += 1
        if e.get("acao") == "odeio":
            odeio[key] = e["ar"]
        if e.get("acao") == "pulou":
            pulos[e["ar"]] = pulos.get(e["ar"], 0) + 1
    top = sorted(((a, s) for a, s in art.items() if s > 0.9), key=lambda x: -x[1])
    musica = {
        "artistas": [{"nome": a, "score": round(s, 1)} for a, s in top[:12]],
        "por_parte": {p: [a for a, s in sorted(v.items(), key=lambda x: -x[1]) if s > 0.9][:4] for p, v in por_parte.items()},
        "favoritas": [f for f in sorted(faixas.values(), key=lambda x: -x["score"]) if f["score"] >= 5][:12],
        "evita": sorted({a for a, s in art.items() if s < -3} | {a for a, n in pulos.items() if n >= 3 and art.get(a, 0) < 2})[:12],
        "odeio": sorted(odeio)[:30],
    }
    # 📍 GPS, 📰 notícias, 💬 assuntos, ⚡ recursos
    def conta(tipo, campo):
        c = dict(acc.get(tipo) or {})
        for e in ev:
            if e["k"] == tipo and e.get(campo):
                c[e[campo]] = c.get(e[campo], 0) + 1
        return [{"nome": k, "n": v} for k, v in sorted(c.items(), key=lambda x: -x[1])][:10]
    lugares = conta("gps", "destino")
    for l in lugares:
        hs = [datetime.fromtimestamp(e["t"]) for e in ev if e["k"] == "gps" and e.get("destino") == l["nome"]]
        modos = [e.get("modo") for e in ev if e["k"] == "gps" and e.get("destino") == l["nome"] and e.get("modo")]
        if hs:
            l["parte"] = max(set(parte_do_dia(h.hour) for h in hs), key=lambda p: sum(parte_do_dia(h.hour) == p for h in hs))
        if modos:
            l["modo"] = max(set(modos), key=modos.count)
    # 🕒 quando usa (dia da semana × hora)
    grade = [row[:] for row in (acc.get("grade") or [[0] * 24 for _ in range(7)])]
    for e in ev:
        dt = datetime.fromtimestamp(e["t"])
        grade[dt.weekday()][dt.hour] += 1
    tot_h = [sum(grade[d][h] for d in range(7)) for h in range(24)]
    tot_d = [sum(grade[d]) for d in range(7)]
    return {"musica": musica, "lugares": lugares, "noticias": conta("noticia", "categoria"), "assuntos": conta("assunto", "assunto"),
            "recursos": conta("recurso", "nome"), "grade": grade, "pico_hora": _pico(tot_h), "dia_mais": _dia(tot_d),
            "eventos": len(ev) + sum(sum(r) for r in (acc.get("grade") or [])), "desde": ev[0]["t"] if ev else None}


def _pico(tot_h: list[int]) -> str | None:
    if sum(tot_h) < 8:
        return None
    best = max(range(24), key=lambda h: tot_h[h] + tot_h[(h + 1) % 24] + tot_h[(h + 2) % 24])
    return f"{best:02d}h–{(best + 3) % 24:02d}h"


_DIAS = ("segunda", "terça", "quarta", "quinta", "sexta", "sábado", "domingo")


def _dia(tot_d: list[int]) -> str | None:
    if sum(tot_d) < 15:
        return None
    m = max(range(7), key=lambda i: tot_d[i])
    return _DIAS[m] if tot_d[m] > 1.25 * (sum(tot_d) / 7) else None


# ------------------------------------------------------------------ usar: escolher música e resumo para a IA
GENERICO = re.compile(r"^(?:qualquer coisa|qualquer uma|qualquer m[uú]sica|qualquer|algo|alguma coisa|alguma|aleat[oó]ri[oa]|"
                      r"uma aleat[oó]ria|que eu goste|que eu curta|que eu gosto|do meu gosto|da minha vibe|minhas? favoritas?|"
                      r"o de sempre|surpreend\w*|sei l[aá]|o que (?:voc[eê]|vc) quiser|o que quiser|qualquer coisa boa|"
                      r"(?:algo|alguma) (?:bo[ma]|legal|massa|top)|(?:uma )?m[uú]sica boa|m[uú]sica|m[uú]sicas|som|sonzinho|uma m[uú]sica|um som|"
                      r"qualquer som|alguma m[uú]sica|m[uú]sica aleat[oó]ria)$", re.I)


def e_generico(q: str) -> bool:
    q = re.sub(r"\s+(?:pra mim|para mim|a[íi]|por favor|agora)$", "", (q or "").strip(" .!?"), flags=re.I)
    q = re.sub(r"^(?:algo|alguma coisa|uma m[uú]sica|um som|alguma m[uú]sica)\s+(?=que |do |da )", "", q, flags=re.I)
    return bool(GENERICO.match(q))


def escolher_musica(recentes: list[str] | None = None) -> dict | None:
    """Uma música do gosto do Senhor para "toca qualquer coisa". None se ainda não sabe o gosto dele."""
    p = perfil()["musica"]
    arts = [a for a in p["artistas"] if a["nome"] not in p["evita"]]
    if not arts:
        return None
    recentes = [_norm(r) for r in (recentes or [])][-5:]
    parte = parte_do_dia()
    da_hora = set(p["por_parte"].get(parte, []))
    pesos = []
    for a in arts:
        w = max(0.5, a["score"]) * (1.8 if a["nome"] in da_hora else 1.0)
        if _norm(a["nome"]) in recentes:
            w *= 0.15
        pesos.append(w)
    fav = [f for f in p["favoritas"] if f["artista"] not in p["evita"] and f["musica"]]
    if fav and random.random() < 0.3:
        f = random.choice(fav[:6])
        return {"query": f"{f['artista']} {f['musica']}", "artista": f["artista"], "musica": f["musica"], "motivo": "favorita",
                "parte": parte}
    a = random.choices(arts, weights=pesos, k=1)[0]
    return {"query": a["nome"], "artista": a["nome"], "musica": "", "motivo": "da_hora" if a["nome"] in da_hora else "gosto",
            "parte": parte}


def bloqueadas() -> dict:
    p = perfil()["musica"]
    return {"faixas": p["odeio"], "artistas": [a for a in p["evita"]]}


FEEDBACK = [
    ("odeio", re.compile(r"^(?:athena[,!]?\s*)?(?:odeio|detesto|n[aã]o gosto d|n[aã]o curto|n[aã]o suporto|que m[uú]sica (?:ruim|chata|horr[ií]vel)|"
                         r"(?:essa|esta) (?:m[uú]sica )?(?:[eé] )?(?:ruim|chata|horr[ií]vel|n[aã]o)|n[aã]o (?:toca|bota|coloca) mais (?:essa|isso|esse)|"
                         r"tira essa|nunca mais (?:toca|bota|coloca))", re.I)),
    ("gostei", re.compile(r"^(?:athena[,!]?\s*)?(?:gostei|amei|adorei|curti|que m[uú]sica (?:boa|linda|top|massa|foda)|"
                          r"(?:essa|esta) (?:m[uú]sica )?(?:[eé] )?(?:boa|top|linda|massa|foda|demais)|amo essa|adoro essa|"
                          r"(?:essa|esta) [eé] (?:muito )?boa)", re.I)),
]


def feedback_cmd(msg: str) -> str | None:
    m = (msg or "").strip()
    if len(m) > 80:
        return None
    for acao, rx in FEEDBACK:
        if rx.search(m):
            return acao
    return None


def contexto(pergunta: str) -> str:
    """Resumo curto dos hábitos que interessam ao pedido (vai junto com a pergunta para a IA)."""
    p = perfil()
    if p["eventos"] < 5:
        return ""
    n = _norm(pergunta)
    lin = []
    mu = p["musica"]
    quer_musica = re.search(r"m[uú]sic|toca|cant|banda|playlist|som\b|ouvir|artista", n)
    if mu["artistas"] and quer_musica:
        s = "Música: mais ouve " + ", ".join(a["nome"] for a in mu["artistas"][:5])
        hora = mu["por_parte"].get(parte_do_dia(), [])
        if hora and quer_musica:
            s += f"; nesta hora do dia ({parte_do_dia()}) costuma ouvir " + ", ".join(hora[:3])
        if mu["evita"]:
            s += "; não curte " + ", ".join(mu["evita"][:4])
        lin.append(s + ".")
    if p["lugares"] and re.search(r"rota|chego|caminho|ir (?:pra|para|at)|gps|onde|lugar|perto|tr[aâ]nsito|sair", n):
        lin.append("Lugares que mais vai: " + ", ".join(
            l["nome"] + (f" ({l.get('parte')}" + (f", {_MODO.get(l.get('modo'), '')}" if l.get("modo") else "") + ")" if l.get("parte") else "")
            for l in p["lugares"][:4]) + ".")
    if p["assuntos"]:
        lin.append("Assuntos que mais puxa: " + ", ".join(a["nome"] for a in p["assuntos"][:4]) + ".")
    if p["noticias"] and re.search(r"not[ií]cia|jornal|aconteceu|novidade", n):
        lin.append("Notícias que mais abre: " + ", ".join(a["nome"] for a in p["noticias"][:3]) + ".")
    quando = []
    if p["pico_hora"]:
        quando.append("costuma usar a Athena entre " + p["pico_hora"])
    if p["dia_mais"]:
        quando.append("mais às " + p["dia_mais"] + "s")
    if quando:
        q = "; ".join(quando)
        lin.append(q[0].upper() + q[1:] + ".")
    if not lin:
        return ""
    return ("## Hábitos do Senhor (observados por você, não ditos por ele)\n" + "\n".join("- " + l for l in lin) +
            "\nUse como intuição de quem conhece o Senhor de perto; são observações, não certezas.")


_MODO = {"car": "de carro", "moto": "de moto", "foot": "a pé", "bike": "de bike", "walk": "a pé"}


def apagar() -> None:
    with _lock:
        try:
            os.remove(_arq())
        except OSError:
            pass
