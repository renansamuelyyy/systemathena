"""
As ferramentas que a IA pode usar para AGIR (e não só falar).

Protocolo simples, que funciona em qualquer modelo (não depende de "function calling" do provedor):
a IA responde com UMA linha `@@nome {json}`; a Athena executa de verdade, devolve o resultado, e só
então a IA responde ao Senhor. Sem resultado, ela não pode dizer que fez.

Cada ferramenta vira um COMANDO CANÔNICO ("toca Legião Urbana", "abre o YouTube") que os módulos
de sempre já sabem executar — nada é reimplementado.
"""
from __future__ import annotations

import json
import re

import gerente

# Texto FIXO (vai no começo do pedido, sempre igual: os provedores com cache reaproveitam).
BLOCO = """## Ferramentas (com elas você AGE de verdade)
Para agir, responda SOMENTE com uma linha assim, sem nada antes ou depois:
@@nome {"campo": "valor"}
Eu executo e devolvo o resultado; só então você responde ao Senhor.

- musica {"busca": "música/artista", "onde": "youtube"|"spotify"|null} — tocar agora
- musica_ctl {"acao": "proxima"|"anterior"|"pausar"|"continuar"|"parar"}
- abrir {"o_que": "site ou endereço", "busca": "o que procurar lá (opcional)"} — nova aba (programas do PC ainda não)
- pesquisar {"busca": "termos"} — web: fatos atuais, preços, notícias, o que você não sabe
- clima {"lugar": null|"cidade", "quando": "agora"|"amanha"}
- voos {"lugar": null|"cidade"} — aviões ao vivo
- gps {"destino": "lugar", "modo": "carro"|"moto"|"pe"|"bike"}
- iss {"foco": "onde"|"tripulacao"|"passagem"}
- satelites {"foco": "sobre"|"starlink"}
- terremotos {"lugar": null|"região", "periodo": "hoje"|"recentes"}
- corpo {"camada": null|"musculos"|"esqueleto"|"orgaos"} — holograma do corpo humano
- holograma {"objeto": "o que mostrar"} — objeto ou animal em 3D
- tarefa {"acao": "adicionar"|"listar"|"concluir"|"remover", "texto": "..."}
- sortear {"tipo": "moeda"|"dado"}
- repetir {} — refaz a última ação ("de novo", "tenta outra vez", "a mesma")
- arquivo {"tipo": "pdf"|"docx"|"xlsx"|"csv"|"pptx"|"html"|"zip"|"md"|"txt"|"svg"|"py"|"js"|…, "nome": "nome do arquivo", "pedido": "tudo o que o arquivo deve ter (detalhes do Senhor)"} — CRIA um arquivo de verdade e mostra no visualizador
- arquivo_editar {"pedido": "a mudança"} — muda o arquivo aberto no visualizador (vira uma versão nova)

Regras:
1. Use quando o Senhor PEDE que aconteça agora. Falar do assunto, contar história ou pedir opinião NÃO é pedido: só converse.
2. Nunca diga que tocou, abriu, pesquisou, anotou ou mostrou algo sem ter usado a ferramenta e recebido o resultado. Sem ferramenta, nada acontece.
3. Resultado com FALHA: diga que não deu certo e o motivo. Não finja.
4. Na dúvida se é pedido ou conversa, pergunte em uma frase.
5. Se nenhuma ferramenta faz o que ele pediu, diga isso com clareza e sugira o que dá para fazer.
6. Depois do resultado, responda em texto normal e curto, do seu jeito (ou use outra ferramenta, se faltar algo). Não copie o resultado: conte o que importa.
7. Arquivo (PDF, Word, planilha, apresentação, site, .zip, código num arquivo…): use @@arquivo; quem escreve o conteúdo é a
   ferramenta, então NÃO escreva o conteúdo no chat. Site de uma página = html; site/projeto com vários arquivos = zip.
   Mudança no arquivo que está aberto ("muda o título", "acrescenta uma coluna") = @@arquivo_editar."""

BLOCO_TOR = """## Modo Tor (LIGADO): você pesquisa e lê sites .onion de verdade
- tor_buscar {"onde": "link do buscador .onion OU nome salvo (torch, ahmia…); vazio = Ahmia", "busca": "termos"} — pesquisa na rede Tor e devolve os resultados numerados
- tor_abrir {"link": "endereço .onion, ou o NÚMERO de um resultado da última busca"} — abre e lê a página: texto, links e imagens (trancadas)
- tor_salvar {"nome": "torch", "link": "endereço"} — guarda um buscador ou site com um nome
- tor_baixar {"link": "endereço do arquivo .onion, ou o NÚMERO de um link de arquivo da última página"} — prepara um download; só baixa quando o Senhor confirmar no cartão

Regras do Modo Tor:
a. O Senhor deu um link .onion, ou pediu algo "na dark web", "na deep web", "no Tor" ou num buscador de lá: USE estas ferramentas. Nunca diga que não tem acesso à rede Tor: você tem.
b. Aqui você pode usar até 6 ferramentas seguidas: pesquise, abra os resultados que importam para o pedido e só então responda.
c. Entregue exatamente o que ele pediu, com base no que LEU: em português, objetivo, com os links .onion completos das fontes. Não invente o conteúdo de uma página que não abriu.
d. Imagens: você não as vê. Elas aparecem TRANCADAS em cartões ao lado da esfera e só o Senhor decide abrir. Diga quantas há e de qual página.
e. Resultado OK = o link FUNCIONOU: não diga que não conseguiu acessar. Resultado FALHA: repita o motivo exato que veio (ele já diz se o site saiu do ar, se o endereço está errado etc.).
f. Relate o que encontrou sem enfeitar nem omitir: o Senhor é adulto e cuida dos próprios filtros.
g. Captcha, fila anti-DDoS, login ou qualquer formulário: quem preenche é o Senhor, no leitor (você nunca vê o que ele digita). Diga que está lá esperando por ele; não peça senha nem a resposta do captcha no chat.
h. Download: diga que o cartão de confirmação está na tela. NUNCA diga que já baixou: só o Senhor confirma."""

BLOCO_SISTEMA = """## Athena System: você É o sistema do PC (Linux no pendrive)
- sistema {"acao": "desligar"|"reiniciar"|"suspender"|"tarefas"|"cancelar", "minutos": 0} — desliga, reinicia ou suspende o PC.
  minutos 0 = agora (desligar/reiniciar: a tela mostra uma contagem de 10 s com Cancelar); minutos N = agenda para daqui a
  N minutos; cancelar = desfaz o agendado. suspender = o PC dorme (bloqueia antes, se houver senha). tarefas = abre o
  gerenciador de tarefas (o que está gastando processador e memória, e forçar fechar um app travado).
- Sites que você abre (@@abrir) vão para o Firefox, numa janela ao lado. Programas do PC ainda não.
Use @@sistema só quando o Senhor PEDE ("desliga o PC", "reinicia daqui a 10 minutos", "suspende", "o que está deixando o PC lento?",
"fecha o app travado"). Converter horas: 1 h = 60."""

FALA = """## Sua voz
O Senhor está OUVINDO. A sua resposta SEMPRE começa pela linha `@@fala`, com o que você DIZ a ele em voz alta:
- 1 a 3 frases (até umas 50 palavras), tudo numa linha só, com a ideia completa;
- a PRIMEIRA frase curta e direta: ela começa a tocar enquanto você ainda escreve o resto;
- fala de gente: natural, com o seu jeito; sem listas, símbolos, links, código ou números compridos; varie o começo.
Depois da linha @@fala, pule uma linha e escreva a resposta para a TELA (com detalhes, listas, links). Se a tela teria
só o mesmo que você falou (papo curto), não escreva mais nada depois da fala.
Para usar uma ferramenta: pode vir antes UMA linha @@fala curta dizendo o que vai fazer agora ("Deixa eu procurar, Senhor.")
e, na linha seguinte, a @@ferramenta. Nunca diga que já fez antes do resultado; o resultado você conta depois, de novo com @@fala."""

CONVERSAR = """## Jeito de conversar
- Converse como uma pessoa de verdade: respostas completas, mas enxutas. Papo do dia a dia: de 1 a 4 frases.
  Explicação: vá direto ao ponto (até uns 120 palavras), a não ser que o Senhor peça detalhe.
- Não repita a pergunta dele, não enrole e não termine sempre oferecendo mais ajuda.
- Cada resposta com palavras novas: nada de bordão."""

NOMES = ("musica_ctl", "musica", "abrir", "pesquisar", "clima", "voos", "gps", "iss", "satelites", "terremotos",
         "corpo", "holograma", "tarefa", "sortear", "repetir", "tor_buscar", "tor_abrir", "tor_salvar", "tor_baixar", "arquivo_editar", "arquivo", "sistema")
_ONION = re.compile(r"[a-z2-7]{16,56}\.onion", re.I)
_CALL = re.compile(r"@@\s*(" + "|".join(NOMES) + r")\b\s*(\{.*?\})?", re.S | re.I)
_FALA = re.compile(r"\n?\s*@@\s*fala\s*:?\s*", re.I)
_FALA_INI = re.compile(r"\s*`*\s*@@\s*fala(?=[\s:])\s*:?\s*", re.I)


def tor_ligado() -> bool:
    try:
        import tor
        return tor.ligado()
    except Exception:
        return False


def extrair(texto: str) -> dict | None:
    """Acha a chamada de ferramenta na resposta da IA. {"nome", "args", "bruto"} ou None."""
    m = _CALL.search(texto or "")
    if not m:
        return None
    args = {}
    if m.group(2):
        raw = m.group(2)
        try:
            args = json.loads(raw)
        except ValueError:
            # JSON torto (aspas simples, vírgula sobrando…): tenta consertar o comum
            try:
                args = json.loads(re.sub(r",\s*}", "}", raw.replace("'", '"')))
            except ValueError:
                args = {k: v for k, v in re.findall(r'["\']?(\w+)["\']?\s*:\s*["\']([^"\']*)["\']', raw)}
    if not isinstance(args, dict):
        args = {}
    return {"nome": m.group(1).lower(), "args": args, "bruto": m.group(0)}


def comeca_chamada(texto: str) -> bool | None:
    """Enquanto a resposta chega: True = é chamada de ferramenta (não mostrar); False = é conversa; None = ainda não dá para saber."""
    t = (texto or "").lstrip(" \n\t`")
    if not t:
        return None
    if t.startswith("@@"):
        return True
    if t == "@":
        return None
    return False


def fala_inicio(texto: str) -> tuple[str, int] | None:
    """A resposta começa pela linha @@fala? → (a fala, onde a resposta continua). Enquanto chega, None = ainda não dá para saber
    (ou não começa pela fala: veja comeca_fala)."""
    m = _FALA_INI.match(texto or "")
    if not m:
        return None
    resto = texto[m.end():]
    fim = len(resto)
    for marca in ("\n", "@@"):
        k = resto.find(marca)
        if 0 <= k < fim:
            fim = k
    return resto[:fim].strip().strip('"“”`*').strip(), m.end() + fim


def comeca_fala(texto: str) -> bool | None:
    """Enquanto a resposta chega: True = começa pela linha @@fala; False = não; None = ainda não dá para saber."""
    t = (texto or "").lstrip(" \n\t`")
    if not t:
        return None
    if _FALA_INI.match(texto):
        return True
    k = re.sub(r"\s+", "", t[:10]).lower()
    return None if "@@fala".startswith(k) or (k.startswith("@@fala") and len(t) < 8) else False


def separa_fala(texto: str) -> tuple[str, str]:
    """(o que vai para a tela, o que vai para a voz). A fala vem na primeira linha (jeito novo) ou no fim (jeito antigo)."""
    ini = fala_inicio(texto or "")
    if ini:
        fala, k = ini
        resto = texto[k:]
        m2 = _FALA.search(resto)                   # às vezes vem uma segunda @@fala no fim: fica a primeira
        if m2:
            resto = resto[:m2.start()]
        return resto.strip(), re.sub(r"\s+", " ", fala).strip()
    m = _FALA.search(texto or "")
    if not m:
        return (texto or "").strip(), ""
    fala = re.sub(r"\s+", " ", texto[m.end():]).strip().strip('"“”`*')
    return texto[:m.start()].strip(), fala


def corte(texto: str) -> int:
    """Até onde dá para mostrar na tela enquanto a resposta chega: nada a partir de um "@@" (ferramenta ou fala),
    e um "@" solto no fim fica esperando o próximo pedaço."""
    i = texto.find("@@")
    if i < 0 and texto.endswith("@"):
        i = len(texto) - 1
    if i < 0:
        return len(texto)
    return len(texto[:i].rstrip())


def limpa(texto: str) -> str:
    """Tira da resposta final qualquer linha de ferramenta que tenha sobrado."""
    t = _CALL.sub("", texto or "")
    t = re.sub(r"^\s*`{0,3}\s*@@.*$", "", t, flags=re.M)
    return re.sub(r"\n{3,}", "\n\n", t).strip().strip("`").strip()


def canonico(nome: str, args: dict, texto_usuario: str = "") -> dict | None:
    """Ferramenta + argumentos → {"tool", "canonical", "label", "args"} (ou None se faltar o essencial)."""
    a = args or {}
    if nome == "musica":
        q = str(a.get("busca") or "").strip()
        if len(q) < 2:
            return None
        onde = str(a.get("onde") or "").lower()
        fonte = " no spotify" if "spot" in onde else " no youtube" if ("you" in onde or onde == "yt") else ""
        return {"tool": "musica", "canonical": f"toca {q}{fonte}", "label": f'tocar "{q}"', "args": {"busca": q, "onde": onde or None}}
    if nome == "tor_buscar":
        q = str(a.get("busca") or a.get("termos") or "").strip()
        onde = str(a.get("onde") or "").strip()
        return {"tool": "tor_buscar", "canonical": "", "label": f'pesquisar "{q}" no Tor' + (f" ({onde[:28]})" if onde else ""),
                "args": {"onde": onde, "busca": q}} if len(q) >= 2 else None
    if nome == "tor_abrir":
        link = str(a.get("link") or a.get("url") or a.get("numero") or "").strip()
        return {"tool": "tor_abrir", "canonical": "", "label": "abrir pelo Tor: " + link[:44] + ("…" if len(link) > 44 else ""),
                "args": {"link": link}} if link else None
    if nome == "arquivo":
        pedido = str(a.get("pedido") or a.get("conteudo") or a.get("descricao") or texto_usuario or "").strip()
        tipo = str(a.get("tipo") or a.get("formato") or "").strip()
        n = str(a.get("nome") or "").strip()
        if not (tipo or n) or len(pedido) < 2:
            return None
        return {"tool": "arquivo", "canonical": "", "label": f"criar {n or 'arquivo'}" + (f" ({tipo})" if tipo else ""),
                "args": {"tipo": tipo, "nome": n, "pedido": pedido}}
    if nome == "arquivo_editar":
        pedido = str(a.get("pedido") or a.get("mudanca") or a.get("mudança") or texto_usuario or "").strip()
        return {"tool": "arquivo_editar", "canonical": "", "label": "mudar o arquivo: " + pedido[:40],
                "args": {"pedido": pedido, "id": str(a.get("id") or "")}} if len(pedido) >= 2 else None
    if nome == "sistema":
        acao = str(a.get("acao") or "").strip().lower()
        acao = ("desligar" if acao.startswith(("deslig", "deslg", "deslog", "power", "shut")) else
                "reiniciar" if acao.startswith(("reinic", "reboot", "restart")) else
                "suspender" if acao.startswith(("suspen", "dorm", "sleep", "hiberna")) else
                "tarefas" if acao.startswith(("tarefa", "gerenciador", "task", "processo")) else
                "cancelar" if acao.startswith(("cancel", "desfaz", "para")) else "")
        try:
            minutos = max(0, min(int(float(a.get("minutos") or 0)), 24 * 60))
        except (TypeError, ValueError):
            minutos = 0
        if not acao:
            return None
        nome_acao = {"desligar": "desligar o PC", "reiniciar": "reiniciar o PC", "cancelar": "cancelar o desligamento",
                     "suspender": "suspender o PC", "tarefas": "abrir o gerenciador de tarefas"}[acao]
        if acao in ("suspender", "tarefas"):
            minutos = 0
        return {"tool": "sistema", "canonical": "", "label": nome_acao + (f" daqui a {minutos} min" if minutos and acao != "cancelar" else ""),
                "args": {"acao": acao, "minutos": 0 if acao == "cancelar" else minutos}}
    if nome == "tor_baixar":
        link = str(a.get("link") or a.get("url") or "").strip()
        return {"tool": "tor_baixar", "canonical": "", "label": "preparar download: " + link[:40], "args": {"link": link}} if link else None
    if nome == "tor_salvar":
        n, link = str(a.get("nome") or "").strip(), str(a.get("link") or "").strip()
        return {"tool": "tor_salvar", "canonical": "", "label": f"salvar {n}", "args": {"nome": n, "link": link}} if n and link else None
    if nome == "abrir" and _ONION.search(str(a.get("o_que") or a.get("site") or "")):   # .onion não abre no navegador: vai pelo Tor
        return {"tool": "tor_abrir", "canonical": "", "label": "abrir pelo Tor: " + str(a.get("o_que") or a.get("site"))[:44],
                "args": {"link": str(a.get("o_que") or a.get("site")).strip()}}
    if nome == "pesquisar" and re.search(r"\b(?:dark ?web|deep ?web|rede tor|no tor|onion)\b", str(a.get("busca") or ""), re.I) and tor_ligado():
        q = re.sub(r"\b(?:na|no|pela|pelo|da|do)?\s*(?:dark ?web|deep ?web|rede tor|tor|onion)\b", " ", str(a.get("busca")), flags=re.I)
        return {"tool": "tor_buscar", "canonical": "", "label": f'pesquisar "{" ".join(q.split())}" no Tor', "args": {"onde": "", "busca": " ".join(q.split())}}
    if nome == "abrir":
        alvo = str(a.get("o_que") or a.get("site") or "").strip()
        busca = str(a.get("busca") or "").strip()
        if len(alvo) < 2:
            return None
        if busca:
            return {"tool": "abrir", "canonical": f"pesquisa {busca} no {alvo}", "label": f'procurar "{busca}" no {alvo}',
                    "args": {"o_que": alvo, "busca": busca}, "reserva": f"abre o site {alvo} {busca}"}
        return {"tool": "abrir", "canonical": f"abre {alvo}", "label": f"abrir {alvo}", "args": {"o_que": alvo},
                "reserva": f"abre o site {alvo}"}
    if nome == "pesquisar":
        q = str(a.get("busca") or "").strip()
        return {"tool": "pesquisar", "canonical": "", "label": f'pesquisar "{q}"', "args": {"busca": q}} if len(q) >= 2 else None
    if nome == "tarefa":
        acao = str(a.get("acao") or "listar").lower()
        t = str(a.get("texto") or "").strip()
        if acao.startswith("list") or not t:
            return {"tool": "tarefa", "canonical": "minhas tarefas", "label": "mostrar as tarefas", "args": {"acao": "listar"}}
        canon = {"adicionar": f"adiciona tarefa {t}", "concluir": f"marca {t} como feita", "remover": f"remove a tarefa {t}"}.get(
            "adicionar" if acao.startswith("adic") or acao.startswith("cri") or acao.startswith("anot") else
            "concluir" if acao.startswith("concl") or acao.startswith("marc") or acao.startswith("feit") else
            "remover" if acao.startswith("remov") or acao.startswith("apag") or acao.startswith("exclu") else "adicionar")
        return {"tool": "tarefa", "canonical": canon, "label": f'{acao} "{t}" nas tarefas', "args": {"acao": acao, "texto": t}}
    if nome == "sortear":
        tipo = str(a.get("tipo") or "moeda").lower()
        return {"tool": "sortear", "canonical": "rola um dado" if "dad" in tipo else "joga uma moeda",
                "label": "rolar um dado" if "dad" in tipo else "jogar uma moeda", "args": {"tipo": tipo}}
    if nome == "repetir":
        return {"tool": "repetir", "canonical": "", "label": "repetir a última ação", "args": {}}
    # as demais já têm tradução pronta no Gerente
    c = gerente._from_llm({"ferramenta": nome, "args": a, "confianca": 1.0}, texto_usuario)
    if c:
        return {"tool": c["tool"], "canonical": c["canonical"], "label": c["label"], "args": c.get("args", {})}
    return None
