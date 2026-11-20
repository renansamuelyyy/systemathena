"""
Ordem ou conversa?

Os atalhos da Athena (música, sites, clima, holograma…) agem sem chamar a IA. Isso é ótimo para ordens
claras ("toca Legião Urbana", "abre o YouTube") e péssimo quando o Senhor só está CONVERSANDO sobre o
assunto ("ouvir música me acalma", "toca Raul é um meme antigo").

Regra: se a frase tem jeito de conversa (opinião, lembrança, história, pergunta sobre o assunto),
NENHUM atalho age sozinho — ela vai para a IA, que tem as ferramentas e decide com contexto.
Errar para o lado da conversa custa uma chamada de IA; errar para o lado da ação abre coisas sem pedir.
"""
from __future__ import annotations

import re
import unicodedata


def fold(t: str) -> str:
    return "".join(c for c in unicodedata.normalize("NFD", (t or "").lower()) if unicodedata.category(c) != "Mn")


# começo opcional de quem está pedindo ("athena, por favor, você pode…")
_LEAD = (r"^\s*(?:(?:ei|hey|oi|ola|e ai|athena)[,!:]?\s+)*(?:(?:por favor|pf|pfv|pfvr)[,]?\s+)?"
         r"(?:(?:voce|vc|tu)\s+)?(?:(?:pode|podia|poderia|consegue|conseguiria|tem como|teria como|da pra|da para|bora|vamos|vamo)\s+)?(?:me\s+)?")

# lembrança, hábito, gosto, opinião — quem fala assim está contando, não mandando
_NARRA = (r"\b(?:gosto|gostava|gostei|adoro|adorava|amo|amava|odeio|odiava|detesto|curto|curtia|costumo|costumava|prefiro|preferia|"
          r"acho|achei|achava|penso|pensei|pensando|lembro|lembrei|lembrava|sinto|sentia|aprendi|aprender|"
          r"fui|fomos|vi|vimos|ouvi|ouvia|escutei|escutava|assisti|toquei|tocava|tocou|cantei|cantava|dancei|"
          r"tive|tinha|tenho medo|morro de medo|sonhava|queria ser|quis ser|abri|abriu|fechei|comprei|paguei|usei|usava|"
          r"choveu|alagou|caiu|aconteceu|rolou|passou|ficou|foi cancelad[oa]|cancelaram|desvalorizou|mostrou)\b")
_PASSADO = (r"\b(?:ontem|anteontem|semana passada|mes passado|ano passado|antigamente|naquela epoca|naquele tempo|outro dia|esses dias|"
            r"quando (?:eu )?era|na minha infancia|da minha infancia|quando crianca|ultimamente|de novo(?= [a-z])|em (?:19|20)\d\d)\b")
_EFEITO = r"\bme (?:lembra|acalma|ajuda|anima|irrita|cansa|emociona|faz|fazendo|deixa (?:triste|feliz|calm|animad|nervos|mal|bem))\b"
_FIGURADO = r"\b(?:sua|tua|minha) (?:opiniao|cabeca|mente|ideia|visao|resposta)\b|\bseu (?:coracao|ponto de vista)\b"
_TERCEIRO = r"\b(?:meu|minha|nosso|nossa) (?:amig[oa]|irma[o]?|pai|mae|filh[oa]|prim[oa]|ti[oa]|vo|avo|namorad[oa]|espos[oa]|marido|vizinh[oa]|chefe|colega|professor[a]?)\b"
# "X é/tá/era Y": afirmação sobre o assunto
_COPULA = (r"\b(?:e|sao|era|eram|foi|foram|ta|tao|esta|estao|tava|tavam|estava|estavam|parece|parecem|virou|continua)\s+"
           r"(?:um|uma|uns|umas|muito|muita|bem|mais|menos|melhor|pior|tao|cheio|cheia|ficando|me|como|super|meio|bastante|"
           r"incrivel|horrivel|legal|bom|boa|ruim|otim[oa]|pessim[oa]|dificil|facil|estranh[oa]|pesad[oa]|car[oa]|subfinanciad[oa]|"
           r"a coisa|o melhor|a melhor|o pior|a pior)\b")
# perguntas SOBRE o assunto (conhecimento, opinião), não pedidos
_PERGUNTA = (r"^\s*(?:athena[,!:]?\s+)?(?:(?:voce|vc|tu) (?:gosta|curte|acha|conhece|ja (?:ouviu|viu)|prefere|sabe|lembra)|o que (?:voce|vc) acha|"
             r"qual (?:e )?(?:a |o )?(?:sua|seu|teu|tua)|quem (?:canta|cantou|toca|e|foi|inventou|criou|compos)|"
             r"o que (?:e|sao|significa|foi)|oq (?:e|significa)|por ?que|como (?:os|as|se|funciona|funcionam|e que|surgiu|surgiram|aprendo|aprender)|"
             r"quanto (?:custa|custam|tempo)|quant[oa]s\b|qual a diferenca|e verdade que)\b")
_OPINIAO = r"\b(?:vale a pena|e melhor que|e pior que|melhor que|pior que|o que (?:voce|vc) acha|sua opiniao)\b"
# verbo solto no infinitivo abrindo a frase ("ouvir música me acalma"): é assunto, não ordem
_INFINITIVO = r"^\s*(?:ouvir|escutar|tocar|cantar|dancar|assistir|ver|abrir|pesquisar|play)\b(?!\s*$)"
_RISADA = r"\b(?:k{3,}|(?:ha){2,}|(?:he){2,}|rs(?:rs)+|kkk+)\b"


def conversa(text: str) -> bool:
    """True quando a frase tem jeito de conversa — aí nenhum atalho age sozinho."""
    f = fold(text).strip()
    if not f:
        return False
    if len(f.split()) > 18:
        return True
    com_lead = re.sub(_LEAD, "", f, count=1)
    pediu = com_lead != f            # começou com "athena, você pode…": é pedido
    if re.search(_RISADA, f):
        return True
    if re.search(_PERGUNTA, f) or re.search(_OPINIAO, f):
        return True
    if re.search(_FIGURADO, f) or re.search(_EFEITO, f):
        return True
    if re.match(_INFINITIVO, f) and not pediu and len(f.split()) >= 5:   # "abrir o Instagram" (curto) ainda é ordem
        return True
    if re.search(_PASSADO, f) or re.search(_TERCEIRO, f):
        return True
    if re.search(_NARRA, f):
        return True
    if re.search(_COPULA, f):
        return True
    return False


# ------------------------------------------------------------------ "de novo"
_REPETIR = re.compile(r"^\s*(?:athena[,!:]?\s+)?(?:(?:pode\s+)?(?:toca|tocar|tenta|tentar|faz|fazer|abre|abrir|coloca|colocar|bota|manda|mostra|mostrar|pesquisa|roda|repete|repetir)\s+)?"
                      r"(?:(?:isso|ela|ele|essa|esse|a mesma|o mesmo|aquela|aquele)\s+)?"
                      r"(?:de novo|denovo|novamente|outra vez|mais uma vez|a mesma(?: coisa)?|o mesmo|a mesma musica)\s*(?:ai|pra mim|por favor|pf)?\s*[.!?]*\s*$")
_REPETIR2 = re.compile(r"^\s*(?:athena[,!:]?\s+)?(?:repete|repetir|repita|tenta de novo|tente de novo|faz de novo|de novo)\s*(?:ai|pra mim|por favor|pf)?\s*[.!?]*\s*$")


def repetir(text: str) -> bool:
    """'toca de novo', 'tenta outra vez', 'a mesma': repetir a última ação."""
    f = fold(text)
    return bool(_REPETIR.match(f) or _REPETIR2.match(f))


# ------------------------------------------------------------------ "a IA disse que fez?"
_PEDE = re.compile(r"\b(?:toca|toque|tocar|coloca|coloque|bota|bote|poe|abre|abra|abrir|pesquisa|pesquise|pesquisar|procura|procure|busca|busque|"
                   r"mostra|mostre|mostrar|liga|ligue|pausa|pause|pula|passa|adiciona|adicione|anota|anote|cria|crie|manda|mande|roda|rode|"
                   r"quero (?:ouvir|ver|escutar)|queria (?:ouvir|ver|escutar)|da play|de novo|outra vez)\b")
_AFIRMA = re.compile(r"\b(?:(?:ja |agora )?(?:ta|esta|estou|to) (?:tocando|abrindo|aberto|aberta|pesquisando|rodando|reproduzindo|na tela)|"
                     r"tocando agora|coloquei|botei|abri (?:o|a|os|as|seu|sua|uma|um|aqui)|abrindo (?:o|a|os|as|seu|sua)|pesquisei|busquei|procurei|"
                     r"adicionei|anotei|pausei|pulei|iniciei|liguei|deixei (?:tocando|aberto)|ja (?:toquei|abri|coloquei|pesquisei)|"
                     r"comecou a tocar|a musica (?:ja )?(?:ta|esta) (?:tocando|rolando)|ta rolando|pronto[,!.]? (?:abri|coloquei|toquei|tocando))\b")


def pede_acao(text: str) -> bool:
    return bool(_PEDE.search(fold(text)))


def afirma_acao(reply: str) -> str | None:
    """A resposta diz que uma ação foi feita? Devolve o trecho (para o aviso) ou None."""
    m = _AFIRMA.search(fold(reply or "")[:600])
    return m.group(0) if m else None


# ------------------------------------------------------------------ mensagens que não ensinam nada
_TRIVIAL = re.compile(r"^\s*(?:ok+|okay|blz|beleza|valeu|vlw|obrigad[oa]|brigad[oa]|tmj|show|top|massa|legal|boa|perfeito|otimo|isso|sim|nao|aham|uhum|"
                      r"entendi|certo|ta|ta bom|tudo bem|oi|ola|e ai|bom dia|boa tarde|boa noite|tchau|ate mais|k+|(?:ha)+|rs+|hm+|ah+|oxe|eita|nossa)"
                      r"(?:[\s,!.]+(?:athena|senhora|ai|mesmo|demais|muito))*[\s!.?]*$")


def trivial(text: str) -> bool:
    f = fold(text)
    return len(f) < 3 or bool(_TRIVIAL.match(f))
