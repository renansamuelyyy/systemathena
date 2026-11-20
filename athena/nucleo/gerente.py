"""
Gerente da Athena: entende pedidos escritos de qualquer jeito.

Os comandos locais (música, voos, clima, ISS, terremotos, satélites) reconhecem
frases conhecidas. Quando a frase foge do padrão, o Gerente entra em 3 camadas:

  1. Palavras-chave com pontos (funciona mesmo com a IA fora do ar):
     verbo de ação + palavra do assunto + lugar/nome somam pontos.
     Pontuação alta  → age direto.
  2. Zona cinza → pergunta para uma IA rápida (o Gerente), que responde em JSON
     qual ferramenta usar (ou "nenhuma", se for só conversa sobre o assunto).
  3. Ainda na dúvida (ou IA fora do ar) → a Athena pergunta com botões:
     "Quer que eu abra os voos ao vivo em Manaus?  [Sim] [Não]"

Toda decisão vira um COMANDO CANÔNICO (ex: "voos ao vivo em Manaus"), que os
módulos de sempre já entendem. Assim nada é reimplementado.

Configuração no .env (opcional):
  GERENTE=on|off                     liga/desliga (padrão: on)
  GERENTE_PROVIDERS=groq,gemini,...  ordem dos provedores (padrão: groq primeiro, é o mais rápido)
  GERENTE_MODELS=groq:llama-3.1-8b-instant;gemini:gemini-flash-lite-latest
  GERENTE_TIMEOUT=6                  segundos máximos esperando a IA
"""
import json
import os
import re
import threading
import time
import unicodedata
from concurrent.futures import ThreadPoolExecutor, TimeoutError as FutTimeout

ACT, GREY, ASK_OFFLINE = 4.0, 2.0, 3.0      # limites de pontuação
CONF_ACT, CONF_ASK = 0.72, 0.42             # limites de confiança da IA
_pool = ThreadPoolExecutor(max_workers=2)
_llm_cache = {}
_stats = {"keyword": 0, "ia": 0, "ask": 0, "none": 0, "ia_fail": 0}


# ------------------------------------------------------------------ texto
def fold(t: str) -> str:
    """minúsculas e sem acento, MESMO tamanho do original (os índices batem)."""
    return "".join((unicodedata.normalize("NFD", c)[0] if c.strip() else c) for c in (t or "")).lower()


def _has(rx, f) -> bool:
    return bool(re.search(rx, f))


TIME_WORDS = r"hoje|amanha|agora|agorinha|depois|mais tarde|essa semana|esta semana|semana que vem|fim de semana|final de semana|de noite|a noite|a tarde|de manha|cedo|nesse momento|neste momento|ja"
STOP_PLACE = set("""mim voce vc ele ela isso isto aqui ai ali la cima baixo ceu tempo vivo casa rua cidade bairro regiao area
trabalho escola faculdade momento hora horas mundo planeta terra brasil? geral total minha meu nossa nosso sua seu um uma o a os as
semana fim final dia noite tarde manha hoje amanha agora radar mapa globo tela favor""".replace("brasil?", "").split())
PREP = r"(?:em cima d[eoa]s?|perto d[eoa]s?|sobre|sobrevoando|acima d[eoa]s?|em|no|na|nos|nas|de|do|da|pra|para|pro|pela|pelo|la em)"


def extract_place(text: str) -> str | None:
    """'que avião tá em cima de Manaus agora?' → 'Manaus'. Prefere nomes com maiúscula."""
    f = fold(text)
    cands = []
    # todas as posições (com sobreposição): "no céu de Fortaleza" testa "céu de Fortaleza" e "Fortaleza"
    for m in re.finditer(r"\b" + PREP + r"\s+(?=([a-z0-9][a-z0-9'\-]*(?:\s+[a-z0-9][a-z0-9'\-]*){0,3}))", f):
        s, e = m.start(1), m.start(1) + len(m.group(1))
        orig = text[s:e].strip()
        words = orig.split()
        # corta palavras de tempo/enchimento no fim ("Manaus agora", "Recife hoje à noite")
        while words and (fold(words[-1]).strip("?!.,;") in STOP_PLACE or re.fullmatch(TIME_WORDS, fold(words[-1]).strip("?!.,;"))
                         or fold(words[-1]).strip("?!.,;") in ("ne", "mesmo", "pra", "para", "e", "com", "que", "por", "tipo", "mano", "cara", "ta", "esta", "tem", "vai")):
            words.pop()
        # e corta tudo depois de uma palavra de tempo / conectivo no meio
        cut = []
        for w in words:
            fw = fold(w).strip("?!.,;")
            if fw in ("agora", "hoje", "amanha", "que", "e", "com", "pra", "para", "tem", "vai", "ta", "esta", "ne"):
                break
            cut.append(w.strip("?!.,;"))
        words = [w for w in cut if w]
        if not words:
            continue
        fw0 = fold(words[0])
        if fw0 in STOP_PLACE or re.fullmatch(TIME_WORDS, " ".join(fold(w) for w in words)):
            continue
        place = " ".join(words)
        if len(place) < 3:
            continue
        cands.append((1 if words[0][:1].isupper() else 0, s, place))
    if not cands:
        return None
    caps = [c for c in cands if c[0]]
    if caps:
        best = min(caps, key=lambda c: c[1])     # o primeiro nome com maiúscula: "Rio de Janeiro", não "Janeiro"
    else:
        best = max(cands, key=lambda c: c[1])
    # sem maiúscula: só aceita se não for palavra comum de clima/voo
    if not best[0] and re.search(r"\b(?:chuva|sol|frio|calor|aviao|voo|avioes|voos|praia|estrada|show|jogo)\b", fold(best[2])):
        return None
    return best[2]


# ------------------------------------------------------------------ palavras-chave
# verbos fortes (quase sempre música) e fracos ("coloca", "bota": também servem para arroz, tabela...)
VERB_PLAY = r"\b(?:toca|toque|tocar|da (?:um )?play|dar (?:um )?play|aperta o play|play|quero ouvir|queria ouvir|quero escutar|queria escutar|to a fim de ouvir|bora ouvir|vamos ouvir|ouvir|escutar|reproduz|reproduza|pra tocar|pra rodar|para tocar)\b"
VERB_WEAK = r"\b(?:coloca|coloque|colocar|bota|bote|botar|poe|ponha|manda|mande|solta|solte|soltar|roda|rode)\b"
MUSIC_NOUN = r"\b(?:musica|musicas|som|sonzinho|cancao|faixa|hit|playlist|album|clipe|banda|cantor|cantora|artista|pagode|funk|rock|sertanejo|forro|samba|rap|trap|mpb|pop|eletronica|lofi|lo-fi|gospel|reggae|brega|piseiro|frevo)\b"
MUSIC_REF = r"\b(?:aquela|aquele|alguma|algum|uma|um|umas|uns)\s+(?:d[aoe]s?|coisa)\b"
NOT_MUSIC = r"\b(?:letra|quem canta|quem cantou|significa|significado|historia|biografia|quando lancou|quantos anos|cifra|acorde|tablatura|na agenda|lembrete|tarefa|no fogo|na mesa|na geladeira|no forno|roupa|agua|comida|toca no assunto|toca na ferida|tabela|resposta|texto|lista|beijo|abraco|mensagem)\b"
OPINION = r"\b(?:favorita|favorito|preferida|preferido|adoro|amo|odeio|gosto|gosta|curte|curto|melhor|pior|voce gosta|vc gosta)\b"
PAST = r"\b(?:foi|era|estava|tava|ontem|semana passada|fiz|vi|vimos|peguei|pegamos|viajei|alagou|choveu muito|teve ontem)\b"

PLANE = r"\b(?:aviao|avioes|aviaozinho|voo|voos|aeronave|aeronaves|jato|jatos|helicoptero|helicopteros|trafego aereo|radar de voo|flight ?radar|flightradar)\b"
LIVE = r"\b(?:radar|agora|ao vivo|tempo real|passando|voando|em cima|por cima|sobrevoando|sobre|perto|por aqui|aqui|no ceu|la em cima|acima|neste momento|nesse momento|mostra|mostrar|ver|veja|quais|qual|que)\b"
NOT_PLANE = r"\b(?:viagem|viajar|viajei|viajou|piloto|pilotar|passagem|passagens|preco|precos|quanto custa|comprar|compra|reserva|reservar|bagagem|check-?in|milhas|medo|fobia|como funciona|como voa|historia|inventou|caiu|cairam|acidente|acidentes|desenho|brinquedo|aeromodelo|santos dumont|quanto tempo de voo|quanto tempo dura)\b"

WEATHER = r"\b(?:clima|chuva|chove|chova|chover|chovendo|choveu|garoa|temporal|tempestade|trovoada|raio|raios|sol|ensolarado|nublado|nuvens|calor|calorao|frio|friozinho|temperatura|graus|umidade|vento|ventania|previsao|guarda-?chuva|sombrinha|neblina|ciclone|furacao|tornado|frente fria|onda de calor)\b"
WEATHER_STRONG = r"\b(?:vai chover|ta chovendo|esta chovendo|previsao do tempo|como ta o tempo|como esta o tempo|como vai estar o tempo|como vai ficar o tempo|guarda-?chuva|sombrinha|quantos graus|que temperatura|qual a temperatura|ta fazendo (?:sol|frio|calor)|esta fazendo (?:sol|frio|calor)|faz (?:sol|frio|calor))\b"
WEATHER_CUE = r"\b(?:como|vai|ta|esta|faz|fazendo|hoje|amanha|agora|previsao|sera|preciso|levo|levar|mostra|ver|quero saber|qual|quais|tem)\b"
NOT_WEATHER = r"\b(?:clima (?:organizacional|da empresa|entre|do filme|da serie|de tensao|ruim entre|pesado entre|de romance)|mudancas? climaticas?|aquecimento global|efeito estufa|el nino|la nina|o que e|como se forma|como funciona|por que chove|porque chove|por que o ceu|historia|filtro solar|protetor|sistema solar|energia solar|painel solar|bronze|signo|sol de|nome do|musica|estrela|planeta|astro|nasce o sol|por do sol|poema|poesia|cancao|redacao|historia|texto)\b|^\s*o sol e\b|\btemperatura (?:d[oa]s? |ideal|de cozimento|corporal)(?:meu|minha|pc|computador|cpu|processador|placa|agua|cafe|corpo|forno|carne|bebe|febre)?"
FEELING = r"\b(?:to|estou|tô|sinto|sentindo|morrendo de|com)\s+(?:muito\s+|um pouco de\s+)?(?:frio|calor)\b"

ISS = r"\b(?:iss|estacao espacial|estacao espacial internacional)\b"
ISS_CUE = r"\b(?:onde|posicao|localizacao|agora|passa|passar|vai passar|quando|ver|mostra|tripulacao|astronautas|quem esta|quem ta|ao vivo)\b"
NOT_ISS = r"\b(?:como funciona|quanto custa|historia|quando foi|construida|construiram|tamanho|pesa|velocidade)\b"

QUAKE = r"\b(?:terremoto|terremotos|sismo|sismos|tremor|tremores|abalo sismico|abalos sismicos|terra tremeu|tremeu a terra)\b"
QUAKE_CUE = r"\b(?:recente|recentes|hoje|agora|ultimos?|ultimas?|teve|houve|aconteceu|acontecendo|mostra|ver|onde|essa semana|esta semana|mes|ao vivo|maiores?)\b"
NOT_QUAKE = r"\b(?:como se forma|o que e|por que|porque acontece|escala richter|placas tectonicas|historia|pior terremoto da historia|filme)\b"

SAT = r"\b(?:satelite|satelites|starlink|constelacao)\b"
SAT_CUE = r"\b(?:passando|sobre|em cima|agora|mostra|ver|quais|quantos|ao vivo|no ceu|visiveis|trem)\b"
NOT_SAT = r"\b(?:como funciona|o que e|internet|plano|preco|antena|instalar|comprar|tv)\b"

BODY = r"\b(?:corpo humano|anatomia|anatomia humana|holograma do corpo|corpo por dentro|corpo de uma pessoa|corpo da gente|esqueleto|musculatura|sistema muscular|orgaos internos|orgaos do corpo)\b"
BODY_LAYER = [("musculos", r"\b(?:musculos?|musculatura|muscular)\b", "mostra os músculos", "mostrar os músculos no holograma"),
              ("esqueleto", r"\b(?:esqueleto|ossos|osseo)\b", "mostra o esqueleto", "mostrar o esqueleto no holograma"),
              ("orgaos", r"\b(?:orgaos|visceras|por dentro)\b", "mostra os órgãos", "mostrar os órgãos no holograma")]
BODY_CUE = r"\b(?:mostra|mostrar|me mostra|ver|veja|abre|abrir|quero ver|queria ver|exibe|projeta|holograma|em 3d|tridimensional)\b"
NOT_BODY = r"\b(?:quantos|quantas|o que e|por que|porque|qual e|quais sao|dor|doendo|doi|machuc)\b"

NEXT = r"\b(?:pula|pular|pule|passa|passar|avanca|avancar|proxima|proximo|troca|trocar|muda|mudar)\b"
PREV = r"\b(?:volta|voltar|volte|anterior|de novo|denovo|repete|outra vez)\b"
PAUSE = r"\b(?:pausa|pause|pausar|para|pare|parar|segura|silencio|cala|desliga|abaixa)\b"
TRACK = r"\b(?:musica|faixa|som|essa|esta|isso|ai)\b"


def _music_query(text: str) -> str:
    """'coloca aí aquela do Linkin Park pra mim' → 'Linkin Park'."""
    t = text.strip()
    f = fold(t)
    drop = (r"(?:sera que|da pra|da para|tem como|teria como|voce pode|vc pode|voce consegue|vc consegue|pode|podia|poderia|consegue|me|"
            r"athena|por favor|pfv|pf|pra mim|para mim|ai|ae|aí|la|agora|ja|rapidinho|um pouco|ai pra gente|pra gente|"
            r"quero ouvir|queria ouvir|quero escutar|queria escutar|quero|queria|to a fim de ouvir|bora ouvir|vamos ouvir|"
            r"da um play em|dar um play em|da play em|dar play em|da um play|da play|aperta o play em|pra tocar|pra rodar|para tocar|"
            r"toca|toque|tocar|coloca|coloque|colocar|bota|bote|botar|poe|ponha|manda|mande|solta|solte|soltar|roda|rode|"
            r"ouvir|escutar|escuta|reproduz|reproduza|play|"
            r"aquela|aquele|alguma coisa|algum|alguma|uma|um|o|a|os|as|"
            r"musica|musicas|som|sonzinho|cancao|faixa|hit|clipe)")
    # remove do começo repetidamente
    while True:
        m = re.match(r"\s*(?:" + drop + r")\b[\s,!.]*", f)
        if not m or m.end() == 0:
            break
        t, f = t[m.end():], f[m.end():]
    # "do Linkin Park" no começo → "Linkin Park"
    m = re.match(r"\s*d[aoe]s?\s+", f)
    if m:
        t, f = t[m.end():], f[m.end():]
    # tira o enchimento do fim
    while True:
        m = re.search(r"[\s,]+(?:pra mim|para mim|por favor|ai|ae|aí|agora|ja|pfv|pf|rapidinho|ai pra gente|pra gente|vai|mano|cara)[\s!.?]*$", f)
        if not m:
            break
        t, f = t[:m.start()], f[:m.start()]
    return t.strip(" ,.;:!?\"'")


GPS_CUE = r"\b(?:como (?:e que )?(?:eu )?(?:chego|chegar|vou|faco pra chegar)|rota|caminho|trajeto|percurso|gps|navega\w*|me (?:leva|leve|guia|guie)|(?:preciso|quero|tenho que|vou|bora|vamos) (?:ir|chegar)|chegar (?:ate|no|na|ao|em|a)|endereco d[oa])\b"
GPS_STRONG = r"\b(?:rota|gps|trajeto|como (?:eu )?chego|me (?:leva|guia)|navega\w*|de carro|a pe|de moto|de bike|de bicicleta)\b"
NOT_GPS = r"\b(?:rota 66|caminho (?:certo|errado|da vida|do sucesso)|voo|aviao|navegador|navegar na internet|navegacao anonima|rota de fuga|vida|sonho|carreira|felicidade|sucesso|ceu|inferno)\b"
GPS_MODE_TXT = {"moto": " de moto", "pe": " a pé", "bike": " de bike"}


def gps_mode(f: str) -> str:
    return "pe" if _has(r"\b(?:a pe|andando|caminhando)\b", f) else "bike" if _has(r"\b(?:bike|bicicleta|pedalando)\b", f) \
        else "moto" if _has(r"\bmoto\b", f) else "carro"


def gps_canon(dest: str, modo: str | None) -> str:
    return f"como chego em {dest}{GPS_MODE_TXT.get(modo or '', '')}"


def gps_dest(text: str) -> str | None:
    """O lugar depois de "ir no / chegar na / até o ..." (ex.: "preciso ir no Shopping Recife amanhã cedo")."""
    m = re.search(r"\b(?:at[ée]|para|pra|pro|no|na|nos|nas|ao|à|em)\s+(?:o\s+|a\s+|os\s+|as\s+)?(?P<d>[^?!,;]{2,70})", text, re.I)
    if not m:
        return None
    d = re.sub(r"\s+(?:de carro|a p[ée]|de moto|de bike|de bicicleta|andando|caminhando|amanh[ãa].*|hoje.*|agora.*|depois.*|mais tarde.*|"
               r"por favor.*|me ajuda.*|[àa]s?\s+\d.*|at[ée]\s+[àa]s\s+\d.*|rapidinho.*|urgente.*|cedo.*|[àa] noite.*|de manh[ãa].*|[àa] tarde.*)$", "", m.group("d").strip(), flags=re.I).strip(" .")
    if not (2 <= len(d) <= 70) or re.fullmatch(r"(?:l[áa]|ali|aqui|casa|isso|ele|ela|voc[êe]|a[íi]|vida|internet)", d, re.I):
        return None
    return d


def score(text: str, ctx: dict | None = None) -> list[dict]:
    """Pontua cada ferramenta. Devolve candidatos [{tool, score, canonical, label, args}] do maior para o menor."""
    ctx = ctx or {}
    f = fold(text)
    out = []
    if len(f) > 220:
        return out
    place = None

    # ---- música
    if not _has(NOT_MUSIC, f):
        s = 0.0
        strong, weak = _has(VERB_PLAY, f), _has(VERB_WEAK, f)
        if strong: s += 3
        elif weak: s += 1.5
        if _has(MUSIC_NOUN, f): s += 2
        if weak and _has(r"\b(?:pagode|funk|rock|sertanejo|forro|samba|rap|trap|mpb|pop|eletronica|lofi|gospel|reggae|brega|piseiro|frevo|som|sonzinho|hit)\b", f): s += 0.5
        if re.search(MUSIC_REF, f): s += 1.5      # "aquela do", "uma da", "alguma coisa do"
        q = _music_query(text) if s > 0 else ""
        if (strong or weak) and re.search(r"\b[A-Z0-9][\w'’]+", q): s += 1     # sobrou um nome próprio: artista/música
        if re.match(r"\s*(?:o que|qual|quem|quando|por que|porque|como)\b", f): s -= 2
        if _has(OPINION, f) and not strong: s -= 1.5
        if s > 0:
            if len(q) >= 2 and not re.fullmatch(r"(?:musica|som|algo|qualquer|qualquer coisa|alguma coisa)", fold(q)):
                out.append({"tool": "musica", "score": s, "args": {"busca": q}, "canonical": f"toca {q}", "label": f'tocar "{q}"'})
    # ---- controles do player (só com o player aberto)
    if ctx.get("player_active") and len(f.split()) <= 7:
        if _has(NEXT, f) and (_has(TRACK, f) or len(f.split()) <= 3):
            out.append({"tool": "musica_ctl", "score": 4.5, "args": {"acao": "proxima"}, "canonical": "próxima", "label": "pular para a próxima música"})
        elif _has(PREV, f) and _has(TRACK, f):
            out.append({"tool": "musica_ctl", "score": 4.5, "args": {"acao": "anterior"}, "canonical": "volta a música", "label": "voltar a música"})
        elif _has(PAUSE, f) and _has(TRACK, f):
            out.append({"tool": "musica_ctl", "score": 4.0, "args": {"acao": "pausar"}, "canonical": "pausa", "label": "pausar a música"})

    # ---- voos
    if _has(PLANE, f) and not _has(NOT_PLANE, f):
        place = place or extract_place(text)
        s = 2.0 + (2 if _has(LIVE, f) else 0) + (1 if place else 0)
        if re.search(r"\b(?:voo|voos)\b", f) and not _has(LIVE, f) and not place: s -= 1
        if re.match(r"\s*(?:como|por que|porque|quanto)\b", f): s -= 2
        if _has(PAST, f): s -= 1.5
        canon = f"voos ao vivo em {place}" if place else "voos ao vivo perto de mim"
        out.append({"tool": "voos", "score": s, "args": {"lugar": place}, "canonical": canon,
                    "label": f"abrir os voos ao vivo {'em ' + place if place else 'perto daqui'}"})

    # ---- clima
    if _has(WEATHER, f) and not _has(NOT_WEATHER, f):
        place = place or extract_place(text)
        s = 2.0 + (2 if _has(WEATHER_STRONG, f) else 1 if _has(WEATHER_CUE, f) else 0) + (1 if place else 0)
        if re.fullmatch(r"\s*(?:sol|frio|calor|chuva|vento)[\s!.]*", f): s = 1.5
        if _has(FEELING, f) and not _has(WEATHER_STRONG, f): s -= 1.5
        if _has(PAST, f) and not _has(r"\b(?:hoje|agora|amanha)\b", f): s -= 1.5
        amanha = bool(re.search(r"\bamanha\b", f))
        if place:
            canon = f"como vai estar o tempo em {place} amanhã?" if amanha else f"como está o tempo em {place}?"
        else:
            canon = "como vai estar o tempo amanhã?" if amanha else "como está o tempo?"
        out.append({"tool": "clima", "score": s, "args": {"lugar": place, "quando": "amanha" if amanha else "agora"}, "canonical": canon,
                    "label": f"mostrar o clima ao vivo {'em ' + place if place else 'na sua cidade'}{' para amanhã' if amanha else ''}"})

    # ---- ISS
    if _has(ISS, f) and not _has(NOT_ISS, f):
        s = 2.0 + (2 if _has(ISS_CUE, f) else 0)
        if _has(r"\b(?:tripulacao|astronautas|quem esta|quem ta)\b", f):
            c, lab = "quem está na ISS agora?", "mostrar quem está na ISS agora"
        elif _has(r"\b(?:passa|passar|vai passar|quando)\b", f):
            c, lab = "quando a ISS passa aqui?", "mostrar quando a ISS passa por aqui"
        else:
            c, lab = "onde está a ISS?", "mostrar onde a ISS está agora"
        out.append({"tool": "iss", "score": s, "args": {}, "canonical": c, "label": lab})

    # ---- terremotos
    if _has(QUAKE, f) and not _has(NOT_QUAKE, f):
        place = place or extract_place(text)
        s = 2.0 + (2 if _has(QUAKE_CUE, f) else 0) + (1 if place else 0)
        per = "de hoje" if _has(r"\b(?:hoje|agora|ultimas? (?:24|vinte)|nas ultimas horas)\b", f) else "recentes"
        canon = f"terremotos {per}" + (f" no {place}" if place else "")
        out.append({"tool": "terremotos", "score": s, "args": {"lugar": place}, "canonical": canon,
                    "label": f"mostrar os terremotos {per}{' em ' + place if place else ''}"})

    # ---- satélites
    if _has(SAT, f) and not _has(NOT_SAT, f):
        s = 2.0 + (2 if _has(SAT_CUE, f) else 0)
        star = _has(r"\bstarlink|constelacao|trem\b", f)
        out.append({"tool": "satelites", "score": s, "args": {}, "canonical": "mostra a constelação Starlink" if star else "satélites passando sobre mim",
                    "label": "mostrar a constelação Starlink" if star else "mostrar os satélites passando sobre a sua cidade"})

    # ---- corpo humano (holograma)
    if _has(BODY, f):
        s = 2.0 + (2 if _has(BODY_CUE, f) else 0) - (2 if _has(NOT_BODY, f) else 0)
        lay = next((x for x in BODY_LAYER if _has(x[1], f)), None)
        canon, lab = (lay[2], lay[3]) if lay else ("mostra o corpo humano", "abrir o holograma do corpo humano")
        out.append({"tool": "corpo", "score": s, "args": {"camada": lay[0] if lay else None}, "canonical": canon, "label": lab})

    # ---- holograma de qualquer coisa ("queria ver como é um ornitorrinco em 3d")
    if _has(r"\b(?:holograma|em 3d|modelo 3d|tres d|tridimensional)\b", f) and not _has(r"\bcorpo\b|\bhumano\b", f):
        m = re.search(r"\b(?:um|uma|o|a)\s+([a-zà-ú][a-zà-ú\s-]{1,40}?)\s+(?:em|no|num)\s+(?:3d|holograma|tres d)", text, re.I) or \
            re.search(r"\b(?:holograma|3d)\s+(?:de|do|da|dum|duma)\s+(?:um\s+|uma\s+)?([a-zà-ú][a-zà-ú\s-]{1,40})", text, re.I)
        if m:
            obj = m.group(1).strip()
            out.append({"tool": "holograma", "score": 3.0, "args": {"objeto": obj}, "canonical": f"holograma de {obj}", "label": f"mostrar {obj} em holograma 3D"})

    # ---- GPS (rota até um lugar)
    if _has(GPS_CUE, f) and not _has(NOT_GPS, f):
        dest, modo = gps_dest(text), gps_mode(f)
        if dest:
            s = 2.5 + (1.5 if _has(GPS_STRONG, f) else 0) + (0.5 if dest[:1].isupper() else 0)
            out.append({"tool": "gps", "score": s, "args": {"destino": dest, "modo": modo}, "canonical": gps_canon(dest, modo),
                        "label": f"traçar a rota até {dest}{GPS_MODE_TXT.get(modo, '')}"})

    out.sort(key=lambda c: -c["score"])
    return out


def veto(tool: str, text: str) -> bool:
    """True quando um comando EXATO pegou uma frase que claramente não é pedido
    ("qual a temperatura ideal da água do café?", "tô com muito frio")."""
    f = fold(text)
    if tool == "clima":
        return _has(NOT_WEATHER, f) or (_has(FEELING, f) and not _has(WEATHER_STRONG, f) and not extract_place(text))
    if tool == "voos":
        return _has(NOT_PLANE, f)
    if tool == "musica":
        return _has(r"\btoca(?:r)? (?:no assunto|na ferida|no ponto|na questao|nisso|no tema)\b", f)
    return False


# ------------------------------------------------------------------ Gerente (IA)
SYSTEM = """Você é o GERENTE da Athena, uma assistente com ferramentas visuais. Leia a mensagem do usuário e decida se ela é um PEDIDO para abrir uma ferramenta ou só conversa.

Ferramentas:
- musica: tocar uma música/artista/estilo. args: {"busca": "nome da música e/ou artista, limpo"}
- musica_ctl: controlar o player que já está tocando. args: {"acao": "proxima"|"anterior"|"pausar"|"continuar"|"parar"}
- voos: ver aviões voando AO VIVO num lugar. args: {"lugar": "cidade/região" ou null = onde o usuário está}
- clima: ver o tempo/chuva/temperatura num lugar. args: {"lugar": ... ou null, "quando": "agora"|"amanha"}
- iss: Estação Espacial Internacional ao vivo. args: {"foco": "onde"|"tripulacao"|"passagem"}
- terremotos: terremotos recentes. args: {"lugar": ... ou null, "periodo": "hoje"|"recentes"}
- satelites: satélites/Starlink passando. args: {"foco": "sobre"|"starlink"}
- corpo: holograma 3D do corpo humano (anatomia) para olhar e girar. args: {"camada": "pele"|"musculos"|"esqueleto"|"orgaos"|null}
- gps: traçar a rota/caminho até um endereço ou lugar (como chegar lá). args: {"destino": "lugar como o usuário escreveu", "modo": "carro"|"moto"|"pe"|"bike"}
- holograma: mostrar QUALQUER objeto, animal, veículo, planta etc. em 3D/holograma (não o corpo humano). args: {"objeto": "o que mostrar, em português"}
- nenhuma: é conversa, pergunta de conhecimento, opinião, história, curiosidade, piada, ou fala de outra coisa.

Regras:
- Só escolha uma ferramenta se o usuário QUER VER/OUVIR aquilo agora. "Como os aviões voam?" = nenhuma. "Tô com medo de avião" = nenhuma. "Que avião tá passando aqui em cima?" = voos.
- "coloca/bota/solta X" sem contexto de música pode ser outra coisa ("bota o arroz") = nenhuma.
- Lugar: copie como o usuário escreveu (corrija só a grafia óbvia). Sem lugar = null.
- confianca de 0 a 1: 0.9+ quando é claríssimo; 0.5–0.7 quando é provável mas ambíguo; abaixo de 0.4 quando provavelmente é conversa.
Responda SOMENTE com JSON: {"ferramenta": "...", "args": {...}, "confianca": 0.0, "motivo": "curto"}"""


def _gerente_llm(llm):
    if getattr(llm, "anonimo", False):   # modo anônimo: só o provedor escolhido para ele, nada de cópia da corrente normal
        return llm
    if "c" in _llm_cache:
        return _llm_cache["c"]
    import copy
    order = [x.strip() for x in os.environ.get("GERENTE_PROVIDERS", "groq,gemini,openrouter,principal").split(",") if x.strip()]
    models = {}
    for part in os.environ.get("GERENTE_MODELS", "").split(";"):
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
    _llm_cache["c"] = c
    return c


def _parse_json(t: str) -> dict | None:
    t = re.sub(r"<think>.*?</think>", "", t or "", flags=re.S)
    m = re.search(r"\{.*\}", t, re.S)
    if not m:
        return None
    try:
        d = json.loads(m.group(0))
        return d if isinstance(d, dict) else None
    except ValueError:
        return None


def ask_llm(llm, text: str, ctx: dict, hint: dict | None) -> dict | None:
    """Pergunta para a IA. None = IA fora do ar / demorou demais."""
    ctx_line = f"Contexto: player de música {'TOCANDO' if ctx.get('player_active') else 'fechado'}."
    if hint:
        ctx_line += f" (palavras-chave sugerem: {hint['tool']})"
    msgs = [{"role": "system", "content": SYSTEM},
            {"role": "user", "content": f"{ctx_line}\nMensagem: \"{text[:300]}\""}]
    c = _gerente_llm(llm)
    fut = _pool.submit(lambda: c.chat(msgs, temperature=0.1))
    try:
        r = fut.result(timeout=float(os.environ.get("GERENTE_TIMEOUT", "6") or 6))
    except (FutTimeout, Exception):
        _stats["ia_fail"] += 1
        return None
    d = _parse_json(r.get("content") or "")
    if not d:
        _stats["ia_fail"] += 1
        return None
    d["_model"] = f"{r.get('provider')}/{r.get('model')}"
    return d


def _from_llm(d: dict, text: str) -> dict | None:
    """Resposta da IA → candidato canônico."""
    tool = str(d.get("ferramenta") or d.get("tool") or "").strip().lower()
    a = d.get("args") or {}
    if not isinstance(a, dict):
        a = {}
    try:
        conf = float(d.get("confianca", d.get("confidence", 0)) or 0)
    except (TypeError, ValueError):
        conf = 0.0
    lugar = (str(a.get("lugar") or "").strip() or None)
    if lugar and fold(lugar) in ("null", "none", "aqui", "mim", "minha cidade", "onde estou"):
        lugar = None
    c = None
    if tool == "musica":
        q = str(a.get("busca") or "").strip() or _music_query(text)
        if len(q) >= 2:
            c = {"tool": "musica", "canonical": f"toca {q}", "label": f'tocar "{q}"', "args": {"busca": q}}
    elif tool == "musica_ctl":
        acao = str(a.get("acao") or "").lower()
        m = {"proxima": ("próxima", "pular para a próxima música"), "anterior": ("volta a música", "voltar a música"),
             "pausar": ("pausa", "pausar a música"), "continuar": ("continua", "continuar a música"), "parar": ("para a música", "parar a música")}
        if acao in m:
            c = {"tool": "musica_ctl", "canonical": m[acao][0], "label": m[acao][1], "args": {"acao": acao}}
    elif tool == "voos":
        c = {"tool": "voos", "canonical": f"voos ao vivo em {lugar}" if lugar else "voos ao vivo perto de mim",
             "label": f"abrir os voos ao vivo {'em ' + lugar if lugar else 'perto daqui'}", "args": {"lugar": lugar}}
    elif tool == "clima":
        am = str(a.get("quando") or "").startswith("aman")
        if lugar:
            canon = f"como vai estar o tempo em {lugar} amanhã?" if am else f"como está o tempo em {lugar}?"
        else:
            canon = "como vai estar o tempo amanhã?" if am else "como está o tempo?"
        c = {"tool": "clima", "canonical": canon, "args": {"lugar": lugar, "quando": "amanha" if am else "agora"},
             "label": f"mostrar o clima ao vivo {'em ' + lugar if lugar else 'na sua cidade'}{' para amanhã' if am else ''}"}
    elif tool == "iss":
        foco = str(a.get("foco") or "onde")
        canon, lab = {"tripulacao": ("quem está na ISS agora?", "mostrar quem está na ISS agora"),
                      "passagem": ("quando a ISS passa aqui?", "mostrar quando a ISS passa por aqui")}.get(foco, ("onde está a ISS?", "mostrar onde a ISS está agora"))
        c = {"tool": "iss", "canonical": canon, "label": lab, "args": {"foco": foco}}
    elif tool == "terremotos":
        per = "de hoje" if str(a.get("periodo") or "") == "hoje" else "recentes"
        c = {"tool": "terremotos", "canonical": f"terremotos {per}" + (f" no {lugar}" if lugar else ""), "args": {"lugar": lugar},
             "label": f"mostrar os terremotos {per}{' em ' + lugar if lugar else ''}"}
    elif tool == "satelites":
        star = str(a.get("foco") or "") == "starlink"
        c = {"tool": "satelites", "canonical": "mostra a constelação Starlink" if star else "satélites passando sobre mim", "args": {},
             "label": "mostrar a constelação Starlink" if star else "mostrar os satélites passando sobre a sua cidade"}
    elif tool == "corpo":
        cam_ = str(a.get("camada") or "").lower()
        canon = {"musculos": "mostra os músculos", "esqueleto": "mostra o esqueleto", "orgaos": "mostra os órgãos"}.get(cam_, "mostra o corpo humano")
        c = {"tool": "corpo", "canonical": canon, "label": "abrir o holograma do corpo humano" if canon.endswith("humano") else canon.replace("mostra", "mostrar") + " no holograma", "args": {"camada": cam_ or None}}
    elif tool == "holograma":
        obj = str(a.get("objeto") or "").strip()[:50]
        if len(obj) >= 2:
            c = {"tool": "holograma", "canonical": f"holograma de {obj}", "label": f"mostrar {obj} em holograma 3D", "args": {"objeto": obj}}
    elif tool == "gps":
        dest = str(a.get("destino") or "").strip()[:70]
        modo = str(a.get("modo") or "carro").lower()
        modo = {"a pe": "pe", "a pé": "pe", "pé": "pe", "bicicleta": "bike"}.get(modo, modo)
        if len(dest) >= 2:
            c = {"tool": "gps", "canonical": gps_canon(dest, modo), "label": f"traçar a rota até {dest}{GPS_MODE_TXT.get(modo, '')}",
                 "args": {"destino": dest, "modo": modo}}
    if c:
        c["confidence"] = conf
        c["model"] = d.get("_model", "")
        c["why"] = str(d.get("motivo") or "")[:120]
    return c


# ------------------------------------------------------------------ decisão
def enabled() -> bool:
    return os.environ.get("GERENTE", "on").strip().lower() not in ("off", "0", "false", "nao", "não")


def route(text: str, ctx: dict | None = None, llm=None, log=None) -> dict | None:
    """Decide o que fazer com uma mensagem que os comandos exatos não pegaram.

    Devolve None (vai para a conversa normal) ou:
      {"do": "act", "canonical", "label", "tool", "via": "palavras-chave"|"gerente IA", ...}
      {"do": "ask", "canonical", "label", "tool", "via": ..., "offline": bool}
    """
    if not enabled() or not text or len(text) > 220:
        return None
    ctx = ctx or {}
    say = log or (lambda m: None)
    cands = score(text, ctx)
    top = cands[0] if cands else None
    if not top or top["score"] < GREY:
        return None
    second = cands[1]["score"] if len(cands) > 1 else 0
    clear = top["score"] - second >= 1.0
    if top["score"] >= ACT and clear:
        _stats["keyword"] += 1
        say(f"Gerente: palavras-chave → {top['tool']} ({top['score']:.1f} pts)")
        return {**top, "do": "act", "via": "palavras-chave"}
    if llm is False:      # sem consulta: o que não é claro vai para a IA principal, que tem as ferramentas
        return None
    # zona cinza → a IA decide
    say(f"Gerente: dúvida ({top['tool']} {top['score']:.1f} pts) — consultando a IA")
    d = ask_llm(llm, text, ctx, top) if llm is not None else None
    if d is not None:
        c = _from_llm(d, text)
        if not c or str(d.get("ferramenta", "")).lower() == "nenhuma":
            _stats["none"] += 1
            say(f"Gerente ({d.get('_model', 'IA')}): é conversa, não abre nada")
            return None
        if c["confidence"] >= CONF_ACT:
            _stats["ia"] += 1
            say(f"Gerente ({c['model']}): {c['tool']} · confiança {c['confidence']:.2f}")
            return {**c, "do": "act", "via": "gerente IA"}
        if c["confidence"] >= CONF_ASK:
            _stats["ask"] += 1
            say(f"Gerente ({c['model']}): talvez {c['tool']} ({c['confidence']:.2f}) — perguntando")
            return {**c, "do": "ask", "via": "gerente IA", "offline": False}
        _stats["none"] += 1
        say(f"Gerente ({c['model']}): provavelmente conversa ({c['confidence']:.2f})")
        return None
    # IA fora do ar: só as palavras-chave
    if top["score"] >= ACT:
        _stats["keyword"] += 1
        say(f"Gerente: IA fora do ar; palavras-chave → {top['tool']}")
        return {**top, "do": "act", "via": "palavras-chave (IA off)"}
    if top["score"] >= ASK_OFFLINE:
        _stats["ask"] += 1
        say(f"Gerente: IA fora do ar; perguntando se é {top['tool']}")
        return {**top, "do": "ask", "via": "palavras-chave (IA off)", "offline": True}
    return None


ASK_LINES = {
    "bom": ["Quer que eu {label}, Senhor?", "Entendi certo? Posso {label}, Senhor?"],
    "medio": ["Quer que eu {label}, Senhor? 👀", "Bora {label}?"],
    "evil": ["Quer que eu {label}, humano? Decide aí.", "Devo {label} ou você só tá falando à toa?"],
}


def ask_line(label: str, mode: str) -> str:
    import random
    return random.choice(ASK_LINES.get(mode, ASK_LINES["bom"])).format(label=label)


def stats() -> dict:
    return dict(_stats)
