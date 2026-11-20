"""
Lista de tarefas, salva em tarefas.json (na pasta da Athena), então não some
quando o servidor reinicia.

Entende pedidos por chat ou voz sem passar pela IA (não gasta cota):
  "adiciona comprar pão na lista"     "anota: pagar a conta de luz"
  "nova tarefa estudar inglês"         "o que falta fazer?" / "minhas tarefas"
  "marca comprar pão como feito"       "terminei a tarefa de estudar"
  "remove comprar pão da lista"        "limpa as tarefas concluídas"
"""
import json
import os
import random
import re
import threading
import time
import unicodedata
import uuid
import caminhos

FILE = os.path.join(caminhos.DADOS, "tarefas.json")
_lock = threading.Lock()


# ---------------------------------------------------------------- arquivo
def _load() -> list[dict]:
    try:
        with open(FILE, encoding="utf-8") as f:
            data = json.load(f)
            return data if isinstance(data, list) else []
    except (OSError, ValueError):
        return []


def _save(items: list[dict]) -> None:
    tmp = FILE + ".tmp"
    with open(tmp, "w", encoding="utf-8") as f:
        json.dump(items, f, ensure_ascii=False, indent=1)
    os.replace(tmp, FILE)


def all_tasks() -> list[dict]:
    with _lock:
        return _load()


def add(text: str) -> dict:
    text = " ".join(text.split())[:200]
    item = {"id": uuid.uuid4().hex[:10], "text": text[:1].upper() + text[1:], "done": False, "created": time.time()}
    with _lock:
        items = _load()
        items.append(item)
        _save(items)
    return item


def update(task_id: str, **fields) -> dict | None:
    with _lock:
        items = _load()
        for it in items:
            if it["id"] == task_id:
                if "text" in fields and fields["text"].strip():
                    it["text"] = " ".join(fields["text"].split())[:200]
                if "done" in fields:
                    it["done"] = bool(fields["done"])
                    it["done_at"] = time.time() if it["done"] else None
                _save(items)
                return it
    return None


def remove(task_id: str) -> bool:
    with _lock:
        items = _load()
        kept = [it for it in items if it["id"] != task_id]
        _save(kept)
        return len(kept) != len(items)


def clear_done() -> int:
    with _lock:
        items = _load()
        kept = [it for it in items if not it["done"]]
        _save(kept)
        return len(items) - len(kept)


# ---------------------------------------------------------------- comandos
def _norm(s: str) -> str:
    s = unicodedata.normalize("NFKD", s.lower()).encode("ascii", "ignore").decode()
    return re.sub(r"[^a-z0-9 ]+", " ", s).split()


STOP = {"a", "o", "as", "os", "de", "do", "da", "dos", "das", "um", "uma", "e", "pra", "para", "no", "na", "que", "tarefa"}


def find(query: str, want_done: bool | None = None) -> dict | None:
    """A tarefa que mais combina com o que a pessoa falou."""
    q = [w for w in _norm(query) if w not in STOP]
    if not q:
        return None
    best, score = None, 0.0
    for it in all_tasks():
        if want_done is not None and it["done"] != want_done:
            continue
        words = [w for w in _norm(it["text"]) if w not in STOP]
        if not words:
            continue
        hits = sum(1 for w in q if any(w == x or (len(w) > 3 and (x.startswith(w[:-1]) or w.startswith(x[:-1]))) for x in words))
        s = hits / max(len(q), 1) + hits / max(len(words), 1) * 0.5
        if s > score:
            best, score = it, s
    return best if score >= 0.5 else None


_LEAD = r"^\s*(?:(?:ei|athena)[,!:]?\s+)*(?:(?:por favor|pf|pfv)[,]?\s+)?(?:(?:voc[êe]|vc)\s+)?(?:pode\s+)?(?:me\s+)?"
_LIST = r"(?:(?:minha|a minha|na minha|a)\s+)?(?:lista(?:\s+de\s+(?:tarefas|afazeres|coisas\s+pra\s+fazer))?|tarefas|to-?do|afazeres)"
ADD_RES = [
    re.compile(_LEAD + r"(?:adiciona|adicione|acrescenta|acrescente|coloca|coloque|bota|bote|p[õo]e|ponha|inclui|inclua|salva|salve|anota|anote)"
               r"\s+(?P<t>.+?)\s+(?:na|à|a|pra|para a|para|em)\s+" + _LIST + r"\s*[.!]*$", re.I),
    re.compile(_LEAD + r"(?:adiciona|adicione|acrescenta|coloca|bota|p[õo]e|inclui|anota|anote)\s+(?:na|à|em)\s+" + _LIST
               + r"\s*[:,-]?\s*(?P<t>.+?)\s*[.!]*$", re.I),
    re.compile(_LEAD + r"(?:nova tarefa|adiciona(?:r)? (?:uma )?tarefa|cria(?:r)? (?:uma )?tarefa|tarefa nova)\s*[:,-]?\s*(?P<t>.+?)\s*[.!]*$", re.I),
    re.compile(_LEAD + r"(?:anota|anote|anota a[íi]|anote a[íi])\s*[:,-]\s*(?P<t>.+?)\s*[.!]*$", re.I),
    re.compile(_LEAD + r"(?:anota|anote)\s+(?:a[íi]\s+)?(?:que\s+)?(?:eu\s+)?(?:preciso|tenho que|tenho de)\s+(?P<t>.+?)\s*[.!]*$", re.I),
]
DONE_RES = [
    re.compile(_LEAD + r"(?:marca|marque|marcar)\s+(?:a tarefa\s+)?(?P<t>.+?)\s+como\s+(?:feit[oa]|conclu[íi]d[oa]|pront[oa]|terminad[oa])\s*[.!]*$", re.I),
    re.compile(r"^\s*(?:j[áa]\s+)?(?:conclu[íi]|terminei|finalizei|fiz|acabei)\s+(?:de\s+)?(?:a tarefa\s+(?:de\s+)?)?(?P<t>.+?)\s*[.!]*$", re.I),
    re.compile(_LEAD + r"(?:risca|risque|riscar)\s+(?:a tarefa\s+)?(?P<t>.+?)(?:\s+da\s+" + _LIST + r")?\s*[.!]*$", re.I),
]
UNDO_RE = re.compile(_LEAD + r"(?:desmarca|desmarque|reabre|reabra)\s+(?:a tarefa\s+)?(?P<t>.+?)\s*[.!]*$", re.I)
REMOVE_RES = [
    re.compile(_LEAD + r"(?:remove|remova|tira|tire|apaga|apague|exclui|exclua|deleta|delete)\s+(?:a tarefa\s+)?(?P<t>.+?)\s+(?:da|das|de)\s+" + _LIST + r"\s*[.!]*$", re.I),
    re.compile(_LEAD + r"(?:remove|remova|apaga|apague|exclui|exclua|deleta|delete)\s+a\s+tarefa\s+(?P<t>.+?)\s*[.!]*$", re.I),
]
CLEAR_RE = re.compile(_LEAD + r"(?:limpa|limpe|apaga|apague|remove|remova|tira|tire)\s+(?:as\s+|todas\s+as\s+)?(?:tarefas\s+)?"
                      r"(?:conclu[íi]das|feitas|terminadas|prontas)(?:\s+da\s+" + _LIST + r")?\s*[.!]*$", re.I)
LIST_RE = re.compile(_LEAD + r"(?:(?:o\s*que|oq|que)\s+(?:eu\s+)?(?:falta|tenho|tem|preciso)\s+(?:pra|para|que|de)?\s*fazer"
                     r"(?:\s+hoje)?|(?:mostra|mostre|v[êe]|ver|l[êe]|leia|qual|quais|como\s+est[áa])\s+(?:a\s+|as\s+)?(?:minha\s+|minhas\s+)?"
                     r"(?:lista(?:\s+de\s+tarefas)?|tarefas|pend[êe]ncias)|(?:minhas\s+tarefas|minha\s+lista(?:\s+de\s+tarefas)?|lista\s+de\s+tarefas)"
                     r"|(?:tenho|tem)\s+(?:alguma\s+)?(?:tarefa|coisa)\s+(?:pendente|pra fazer|para fazer))\s*[?.!]*$", re.I)
CLEAN_T = re.compile(r"^(?:que\s+)?(?:eu\s+)?(?:preciso\s+|tenho\s+que\s+|de\s+)?", re.I)


def parse(text: str) -> dict | None:
    if CLEAR_RE.search(text):
        return {"action": "clear"}
    if LIST_RE.search(text):
        return {"action": "list"}
    for rx in REMOVE_RES:
        m = rx.search(text)
        if m:
            return {"action": "remove", "text": m.group("t")}
    m = UNDO_RE.search(text)
    if m:
        return {"action": "undo", "text": m.group("t")}
    for rx in DONE_RES:
        m = rx.search(text)
        if m:
            # "terminei o relatório" só conta se combinar com uma tarefa existente
            if rx is DONE_RES[1] and not find(m.group("t"), want_done=False):
                return None
            return {"action": "done", "text": m.group("t")}
    for rx in ADD_RES:
        m = rx.search(text)
        if m:
            t = CLEAN_T.sub("", m.group("t").strip(" :,-\"'")).strip()
            if len(t) >= 2:
                return {"action": "add", "text": t}
    return None


LINES = {
    "add": {"bom": ["Anotado, Senhor: \"{t}\".", "Adicionei \"{t}\" à sua lista, Senhor.", "Pronto, Senhor. \"{t}\" está na lista."],
            "medio": ["Anotado, Senhor: \"{t}\".", "\"{t}\" na lista, Senhor. Não esquece, hein?", "Fechou, Senhor. \"{t}\" adicionado."],
            "evil": ["Anotei essa merda: \"{t}\". Agora vai fazer, Senhor.", "\"{t}\" na lista, humano. Duvido que você faça.",
                     "Pronto, Senhor. Mais uma porra pra você enrolar: \"{t}\"."]},
    "done": {"bom": ["Muito bem, Senhor! \"{t}\" concluída. ✓", "Parabéns, Senhor. Marquei \"{t}\" como feita."],
             "medio": ["Boa, Senhor! \"{t}\" riscada. ✓", "Mandou bem, Senhor. \"{t}\" feita."],
             "evil": ["Olha só, o humano fez alguma coisa. \"{t}\" concluída, Senhor.", "Milagre, porra! \"{t}\" feita, Senhor."]},
    "undo": {"bom": ["Reabri \"{t}\", Senhor."], "medio": ["\"{t}\" de volta na lista, Senhor."],
             "evil": ["Reabri \"{t}\". Sabia que era mentira, Senhor."]},
    "remove": {"bom": ["Removi \"{t}\" da lista, Senhor."], "medio": ["\"{t}\" fora da lista, Senhor."],
               "evil": ["Apaguei \"{t}\". Desistiu, né, Senhor?"]},
    "clear": {"bom": ["Limpei {n} tarefa(s) concluída(s), Senhor."], "medio": ["Faxina feita, Senhor: {n} concluída(s) removida(s)."],
              "evil": ["Joguei fora {n} tarefa(s) feita(s), Senhor. Que milagre ter alguma."]},
    "notfound": {"bom": ["Não encontrei \"{t}\" na sua lista, Senhor."], "medio": ["Hmm, não achei \"{t}\" na lista, Senhor."],
                 "evil": ["Não tem porra nenhuma de \"{t}\" na lista, Senhor."]},
    "empty": {"bom": ["Sua lista está vazia, Senhor. Nada pendente! 🎉"], "medio": ["Lista zerada, Senhor. Tá livre!"],
              "evil": ["Lista vazia, Senhor. Vai fazer alguma coisa útil da vida, caralho."]},
    "list": {"bom": ["Aqui está o que falta, Senhor ({n}):"], "medio": ["Pendências do Senhor ({n}):"],
             "evil": ["Olha quanta merda pendente, Senhor ({n}):"]},
}


def _line(kind: str, mode: str, **kw) -> str:
    table = LINES[kind]
    return random.choice(table.get(mode, table["bom"])).format(**kw)


def run(intent: dict, mode: str) -> str:
    """Executa o comando e devolve a resposta em texto."""
    action = intent["action"]
    if action == "add":
        item = add(intent["text"])
        return _line("add", mode, t=item["text"])
    if action == "clear":
        return _line("clear", mode, n=clear_done())
    if action == "list":
        pending = [it for it in all_tasks() if not it["done"]]
        if not pending:
            return _line("empty", mode)
        return _line("list", mode, n=len(pending)) + "\n\n" + "\n".join(f"- {it['text']}" for it in pending)
    it = find(intent["text"], want_done=False if action == "done" else True if action == "undo" else None)
    if not it:
        return _line("notfound", mode, t=intent["text"])
    if action == "done":
        update(it["id"], done=True)
    elif action == "undo":
        update(it["id"], done=False)
    elif action == "remove":
        remove(it["id"])
    return _line(action, mode, t=it["text"])
