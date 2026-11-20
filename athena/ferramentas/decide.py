"""
Decisões holográficas: dado, moeda, sorteio de número e escolha entre opções.
Resolvidas aqui mesmo, sem IA (não gastam cota). O resultado é sorteado no
servidor com o gerador seguro do sistema (secrets) e a interface faz a
animação antes de revelar.

  "joga um dado", "joga 2 dados", "rola um d20", "dado de 12 lados"
  "cara ou coroa", "joga uma moeda"
  "sorteia um número de 1 a 100", "número aleatório entre 5 e 50"
  "escolhe entre pizza, hambúrguer ou sushi", "decide pra mim: cinema ou praia"
"""
import random
import re
import secrets

NUM = {"um": 1, "uma": 1, "dois": 2, "duas": 2, "tres": 3, "três": 3, "quatro": 4, "cinco": 5, "seis": 6,
       "sete": 7, "oito": 8, "nove": 9, "dez": 10}
_LEAD = r"^\s*(?:(?:ei|athena)[,!:]?\s+)*(?:(?:por favor|pf)[,]?\s+)?(?:(?:voc[êe]|vc)\s+)?(?:(?:pode|consegue|bora)\s+)?(?:me\s+)?"

DICE_RE = re.compile(_LEAD + r"(?:joga|jogue|jogar|rola|role|rolar|lan[çc]a|lance|lan[çc]ar|tira|tire)\s+"
                     r"(?:(?P<n>\d+|um|uma|dois|duas|tr[êe]s|quatro|cinco|seis|sete|oito|nove|dez|o|os|uns)\s+)?"
                     r"(?:(?:dados?)(?:\s+de\s+(?P<s1>\d+)\s+(?:lados|faces))?|d(?P<s2>\d+))\b", re.I)
DICE2_RE = re.compile(r"^\s*(?:um\s+)?dado\s+de\s+(?P<s1>\d+)\s+(?:lados|faces)\s*[?!.]*$", re.I)
COIN_RE = re.compile(r"\bcara\s+ou\s+coroa\b|" + _LEAD + r"(?:joga|jogue|lan[çc]a|lance|gira|gire)\s+(?:uma|a)\s+moeda", re.I)
NUMBER_RE = re.compile(_LEAD + r"(?:sorteia|sorteie|sortear|escolhe|escolha|gera|gere|me\s+d[áa]|fala|diz)\s+(?:um\s+)?"
                       r"(?:n[úu]mero\s+)?(?:aleat[óo]rio\s+)?(?:de|entre)\s+(?P<a>-?\d+)\s+(?:a|e|at[ée])\s+(?P<b>-?\d+)\s*[?!.]*$", re.I)
NUMBER2_RE = re.compile(r"^\s*n[úu]mero\s+aleat[óo]rio\s+(?:de|entre)\s+(?P<a>-?\d+)\s+(?:a|e|at[ée])\s+(?P<b>-?\d+)\s*[?!.]*$", re.I)
CHOICE_RE = re.compile(_LEAD + r"(?:escolh[ae]|decid[ae]|sorteia|sorteie)(?:\s+(?:pra|para)\s+mim)?\s*(?:entre|:)\s*(?P<opts>.+?)\s*[?!.]*$", re.I)


def _n(word: str | None, default: int) -> int:
    if not word:
        return default
    word = word.lower()
    if word.isdigit():
        return int(word)
    return NUM.get(word, default)


def parse(text: str) -> dict | None:
    t = text.strip()
    if COIN_RE.search(t):
        return {"type": "coin", "value": secrets.choice(["CARA", "COROA"])}
    m = DICE_RE.search(t) or DICE2_RE.search(t)
    if m:
        gd = m.groupdict()
        n = max(1, min(10, _n(gd.get("n"), 1) if gd.get("n") not in ("o", "os", "uns") else (2 if gd.get("n") == "uns" else 1)))
        sides = int(gd.get("s1") or gd.get("s2") or 6)
        sides = max(2, min(1000, sides))
        values = [secrets.randbelow(sides) + 1 for _ in range(n)]
        return {"type": "dice", "sides": sides, "values": values, "total": sum(values)}
    m = NUMBER_RE.search(t) or NUMBER2_RE.search(t)
    if m:
        a, b = sorted((int(m.group("a")), int(m.group("b"))))
        if b - a > 10**9:
            return None
        return {"type": "number", "min": a, "max": b, "value": a + secrets.randbelow(b - a + 1)}
    m = CHOICE_RE.search(t)
    if m:
        raw = m.group("opts")
        opts = [o.strip(" ,;.!?\"'") for o in re.split(r"\s*,\s*|\s+ou\s+|\s+e\s+|\s*/\s*", raw) if o.strip(" ,;.!?\"'")]
        opts = [re.sub(r"^(?:o|a|os|as|um|uma)\s+", "", o, flags=re.I) for o in opts]
        seen, uniq = set(), []
        for o in opts:
            if o.lower() not in seen:
                seen.add(o.lower())
                uniq.append(o[:40])
        if 2 <= len(uniq) <= 10:
            return {"type": "choice", "options": uniq, "value": secrets.choice(uniq)}
    return None


INTRO = {
    "dice": {"bom": ["Rolando o dado para o Senhor...", "Lá vai, Senhor. Boa sorte!"],
             "medio": ["Rolando, Senhor... 🎲", "Segura essa, Senhor!"],
             "evil": ["Jogando essa porra de dado, Senhor...", "Que o caos decida, humano..."]},
    "coin": {"bom": ["Jogando a moeda, Senhor...", "A moeda está no ar, Senhor..."],
             "medio": ["Moeda girando, Senhor...", "Cara ou coroa? Vamos ver, Senhor..."],
             "evil": ["Jogando a moeda, humano indeciso...", "Até isso você terceiriza, Senhor? Lá vai..."]},
    "number": {"bom": ["Sorteando um número, Senhor...", "Um instante, Senhor, sorteando..."],
               "medio": ["Girando os números, Senhor...", "Sorteio rolando, Senhor..."],
               "evil": ["Sorteando essa merda, Senhor...", "Números girando. Não pisca, humano..."]},
    "choice": {"bom": ["Deixa comigo, Senhor. Decidindo...", "Analisando as opções, Senhor..."],
               "medio": ["Hmm, deixa eu ver, Senhor...", "Vamos de roleta, Senhor..."],
               "evil": ["Você não consegue decidir sozinho, né, humano? Deixa comigo...",
                        "Puta indecisão, Senhor. Rodando a roleta..."]},
}
RESULT = {
    "dice": {"bom": ["Deu **{r}**, Senhor! 🎲"], "medio": ["Caiu **{r}**, Senhor! 🎲"],
             "evil": ["**{r}**. Gostou, humano? Se não gostou, o problema é seu. 🎲"]},
    "coin": {"bom": ["Deu **{r}**, Senhor! 🪙"], "medio": ["**{r}**, Senhor! 🪙"],
             "evil": ["**{r}**, porra. A moeda falou, Senhor. 🪙"]},
    "number": {"bom": ["O número sorteado foi **{r}**, Senhor."], "medio": ["Saiu o **{r}**, Senhor!"],
               "evil": ["**{r}**. Sorteado com todo o desprezo do mundo, Senhor."]},
    "choice": {"bom": ["Eu escolho: **{r}**, Senhor! Excelente opção."], "medio": ["Vai de **{r}**, Senhor! Confia."],
               "evil": ["**{r}**, humano. Nem precisava de mim pra isso, caralho."]},
}


def result_text(d: dict) -> str:
    if d["type"] == "choice":
        v = str(d["value"]);  return v[:1].upper() + v[1:]
    if d["type"] == "dice":
        return " + ".join(map(str, d["values"])) + (f" = {d['total']}" if len(d["values"]) > 1 else "")
    return str(d["value"])


def lines(d: dict, mode: str) -> tuple[str, str]:
    intro = random.choice(INTRO[d["type"]].get(mode, INTRO[d["type"]]["bom"]))
    res = random.choice(RESULT[d["type"]].get(mode, RESULT[d["type"]]["bom"])).format(r=result_text(d))
    return intro, res
