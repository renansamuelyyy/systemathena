"""
Memória da Athena — tudo o que ela aprende sobre o Senhor.

Fase 1: o que o Senhor DIZ.
- Depois das conversas, um "extrator" (a própria IA, com temperatura baixa) separa os
  detalhes sobre o Senhor — dos grandes aos mínimos — e o que fizemos juntos (diário).
- Detalhes repetidos são juntados (o "vezes" sobe), detalhes que mudaram são atualizados.
- A cada pergunta, só as lembranças que têm a ver com o pedido vão junto para a IA.
- Comandos: "lembra que…", "esquece que…", "o que você sabe sobre mim?", "para de aprender".
- Tudo fica em arquivos JSON na pasta memoria/ (no PC do Senhor). Nada vai para a nuvem
  além do trecho da conversa que o extrator lê — o mesmo que já iria para a IA.

Arquivos:
  memoria/fatos.json    detalhes sobre o Senhor
  memoria/diario.json   o que fizemos juntos
  memoria/estado.json   aprender ligado/desligado, data de início
"""
from __future__ import annotations

import json
import math
import os
import re
import threading
import time
import unicodedata
import uuid
from datetime import datetime
from difflib import SequenceMatcher
import anonimo
import intencao
import caminhos

PASTA = os.environ.get("ATHENA_MEMORIA_DIR") or os.path.join(caminhos.DADOS, "memoria")

# categorias: chave -> (rótulo, emoji). A ordem é a ordem no painel.
CATEGORIAS = {
    "quem": ("Quem o Senhor é", "👤"),
    "gostos": ("Do que gosta", "❤️"),
    "nao_gosta": ("Do que não gosta", "🚫"),
    "manias": ("Jeitos e manias", "🌀"),
    "rotina": ("Rotina", "🕒"),
    "pessoas": ("Pessoas", "👥"),
    "projetos": ("Projetos e trabalho", "🛠️"),
    "estudos": ("Estudos", "📚"),
    "metas": ("Sonhos e metas", "🎯"),
    "datas": ("Datas", "📅"),
    "lugares": ("Lugares", "📍"),
    "coisas": ("Coisas dele", "🎒"),
    "saude": ("Saúde e bem-estar", "🩺"),
    "humor": ("O que o alegra ou irrita", "🎭"),
    "piadas": ("Piadas internas", "😂"),
    "jeito": ("Como prefere ser tratado", "🤝"),
    "outros": ("Outros detalhes", "✨"),
}
# sempre vão junto (o "núcleo" de quem ele é)
NUCLEO = ("quem", "jeito")

_lock = threading.RLock()
_llm = None
_pend: list[dict] = []          # trechos de conversa esperando o extrator
_ult_obs = 0.0
_ultimos_ids: list[str] = []     # o que foi aprendido no último lote (para "esquece isso")
_worker = None
_novidades: list[dict] = []      # para o aviso "🧠 aprendi…" na interface


# ------------------------------------------------------------------ arquivos
def _arq(nome: str) -> str:
    return os.path.join(PASTA, nome)


def _ler(nome: str, padrao):
    try:
        with open(_arq(nome), encoding="utf-8") as f:
            return json.load(f)
    except (OSError, ValueError):
        return padrao


def _gravar(nome: str, dados) -> None:
    os.makedirs(PASTA, exist_ok=True)
    tmp = _arq(nome + ".tmp")
    with open(tmp, "w", encoding="utf-8") as f:
        json.dump(dados, f, ensure_ascii=False, indent=1)
    os.replace(tmp, _arq(nome))   # troca de uma vez: nunca fica um arquivo pela metade


def _agora() -> str:
    return datetime.now().isoformat(timespec="seconds")


def estado() -> dict:
    e = _ler("estado.json", {})
    e.setdefault("aprender", True)
    e.setdefault("desde", None)
    return e


def set_aprender(on: bool) -> dict:
    with _lock:
        e = estado()
        e["aprender"] = bool(on)
        _gravar("estado.json", e)
        return e


def fatos(todos: bool = False) -> list[dict]:
    lst = _ler("fatos.json", [])
    return lst if todos else [f for f in lst if not f.get("removido")]


def diario() -> list[dict]:
    return _ler("diario.json", [])


# ------------------------------------------------------------------ texto
_STOP = set("""a o os as um uma uns umas de do da dos das em no na nos nas por pelo pela pelos pelas para pra pro com sem que
e ou mas se ja já nao não sim eu me mim meu minha meus minhas voce você vc ele ela eles elas isso isto aquilo esse essa este
esta aqui ali la lá muito muita pouco mais menos tambem também so só quando onde como qual quais quem porque pq tem ter ser
estar esta está era foi vai vou fica ficar faz fazer senhor athena tipo ai aí ne né entao então ate até sobre ao aos à às""".split())


def _norm(s: str) -> str:
    s = unicodedata.normalize("NFD", (s or "").lower())
    return "".join(c for c in s if unicodedata.category(c) != "Mn")


def _toks(s: str) -> set[str]:
    out = set()
    for w in re.findall(r"[a-z0-9]+", _norm(s)):
        if len(w) < 3 or w in _STOP:
            continue
        out.add(w[:5])   # "radical" grosseiro: café/cafezinho, estuda/estudo
    return out


def _parecido(a: str, b: str) -> float:
    na, nb = _norm(a), _norm(b)
    r = SequenceMatcher(None, na, nb).ratio()
    ta, tb = _toks(a), _toks(b)
    j = len(ta & tb) / max(1, len(ta | tb))
    return max(r, j)


def _limpa(texto: str) -> str:
    t = re.sub(r"\s+", " ", str(texto or "")).strip().strip("-•* ")
    if t and t[-1] not in ".!?":
        t += "."
    return t[:240]


# coisas que nunca ficam guardadas, mesmo se o Senhor falar
_SEGREDO = re.compile(r"(senha|password|pin\b|cvv|c[oó]digo de seguran|n[uú]mero do cart|\b\d{4}[ .-]?\d{4}[ .-]?\d{4}[ .-]?\d{4}\b|"
                      r"\b\d{3}\.?\d{3}\.?\d{3}-?\d{2}\b|token|chave de api|api key)", re.I)


# ------------------------------------------------------------------ escrever
def adicionar(texto: str, cat: str = "outros", origem: str = "conversa") -> tuple[dict | None, str]:
    """Guarda um detalhe. Se já existir um parecido, junta (vezes+1). Devolve (fato, 'novo'|'junto'|'recusado')."""
    texto = _limpa(texto)
    if len(texto) < 4:
        return None, "recusado"
    if _SEGREDO.search(texto):
        return None, "recusado"
    cat = cat if cat in CATEGORIAS else "outros"
    with _lock:
        lst = fatos(todos=True)
        vivos = [f for f in lst if not f.get("removido")]
        melhor, sim = None, 0.0
        for f in vivos:
            s = _parecido(f["texto"], texto)
            if s > sim:
                melhor, sim = f, s
        if melhor and sim >= 0.82:
            melhor["vezes"] = int(melhor.get("vezes", 1)) + 1
            melhor["visto"] = _agora()
            if origem == "pedido":
                melhor["origem"] = "pedido"
            _gravar("fatos.json", lst)
            return melhor, "junto"
        f = {"id": "f_" + uuid.uuid4().hex[:10], "texto": texto, "cat": cat, "criado": _agora(), "visto": _agora(),
             "vezes": 1, "origem": origem}
        lst.append(f)
        _gravar("fatos.json", lst)
        e = estado()
        if not e.get("desde"):
            e["desde"] = _agora()
            _gravar("estado.json", e)
        return f, "novo"


def editar(fid: str, texto: str | None = None, cat: str | None = None) -> dict | None:
    with _lock:
        lst = fatos(todos=True)
        for f in lst:
            if f["id"] == fid and not f.get("removido"):
                if texto is not None and _limpa(texto) and not _SEGREDO.search(texto):
                    f["texto"] = _limpa(texto)
                if cat in CATEGORIAS:
                    f["cat"] = cat
                f["visto"] = _agora()
                _gravar("fatos.json", lst)
                return f
    return None


def remover(fid: str) -> bool:
    """Esquece (fica 30 dias numa "lixeira" para poder desfazer)."""
    with _lock:
        lst = fatos(todos=True)
        hit = False
        for f in lst:
            if f["id"] == fid and not f.get("removido"):
                f["removido"] = _agora()
                hit = True
        lst = [f for f in lst if not f.get("removido") or _dias(f["removido"]) < 30]
        if hit:
            _gravar("fatos.json", lst)
        return hit


def restaurar(fid: str) -> bool:
    with _lock:
        lst = fatos(todos=True)
        for f in lst:
            if f["id"] == fid and f.get("removido"):
                f.pop("removido", None)
                _gravar("fatos.json", lst)
                return True
    return False


def apagar_tudo() -> None:
    with _lock:
        for n in ("fatos.json", "diario.json"):
            try:
                os.remove(_arq(n))
            except OSError:
                pass
        _pend.clear()
        try:
            import habitos
            import padroes
            habitos.apagar()
            padroes.apagar()
        except Exception:
            pass
        e = estado()
        e["desde"] = None
        _gravar("estado.json", e)


def diario_add(texto: str) -> dict | None:
    texto = _limpa(texto)
    if len(texto) < 6 or _SEGREDO.search(texto):
        return None
    with _lock:
        d = diario()
        if any(_parecido(x["texto"], texto) > 0.85 for x in d[-30:]):
            return None
        e = {"id": "d_" + uuid.uuid4().hex[:10], "data": _agora(), "texto": texto}
        d.append(e)
        _gravar("diario.json", d[-3000:])
        return e


def diario_remover(did: str) -> bool:
    with _lock:
        d = diario()
        n = [x for x in d if x["id"] != did]
        if len(n) != len(d):
            _gravar("diario.json", n)
            return True
    return False


def _dias(iso: str) -> float:
    try:
        return (datetime.now() - datetime.fromisoformat(iso)).total_seconds() / 86400
    except (TypeError, ValueError):
        return 999


# ------------------------------------------------------------------ lembrar (o que vai junto com cada pergunta)
def relevantes(pergunta: str, n: int = 22) -> tuple[list[dict], list[dict]]:
    """Os detalhes e as lembranças do diário que têm a ver com a pergunta."""
    vivos = fatos()
    if not vivos and not diario():
        return [], []
    q = _toks(pergunta)
    pont = []
    for f in vivos:
        t = _toks(f["texto"] + " " + CATEGORIAS.get(f.get("cat"), ("",))[0])
        s = 3.0 * len(q & t)
        s += 0.6 * math.log1p(int(f.get("vezes", 1)))
        s += 0.8 if f.get("origem") == "pedido" else 0
        s += max(0.0, 0.6 - _dias(f.get("visto")) / 30)     # o que é recente pesa um pouco mais
        if f.get("cat") in NUCLEO:
            s += 2.5
        pont.append((s, f))
    pont.sort(key=lambda x: -x[0])
    escolhidos = [f for s, f in pont[:n] if s > 0.4 or f.get("cat") in NUCLEO]
    # sempre alguns detalhes "do dia a dia", mesmo sem palavra em comum: é isso que faz ela parecer que conhece o Senhor
    if len(escolhidos) < 8:
        for s, f in pont:
            if f not in escolhidos:
                escolhidos.append(f)
            if len(escolhidos) >= 8:
                break
    d = diario()
    dp = sorted(((3.0 * len(q & _toks(x["texto"])) + max(0.0, 1.0 - _dias(x["data"]) / 7), x) for x in d), key=lambda x: -x[0])
    lemb = [x for s, x in dp[:4] if s > 0.3]
    return escolhidos, lemb


def contexto(pergunta: str) -> tuple[str, int]:
    """Bloco para o prompt da IA (texto, quantidade de lembranças)."""
    if anonimo.ativo():   # modo anônimo: nada do Senhor vai para a IA
        return "", 0
    fs, ds = relevantes(pergunta)
    try:
        import habitos
        hab = habitos.contexto(pergunta)
    except Exception:
        hab = ""
    if not fs and not ds:
        return (hab, 1) if hab else ("", 0)
    linhas = [f"- {f['texto']}" for f in fs]
    txt = ("## O que você sabe sobre o Senhor\n"
           "Você conhece o Senhor de verdade: estes detalhes vieram de conversas com ele. Use-os com naturalidade, como quem "
           "lembra das coisas de alguém que ama servir — só quando encaixarem no assunto, sem listar, sem forçar e sem dizer "
           "\"segundo minha memória\" ou \"no meu banco de dados\". Um detalhe pequeno lembrado na hora certa vale mais que dez "
           "jogados. Nunca invente detalhes que não estão aqui; se não souber algo dele, pergunte.\n" + "\n".join(linhas))
    if ds:
        txt += "\n\n## O que vocês já fizeram juntos\n" + "\n".join(f"- {x['data'][:10]}: {x['texto']}" for x in ds)
    if hab:
        txt += "\n\n" + hab
    return txt, len(fs) + len(ds) + (1 if hab else 0)


def tudo_para_mostrar(limite: int = 160) -> str:
    """Para "o que você sabe sobre mim?": a memória inteira agrupada por categoria."""
    vivos = fatos()
    if not vivos:
        return ""
    blocos = []
    for cat, (rot, emo) in CATEGORIAS.items():
        itens = [f for f in vivos if f.get("cat") == cat]
        if itens:
            itens.sort(key=lambda f: -int(f.get("vezes", 1)))
            blocos.append(f"{emo} {rot}:\n" + "\n".join(f"- {f['texto']}" for f in itens[:25]))
    return "\n\n".join(blocos)[:limite * 120]


# ------------------------------------------------------------------ comandos por voz/chat
_LEAD = r"^\s*(?:athena[,!]?\s*)?(?:por favor[,]?\s*)?"
_LEMBRA = re.compile(_LEAD + r"(?:lembra|lembre|lembre-se|se lembra|guarda|guarde|grava|grave|memoriza|memorize|"
                             r"n[aã]o esquece|n[aã]o esque[çc]a|anota|anote|registra|registre)\s+(?:a[íi]\s+)?(?:que|disso:?|isso:?|:)\s*(?P<t>.+)$", re.I)
_ESQUECE = re.compile(_LEAD + r"(?:esquece|esque[çc]a|apaga da (?:sua )?mem[oó]ria|tira da (?:sua )?mem[oó]ria|desaprende)"
                              r"(?:\s+(?:que|de que|o que eu disse sobre|sobre|disso:?|isso:?|:))?\s*(?P<t>.*)$", re.I)
_SABE = re.compile(r"(o que (?:voc[eê]|vc) (?:sabe|lembra|aprendeu|conhece) (?:sobre|de|a respeito de) mim|"
                   r"(?:me )?(?:fala|diz|conta|mostra) (?:tudo )?o que (?:voc[eê]|vc) sabe (?:sobre|de) mim|"
                   r"quem (?:sou|eu sou) (?:eu )?(?:pra|para) (?:voc[eê]|vc)|o que tem na sua mem[oó]ria|"
                   r"(?:abre|abra|mostra|mostre) (?:a |sua |a sua )?mem[oó]ria)", re.I)
_PARA = re.compile(r"(para|pare|parar|pausa|pause|desliga|desligue) (?:de )?(?:aprender|a mem[oó]ria|de memorizar|de me estudar)", re.I)
_VOLTA = re.compile(r"(volta|volte|liga|ligue|continua|continue|pode voltar) (?:a )?(?:aprender|a mem[oó]ria|memorizar)", re.I)
# o que é tarefa (lista de tarefas) não é memória: "anota que preciso comprar pão"
_TAREFA = re.compile(r"^(?:eu\s+)?(?:preciso|tenho que|tenho de|devo)\b", re.I)


def comando(msg: str) -> dict | None:
    """Reconhece pedidos sobre a memória. Devolve {'tipo': 'lembra'|'esquece'|'sabe'|'para'|'volta', ...} ou None."""
    m = (msg or "").strip()
    if _SABE.search(m):
        return {"tipo": "sabe"}
    if _PARA.search(m):
        return {"tipo": "para"}
    if _VOLTA.search(m):
        return {"tipo": "volta"}
    mm = _LEMBRA.match(m)
    if mm:
        t = mm.group("t").strip(" .!")
        if _TAREFA.match(t):
            return None
        return {"tipo": "lembra", "texto": t} if len(t) >= 3 else None
    mm = _ESQUECE.match(m)
    if mm:
        t = mm.group("t").strip(" .!?")
        if t.startswith(",") or re.search(r"\bdeixa\b|pra l[aá]|n[aã]o importa|bobagem", t, re.I):
            return None   # "esquece, deixa pra lá" é jeito de falar, não pedido para apagar
        if t.lower() in ("", "isso", "isto", "disso", "aquilo"):
            return {"tipo": "esquece", "texto": ""}
        if len(t.split()) <= 1 and t.lower() in ("tudo", "deixa", "pra", "la", "lá"):
            return None
        return {"tipo": "esquece", "texto": t}
    return None


def _primeira_pessoa(t: str) -> str:
    """'eu odeio café frio' -> 'O Senhor odeia café frio.' (versão simples; o extrator refina depois)."""
    s = t.strip()
    troca = [(r"^eu\s+sou\b", "O Senhor é"), (r"^eu\s+tenho\b", "O Senhor tem"), (r"^eu\s+gosto\b", "O Senhor gosta"),
             (r"^eu\s+odeio\b", "O Senhor odeia"), (r"^eu\s+amo\b", "O Senhor ama"), (r"^eu\s+prefiro\b", "O Senhor prefere"),
             (r"^eu\s+moro\b", "O Senhor mora"), (r"^eu\s+estudo\b", "O Senhor estuda"), (r"^eu\s+trabalho\b", "O Senhor trabalha"),
             (r"^eu\s+n[aã]o\s+gosto\b", "O Senhor não gosta"), (r"^eu\s+", "O Senhor ")]
    pos = re.match(r"^(meus|minhas|meu|minha)\s+(.+)$", s, re.I)
    if pos:
        art = {"meu": "O", "minha": "A", "meus": "Os", "minhas": "As"}[pos.group(1).lower()]
        resto = pos.group(2)
        m2 = re.match(r"^(.+?)\s+((?:é|e|são|sao|era|fica|faz|fazem|tem|têm|mora|chama|se chama|chia|está|esta|vive)\b.*)$", resto, re.I)
        if m2:
            s = f"{art} {m2.group(1)} do Senhor {m2.group(2)}"
        else:
            w = resto.split(" ", 1)
            s = f"{art} {w[0]} do Senhor" + (" " + w[1] if len(w) > 1 else "")
    else:
        for a, b in troca:
            if re.match(a, s, re.I):
                s = re.sub(a, b, s, count=1, flags=re.I)
                break
        else:
            if not re.match(r"^o senhor\b", s, re.I):
                s = "O Senhor pediu para lembrar: " + s
    s = re.sub(r"\bme\b", "o", s)
    s = re.sub(r"\bmim\b", "ele", s)
    s = re.sub(r"\bmeu\b", "seu", s)
    s = re.sub(r"\bminha\b", "sua", s)
    return _limpa(s)


def lembrar_pedido(texto: str) -> tuple[dict | None, str]:
    """'lembra que eu odeio café frio' -> guarda na hora (o extrator depois só confirma/junta)."""
    return adicionar(_primeira_pessoa(texto), _cat_rapida(texto), origem="pedido")


def _cat_rapida(t: str) -> str:
    n = _norm(t)
    regras = [("nao_gosta", r"\b(odeio|detesto|nao gosto|nao suporto|tenho nojo|irrita)"),
              ("gostos", r"\b(gosto|amo|adoro|curto|favorit|preferid|prefiro|torco|meu time|fa de)"),
              ("datas", r"\b(aniversario|dia \d|\d+/\d+|janeiro|fevereiro|marco|abril|maio|junho|julho|agosto|setembro|outubro|novembro|dezembro)"),
              ("pessoas", r"\b(mae|pai|irma|irmao|amig|namorad|avo|tio|tia|primo|prima|professor)"),
              ("estudos", r"\b(escola|prova|materia|estud|faculdade|curso|professor)"),
              ("projetos", r"\b(projeto|site|cliente|empresa|trabalho|esquadro|gateia)"),
              ("metas", r"\b(quero|sonho|meta|objetivo|pretendo|vou comprar|juntar)"),
              ("rotina", r"\b(acordo|durmo|todo dia|toda (?:segunda|terca|quarta|quinta|sexta)|de manha|a noite|horario)"),
              ("lugares", r"\b(moro|bairro|cidade|rua|casa d)"),
              ("saude", r"\b(alergi|remedio|dor |doente|medico|dormir mal)"),
              ("quem", r"\b(sou |meu nome|tenho \d+ anos|me chamo)")]
    for cat, rx in regras:
        if re.search(rx, n):
            return cat
    return "outros"


def esquecer(texto: str) -> list[dict]:
    """Esquece os detalhes que batem com o texto. Sem texto: o que foi aprendido por último."""
    with _lock:
        vivos = fatos()
        if not texto:
            alvo = [f for f in vivos if f["id"] in _ultimos_ids][:5]
        else:
            q = _toks(texto)
            cand = []
            for f in vivos:
                t = _toks(f["texto"])
                s = len(q & t) / max(1, len(q)) if q else 0
                s = max(s, _parecido(f["texto"], texto) * 0.9)
                if s >= 0.5:
                    cand.append((s, f))
            cand.sort(key=lambda x: -x[0])
            alvo = [f for s, f in cand if s >= cand[0][0] - 0.15][:4] if cand else []
        for f in alvo:
            remover(f["id"])
        return alvo


# ------------------------------------------------------------------ o extrator (aprende sozinho depois das conversas)
EXTRATOR = """MEMORIA_EXTRATOR
Você é a parte da Athena que aprende sobre o Senhor (o usuário dela). Leia o trecho de conversa e extraia TUDO o que ela
revela sobre o Senhor — principalmente os detalhes pequenos que ninguém liga, mas que fazem diferença para ele:
manias, gostos, implicâncias, comidas, músicas, apelidos, rotina, pessoas da vida dele, escola, projetos, metas, datas,
lugares, coisas dele (o fone que chia, o PC de 4 GB), o que o deixa feliz ou irritado, como ele gosta de ser tratado,
piadas internas.

Regras:
- Só o que o SENHOR disse ou mostrou claramente. Nada que a Athena disse, nada de palpite ou diagnóstico.
- Um detalhe por item, curto, em terceira pessoa, começando por "O Senhor" (ex.: "O Senhor odeia café frio.").
- Se um detalhe já existe na lista de conhecidos, não repita: se nada mudou, ignore; se mudou ou ficou mais completo,
  use "atualizar" com o id. Se a conversa mostra que um detalhe antigo não vale mais, use "remover".
- Pedidos de comando sem informação pessoal (ex.: "toca rock", "qual a previsão") não geram detalhe. Mas "toca Hozier
  que eu amo" gera ("O Senhor ama Hozier.").
- NUNCA guarde senhas, números de cartão, documentos, códigos ou chaves.
- "diario": se a Athena e o Senhor FIZERAM algo que vale lembrar (criaram algo, resolveram um problema, uma conquista
  dele, um momento marcante), escreva 1 linha no passado do ponto de vista da Athena ("Ajudei o Senhor a montar o site
  da Esquadro."). Senão, null.
- Categorias: {cats}

Responda SÓ com JSON, sem texto fora dele:
{{"novos": [{{"texto": "...", "cat": "..."}}], "atualizar": [{{"id": "...", "texto": "..."}}], "remover": ["id"], "diario": "..." ou null}}"""


def init(llm) -> None:
    """Liga a memória ao cliente da IA e inicia o "aprendiz" em segundo plano."""
    global _llm, _worker
    _llm = llm
    if _worker is None:
        _worker = threading.Thread(target=_loop, daemon=True, name="memoria")
        _worker.start()


def observar(usuario: str, resposta: str = "") -> None:
    """Anota um trecho de conversa para o extrator ler depois (em lote, para gastar pouca cota)."""
    global _ult_obs
    if anonimo.ativo() or not estado().get("aprender", True):   # modo anônimo: não aprende nada
        return
    u = (usuario or "").strip()
    if len(u) < 3 or intencao.trivial(u):   # "ok", "valeu", "kkk": nada para aprender (e nada para gastar)
        return
    with _lock:
        _pend.append({"u": u[:700], "a": (resposta or "").strip()[:280], "t": _agora()})
        _ult_obs = time.time()
    try:   # Fase 2: assunto e horário da conversa
        import habitos
        habitos.observar_conversa(u)
    except Exception as e:
        print(f"[memória] hábitos: {e}")


LOTE = int(os.environ.get("MEMORIA_LOTE", "4"))           # quantos trechos juntar antes de aprender
OCIOSO = float(os.environ.get("MEMORIA_OCIOSO", "45"))    # ou depois de quantos segundos sem conversa


def _loop():
    while True:
        time.sleep(3)
        try:
            if anonimo.ativo():   # pausado: o aprendiz mandaria conversas para a IA
                continue
            with _lock:
                n = len(_pend)
                pronto = n and (n >= LOTE or time.time() - _ult_obs >= OCIOSO)
            if pronto:
                processar()
        except Exception as e:   # o aprendiz nunca derruba a Athena
            print(f"[memória] erro no aprendizado: {e}")


def processar() -> dict:
    """Roda o extrator agora sobre o que estiver pendente. Devolve o que aprendeu."""
    global _ultimos_ids
    if anonimo.ativo():   # o que ficou na fila de antes espera o anônimo desligar
        return {"novos": [], "juntos": [], "atualizados": [], "removidos": [], "diario": None, "pausado": "anonimo"}
    with _lock:
        lote = _pend[:8]
        del _pend[:8]
    if not lote or _llm is None:
        return {"novos": [], "juntos": [], "atualizados": [], "removidos": [], "diario": None}
    conversa = "\n".join(f"[{x['t'][:16]}] Senhor: {x['u']}" + (f"\n   Athena: {x['a']}" if x["a"] else "") for x in lote)
    texto_lote = " ".join(x["u"] for x in lote)
    rel, _ = relevantes(texto_lote, n=40)
    conhecidos = "\n".join(f"{f['id']}: {f['texto']}" for f in rel) or "(nenhum ainda)"
    cats = ", ".join(f"{k} ({v[0]})" for k, v in CATEGORIAS.items())
    msgs = [{"role": "system", "content": EXTRATOR.format(cats=cats)},
            {"role": "user", "content": f"Hoje: {datetime.now():%d/%m/%Y %H:%M}\n\nDetalhes já conhecidos:\n{conhecidos}\n\n"
                                        f"Trecho de conversa:\n{conversa}"}]
    try:
        r = _llm.chat(msgs, temperature=0.15)
        raw = r.get("content") if isinstance(r, dict) else str(r)
    except Exception as e:
        with _lock:   # devolve para a fila: tenta de novo mais tarde
            _pend[:0] = lote
        print(f"[memória] extrator indisponível: {e}")
        return {"erro": str(e)}
    d = _json(raw)
    out = {"novos": [], "juntos": [], "atualizados": [], "removidos": [], "diario": None}
    ids_validos = {f["id"] for f in fatos()}
    for it in (d.get("novos") or [])[:20]:
        if isinstance(it, dict) and it.get("texto"):
            f, como = adicionar(it["texto"], it.get("cat") or "outros")
            if f and como == "novo":
                out["novos"].append(f)
            elif f:
                out["juntos"].append(f)
    for it in (d.get("atualizar") or [])[:10]:
        if isinstance(it, dict) and it.get("id") in ids_validos and it.get("texto"):
            f = editar(it["id"], it["texto"])
            if f:
                out["atualizados"].append(f)
    for fid in (d.get("remover") or [])[:5]:
        if fid in ids_validos and remover(fid):
            out["removidos"].append(fid)
    if isinstance(d.get("diario"), str) and d["diario"].strip():
        out["diario"] = diario_add(d["diario"])
    _ultimos_ids = [f["id"] for f in out["novos"] + out["atualizados"]] or _ultimos_ids
    if out["novos"] or out["atualizados"] or out["diario"]:
        with _lock:
            _novidades.append({"t": time.time(), "novos": [f["texto"] for f in out["novos"]],
                               "atualizados": [f["texto"] for f in out["atualizados"]],
                               "diario": out["diario"]["texto"] if out["diario"] else None})
            del _novidades[:-20]
    return out


def _json(raw: str) -> dict:
    if not raw:
        return {}
    m = re.search(r"\{.*\}", raw, re.S)
    if not m:
        return {}
    try:
        d = json.loads(m.group(0))
        return d if isinstance(d, dict) else {}
    except ValueError:
        return {}


def novidades(desde: float) -> list[dict]:
    with _lock:
        return [n for n in _novidades if n["t"] > desde]


def pendentes() -> int:
    with _lock:
        return len(_pend)


def resumo() -> dict:
    vivos = fatos()
    por = {}
    for f in vivos:
        por[f.get("cat", "outros")] = por.get(f.get("cat", "outros"), 0) + 1
    e = estado()
    return {"fatos": len(vivos), "diario": len(diario()), "por_categoria": por, "aprender": e["aprender"],
            "desde": e.get("desde"), "pendentes": pendentes()}
