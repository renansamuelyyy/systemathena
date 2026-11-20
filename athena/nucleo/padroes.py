"""
Memória da Athena — Fase 3: os padrões ("conhecer o Senhor mais que ele mesmo").

Ela cruza o que o Senhor DIZ (memoria.py) com o que ele FAZ (habitos.py) e percebe coisas que ele talvez nunca
tenha notado. Tudo vira PALPITE até o Senhor confirmar:

  palpite    ela acha, ainda não sabe            → de vez em quando pergunta "acertei?"
  confirmado o Senhor disse que sim              → vira um detalhe da memória (passa a ser usado nas respostas)
  negado     o Senhor disse que não              → ela não volta a sugerir aquilo

Ela também se adianta (avisos proativos) e escreve, toda semana, o "relatório do Senhor".
Nunca dá diagnóstico de saúde ou de humor: percebe padrões de uso, não rotula o Senhor.

Arquivo: memoria/padroes.json
"""
from __future__ import annotations

import json
import os
import re
import threading
import time
import uuid
from collections import Counter, defaultdict
from datetime import datetime, timedelta

import anonimo
import habitos
import memoria

_lock = threading.RLock()
_llm = None
_worker = None
ATIVO = os.environ.get("ATHENA_PADROES", "1") != "0"
DIAS = ("segunda", "terça", "quarta", "quinta", "sexta", "sábado", "domingo")
_MODO = {"car": "de carro", "moto": "de moto", "foot": "a pé", "walk": "a pé", "bike": "de bike"}


# ------------------------------------------------------------------ arquivo
def _arq() -> str:
    return os.path.join(memoria.PASTA, "padroes.json")


def _ler() -> dict:
    try:
        with open(_arq(), encoding="utf-8") as f:
            d = json.load(f)
    except (OSError, ValueError):
        d = {}
    d.setdefault("palpites", [])
    d.setdefault("relatorios", [])
    d.setdefault("avisos", [])
    d.setdefault("ctrl", {})
    return d


def _gravar(d: dict) -> None:
    os.makedirs(memoria.PASTA, exist_ok=True)
    tmp = _arq() + ".tmp"
    with open(tmp, "w", encoding="utf-8") as f:
        json.dump(d, f, ensure_ascii=False, indent=1)
    os.replace(tmp, _arq())


def _agora() -> str:
    return datetime.now().isoformat(timespec="seconds")


def _parte(h: int) -> str:
    return habitos.parte_do_dia(h)


def _lista(xs: list[str]) -> str:
    xs = [x for x in xs if x]
    return xs[0] if len(xs) == 1 else ", ".join(xs[:-1]) + " e " + xs[-1] if xs else ""


# ------------------------------------------------------------------ detectores (estatística simples, sem IA)
def detectar() -> list[dict]:
    """Os padrões que os dados mostram agora. Cada um: {id, tipo, texto, cat, forca, evid}."""
    ev = habitos._ler()["eventos"]
    agora = time.time()
    out = []
    mus = [e for e in ev if e["k"] == "musica" and e.get("ar") and e.get("acao") in ("tocou", "terminou", "repetiu", "gostei")]

    # 1) música × parte do dia
    if len(mus) >= 20:
        geral = Counter(e["ar"] for e in mus)
        tot = sum(geral.values())
        por = defaultdict(Counter)
        for e in mus:
            por[_parte(datetime.fromtimestamp(e["t"]).hour)][e["ar"]] += 1
        for parte, c in por.items():
            n = sum(c.values())
            if n < 8:
                continue
            tops = []
            for ar, k in c.most_common(3):
                share, base = k / n, geral[ar] / tot
                if share >= 0.25 and share / max(base, 1e-6) >= 1.5:
                    tops.append(ar)
            if tops:
                out.append({"id": f"musica_parte:{parte}:{tops[0]}", "tipo": "musica", "cat": "gostos",
                            "texto": f"De {parte}, o Senhor costuma ouvir {_lista(tops[:2])}.",
                            "forca": round(min(1.0, n / 40), 2), "evid": f"{n} músicas de {parte}"})

    # 2) música × chuva
    chuva = [e for e in mus if e.get("chuva") is True]
    seco = [e for e in mus if e.get("chuva") is False]
    if len(chuva) >= 6 and len(seco) >= 10:
        cc, cs = Counter(e["ar"] for e in chuva), Counter(e["ar"] for e in seco)
        for ar, k in cc.most_common(2):
            s1, s0 = k / len(chuva), cs.get(ar, 0) / len(seco)
            if s1 >= 0.25 and s1 >= 1.7 * max(s0, 0.02):
                out.append({"id": f"musica_chuva:{ar}", "tipo": "musica", "cat": "gostos",
                            "texto": f"Quando chove, o Senhor ouve mais {ar}.", "forca": round(min(1.0, len(chuva) / 20), 2),
                            "evid": f"{k} de {len(chuva)} músicas em dias de chuva"})
                break

    # 3) pula numa parte do dia o que costuma ouvir em outra
    pul = [e for e in ev if e["k"] == "musica" and e.get("acao") == "pulou" and e.get("ar")]
    if pul:
        cp = Counter((e["ar"], _parte(datetime.fromtimestamp(e["t"]).hour)) for e in pul)
        gosta = {a["nome"] for a in habitos.perfil()["musica"]["artistas"] if a["score"] >= 8}
        fim_outras = Counter((e["ar"], _parte(datetime.fromtimestamp(e["t"]).hour)) for e in mus if e.get("acao") in ("terminou", "repetiu", "gostei"))
        for (ar, parte), k in cp.most_common(12):
            ouve_em_outra = sum(n for (a2, p2), n in fim_outras.items() if a2 == ar and p2 != parte)
            fim_aqui = fim_outras.get((ar, parte), 0)
            if k >= 3 and ar in gosta and ouve_em_outra >= 4 and k > fim_aqui:
                out.append({"id": f"pula_parte:{parte}:{ar}", "tipo": "musica", "cat": "manias",
                            "texto": f"O Senhor gosta de {ar}, mas costuma pular quando é de {parte}.",
                            "forca": round(min(1.0, k / 6), 2), "evid": f"pulou {k}× de {parte}"})

    # 4) rotina de lugares (dias de semana / fim de semana × parte do dia)
    gps = [e for e in ev if e["k"] == "gps" and e.get("destino")]
    grupos = defaultdict(list)
    for e in gps:
        dt = datetime.fromtimestamp(e["t"])
        grupos[(e["destino"], "semana" if dt.weekday() < 5 else "fim", _parte(dt.hour))].append(e)
    for (dest, tipo_dia, parte), es in grupos.items():
        if len(es) < 3:
            continue
        horas = sorted(datetime.fromtimestamp(e["t"]).hour + datetime.fromtimestamp(e["t"]).minute / 60 for e in es)
        h = horas[len(horas) // 2]
        modos = Counter(e.get("modo") for e in es if e.get("modo"))
        modo = _MODO.get(modos.most_common(1)[0][0], "") if modos else ""
        quando = "Nos dias de semana" if tipo_dia == "semana" else "Nos fins de semana"
        out.append({"id": f"rotina:{dest}:{tipo_dia}:{parte}", "tipo": "rotina", "cat": "rotina",
                    "texto": f"{quando}, o Senhor costuma ir para {dest}{' ' + modo if modo else ''} por volta das {int(h):02d}h.",
                    "forca": round(min(1.0, len(es) / 8), 2), "evid": f"{len(es)} rotas", "dest": dest, "hora": round(h, 2),
                    "dias": tipo_dia, "modo": modo})

    # 5) horário de uso e 6) dia mais movimentado
    p = habitos.perfil()
    if p["pico_hora"] and p["eventos"] >= 40:
        out.append({"id": f"uso_pico:{p['pico_hora']}", "tipo": "uso", "cat": "rotina",
                    "texto": f"O Senhor usa mais a Athena entre {p['pico_hora'].replace('–', ' e ')}.", "forca": 0.6, "evid": f"{p['eventos']} registros"})
    if p["dia_mais"]:
        out.append({"id": f"dia_mais:{p['dia_mais']}", "tipo": "uso", "cat": "rotina",
                    "texto": f"{p['dia_mais'].capitalize()} costuma ser o dia mais movimentado do Senhor.", "forca": 0.5,
                    "evid": "mapa de calor da semana"})

    # 7) assuntos × parte do dia
    ass = [e for e in ev if e["k"] == "assunto" and e.get("assunto")]
    if len(ass) >= 20:
        geral = Counter(e["assunto"] for e in ass)
        tot = sum(geral.values())
        por = defaultdict(Counter)
        for e in ass:
            por[_parte(datetime.fromtimestamp(e["t"]).hour)][e["assunto"]] += 1
        frases = []
        for parte in ("manhã", "tarde", "noite", "madrugada"):
            c = por.get(parte)
            if not c or sum(c.values()) < 6:
                continue
            a, k = c.most_common(1)[0]
            if k / sum(c.values()) >= 1.35 * geral[a] / tot and k >= 3:
                frases.append((parte, a))
        if len(frases) >= 2:
            t = "; ".join(f"de {pt}, mais de {a}" for pt, a in frases[:3])
            out.append({"id": "assunto_parte:" + "|".join(f"{pt}:{a}" for pt, a in frases[:3]), "tipo": "assunto", "cat": "rotina",
                        "texto": f"O Senhor muda de assunto conforme a hora: {t}.", "forca": 0.55, "evid": f"{len(ass)} conversas"})

    # 8) novidade da semana
    semana = [e for e in mus if agora - e["t"] < 7 * 86400]
    antes = Counter(e["ar"] for e in mus if agora - e["t"] >= 7 * 86400)
    for ar, k in Counter(e["ar"] for e in semana).most_common(5):
        if k >= 4 and antes.get(ar, 0) <= 1:
            out.append({"id": f"novidade:{ar}:{datetime.now():%Y-%W}", "tipo": "musica", "cat": "gostos",
                        "texto": f"Esta semana o Senhor descobriu {ar} e não para de ouvir.", "forca": 0.5, "evid": f"{k} vezes na semana",
                        "expira": agora + 10 * 86400})
            break

    # 9) notícias
    nots = p["noticias"]
    tot_n = sum(x["n"] for x in nots)
    if tot_n >= 10 and nots[0]["n"] / tot_n >= 0.45:
        out.append({"id": f"noticia:{nots[0]['nome']}", "tipo": "noticia", "cat": "gostos",
                    "texto": f"Das notícias, o Senhor quase sempre abre as de {nots[0]['nome']}.", "forca": 0.5,
                    "evid": f"{nots[0]['n']} de {tot_n} notícias abertas"})
    return out


def atualizar() -> dict:
    """Roda os detectores e junta com o que já existe (sem repetir, sem voltar com o que o Senhor negou)."""
    novos = detectar()
    with _lock:
        d = _ler()
        por_id = {x["id"]: x for x in d["palpites"]}
        agora = time.time()
        add = 0
        for n in novos:
            x = por_id.get(n["id"])
            if x:
                if x["status"] == "palpite":   # ainda não respondido: atualiza o texto e a força
                    x.update({k: n[k] for k in ("texto", "forca", "evid") if k in n})
                    for k in ("dest", "hora", "dias", "modo", "expira"):
                        if k in n:
                            x[k] = n[k]
                continue
            # mesma "família" negada há pouco (ex.: outro artista no mesmo padrão) → espera 30 dias
            fam = n["id"].split(":")[0] + ":" + (n["id"].split(":")[1] if ":" in n["id"] else "")
            if any(y["status"] == "negado" and y["id"].startswith(fam) and agora - y.get("resp_t", 0) < 30 * 86400 for y in d["palpites"]):
                continue
            n.update({"status": "palpite", "criado": _agora(), "origem": "dados"})
            d["palpites"].append(n)
            add += 1
        # palpites vencidos ("novidade da semana") somem se ninguém respondeu
        d["palpites"] = [x for x in d["palpites"] if not (x["status"] == "palpite" and x.get("expira") and x["expira"] < agora)]
        _gravar(d)
        return {"novos": add, "total": len(d["palpites"])}


def responder(pid: str, acertou: bool) -> dict | None:
    """O Senhor respondeu um palpite. Acertou → vira detalhe da memória. Errou → ela não insiste."""
    with _lock:
        d = _ler()
        x = next((y for y in d["palpites"] if y["id"] == pid), None)
        if not x:
            return None
        x["status"] = "confirmado" if acertou else "negado"
        x["resp_t"] = time.time()
        if acertou:
            f, _ = memoria.adicionar(x["texto"], x.get("cat") or "outros", origem="padrao")
            if f:
                x["fato"] = f["id"]
        elif x.get("fato"):
            memoria.remover(x["fato"])
        _gravar(d)
        return x


def pendentes() -> list[dict]:
    d = _ler()
    return sorted([x for x in d["palpites"] if x["status"] == "palpite"], key=lambda x: -x.get("forca", 0))


def perguntar() -> dict | None:
    """Um palpite para perguntar no chat, sem ser chato: no máximo 2 por dia e 3 h entre um e outro."""
    with _lock:
        d = _ler()
        c = d["ctrl"]
        hoje = datetime.now().strftime("%Y-%m-%d")
        if c.get("perg_dia") != hoje:
            c["perg_dia"], c["perg_n"] = hoje, 0
        if c.get("perg_n", 0) >= MAX_PERGUNTAS_DIA or time.time() - c.get("perg_t", 0) < INTERVALO_PERGUNTAS:
            return None
        ja = set(c.get("perguntados") or [])
        cand = [x for x in pendentes() if x["id"] not in ja and x.get("forca", 0) >= 0.4]
        if not cand:
            return None
        x = cand[0]
        c["perg_t"], c["perg_n"] = time.time(), c.get("perg_n", 0) + 1
        c["perguntados"] = (list(ja) + [x["id"]])[-200:]
        _gravar(d)
        return {"id": x["id"], "texto": x["texto"], "evid": x.get("evid", "")}


# frequência baixa de propósito: ela pergunta pouco e só quando tem algo bom
MAX_PERGUNTAS_DIA = int(os.environ.get("PADROES_PERGUNTAS_DIA", "1"))
INTERVALO_PERGUNTAS = float(os.environ.get("PADROES_INTERVALO_H", "20")) * 3600
MUSICA_A_CADA_DIAS = float(os.environ.get("PADROES_MUSICA_DIAS", "3"))       # sugestão "hora da música"
RELATORIO_A_CADA_DIAS = float(os.environ.get("PADROES_RELATORIO_DIAS", "14"))  # relatório do Senhor


# ------------------------------------------------------------------ se adiantar (avisos proativos)
def _clima_cidade() -> dict | None:
    try:
        import clima
        import geo
        h = geo.home()
        if not h:
            return None
        return clima.snapshot(h["lat"], h["lon"], h["name"])
    except Exception:
        return None


def checar_avisos(snap: dict | None = None) -> list[dict]:
    """Vê se vale avisar o Senhor de algo agora. Cada aviso sai uma vez só."""
    if not ATIVO or not memoria.estado().get("aprender", True):
        return []
    with _lock:
        d = _ler()
        c = d["ctrl"]
        hoje = datetime.now().strftime("%Y-%m-%d")
        dados = c.setdefault("avisados", {})
        dados = {k: v for k, v in dados.items() if v >= (datetime.now() - timedelta(days=10)).strftime("%Y-%m-%d")}
        c["avisados"] = dados
        novos = []
        agora = datetime.now()
        hnow = agora.hour + agora.minute / 60
        # A) rotina + chuva: "o senhor costuma ir para a Escola a pé às 7h e vai chover"
        rotinas = [x for x in d["palpites"] if x.get("tipo") == "rotina" and x["status"] != "negado"]
        for r in rotinas:
            if (r.get("dias") == "semana") != (agora.weekday() < 5):
                continue
            falta = r.get("hora", 0) - hnow
            chave = f"chuva:{hoje}"      # no máximo um aviso de chuva por dia, seja qual for a rotina
            if not (0.4 <= falta <= 2.6) or chave in dados:
                continue
            snap = snap if snap is not None else _clima_cidade()
            if not snap:
                break
            hh = f"{int(r['hora']):02d}:00"
            alvo = next((x for x in snap.get("hours", []) if x["t"] == hh), None)
            if alvo and alvo.get("pp", 0) >= 50:
                a_pe = r.get("modo") in ("a pé", "de bike", "de moto")
                novos.append({"id": uuid.uuid4().hex[:10], "tipo": "rotina_chuva", "t": time.time(),
                              "texto": f"O Senhor costuma ir para {r['dest']} {r.get('modo') or ''} por volta das {int(r['hora'])}h e há "
                                       f"{alvo['pp']}% de chance de chuva nesse horário." + (" Melhor levar o guarda-chuva. ☔" if a_pe else ""),
                              "acao": None})
                dados[chave] = hoje
        # B) hora da música do Senhor (uma vez por dia, na parte do dia em que ele mais ouve)
        p = habitos.perfil()["musica"]
        parte = habitos.parte_do_dia()
        favs = p["por_parte"].get(parte) or []
        chave = f"musica:{hoje}"
        ult = max([v for k, v in dados.items() if k.startswith("musica:")] or ["2000-01-01"])
        longe = (agora - datetime.strptime(ult, "%Y-%m-%d")).days >= MUSICA_A_CADA_DIAS
        if favs and longe and chave not in dados and len(p["artistas"]) >= 2:
            n_parte = sum(1 for e in habitos._ler()["eventos"][-800:] if e["k"] == "musica" and e.get("acao") == "tocou"
                          and _parte(datetime.fromtimestamp(e["t"]).hour) == parte)
            if n_parte >= 6 and agora.minute < 40:
                novos.append({"id": uuid.uuid4().hex[:10], "tipo": "musica_hora", "t": time.time(),
                              "texto": f"É a hora em que o Senhor costuma ouvir {_lista(favs[:2])}.",
                              "acao": {"rotulo": "🎵 Tocar algo do meu gosto", "msg": "toca algo que eu goste"}})
                dados[chave] = hoje
        d["avisos"] = (d["avisos"] + novos)[-30:]
        _gravar(d)
        return novos


def avisos_para(desde: float) -> list[dict]:
    return [a for a in _ler()["avisos"] if a["t"] > desde]


# ------------------------------------------------------------------ relatório do Senhor (IA, toda semana)
RELATORIO = """RELATORIO_SENHOR
Você é a Athena e vai escrever o "Relatório do Senhor": o que você percebeu sobre o Senhor (seu usuário, a quem você serve
com devoção) a partir do que ele DISSE e do que ele FAZ. Escreva em português do Brasil, no seu tom ({modo}), chamando-o
de Senhor, em 3 a 6 tópicos curtos e um fecho de 1 linha. Cruze as informações: o que ele diz × o que ele faz, mudanças da
semana, rotina, gostos que estão crescendo. Seja específica e carinhosa, nunca genérica. Nada de diagnóstico de saúde ou de
humor, nada de rótulo de personalidade, nada inventado: só o que os dados mostram. O que for palpite, diga como palpite.

Depois, proponha até 3 PALPITES NOVOS que cruzem o que ele diz com o que faz (coisas que nenhum dado sozinho mostra), cada
um em 1 frase começando por "O Senhor", com a categoria entre: {cats}.

Responda SÓ com JSON: {{"relatorio": "texto em markdown simples", "palpites": [{{"texto": "...", "cat": "..."}}]}}"""


def gerar_relatorio(modo: str = "bom") -> dict | None:
    if _llm is None or anonimo.ativo():   # o relatório leva todos os dados do Senhor para a IA: nunca no anônimo
        return None
    fatos = memoria.fatos()
    p = habitos.perfil()
    pal = [x for x in _ler()["palpites"] if x["status"] in ("palpite", "confirmado")][:12]
    dia = memoria.diario()[-10:]
    dados = {
        "o_que_ele_disse": [f["texto"] for f in sorted(fatos, key=lambda f: -int(f.get("vezes", 1)))[:40]],
        "musica": {"artistas": [a["nome"] for a in p["musica"]["artistas"][:8]], "por_parte": p["musica"]["por_parte"],
                   "favoritas": [f"{f['artista']} — {f['musica']}" for f in p["musica"]["favoritas"][:5]], "evita": p["musica"]["evita"][:5]},
        "lugares": p["lugares"][:5], "assuntos": p["assuntos"][:6], "noticias": p["noticias"][:4], "recursos": p["recursos"][:6],
        "pico_hora": p["pico_hora"], "dia_mais": p["dia_mais"],
        "padroes_percebidos": [f"{x['texto']} ({'confirmado' if x['status'] == 'confirmado' else 'palpite'})" for x in pal],
        "diario_recente": [x["texto"] for x in dia],
    }
    cats = ", ".join(memoria.CATEGORIAS)
    msgs = [{"role": "system", "content": RELATORIO.format(modo=modo, cats=cats)},
            {"role": "user", "content": f"Hoje: {datetime.now():%d/%m/%Y}\nDados:\n" + json.dumps(dados, ensure_ascii=False, indent=1)}]
    try:
        r = _llm.chat(msgs, temperature=0.6)
    except Exception as e:
        print(f"[padrões] relatório: IA indisponível ({e})")
        return None
    j = memoria._json(r.get("content") or "")
    texto = (j.get("relatorio") or "").strip() if isinstance(j, dict) else ""
    if not texto:
        texto = (r.get("content") or "").strip()[:3000]
    if not texto:
        return None
    rel = {"id": uuid.uuid4().hex[:10], "data": _agora(), "texto": texto[:4000], "modo": modo}
    with _lock:
        d = _ler()
        d["relatorios"] = (d["relatorios"] + [rel])[-30:]
        ids = {x["id"] for x in d["palpites"]}
        for it in (j.get("palpites") or [])[:3] if isinstance(j, dict) else []:
            if isinstance(it, dict) and it.get("texto") and not memoria._SEGREDO.search(it["texto"]):
                pid = "ia:" + re.sub(r"[^a-z0-9]+", "-", memoria._norm(it["texto"]))[:60]
                if pid not in ids and not any(memoria._parecido(x["texto"], it["texto"]) > 0.8 for x in d["palpites"]):
                    d["palpites"].append({"id": pid, "tipo": "ia", "cat": it.get("cat") if it.get("cat") in memoria.CATEGORIAS else "outros",
                                          "texto": memoria._limpa(it["texto"]), "forca": 0.45, "evid": "cruzamento do que o Senhor diz e faz",
                                          "status": "palpite", "criado": _agora(), "origem": "ia"})
        d["avisos"] = (d["avisos"] + [{"id": rel["id"], "tipo": "relatorio", "t": time.time(),
                                       "texto": "Um novo Relatório do Senhor está pronto.", "acao": {"rotulo": "📜 Ler", "abrir": "padroes"}}])[-30:]
        d["ctrl"]["relatorio_t"] = time.time()
        _gravar(d)
    return rel


def ultimo_relatorio() -> dict | None:
    r = _ler()["relatorios"]
    return r[-1] if r else None


# ------------------------------------------------------------------ o "observador" em segundo plano
def init(llm) -> None:
    global _llm, _worker
    _llm = llm
    if _worker is None and ATIVO:
        _worker = threading.Thread(target=_loop, daemon=True, name="padroes")
        _worker.start()


CICLO = float(os.environ.get("PADROES_CICLO_MIN", "10")) * 60


def _loop():
    time.sleep(20)
    while True:
        try:
            ciclo()
        except Exception as e:
            print(f"[padrões] erro: {e}")
        time.sleep(CICLO)


def ciclo() -> dict:
    """Uma rodada: clima → padrões → avisos → relatório semanal."""
    if anonimo.ativo():
        return {"pausado": "anonimo"}
    if not memoria.estado().get("aprender", True):
        return {"pausado": True}
    snap = _clima_cidade()
    if snap:
        habitos.CLIMA.update({"chuva": bool(snap.get("rain", {}).get("raining")), "t": time.time()})
    a = atualizar()
    av = checar_avisos(snap)
    rel = None
    d = _ler()
    p = habitos.perfil()
    if time.time() - d["ctrl"].get("relatorio_t", 0) > RELATORIO_A_CADA_DIAS * 86400 and (p["eventos"] >= 120 or len(memoria.fatos()) >= 12):
        rel = gerar_relatorio()
    return {"padroes": a, "avisos": len(av), "relatorio": bool(rel)}


def apagar() -> None:
    with _lock:
        try:
            os.remove(_arq())
        except OSError:
            pass


def estado_painel() -> dict:
    d = _ler()
    pal = d["palpites"]
    return {"pendentes": sorted([x for x in pal if x["status"] == "palpite"], key=lambda x: -x.get("forca", 0)),
            "confirmados": [x for x in pal if x["status"] == "confirmado"][-40:][::-1],
            "negados": len([x for x in pal if x["status"] == "negado"]),
            "relatorios": d["relatorios"][::-1][:10]}
