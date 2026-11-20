"""
Cérebro Athena: o "Diretor" da Athena.

Depois que a Athena responde, o Diretor decide se a pergunta fica melhor com
uma animação no globo. Se fica, ele escreve um ROTEIRO (cenas com legenda e
ações: voar até um lugar, marcar, pulsar, traçar rotas, pintar países,
levantar colunas, desenhar rios...). O navegador apresenta o roteiro como um
documentário.

Regras de segurança do roteiro:
  - a IA diz NOMES de lugares; quem acha a posição é o atlas (atlas.py) ou o
    OpenStreetMap. Coordenada da IA só vale para pontos sem nome (um
    naufrágio, um epicentro) e aparece como "aproximada";
  - toda ação passa por validação: o que não existe ou não faz sentido é
    descartado; se o roteiro inteiro falhar, fica só a resposta em texto;
  - para fatos atuais (desastres de hoje, notícias) ele pede uma busca na web
    antes de montar a cena.
"""
import json
import math
import re
import threading
import time
from concurrent.futures import ThreadPoolExecutor, TimeoutError as FutTimeout
from datetime import datetime, timedelta, timezone

import atlas
import geo

BRT = timezone(timedelta(hours=-3))
COLORS = {"accent", "red", "orange", "yellow", "green", "blue", "cyan", "purple", "pink", "white", "gold"}
VEHICLES = {"ship", "plane", "car", "train", "person", "rocket", "dot", "animal", "storm"}
MAX_SCENES = 12
MAX_STORY_SCENES = 22

# ------------------------------------------------------------------ quando vale tentar
GLOBE_ASK = re.compile(r"\bno\s+globo\b|\bno\s+mapa\b|\bmostra(?:r)?\s+(?:isso|pra\s+mim|no|na)\b|\banima(?:[çc][ãa]o|r)?\b|"
                       r"\bvisualiza|\bdesenha\s+(?:no|a\s+rota)", re.I)
STORY_RE = re.compile(r"conta\s+(?:a\s+)?hist[óo]ria|linha\s+do\s+tempo|como\s+foi\s+a|cronologia|passo\s+a\s+passo|"
                      r"hist[óo]ria\s+(?:da|do|de)|me\s+explica\s+a\s+(?:guerra|revolu|expans|coloniza)|narra", re.I)
SKIP_RE = re.compile(r"```|\bdef\s+\w+\(|\bfunction\s*\(|\bconsole\.log|\bimport\s+\w+|^\s*[\d\s+\-*/().,^%=]+\s*$|"
                     r"\b(?:piada|receita|poema|poesia|traduz|tradu[çc][ãa]o|resum[eo] (?:esse|este) texto|corrige|reescreve|"
                     r"c[óo]digo|programa|script|planilha|senha|e-?mail para)\b", re.I)
SMALLTALK = re.compile(r"^\s*(?:oi|ol[áa]|e\s*a[íi]|bom\s+dia|boa\s+(?:tarde|noite)|tudo\s+bem|valeu|obrigad[oa]|kk+|haha+|"
                       r"blz|beleza|show|top|legal|ok|sim|n[ãa]o|tchau|at[ée]\s+mais)\b[\s!?.,]*$", re.I)


def gate(question: str, mode: str) -> str | None:
    """Motivo para NÃO chamar o Diretor (economiza cota), ou None para seguir."""
    q = (question or "").strip()
    if not q:
        return "vazio"
    if mode == "off":
        return "desligado"
    if mode == "ask" and not GLOBE_ASK.search(q):
        return "só quando pedir"
    if GLOBE_ASK.search(q):
        return None
    if SMALLTALK.match(q):
        return "conversa"
    if SKIP_RE.search(q):
        return "assunto sem mapa"
    if len(q) < 6:
        return "curta demais"
    return None


# ------------------------------------------------------------------ tem lugar na conversa? (antes de gastar uma chamada)
GEO_RE = re.compile(r"\b(?:pa[ií]s(?:es)?|capital|capitais|cidades?|continentes?|oceanos?|mar(?:es)?|rios?|lagos?|montanhas?|"
                    r"cordilheira|vulc[ãa]o|vulc[õo]es|ilhas?|desertos?|florestas?|fronteiras?|territ[óo]rio|regi[ãa]o|hemisf[ée]rio|"
                    r"mapa|globo|planeta|viag(?:em|ens)|viajar|rota|trajeto|expedi[çc][ãa]o|navega[çc][ãa]o|migra[çc][ãa]o|"
                    r"guerra|batalha|invas[ãa]o|imp[ée]rio|col[ôo]nia|coloniza[çc][ãa]o|descobrimento|revolu[çc][ãa]o|"
                    r"terremoto|furac[ãa]o|tsunami|erup[çc][ãa]o|onde fica|onde [ée]|onde est[áa]|de onde|dist[âa]ncia|"
                    r"quil[ôo]metros|km|popula[çc][ãa]o|habitantes|latitude|longitude|norte|sul|leste|oeste)\b", re.I)
_paises: set | None = None


def tem_lugar(question: str, answer: str = "") -> bool:
    """A pergunta ou a resposta falam de lugares? Checagem local e barata: sem lugar, o Diretor nem é chamado."""
    global _paises
    txt = (question or "") + " \n " + (answer or "")[:900]
    if GEO_RE.search(txt):
        return True
    try:
        d = atlas._load()
        if _paises is None:
            _paises = {k for k, rs in d["idx"].items() if len(k) >= 4 and any(r.get("k") == "country" for r in rs)}
        w = atlas.norm(txt).split()
        for n in (1, 2, 3):
            for i in range(len(w) - n + 1):
                if " ".join(w[i:i + n]) in _paises:
                    return True
        # nomes próprios no meio da frase (Paris, Amazonas, Everest…) que o atlas conhece
        for m in re.finditer(r"(?<![.!?\n]\s)(?<!^)\b([A-ZÁÉÍÓÚÂÊÔÃÕÇ][\wáéíóúâêôãõç]{3,}(?:\s+(?:d[aeo]s?\s+)?[A-ZÁÉÍÓÚÂÊÔÃÕÇ][\wáéíóúâêôãõç]+){0,2})", txt):
            if atlas.norm(m.group(1)) in d["idx"]:
                return True
    except Exception:
        return True    # atlas indisponível: na dúvida, deixa o Diretor decidir
    return False


# ------------------------------------------------------------------ o prompt
SYSTEM = """Você é o DIRETOR_VISUAL da Athena, uma assistente estilo JARVIS que tem um GLOBO TERRESTRE holográfico.
Sua função: decidir se a pergunta do usuário fica MELHOR com uma animação no globo e, se sim, escrever o ROTEIRO.

QUANDO MOSTRAR (show=true): lugares, países, cidades, viagens e rotas, eventos com local (desastres, guerras, notícias,
descobertas), comparações e rankings entre países/cidades, história com lugares, natureza (montanhas, rios, desertos,
oceanos, onde vivem animais), clima no mundo, distâncias, geografia em geral, curiosidades sobre o planeta.
QUANDO NÃO MOSTRAR (show=false): conversa, sentimentos, piadas, matemática, programação, receitas, conselhos pessoais,
definições sem relação com lugares, qualquer coisa em que um globo não acrescenta nada. Na dúvida, NÃO mostre.

RESPONDA SÓ COM JSON VÁLIDO, sem texto antes ou depois, sem comentários.
Se não vale mostrar: {"show": false}
Se precisa de fatos ATUAIS (hoje, esta semana, notícias, eventos recentes) e NÃO há FONTES na mensagem:
  {"show": true, "need_search": "consulta curta para buscar na web"}
Caso contrário, o roteiro:
{
 "show": true,
 "title": "título curto (até 40 letras)",
 "summary": "2 ou 3 frases para o cartão lateral, factuais",
 "facts": [["rótulo", "valor"], ...],              // até 5 fatos curtos (opcional)
 "image": "termo para buscar uma foto",             // opcional
 "places": {"id": "Nome, País", "id2": {"name": "Nome do ponto", "lat": 0.0, "lon": 0.0}},
 "chart": {"title": "...", "unit": "...", "items": [["rótulo", número], ...]},   // opcional, até 10 itens
 "scenes": [ {"caption": "legenda da cena", "year": "1912", "chapter": "nome do capítulo", "clear": false, "actions": [ ... ]} ]
}

PLACES: use nomes em português, com o país quando ajudar ("Southampton, Reino Unido", "Paris, França").
Países, cidades, montanhas, desertos, mares, rios, lagos e monumentos famosos: SÓ o nome (o sistema acha a posição exata).
Só dê lat/lon para pontos SEM nome no mapa (local de um naufrágio, epicentro, ponto no oceano).

AÇÕES (cada ação é um objeto; refs são ids de PLACES ou nomes):
 {"fly": "id", "zoom": 1.2}            gira e aproxima (zoom 1 = planeta inteiro, 2 = região, 3 = bem perto)
 {"mark": ["id", "id2"], "color": "accent"}    marcadores com o nome do lugar
 {"pulse": "id", "color": "red", "size": 2}   ondas pulsando (evento, explosão, epicentro); size 1 a 3
 {"arc": ["id_origem", "id_destino"], "style": "flight"}   arco no céu; style: flight, dashed, missile, sea
 {"route": ["id1", "id2", "id3"], "vehicle": "ship"}   viagem animada passando pelos pontos em ordem;
        vehicle: ship, plane, car, train, person, rocket, animal, storm, dot
 {"countries": ["Brasil", "Portugal"], "color": "green", "values": [5, 1]}   pinta países (values opcional, mesma ordem)
 {"compare": ["Rússia", "Brasil"]}   COMPARA TAMANHOS: o 2º país (e o 3º) se solta e desliza por cima do 1º em TAMANHO REAL,
        com área, população e PIB lado a lado no cartão. Use para "compare X e Y", "X x Y", "qual é maior", "tamanho real".
        Coloque o MAIOR primeiro. Uma cena só costuma bastar (com fly no 1º país e zoom ~1.6).
 {"bars": [["id", 37.4], ["id2", 32.9]], "unit": "milhões", "color": "cyan"}   colunas 3D saindo do globo
 {"radius": "id", "km": 30, "color": "orange", "label": "zona de exclusão"}   círculo de X km no chão
 {"region": "Deserto do Saara", "color": "orange"}   pinta o contorno de um deserto, cordilheira, lago, bacia, planalto
 {"river": "Rio Nilo", "color": "blue"}      desenha o traçado de um rio
 {"heat": [["id", 10], ["id2", 4]], "color": "red"}   manchas de intensidade (valores relativos)
 {"counter": [1939, 1945]}                   contador de ANOS animado durante a cena
 {"shock": "id", "km": 1200, "color": "red"}   ONDA DE CHOQUE real, em km: frentes de onda varrendo o chão (explosão, erupção, tsunami, impacto)
 {"links": ["id_centro", "id2", "id3", "id4"], "color": "cyan"}   REDE: fios saem do 1º lugar para os outros, com dados trafegando
        (cabos, alianças, rotas comerciais, sedes e filiais, internet). Com "mesh": true liga um no outro em sequência, sem centro.
 {"count": "id", "value": 214000000, "unit": "habitantes", "label": "população"}   NÚMERO GRANDE subindo em cima do lugar
        (população, mortos, altura, preço, distância). Só com número REAL e certo. Um ou dois por cena.
 {"spotlight": "Brasil", "color": "green"}   HOLOFOTE: escurece o resto do planeta, acende e escaneia o país (ou região) e a câmera
        enquadra sozinha. Use quando a cena é SOBRE um país só ("onde fica", "me fala do Japão"). Não precisa de fly.
 {"flow": [["id_origem", "id_destino", 9], ["id_origem", "id_destino2", 4]], "unit": "bi", "color": "gold"}   FLUXOS de partículas;
        o número é o volume (migração, exportação, tráfego, dinheiro). Sem número certo, use valores relativos e não ponha "unit".
 {"spread": "id", "km": 1500, "color": "green"}   ESPALHAMENTO a partir de um ponto (epidemia, império crescendo, incêndio, cultura)
 {"beacon": ["id", "id2"], "color": "accent"}   FAROL: coluna de luz subindo ao céu (capitais, sedes, lugar mais importante da cena)
 {"scan": "id", "km": 900, "color": "cyan"}    RADAR girando em volta do ponto (busca, vigilância, alcance de antena, área de resgate)
 {"tool": "quakes", "period": "day"}         terremotos reais do USGS (period: day, week, month)
 {"tool": "iss"}                             posição real da Estação Espacial agora
 {"tool": "sats"}                            constelação Starlink real agora
CORES: accent (cor do tema), red, orange, yellow, green, blue, cyan, purple, pink, white, gold.

REGRAS DO ROTEIRO:
- 3 a 8 cenas (história longa pedida pelo usuário: 10 a 20 cenas com "chapter" e "year").
- A 1ª cena situa (fly + mark). A última mostra o conjunto (fly com zoom 1 ou 1.3 mostrando tudo).
- Cada cena tem 1 a 4 ações. As marcações ficam de uma cena para a outra; use "clear": true para limpar.
- LEGENDAS: português do Brasil, até 140 letras, tom de documentário, uma ideia por cena, coerentes com a RESPOSTA DA ATHENA.
- NÃO invente números, datas ou fatos. Se não tem certeza, não cite o número. Use valores reais em bars/values/chart.
- Coerência visual: viagem → route; ligação entre dois lugares → arc; evento → pulse; ranking → bars ou countries com values;
  grupo de países → countries; área de alcance → radius; rio → river; deserto/cordilheira/lago → region;
  explosão/erupção/tsunami → shock; rede ou várias ligações saindo de um lugar → links; volume indo de um lugar a outro → flow;
  um país só em destaque → spotlight; número marcante de um lugar → count; algo se alastrando → spread; busca/vigilância → scan.
- Varie: não use só mark e arc. Escolha a animação que mais combina com o que a legenda está contando.
- Cada cena acrescenta algo NOVO no globo (não repita marcações já feitas) e a legenda fala do que está aparecendo nela.
- Quando a história muda de região do mundo, a cena começa com fly até o novo lugar.
- Comparar tamanho/população entre 2 ou 3 países → compare (não invente áreas: o sistema calcula).
TOM DA LEGENDA conforme o modo: bom = gentil e claro; medio = animado; evil = sarcástico e seco (sem palavrões nas legendas).

EXEMPLO (pergunta: "qual foi a rota do Titanic?"):
{"show":true,"title":"A viagem do Titanic","summary":"O RMS Titanic partiu de Southampton em 10 de abril de 1912, passou por Cherbourg e Queenstown e afundou no Atlântico Norte na madrugada de 15 de abril, a caminho de Nova York.","facts":[["Partida","10/04/1912"],["Naufrágio","15/04/1912"],["Destino","Nova York"]],"image":"RMS Titanic 1912","places":{"sou":"Southampton, Reino Unido","che":"Cherbourg, França","que":"Cobh, Irlanda","wreck":{"name":"Naufrágio do Titanic","lat":41.73,"lon":-49.95},"ny":"Nova York, Estados Unidos"},"scenes":[{"caption":"10 de abril de 1912: o Titanic deixa o porto de Southampton.","year":"1912","actions":[{"fly":"sou","zoom":2.2},{"mark":["sou"]}]},{"caption":"Faz escalas em Cherbourg, na França, e em Queenstown, na Irlanda.","actions":[{"route":["sou","che","que"],"vehicle":"ship"},{"mark":["che","que"]}]},{"caption":"Cruza o Atlântico Norte rumo a Nova York.","actions":[{"fly":"wreck","zoom":1.5},{"route":["que","wreck"],"vehicle":"ship"}]},{"caption":"14 de abril, 23h40: o navio colide com um iceberg e afunda horas depois.","actions":[{"pulse":"wreck","color":"red","size":3},{"mark":["wreck"],"color":"red"}]},{"caption":"Nova York, o destino que o Titanic nunca alcançou.","actions":[{"arc":["wreck","ny"],"style":"dashed"},{"mark":["ny"]},{"fly":"wreck","zoom":1.2}]}]}
"""


def _today() -> str:
    d = datetime.now(BRT)
    return d.strftime("%d/%m/%Y")


def _user_block(question: str, answer: str, sources: list, mode: str, story: bool, extra: str = "") -> str:
    parts = [f"DATA DE HOJE: {_today()}", f"MODO DA ATHENA: {mode}"]
    h = geo.home()
    if h:
        parts.append(f"CIDADE DO USUÁRIO: {h['name']}")
    if story:
        parts.append("O USUÁRIO PEDIU UMA HISTÓRIA/LINHA DO TEMPO: faça 10 a 20 cenas com 'chapter' e 'year'.")
    parts.append(f"PERGUNTA DO USUÁRIO:\n{question.strip()[:600]}")
    if answer:
        parts.append(f"RESPOSTA DA ATHENA (as legendas devem ser coerentes com ela):\n{answer.strip()[:2200]}")
    if sources:
        lines = []
        for i, s in enumerate(sources[:8], 1):
            lines.append(f"[{i}] {s.get('title', '')} — {(s.get('snippet') or '')[:300]}")
        parts.append("FONTES (fatos atuais da web):\n" + "\n".join(lines))
    if extra:
        parts.append(extra)
    parts.append("Responda só com o JSON.")
    return "\n\n".join(parts)


def _parse_json(text: str) -> dict | None:
    if not text:
        return None
    t = text.strip()
    t = re.sub(r"^```(?:json)?\s*|\s*```$", "", t, flags=re.S)
    a = t.find("{")
    if a < 0:
        return None
    depth, end, ins, esc = 0, -1, False, False
    for i in range(a, len(t)):
        c = t[i]
        if ins:
            if esc:
                esc = False
            elif c == "\\":
                esc = True
            elif c == '"':
                ins = False
            continue
        if c == '"':
            ins = True
        elif c == "{":
            depth += 1
        elif c == "}":
            depth -= 1
            if depth == 0:
                end = i
                break
    chunk = t[a:end + 1] if end > 0 else t[a:]
    for attempt in (chunk, re.sub(r",\s*([}\]])", r"\1", chunk), re.sub(r"//[^\n]*", "", re.sub(r",\s*([}\]])", r"\1", chunk))):
        try:
            v = json.loads(attempt)
            return v if isinstance(v, dict) else None
        except ValueError:
            continue
    return None


# ------------------------------------------------------------------ validação
def _num(v, lo=None, hi=None, default=None):
    try:
        x = float(v)
        if math.isnan(x) or math.isinf(x):
            return default
    except (TypeError, ValueError):
        return default
    if lo is not None:
        x = max(lo, x)
    if hi is not None:
        x = min(hi, x)
    return x


def _color(v, default="accent"):
    v = str(v or "").lower().strip()
    if re.fullmatch(r"#[0-9a-f]{6}", v):
        return v
    alias = {"vermelho": "red", "laranja": "orange", "amarelo": "yellow", "verde": "green", "azul": "blue", "ciano": "cyan",
             "roxo": "purple", "rosa": "pink", "branco": "white", "dourado": "gold", "ouro": "gold", "violeta": "purple"}
    v = alias.get(v, v)
    return v if v in COLORS else default


ACTION_KEYS = ("fly", "mark", "pulse", "arc", "route", "countries", "compare", "bars", "heat", "radius", "region", "river", "counter", "tool",
               "shock", "links", "count", "spotlight", "flow", "spread", "beacon", "scan")
ALIAS_ACT = {"comparar": "compare", "versus": "compare", "true_size": "compare", "truesize": "compare", "goto": "fly", "go": "fly", "camera": "fly", "zoom_to": "fly", "focus": "fly", "voar": "fly", "marker": "mark", "markers": "mark",
             "pin": "mark", "marcar": "mark", "highlight_country": "countries", "country": "countries", "paint": "countries",
             "pintar": "countries", "line": "arc", "connect": "arc", "path": "route", "trip": "route", "journey": "route", "rota": "route",
             "columns": "bars", "bar": "bars", "column": "bars", "colunas": "bars", "circle": "radius", "raio": "radius", "area": "region",
             "shape": "region", "rio": "river", "year": "counter", "years": "counter", "contador": "counter", "explosion": "pulse",
             "ping": "pulse", "event": "pulse", "heatmap": "heat", "calor": "heat",
             "shockwave": "shock", "blast": "shock", "onda": "shock", "onda_de_choque": "shock", "network": "links", "connections": "links",
             "link": "links", "rede": "links", "conexoes": "links", "conexões": "links", "number": "count", "stat": "count", "numero": "count",
             "número": "count", "contagem": "count", "highlight": "spotlight", "holofote": "spotlight", "destaque": "spotlight",
             "flows": "flow", "fluxo": "flow", "fluxos": "flow", "contagion": "spread", "espalhar": "spread", "expansion": "spread",
             "farol": "beacon", "pillar": "beacon", "beacons": "beacon", "radar": "scan", "sweep": "scan", "varredura": "scan"}


def _norm_action(a: dict) -> dict:
    """Aceita os jeitos mais comuns de a IA escrever uma ação ({"type": "fly", "target": "x"}, {"action": "mark", ...})."""
    if any(k in a for k in ACTION_KEYS):
        return a
    for k in list(a):
        if k in ALIAS_ACT:
            a = dict(a); a[ALIAS_ACT[k]] = a.pop(k)
            return a
    kind = a.get("type") or a.get("action") or a.get("do") or a.get("t")
    if not kind:
        return a
    kind = ALIAS_ACT.get(str(kind).lower(), str(kind).lower())
    if kind not in ACTION_KEYS:
        return a
    main = None
    if kind in ("arc", "counter") and a.get("from") is not None and a.get("to") is not None:
        main = [a["from"], a["to"]]
    else:
        for k in ("target", "at", "place", "places", "path", "items", "names", "name", "ids", "id", "to", "list", "value"):
            if k in a:
                main = a[k]
                break
    out = {k: v for k, v in a.items() if k not in ("type", "action", "do", "t")}
    out[kind] = main
    return out


class _Resolver:
    """Resolve referências (ids ou nomes) para lugares reais, com cache e limite de buscas na internet."""

    def __init__(self, places: dict):
        self.raw = places if isinstance(places, dict) else {}
        self.out: dict[str, dict] = {}
        self.missing: list[str] = []
        self.web_left = 6
        self.countries: dict[str, dict] = {}
        self.regions: dict[str, dict] = {}

    def _resolve_spec(self, key: str, spec) -> dict | None:
        if isinstance(spec, dict):
            name = str(spec.get("name") or key)
            lat, lon = _num(spec.get("lat"), -90, 90), _num(spec.get("lon"), -180, 180)
            found = None
            if lat is None or lon is None:
                found = atlas.lookup(name, spec.get("kind"), web=self._web())
            if found:
                return found
            if lat is not None and lon is not None:
                return {"name": name, "lat": round(lat, 4), "lon": round(lon, 4), "kind": "point", "src": "ia", "approx": True}
            return None
        name = str(spec)
        return atlas.lookup(name, web=self._web())

    def _web(self) -> bool:
        if self.web_left > 0:
            self.web_left -= 1
            return True
        return False

    def get(self, ref) -> str | None:
        """Devolve o id do lugar resolvido (cria um id para nomes soltos)."""
        if ref is None:
            return None
        if isinstance(ref, dict):
            key = re.sub(r"\W+", "_", str(ref.get("name") or "p"))[:24].lower() or "p"
            if key not in self.out:
                p = self._resolve_spec(key, ref)
                if not p:
                    self.missing.append(str(ref.get("name")))
                    return None
                self.out[key] = p
            return key
        ref = str(ref).strip()
        if not ref:
            return None
        if ref in self.out:
            return ref
        if ref in self.raw:
            p = self._resolve_spec(ref, self.raw[ref])
            if not p:
                self.missing.append(str(self.raw[ref]) if not isinstance(self.raw[ref], dict) else str(self.raw[ref].get("name")))
                return None
            self.out[ref] = p
            return ref
        key = "n_" + re.sub(r"\W+", "_", atlas.norm(ref))[:28]
        if key in self.out:
            return key
        p = atlas.lookup(ref, web=self._web())
        if not p:
            self.missing.append(ref)
            return None
        self.out[key] = p
        return key

    def country(self, name) -> str | None:
        c = atlas.find_country(str(name))
        if not c:
            p = atlas.lookup(str(name), "country", web=False)
            if p and p.get("kind") == "country":
                c = atlas._load()["countries"].get(p.get("a3"))
        if not c:
            self.missing.append(str(name))
            return None
        a3 = c["a3"]
        if a3 not in self.countries:
            shp = atlas.country_shape(a3)
            self.countries[a3] = {"name": str(name) if len(str(name)) > 2 else c["n"], "lat": c["la"], "lon": c["lo"],
                                  "rings": (shp or {}).get("r", []), "bb": c.get("bb")}
        return a3

    def region(self, name, want=None) -> str | None:
        p = atlas.lookup(str(name), want, web=False)
        if not p or not p.get("rid"):
            # sem contorno: vira um ponto marcado
            return None
        rid = p["rid"]
        if rid not in self.regions:
            shp = atlas.region_shape(rid) or {}
            self.regions[rid] = {"name": str(name), "lat": p["lat"], "lon": p["lon"], "bb": p.get("bb"),
                                 "rings": shp.get("r"), "lines": shp.get("l"), "kind": p.get("kind")}
        return rid


def _auto_zoom(p: dict) -> float:
    bb = p.get("bb")
    if bb:
        span = max(abs(bb[1] - bb[0]), abs(bb[3] - bb[2]) * math.cos(math.radians((bb[0] + bb[1]) / 2)))
        return max(1.0, min(3.0, 3.2 - math.log2(max(1.0, span)) * 0.42))
    return {"country": 1.7, "city": 2.6, "landmark": 2.8, "mountain": 2.4, "ocean": 1.1, "sea": 1.6, "continent": 1.1}.get(p.get("kind"), 2.2)


def build(raw: dict, story: bool = False) -> dict | None:
    """Valida e completa o roteiro da IA. Devolve o roteiro pronto para o navegador ou None."""
    if not isinstance(raw, dict) or not raw.get("show"):
        return None
    scenes_in = raw.get("scenes")
    if not isinstance(scenes_in, list) or not scenes_in:
        return None
    places = raw.get("places") or {}
    if isinstance(places, list):   # [{"id": "x", "name": "..."}] → {"x": {...}}
        places = {str(p.get("id") or p.get("name") or i): (p if (p.get("lat") is not None) else (p.get("name") or "")) for i, p in enumerate(places) if isinstance(p, dict)}
    res = _Resolver(places)
    limit = MAX_STORY_SCENES if story else MAX_SCENES
    scenes, dropped = [], 0
    for sc in scenes_in[:limit]:
        if not isinstance(sc, dict):
            continue
        acts = []
        for a in (sc.get("actions") or [])[:8]:
            if not isinstance(a, dict):
                dropped += 1
                continue
            try:
                act = _action(_norm_action(a), res)
            except Exception:
                act = None
            if act:
                acts.append(act)
            else:
                dropped += 1
        cap = re.sub(r"\s+", " ", str(sc.get("caption") or sc.get("narration") or sc.get("text") or sc.get("legenda") or "")).strip()[:180]
        if not acts and not cap:
            continue
        out = {"caption": cap, "actions": acts}
        if sc.get("year") not in (None, ""):
            out["year"] = str(sc["year"])[:14]
        if sc.get("chapter"):
            out["chapter"] = str(sc["chapter"])[:40]
        if sc.get("clear"):
            out["clear"] = True
        scenes.append(out)
    if not scenes or not any(s["actions"] for s in scenes):
        return None
    _polish(scenes, res)
    # a 1ª cena sem "voar": voa até o primeiro lugar que aparecer
    if not any(a["t"] == "fly" for a in scenes[0]["actions"]):
        first = next((x for s in scenes for a in s["actions"] for x in _refs(a)), None)
        if first:
            scenes[0]["actions"].insert(0, {"t": "fly", "at": first, "zoom": None})
    # zoom automático pelo tamanho do lugar
    for s in scenes:
        for a in s["actions"]:
            if a["t"] == "fly" and a.get("zoom") is None:
                p = res.out.get(a["at"]) or res.countries.get(a["at"]) or res.regions.get(a["at"])
                a["zoom"] = round(_auto_zoom(p or {}), 2)
    facts = []
    for f in (raw.get("facts") or [])[:6]:
        if isinstance(f, (list, tuple)) and len(f) >= 2 and str(f[0]).strip() and str(f[1]).strip():
            facts.append([str(f[0])[:28], str(f[1])[:40]])
    chart = None
    ch = raw.get("chart")
    if isinstance(ch, dict) and isinstance(ch.get("items"), list):
        items = [[str(i[0])[:24], _num(i[1])] for i in ch["items"][:12] if isinstance(i, (list, tuple)) and len(i) >= 2 and _num(i[1]) is not None]
        if len(items) >= 2:
            chart = {"title": str(ch.get("title") or "")[:50], "unit": str(ch.get("unit") or "")[:20], "items": items}
    comp = []
    for s_ in scenes:
        for a in s_["actions"]:
            if a["t"] == "compare":
                for k in a["items"]:
                    if k not in [c["a3"] for c in comp]:
                        st = atlas.country_stats(k) or {}
                        comp.append({"a3": k, "name": res.countries.get(k, {}).get("name") or k, **st})
    return {
        "compare": comp[:3],
        "title": str(raw.get("title") or "Cérebro Athena")[:60],
        "summary": str(raw.get("summary") or "")[:600],
        "facts": facts, "chart": chart, "image_query": str(raw.get("image") or "")[:80],
        "places": res.out, "countries": res.countries, "regions": res.regions,
        "scenes": scenes, "story": story or len(scenes) >= 9,
        "missing": sorted(set(res.missing))[:12], "dropped": dropped,
    }


def _pos(res, ref):
    p = res.out.get(ref) or res.countries.get(ref) or res.regions.get(ref)
    if p and p.get("lat") is not None and p.get("lon") is not None:
        return float(p["lat"]), float(p["lon"])
    return None


def _ang(a, b) -> float:
    """Distância em graus entre dois pontos (lat, lon) na esfera."""
    la1, lo1, la2, lo2 = map(math.radians, (a[0], a[1], b[0], b[1]))
    c = math.sin(la1) * math.sin(la2) + math.cos(la1) * math.cos(la2) * math.cos(lo1 - lo2)
    return math.degrees(math.acos(max(-1.0, min(1.0, c))))


def _norm_txt(t: str) -> str:
    import unicodedata
    return "".join(ch for ch in unicodedata.normalize("NFD", (t or "").lower()) if unicodedata.category(ch) != "Mn")


def _polish(scenes: list, res) -> None:
    """Revisão do roteiro antes de ir para a tela (o "editor" do documentário):
    - legenda limpa e com ponto final;
    - marcações repetidas (que já estão no globo) saem;
    - cena só com texto ganha a marcação dos lugares que a legenda cita;
    - se a ação acontece longe de onde a câmera está, a cena começa voando até lá;
    - globo cheio demais: limpa ao trocar de capítulo."""
    names = {}
    for ref, p in list(res.out.items()) + list(res.countries.items()) + list(res.regions.items()):
        nm = _norm_txt(str((p or {}).get("name") or "")).split(",")[0].strip()
        if len(nm) >= 4:
            names.setdefault(nm, ref)
    seen, cam, live = set(), None, 0
    for i, sc in enumerate(scenes):
        cap = re.sub(r"[*_`#]+", "", sc.get("caption") or "").strip()
        if cap and cap[-1] not in ".!?…:\"”)":
            cap += "."
        sc["caption"] = cap
        # globo cheio: na troca de capítulo, começa limpo
        if i and not sc.get("clear") and live >= 10 and sc.get("chapter") and sc["chapter"] != scenes[i - 1].get("chapter"):
            sc["clear"] = True
        if sc.get("clear"):
            seen, live = set(), 0
        acts = []
        for a in sc["actions"]:
            if a["t"] in ("mark",):
                keep = [x for x in a["at"] if ("mark", x) not in seen]
                if not keep:
                    continue
                a["at"] = keep
                seen.update(("mark", x) for x in keep)
            elif a["t"] not in ("fly", "counter", "tool"):
                key = (a["t"], json.dumps({k: v for k, v in a.items() if k != "t"}, sort_keys=True, ensure_ascii=False))
                if key in seen:
                    continue
                seen.add(key)
            acts.append(a)
        sc["actions"] = acts
        # cena sem nada no globo: marca o que a legenda cita
        if not any(a["t"] not in ("fly", "counter") for a in acts) and cap:
            low = _norm_txt(cap)
            # lugares que a IA declarou mas não usou: resolve só os que a legenda cita
            for key, spec in res.raw.items():
                if key in res.out:
                    continue
                nm = _norm_txt(str(spec.get("name") if isinstance(spec, dict) else spec)).split(",")[0].strip()
                if len(nm) >= 4 and nm not in names and re.search(r"\b" + re.escape(nm) + r"\b", low):
                    rid = res.get(key)
                    if rid:
                        names[nm] = rid
            hits = [ref for nm, ref in names.items() if re.search(r"\b" + re.escape(nm) + r"\b", low) and ("mark", ref) not in seen]
            hits = [h for h in hits if h in res.out][:3]
            if hits:
                acts.append({"t": "mark", "at": hits, "color": "accent"})
                seen.update(("mark", h) for h in hits)
        live += sum(1 for a in acts if a["t"] not in ("fly", "counter", "tool"))
        # câmera: se a ação nova está longe de onde a câmera aponta, voa até ela
        fly = next((a for a in reversed(acts) if a["t"] == "fly"), None)
        if fly:
            cam = _pos(res, fly["at"]) or cam
            continue
        rt = next((a for a in reversed(acts) if a["t"] == "route"), None)
        if rt:   # a rota já é seguida pela câmera; ela termina no fim do caminho
            cam = _pos(res, rt["path"][-1]) or cam
            continue
        refs = [r for a in acts if a["t"] not in ("countries",) for r in _refs(a)]
        refs += [x[0] for a in acts if a["t"] == "countries" for x in a.get("items", [])[:1]]
        pts = [q for q in (_pos(res, r) for r in refs) if q]
        if pts and cam and i:
            # centro das ações novas (média em 3D)
            vx = sum(math.cos(math.radians(a)) * math.cos(math.radians(b)) for a, b in pts)
            vy = sum(math.cos(math.radians(a)) * math.sin(math.radians(b)) for a, b in pts)
            vz = sum(math.sin(math.radians(a)) for a, b in pts)
            c = (math.degrees(math.atan2(vz, math.hypot(vx, vy))), math.degrees(math.atan2(vy, vx)))
            if _ang(cam, c) > 38:
                tgt = min(refs, key=lambda r: _ang(_pos(res, r) or c, c) if _pos(res, r) else 999)
                acts.insert(0, {"t": "fly", "at": tgt, "zoom": None})
                cam = _pos(res, tgt)
        elif pts and not cam:
            cam = pts[0]


def _refs(a: dict) -> list:
    t = a["t"]
    if t in ("fly", "pulse", "radius", "shock", "count", "spread", "scan", "spotlight"):
        return [a["at"]]
    if t in ("mark", "beacon"):
        return a["at"]
    if t in ("arc", "route", "links"):
        return a["path"]
    if t == "flow":
        return [r for x in a["items"] for r in x[:2]]
    if t in ("bars", "heat"):
        return [x[0] for x in a["items"]]
    if t == "compare":
        return list(a["items"])
    return []


def _ref_list(v, res) -> list:
    if isinstance(v, (str, dict)):
        v = [v]
    if not isinstance(v, list):
        return []
    out = []
    for r in v[:30]:
        k = res.get(r)
        if k and (not out or out[-1] != k):
            out.append(k)
    return out


def _place_or_country(ref, res) -> str | None:
    """Um lugar pelo id/nome; se for o nome de um país, o centro dele."""
    k = res.get(ref)
    if not k and isinstance(ref, str):
        c = res.country(ref)
        if c:
            cc = res.countries[c]
            k = "c_" + c
            res.out.setdefault(k, {"name": cc["name"], "lat": cc["lat"], "lon": cc["lon"], "kind": "country", "src": "atlas"})
    return k


def _action(a: dict, res: _Resolver) -> dict | None:
    if "fly" in a:
        v = a["fly"]
        k = res.get(v)
        if not k:
            c = res.country(v) if isinstance(v, str) else None
            if c:
                return {"t": "fly", "at": c, "kind": "country", "zoom": _num(a.get("zoom"), 0.8, 3.2)}
            return None
        return {"t": "fly", "at": k, "zoom": _num(a.get("zoom"), 0.8, 3.2)}
    if "mark" in a:
        pts = _ref_list(a["mark"], res)
        return {"t": "mark", "at": pts, "color": _color(a.get("color"))} if pts else None
    if "pulse" in a:
        k = res.get(a["pulse"])
        return {"t": "pulse", "at": k, "color": _color(a.get("color"), "red"), "size": _num(a.get("size"), 1, 3, 2)} if k else None
    if "arc" in a:
        pts = _ref_list(a["arc"], res)
        style = str(a.get("style") or "flight").lower()
        return {"t": "arc", "path": pts[:2], "style": style if style in ("flight", "dashed", "missile", "sea") else "flight",
                "color": _color(a.get("color"), "white")} if len(pts) >= 2 else None
    if "route" in a:
        pts = _ref_list(a["route"], res)
        veh = str(a.get("vehicle") or "dot").lower()
        return {"t": "route", "path": pts, "vehicle": veh if veh in VEHICLES else "dot", "color": _color(a.get("color"), "white")} if len(pts) >= 2 else None
    if "countries" in a:
        names = a["countries"] if isinstance(a["countries"], list) else [a["countries"]]
        vals = a.get("values") if isinstance(a.get("values"), list) else []
        items = []
        for i, n in enumerate(names[:40]):
            k = res.country(n)
            if k:
                items.append([k, _num(vals[i]) if i < len(vals) else None])
        return {"t": "countries", "items": items, "color": _color(a.get("color"))} if items else None
    if "compare" in a:
        names = a["compare"] if isinstance(a["compare"], list) else [a["compare"]]
        items = []
        for n in names[:3]:
            k = res.country(n)
            if k and k not in items:
                items.append(k)
        return {"t": "compare", "items": items, "color": _color(a.get("color"))} if len(items) >= 2 else None
    if "bars" in a or "heat" in a:
        t = "bars" if "bars" in a else "heat"
        items = []
        for it in (a[t] if isinstance(a[t], list) else [])[:25]:
            if isinstance(it, dict):
                it = [it.get("at") or it.get("place") or it.get("name"), it.get("value")]
            if not isinstance(it, (list, tuple)) or len(it) < 2:
                continue
            v = _num(it[1])
            k = res.get(it[0])
            if not k:
                c = res.country(it[0]) if isinstance(it[0], str) else None
                if c:  # país: a coluna sai do centro dele
                    cc = res.countries[c]
                    k = "c_" + c
                    res.out.setdefault(k, {"name": cc["name"], "lat": cc["lat"], "lon": cc["lon"], "kind": "country", "src": "atlas"})
            if k and v is not None and v >= 0:
                items.append([k, v])
        if not items:
            return None
        out = {"t": t, "items": items, "color": _color(a.get("color"), "cyan" if t == "bars" else "red")}
        if t == "bars":
            out["unit"] = str(a.get("unit") or "")[:20]
        return out
    if "radius" in a:
        k = res.get(a["radius"])
        km = _num(a.get("km"), 1, 6000)
        return {"t": "radius", "at": k, "km": km, "color": _color(a.get("color"), "orange"), "label": str(a.get("label") or "")[:40]} if k and km else None
    if "region" in a or "river" in a:
        t = "river" if "river" in a else "region"
        name = a[t]
        rid = res.region(name, "river" if t == "river" else None)
        if not rid:   # sem contorno: marca o ponto
            k = res.get(name)
            return {"t": "mark", "at": [k], "color": _color(a.get("color"))} if k else None
        return {"t": "shape", "at": rid, "color": _color(a.get("color"), "blue" if t == "river" else "orange")}
    if "counter" in a:
        v = a["counter"]
        if isinstance(v, (list, tuple)) and len(v) >= 2:
            x, y = _num(v[0]), _num(v[1])
            if x is not None and y is not None and abs(y - x) <= 5000:
                return {"t": "counter", "from": int(x), "to": int(y)}
        return None
    if "shock" in a or "spread" in a or "scan" in a:
        t = "shock" if "shock" in a else "spread" if "spread" in a else "scan"
        k = _place_or_country(a[t], res)
        km = _num(a.get("km") or a.get("raio"), 20, 9000, {"shock": 800, "spread": 1200, "scan": 600}[t])
        return {"t": t, "at": k, "km": km, "color": _color(a.get("color"), {"shock": "red", "spread": "green", "scan": "cyan"}[t]),
                "label": str(a.get("label") or "")[:40]} if k else None
    if "links" in a:
        pts = []
        for k in _ref_list(a["links"], res)[:14]:
            if k not in pts:
                pts.append(k)
        return {"t": "links", "path": pts, "color": _color(a.get("color"), "cyan"), "mesh": bool(a.get("mesh"))} if len(pts) >= 2 else None
    if "count" in a:
        k = _place_or_country(a["count"], res)
        v = _num(a.get("value") if a.get("value") is not None else a.get("valor"), 0, 9e15)
        return {"t": "count", "at": k, "value": v, "unit": str(a.get("unit") or "")[:22], "label": str(a.get("label") or "")[:32],
                "color": _color(a.get("color"))} if k and v is not None else None
    if "spotlight" in a:
        v = a["spotlight"]
        if isinstance(v, list):
            v = v[0] if v else ""
        c = res.country(v) if isinstance(v, str) else None
        if c and res.countries[c].get("rings"):
            return {"t": "spotlight", "at": c, "color": _color(a.get("color")), "label": str(a.get("label") or "")[:36]}
        rid = res.region(v) if isinstance(v, str) else None
        if rid and res.regions[rid].get("rings"):
            return {"t": "spotlight", "at": rid, "color": _color(a.get("color")), "label": str(a.get("label") or "")[:36]}
        k = res.get(v)   # sem contorno: vira marcador
        return {"t": "mark", "at": [k], "color": _color(a.get("color"))} if k else None
    if "flow" in a:
        items = []
        for it in (a["flow"] if isinstance(a["flow"], list) else [])[:10]:
            if isinstance(it, dict):
                it = [it.get("from"), it.get("to"), it.get("value")]
            if not isinstance(it, (list, tuple)) or len(it) < 2:
                continue
            ka, kb = _place_or_country(it[0], res), _place_or_country(it[1], res)
            v = _num(it[2], 0) if len(it) > 2 else None
            if ka and kb and ka != kb:
                items.append([ka, kb, v if v else 1])
        if not items:
            return None
        return {"t": "flow", "items": items, "color": _color(a.get("color"), "gold"), "unit": str(a.get("unit") or "")[:14]}
    if "beacon" in a:
        pts = _ref_list(a["beacon"], res)[:6]
        return {"t": "beacon", "at": pts, "color": _color(a.get("color"))} if pts else None
    if "tool" in a:
        tool = str(a["tool"]).lower()
        if tool in ("quakes", "terremotos"):
            per = str(a.get("period") or "week").lower()
            return {"t": "tool", "tool": "quakes", "period": per if per in ("day", "week", "month") else "week"}
        if tool in ("iss", "sats"):
            return {"t": "tool", "tool": tool}
        return None
    return None


# ------------------------------------------------------------------ dados das ferramentas reais
def _tool_data(scene: dict) -> None:
    """Coloca no roteiro os dados reais das ferramentas pedidas (terremotos, ISS, Starlink)."""
    need = {(a["tool"], a.get("period")) for s in scene["scenes"] for a in s["actions"] if a["t"] == "tool"}
    data = {}
    for tool, period in need:
        try:
            if tool == "quakes":
                import quakes
                d = quakes.snapshot(period or "week")
                data["quakes_" + (period or "week")] = {"items": [{k: q[k] for k in ("id", "mag", "lat", "lon", "depth", "time", "place")}
                                                                  for q in d["items"][:400]], "count": d["count"], "label": d["label"],
                                                        "biggest": d["biggest"]}
            elif tool == "iss":
                import iss
                d = iss.snapshot(with_region=False)
                data["iss"] = {"track": d["track"], "sun": d["sun"], "now": d["now"], "pos": d["pos"]}
            elif tool == "sats":
                import satellites
                d = satellites.snapshot(400)
                if not d.get("error"):
                    data["sats"] = {"pts": d["pts"], "t0": d["t0"], "dt": d["dt"], "sun": d["sun"], "total": d["total"]}
        except Exception:
            continue
    if data:
        scene["tools"] = data


# ------------------------------------------------------------------ imagens do cartão
def _images(query: str) -> list:
    if not query:
        return []
    try:
        import web_search
        out = []
        for r in web_search._client().images(query, region=web_search.REGION, max_results=8) or []:
            src = r.get("image") or r.get("thumbnail")
            if src and src.startswith("http"):
                out.append({"src": src, "thumb": r.get("thumbnail") or src, "title": (r.get("title") or "")[:90],
                            "page": r.get("url") or "", "source": r.get("source") or ""})
            if len(out) >= 4:
                break
        return out
    except Exception:
        return []


def _search(query: str) -> list:
    try:
        import web_search
        found = web_search.search(query, max_text=7, max_images=0)
        return found.get("results") or []
    except Exception:
        return []


# ------------------------------------------------------------------ qual IA o Diretor usa
_dir_llm = {}


def _director_llm(llm):
    """O Diretor usa a mesma corrente de provedores da Athena, mas pode ter a sua própria ordem e modelos
    (para não gastar a cota da conversa):
      DIRECTOR_PROVIDERS=gemini,groq,openrouter      (padrão: o Gemini primeiro, se tiver chave)
      DIRECTOR_MODELS=groq:qwen/qwen3.8-27b;gemini:gemini-flash-latest"""
    if getattr(llm, "anonimo", False):   # modo anônimo: só o provedor escolhido para ele
        return llm
    if "c" in _dir_llm:
        return _dir_llm["c"]
    import copy
    import os
    order = [x.strip() for x in os.environ.get("DIRECTOR_PROVIDERS", "gemini,groq,openrouter,principal").split(",") if x.strip()]
    models = {}
    for part in os.environ.get("DIRECTOR_MODELS", "").split(";"):
        if ":" in part:
            name, ms = part.split(":", 1)
            models[name.strip()] = [m.strip() for m in ms.split(",") if m.strip()]
    try:
        c = copy.copy(llm)
        provs = []
        for p in llm.providers:
            q = copy.copy(p)
            if p.name in models:
                q.models = models[p.name]
            provs.append(q)
        provs.sort(key=lambda p: order.index(p.name) if p.name in order else len(order))
        c.providers = provs
    except Exception:
        c = llm
    _dir_llm["c"] = c
    return c


# ------------------------------------------------------------------ ponto de entrada
_pool = ThreadPoolExecutor(max_workers=3)


def direct(llm, question: str, answer: str = "", sources: list | None = None, mode: str = "bom",
           brain: str = "auto", log=None) -> dict:
    """Decide e monta a cena. Sempre devolve um dict com 'show' e o porquê."""
    t0 = time.time()
    steps = []
    say = (lambda m: (steps.append(m), log and log(m)))
    why = gate(question, brain)
    if why:
        return {"show": False, "why": why, "elapsed": 0}
    if not GLOBE_ASK.search(question or "") and not STORY_RE.search(question or "") and not tem_lugar(question, answer):
        return {"show": False, "why": "conversa sem lugares (Diretor não foi chamado)", "elapsed": 0}
    story = bool(STORY_RE.search(question or ""))
    sources = list(sources or [])
    searched = False
    msgs = [{"role": "system", "content": SYSTEM},
            {"role": "user", "content": _user_block(question, answer, sources, mode, story)}]
    raw, model = None, ""
    llm = _director_llm(llm)
    for attempt in range(3):
        try:
            r = llm.chat(msgs, temperature=0.35)
        except Exception as e:
            return {"show": False, "why": f"IA indisponível ({str(e)[:80]})", "elapsed": round(time.time() - t0, 2)}
        model = f"{r.get('provider')}/{r.get('model')}"
        raw = _parse_json(r.get("content") or "")
        if raw is None:
            say("roteiro veio quebrado, pedindo de novo")
            msgs = msgs + [{"role": "assistant", "content": (r.get("content") or "")[:1500]},
                           {"role": "user", "content": "Isso não é um JSON válido. Responda SOMENTE com o JSON do roteiro."}]
            continue
        if raw.get("show") and raw.get("need_search") and not searched and not raw.get("scenes"):
            q = str(raw["need_search"])[:120]
            say(f'pesquisando na web: "{q}"')
            found = _search(q)
            searched = True
            sources = found + sources
            msgs = [{"role": "system", "content": SYSTEM},
                    {"role": "user", "content": _user_block(question, answer, sources, mode, story,
                                                            "Agora você TEM as fontes: escreva o roteiro completo (sem need_search).")}]
            continue
        break
    if not raw or not raw.get("show"):
        return {"show": False, "why": "o Diretor achou que não vale mostrar no globo", "model": model, "elapsed": round(time.time() - t0, 2)}
    scene = build(raw, story)
    if not scene:
        return {"show": False, "why": "roteiro sem cenas válidas", "model": model, "elapsed": round(time.time() - t0, 2)}
    img_future = _pool.submit(_images, scene["image_query"]) if scene["image_query"] else None
    _tool_data(scene)
    if img_future:
        try:
            scene["images"] = img_future.result(timeout=6)
        except (FutTimeout, Exception):
            scene["images"] = []
    scene.update(show=True, model=model, searched=searched, steps=steps, elapsed=round(time.time() - t0, 2),
                 sources=[{"title": s.get("title", ""), "url": s.get("url", "")} for s in sources[:6] if s.get("url")])
    return scene
