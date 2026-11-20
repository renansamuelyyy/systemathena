"""
🫀 Corpo humano (holograma).

Pedidos como "mostra o corpo humano", "abre a anatomia" ou "holograma do corpo"
abrem o holograma: a esfera da Athena se transforma no corpo. "fecha o corpo"
fecha. Tudo local, sem IA (não gasta cota).

Fase 1: o corpo (pele) com respiração, batimento e giro.
Fase 2: camadas (músculos, esqueleto, órgãos) e "onde fica o fígado?".
Fase 3: modo sintomas com sinais de alerta (sintomas.py).
"""
import random
import re

import sintomas

VIEW = r"(?:mostra|mostre|mostrar|me mostra|abre|abra|abrir|exibe|exiba|ver|veja|quero ver|queria ver|ativa|ative|carrega|projeta|projete)"
OPEN_RE = re.compile(
    r"\b" + VIEW + r"\b.{0,20}?\b(?:o\s+|um\s+|a\s+)?(?:corpo\s+humano|anatomia(?:\s+humana)?|holograma\s+(?:do|de\s+um)\s+corpo(?:\s+humano)?|corpo\s+em\s+holograma|corpo)\b"
    r"|^\s*(?:athena[,!:]?\s+)?(?:o\s+)?(?:corpo\s+humano|anatomia\s+humana|holograma\s+do\s+corpo(?:\s+humano)?)\s*[!?.]*\s*$", re.I)
NOT_RE = re.compile(r"\bcorpo\s+(?:de\s+bombeiros|celeste|docente|diplom|de\s+prova|do\s+texto|do\s+e-?mail|da\s+mensagem|estranho|de\s+delito|a\s+corpo)"
                    r"|\b(?:d[oó]i|doendo|dor|dores|machuc|fazer\s+um\s+corpo|corpo\s+sarado|emagrec|academia|treino|malhar|meu\s+corpo|seu\s+corpo)\b", re.I)
CLOSE_RE = re.compile(r"^\s*(?:athena[,!:]?\s+)?(?:fecha|feche|fechar|tira|tire|some\s+com|desliga|desligue|esconde|esconda)\s+(?:o\s+|esse\s+|este\s+)?"
                      r"(?:corpo(?:\s+humano)?|holograma(?:\s+do\s+corpo)?|anatomia)\s*[.!]*\s*$", re.I)


# camadas (fase 2): pele → músculos → esqueleto → órgãos
LAYER_WORDS = [
    ("musculos", r"m[úu]sculos?|musculatura|sistema\s+muscular"),
    ("esqueleto", r"esqueleto|ossos|ossada|sistema\s+[óo]sseo|sistema\s+esquel[ée]tico"),
    ("orgaos", r"[óo]rg[ãa]os(?:\s+internos)?|v[íi]sceras|por\s+dentro|interior\s+do\s+corpo|cora[çc][ãa]o\s+e\s+(?:os\s+)?pulm[õo]es"),
    ("pele", r"pele|por\s+fora|corpo\s+inteiro\s+de\s+novo"),
]
LAYER_VERB = r"(?:mostra|mostre|mostrar|me\s+mostra|abre|abra|abrir|exibe|exiba|quero\s+ver|queria\s+ver|ver|veja|vai\s+(?:para|pra)|volta\s+(?:para|pra)|voltar\s+(?:para|pra)|passa\s+(?:para|pra)|troca\s+(?:para|pra)|camada\s+(?:de|do|da|dos|das)?|projeta)"
QUESTION_RE = re.compile(r"^\s*(?:quantos|quantas|qual|quais|o\s+que|por\s*que|porque|como|quando|onde\s+fica|para\s+que|pra\s+que)\b|\b(?:serve|funciona|significa|doença|doenca)\b", re.I)
DIVE_RE = re.compile(r"\b(?:mergulh\w*|entra\w*|atravess\w*|passa\w*)\b.{0,25}\b(?:no\s+corpo|dentro\s+do\s+corpo|pelas\s+camadas|as\s+camadas|camada\s+por\s+camada)\b"
                     r"|^\s*(?:athena[,!:]?\s+)?(?:mergulha|mergulhe|mergulhar)\s*[!.]*\s*$", re.I)


def _layer(t: str) -> str | None:
    for key, rx in LAYER_WORDS:
        if re.search(r"\b(?:" + rx + r")\b", t, re.I):
            return key
    return None


def parse(text: str) -> dict | None:
    t = (text or "").strip()
    if not t or len(t) > 140:
        return None
    if CLOSE_RE.search(t):
        return {"action": "close"}
    s = sintomas.parse(t)          # fase 3: "tô com dor do lado direito da barriga"
    if s:
        return s
    if DIVE_RE.search(t) and not QUESTION_RE.search(t):
        return {"action": "dive"}
    f = parse_focus(t)
    if f:
        return f
    lay = _layer(t)
    if lay and not QUESTION_RE.search(t) and not NOT_RE.search(t):
        # "mostra os músculos", "camada do esqueleto", "volta para a pele", "esqueleto humano"
        if re.search(r"\b" + LAYER_VERB + r"\b.{0,25}?\b(?:" + dict(LAYER_WORDS)[lay] + r")\b", t, re.I) \
                or re.fullmatch(r"\s*(?:athena[,!:]?\s+)?(?:o\s+|os\s+|a\s+)?(?:" + dict(LAYER_WORDS)[lay] + r")(?:\s+(?:humano|humanos|do\s+corpo(?:\s+humano)?))?\s*[!.]*\s*", t, re.I):
            if lay == "pele" and not re.search(r"\bcorpo|holograma|camada|volta|voltar\b", t, re.I):
                return None   # "mostra a pele" sozinho é vago demais
            return {"action": "layer", "layer": lay}
    if NOT_RE.search(t):
        return None
    if OPEN_RE.search(t):
        return {"action": "open"}
    return None


# "onde fica o fígado?", "mostra o coração", "zoom no fêmur" → a câmera vai até a parte (zoom de perto)
_B = ["direito", "esquerdo"]
_F = ["direita", "esquerda"]
FOCUS = [
    (r"cora[çc][ãa]o", "orgaos", ["Coração"], "O coração",
     "O coração fica no meio do peito, entre os dois pulmões, atrás do esterno, com a ponta virada um pouco para a esquerda."),
    (r"pulm[ãa]o|pulm[õo]es", "orgaos", ["Pulmão direito", "Pulmão esquerdo"], "Os pulmões",
     "Os pulmões ocupam quase todo o peito, um de cada lado do coração, protegidos pelas costelas. O esquerdo é um pouco menor."),
    (r"f[íi]gado", "orgaos", ["Fígado"], "O fígado",
     "O fígado fica no lado direito do abdome, logo abaixo do diafragma, protegido pelas últimas costelas."),
    (r"est[ôo]mago", "orgaos", ["Estômago"], "O estômago",
     "O estômago fica na parte de cima do abdome, mais para a esquerda, logo abaixo do diafragma."),
    (r"c[ée]rebro", "orgaos", ["Cérebro"], "O cérebro", "O cérebro fica dentro do crânio, protegido pelos ossos da cabeça."),
    (r"rins?\b", "orgaos", ["Rim direito", "Rim esquerdo"], "Os rins",
     "Os rins ficam nas costas, um de cada lado da coluna, na altura das últimas costelas. O direito fica um pouco mais baixo por causa do fígado."),
    (r"ba[çc]o", "orgaos", ["Baço"], "O baço", "O baço fica no alto do abdome, do lado esquerdo, atrás do estômago e protegido pelas costelas."),
    (r"p[âa]ncreas", "orgaos", ["Pâncreas"], "O pâncreas", "O pâncreas fica atrás do estômago, atravessado na parte de cima do abdome."),
    (r"ves[íi]cula", "orgaos", ["Vesícula biliar"], "A vesícula", "A vesícula biliar fica embaixo do fígado, do lado direito do abdome."),
    (r"intestino\s+delgado", "orgaos", ["Intestino delgado"], "O intestino delgado", "O intestino delgado fica no meio da barriga, todo dobrado, contornado pelo intestino grosso."),
    (r"intestino\s+grosso|c[óo]lon|ap[êe]ndice", "orgaos", ["Intestino grosso"], "O intestino grosso",
     "O intestino grosso contorna a barriga como uma moldura: sobe pela direita, atravessa por cima e desce pela esquerda. O apêndice fica no começo dele, embaixo à direita."),
    (r"intestinos?", "orgaos", ["Intestino delgado", "Intestino grosso"], "Os intestinos", "Os intestinos ocupam a maior parte da barriga, abaixo do estômago e do fígado."),
    (r"bexiga", "orgaos", ["Bexiga"], "A bexiga", "A bexiga fica na pelve, logo atrás do osso do púbis."),
    (r"tireoide|tire[óo]ide", "orgaos", ["Tireoide"], "A tireoide", "A tireoide fica na frente do pescoço, logo abaixo do pomo de adão."),
    (r"traqueia|br[ôo]nquios?", "orgaos", ["Traqueia e brônquios"], "A traqueia", "A traqueia desce pela frente do pescoço até o peito, onde se divide em dois brônquios."),
    (r"es[ôo]fago", "orgaos", ["Esôfago"], "O esôfago", "O esôfago desce atrás da traqueia, do pescoço até o estômago."),
    (r"olhos?", "orgaos", ["Olho direito", "Olho esquerdo"], "Os olhos", "Os olhos ficam nas órbitas, as cavidades do crânio na frente do rosto."),
    (r"aorta|art[ée]rias?", "orgaos", ["Artérias"], "As artérias", "A aorta sai do coração, faz um arco e desce na frente da coluna, se dividindo para as pernas."),
    (r"veias?|veia\s+cava", "orgaos", ["Veias"], "As veias", "As veias trazem o sangue de volta; as duas veias cavas chegam ao lado direito do coração."),
    (r"f[êe]mur", "esqueleto", ["Fêmur direito", "Fêmur esquerdo"], "O fêmur", "O fêmur é o osso da coxa: vai do quadril até o joelho. É o maior osso do corpo."),
    (r"costelas?", "esqueleto", ["Costelas"], "As costelas", "As costelas formam a caixa torácica em volta do coração e dos pulmões: 12 pares, presos na coluna."),
    (r"coluna(?:\s+vertebral)?|v[ée]rtebras?", "esqueleto", ["Coluna vertebral"], "A coluna", "A coluna vai da base do crânio até a pelve, nas costas, e protege a medula espinhal."),
    (r"cr[âa]nio|caveira", "esqueleto", ["Crânio"], "O crânio", "O crânio forma a cabeça e protege o cérebro."),
    (r"pelve|bacia|quadril", "esqueleto", ["Pelve direita", "Pelve esquerda", "Sacro e cóccix"], "A pelve", "A pelve (bacia) liga a coluna às pernas, na altura do quadril."),
    (r"[úu]mero", "esqueleto", ["Úmero direito", "Úmero esquerdo"], "O úmero", "O úmero é o osso do braço, do ombro até o cotovelo."),
    (r"t[íi]bias?\b|canelas?\b", "esqueleto", ["Tíbia direita", "Tíbia esquerda"], "A tíbia", "A tíbia é o osso da canela, do joelho até o tornozelo."),
    (r"clav[íi]cula", "esqueleto", ["Clavícula direita", "Clavícula esquerda"], "A clavícula", "A clavícula fica na frente do ombro, ligando o esterno ao ombro."),
    (r"esterno\b", "esqueleto", ["Esterno"], "O esterno", "O esterno é o osso no meio do peito, onde as costelas se juntam na frente."),
    (r"patela|r[óo]tula", "esqueleto", ["Patela direita", "Patela esquerda"], "A patela", "A patela (rótula) fica na frente do joelho."),
    (r"mand[íi]bula|maxilar", "esqueleto", ["Mandíbula"], "A mandíbula", "A mandíbula é o osso do queixo, o único da cabeça que se mexe."),
    (r"esc[áa]pula|omoplata", "esqueleto", ["Escápula direita", "Escápula esquerda"], "A escápula", "A escápula fica nas costas, atrás de cada ombro."),
    (r"b[íi]ceps(?!\s+femora)", "musculos", ["Bíceps direito", "Bíceps esquerdo"], "O bíceps", "O bíceps fica na frente do braço, entre o ombro e o cotovelo."),
    (r"tr[íi]ceps", "musculos", ["Tríceps direito", "Tríceps esquerdo"], "O tríceps", "O tríceps fica atrás do braço, entre o ombro e o cotovelo."),
    (r"peitora(?:l|is)", "musculos", ["Peitoral maior direito", "Peitoral maior esquerdo"], "O peitoral", "O peitoral maior cobre a frente do peito, do esterno até o braço."),
    (r"deltoides?", "musculos", ["Deltoide direito", "Deltoide esquerdo"], "O deltoide", "O deltoide é o músculo que arredonda o ombro."),
    (r"abd[ôo]men|abdominal|abdominais|tanquinho", "musculos", ["Reto abdominal", "Linha alba"], "O abdominal", "O reto abdominal (o \"tanquinho\") fica na frente da barriga, do peito até o púbis."),
    (r"gl[úu]teos?|bumbum", "musculos", ["Glúteo máximo direito", "Glúteo máximo esquerdo"], "O glúteo", "O glúteo máximo fica atrás do quadril. É o maior músculo do corpo."),
    (r"panturrilhas?|batata\s+da\s+perna|gastrocn[êe]mios?|s[óo]leo", "musculos", [f"{m} {s}" for m in ("Gastrocnêmio", "Sóleo") for s in _B], "A panturrilha",
     "A panturrilha fica atrás da perna, entre o joelho e o tornozelo: o gastrocnêmio por cima e o sóleo por baixo."),
    (r"tend[ãa]o\s+de\s+aquiles|aquiles", "musculos", ["Tendão de Aquiles direito", "Tendão de Aquiles esquerdo"], "O tendão de Aquiles",
     "O tendão de Aquiles fica atrás do tornozelo, ligando a panturrilha ao calcanhar."),
    (r"posteriores?\s+da\s+coxa|isquiotibiais|b[íi]ceps\s+femoral|semitendinoso", "musculos", [f"{m} {s}" for m in ("Bíceps femoral", "Semitendinoso") for s in _B],
     "Os posteriores da coxa", "Os posteriores da coxa ficam atrás da coxa, do glúteo até o joelho."),
    (r"antebra[çc]os?", "musculos", [f"{m} {s}" for m in ("Flexores do antebraço", "Extensores do antebraço", "Braquiorradial") for s in _B], "O antebraço",
     "Os músculos do antebraço vão do cotovelo ao punho: os da frente fecham a mão, os de trás abrem."),
    (r"obl[íi]quos?", "musculos", ["Oblíquo externo direito", "Oblíquo externo esquerdo"], "Os oblíquos", "Os oblíquos ficam dos lados da barriga, entre as costelas e o quadril."),
    (r"(?:grande\s+)?dorsal|dorsais", "musculos", ["Grande dorsal direito", "Grande dorsal esquerdo"], "O grande dorsal",
     "O grande dorsal cobre a parte de baixo e o lado das costas, até perto da axila."),
    (r"lombar|eretor(?:es)?\s+da\s+espinha", "musculos", ["Eretor da espinha direito", "Eretor da espinha esquerdo", "Fáscia toracolombar"], "A lombar",
     "Os eretores da espinha correm dos dois lados da coluna; embaixo fica a fáscia toracolombar, o \"losango\" branco."),
    (r"sart[óo]rio", "musculos", ["Sartório direito", "Sartório esquerdo"], "O sartório", "O sartório cruza a coxa na diagonal, do quadril até a parte de dentro do joelho."),
    (r"masseter|m[úu]sculo\s+da\s+mand[íi]bula", "musculos", ["Masseter direito", "Masseter esquerdo"], "O masseter", "O masseter fica no lado do rosto, do osso da bochecha até a mandíbula."),
    (r"linha\s+alba", "musculos", ["Linha alba"], "A linha alba", "A linha alba é a faixa branca no meio da barriga, do esterno até o púbis."),
    (r"(?:trato|banda)\s+iliotibial", "musculos", ["Trato iliotibial direito", "Trato iliotibial esquerdo"], "O trato iliotibial",
     "O trato iliotibial é uma faixa forte que desce pelo lado de fora da coxa, do quadril até o joelho."),
    (r"tibial\s+anterior", "musculos", ["Tibial anterior direito", "Tibial anterior esquerdo"], "O tibial anterior", "O tibial anterior fica na frente da perna, do lado de fora da canela."),
    (r"serr[áa]til", "musculos", ["Serrátil anterior direito", "Serrátil anterior esquerdo"], "O serrátil", "O serrátil anterior fica do lado do peito, embaixo do braço, como \"dedos\" nas costelas."),
    (r"adutor(?:es)?", "musculos", ["Adutores direitos", "Adutores esquerdos"], "Os adutores", "Os adutores ficam na parte de dentro da coxa."),
    (r"esternocleidomastoideo", "musculos", ["Esternocleidomastoideo direito", "Esternocleidomastoideo esquerdo"], "O esternocleidomastoideo",
     "O esternocleidomastoideo desce de trás da orelha até o esterno e a clavícula, dos dois lados do pescoço."),
    (r"quadr[íi]ceps", "musculos", [f"{m} {s}" for m in ("Reto femoral", "Vasto lateral", "Vasto medial") for s in _B], "O quadríceps",
     "O quadríceps fica na frente da coxa: são 4 músculos que esticam o joelho."),
    (r"trap[ée]zio", "musculos", ["Trapézio direito", "Trapézio esquerdo"], "O trapézio", "O trapézio vai da nuca até o meio das costas e os ombros."),
]
FOCUS_VERB = re.compile(r"\b(?:onde\s+(?:fica|ficam|est[áa]|est[ãa]o)|cad[êe]|mostra|mostre|mostrar|me\s+mostra|zoom\s+(?:no|na|nos|nas)|foca\s+(?:no|na|nos|nas)|aproxima\s+(?:do|da|dos|das)|chega\s+perto\s+(?:do|da|dos|das)|quero\s+ver|ver\s+(?:o|a|os|as))\b", re.I)


def parse_focus(t: str) -> dict | None:
    if not FOCUS_VERB.search(t) or NOT_RE.search(t) or len(t) > 90:
        return None
    if re.search(r"\b(?:o\s+que|para\s+que|pra\s+que|por\s*que|como\s+funciona|quanto|quantos|quantas|doen[çc]a)\b", t, re.I):
        return None
    for rx, layer, names, label, where in FOCUS:
        if re.search(r"\b(?:" + rx + r")", t, re.I):
            return {"action": "focus", "layer": layer, "names": names, "label": label, "where": where}
    return None


LAYER_NAMES = {"pele": "a pele", "musculos": "os músculos", "esqueleto": "o esqueleto", "orgaos": "os órgãos"}


LINES = {
    "open": {
        "bom": ["Projetando o corpo humano, Senhor. Arraste para girar e use a roda do mouse para aproximar.",
                "Aqui está o corpo humano em holograma, Senhor. Pode girar com o mouse."],
        "medio": ["Bora de anatomia, Senhor! 🫀 Arrasta pra girar e usa a rodinha pra chegar perto.",
                  "Corpo humano na área, Senhor! Gira ele com o mouse. 🫀"],
        "evil": ["Lá vai a carcaça humana, Senhor. Frágil, né? Gira aí.",
                 "Contemple a máquina biológica mais mal projetada do planeta, Senhor."],
    },
    "layer": {
        "bom": ["Mostrando {q}, Senhor.", "Entrando no corpo: {q}, Senhor."],
        "medio": ["Bora ver {q}! 🔬", "Lá vai: {q}, Senhor!"],
        "evil": ["Arrancando a pele pra mostrar {q}, Senhor. Brincadeira. Ou não.", "Aí estão {q}, humano. Nojento e lindo."],
    },
    "dive": {
        "bom": ["Mergulhando no corpo, Senhor: pele, músculos, esqueleto e órgãos."],
        "medio": ["Segura firme, Senhor! Mergulhando camada por camada. 🫀"],
        "evil": ["Vamos descascar o humano, camada por camada, Senhor."],
    },
    "close": {
        "bom": ["Holograma fechado, Senhor."], "medio": ["Fechei o corpo, Senhor! 👋"], "evil": ["Desmontei o humano, Senhor. Sem sangue, prometo."],
    },
}


def focus_line(f: dict, mode: str) -> str:
    end = {"bom": " Fiz um zoom nele para o Senhor.", "medio": " Dei um zoom pra você ver de pertinho! 🔎", "evil": " Zoom feito, humano. Olha aí."}
    return f["where"] + end.get(mode, end["bom"])


def line(action: str, mode: str, layer: str = "") -> str:
    t = random.choice(LINES[action].get(mode, LINES[action]["bom"]))
    return t.replace("{q}", LAYER_NAMES.get(layer, "o corpo"))
