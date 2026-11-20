"""
Núcleo do agente. Monta o prompt de sistema (persona + skills + ferramentas),
mantém o histórico da conversa (resumindo o que ficou antigo), junta anexos e
resultados de busca à pergunta e roda o ciclo de ferramentas:

    IA pede "@@ferramenta {…}"  →  a interface executa de verdade  →  a IA lê o resultado  →  responde.

Quem executa é sempre o web_ui.py (função passada em `executar`); aqui nada é aberto nem tocado.
Comandos de shell continuam só sugeridos: rodam apenas com clique do Senhor.
"""
import base64
import json
import os
import queue
import re
import threading
import time

import ferramentas_ia
import image_edit
import intencao
import geo
import image_gen
import links
import memoria
import modelos
import news
import quotes
import web_search
from llm_client import LLMClient, LLMError
from skills import load_skills
import caminhos

QUOTE_RE = re.compile(r"d[óo]lar|euro|bitcoin|\bbtc\b|ethereum|\beth\b|cota[çc][ãa]o|c[âa]mbio|cripto", re.I)

SHELL_BLOCK_RE = re.compile(r"```(?:bash|sh|shell|powershell|cmd)\n(.*?)```", re.DOTALL)


PERSONA_DIR = caminhos.PERSONALIDADE
MODES = {"bom", "medio", "evil"}


def _read_persona_file(name: str) -> str:
    try:
        with open(os.path.join(PERSONA_DIR, f"{name}.md"), encoding="utf-8") as f:
            return f.read().strip()
    except OSError:
        return ""


# Temperatura das respostas (dá para mudar no .env).
# Conversa: mais alta = palavras menos óbvias, cada resposta sai diferente.
# Precisa (busca na web, anexos, código, contas): mais baixa = sem inventar.
def _env_temp(name: str, default: float) -> float:
    try:
        return max(0.0, min(1.5, float(os.environ.get(name, default))))
    except ValueError:
        return default


TEMP_CHAT = _env_temp("CHAT_TEMPERATURE", 0.95)
TEMP_PRECISE = _env_temp("PRECISE_TEMPERATURE", 0.6)
_PRECISE_RE = re.compile(r"\b(c[oó]digo|script|python|javascript|html|css|sql|fun[cç][aã]o|programa|calcul|conta|quanto [eé]|"
                         r"porcentagem|equa[cç][aã]o|converte|tradu[zç]|resum[eo]|comando|terminal|powershell|cmd)\b", re.I)


def _recent_openers(history: list, n: int = 3) -> list[str]:
    """O começo das últimas respostas dela, para pedir que a próxima comece diferente."""
    out = []
    for m in reversed(history):
        if m.get("role") != "assistant" or not isinstance(m.get("content"), str):
            continue
        words = m["content"].strip().split()
        if words:
            out.append(" ".join(words[:7])[:70])
        if len(out) >= n:
            break
    return out


def load_persona(mode: str) -> str:
    """Lê personalidade/geral.md + personalidade/<modo>.md.

    Os arquivos são relidos a cada mensagem: edite e já vale, sem reiniciar.
    """
    mode = mode if mode in MODES else "bom"
    parts = [_read_persona_file("geral"), _read_persona_file(mode)]
    return "\n\n".join(p for p in parts if p)


def build_system_prompt(mode: str = "bom") -> str:
    name = os.environ.get("AGENT_NAME", "Athena")
    skills_text = load_skills()

    base = (
        f"Você é {name}, a assistente pessoal do Senhor: prestativa, direta e "
        "organizada. Ajude com conversa, pesquisa, organização de tarefas, escrita "
        "e automação. Quando sugerir comandos de shell, "
        "explique brevemente o que cada um faz antes do bloco de código; "
        "comandos de shell você nunca executa sozinha — apenas sugere, e o Senhor "
        "decide se roda. Quando a mensagem trouxer arquivos anexados, "
        "baseie a resposta no conteúdo deles. Quando trouxer resultados de "
        "busca na web, use-os, cite as fontes pelo número entre colchetes "
        "e diga claramente se os resultados não respondem à pergunta."
    )

    persona = load_persona(mode)
    if persona:
        base += ("\n\n## Personalidade atual\nAdote o jeito de falar descrito abaixo em toda a "
                 "resposta. A personalidade muda só o tom: as informações continuam corretas e "
                 "completas, e as regras acima continuam valendo.\n\n" + persona)

    if skills_text:
        base += "\n\n" + skills_text

    return base


# ---------------------------------------------------------------- modelo "estrito" (DeepSeek no BeaverAI)
ESTRITO_MAX_1A = 4000      # tokens numa rodada sem histórico (regra do servidor)
ESTRITO_MAX_NOVO = 1500    # tokens novos por mensagem depois (mantém o cache acima de 90%)


def _tokens(content) -> float:
    """Estimativa de tokens (português ≈ 3,2 caracteres por token; imagem ≈ 1000)."""
    if isinstance(content, list):
        return sum(_tokens(c.get("text", "")) if c.get("type") == "text" else 1000 for c in content)
    return len(content or "") / 3.2


def _ajuste_estrito(sys_text: str, hist: list[dict], user_message: str, content_now, content_hist: str, dyn: list[str]):
    """Põe o que muda no FIM da mensagem e corta o excesso do contexto (busca, arquivos) — nunca a fala do Senhor."""
    def texto(c):
        return c if isinstance(c, str) else next((x["text"] for x in c if x.get("type") == "text"), "")
    t = texto(content_now)
    fim = ("\n\n[Contexto desta mensagem — para você, não repita]\n" + "\n\n".join(dyn)) if dyn else ""
    imgs = 0 if isinstance(content_now, str) else sum(1 for x in content_now if x.get("type") != "text")
    if hist:
        limite = ESTRITO_MAX_NOVO
    else:
        limite = ESTRITO_MAX_1A * 0.92 - _tokens(sys_text)
    limite -= imgs * 1000 + _tokens(fim)
    if _tokens(user_message) > limite:
        raise LLMError("pedido grande demais para as regras do DeepSeek (o servidor dele recusa mais de ~4 mil "
                       "tokens numa rodada). Para este, use o Automático.", status=413)
    if _tokens(t) > limite:
        base = user_message if t.startswith(user_message) else ""
        resto = t[len(base):]
        sobra = max(0, int((limite - _tokens(base)) * 3.2) - 120)
        t = base + resto[:sobra] + "\n\n[…contexto cortado para caber nas regras do modelo escolhido]"
    t += fim
    if isinstance(content_now, str):
        content_now = t
        content_hist = t                      # histórico = exatamente o que foi enviado (o cache agradece)
    else:
        content_now = [{"type": "text", "text": t}] + [x for x in content_now if x.get("type") != "text"]
        content_hist = t + "\n\n[imagens anexadas]"
    return content_now, content_hist


MAX_FERRAMENTAS = 2          # ações por mensagem
MAX_RESULTADO = 2600         # caracteres do resultado de uma ferramenta que a IA lê
MAX_RESULTADO_HIST = 500     # …e quanto disso fica guardado na conversa
COMPACTA_APOS = int(os.environ.get("HISTORICO_MAX", "26"))   # mensagens na conversa antes de resumir as mais antigas
COMPACTA_TIRA = 12
HIST_MAX_SEM_RESUMO = 60
RESUMO_SYS = ("Você resume conversas entre o Senhor (usuário) e a Athena (assistente). Escreva em português, em até 10 linhas "
              "curtas, só o que importa para continuar a conversa: assuntos tratados, decisões, pedidos em aberto, nomes, "
              "números e preferências citados, e o que a Athena fez (tocou, abriu, pesquisou). Sem introdução e sem opinião. "
              "Se receber um resumo anterior, junte tudo num resumo só.")

ANON_NOTA = ("## Modo anônimo\nO Senhor está no modo anônimo: você não tem memória nem perfil dele e não sabe nada sobre "
             "ele além desta conversa. Não diga que lembra de nada, não tente adivinhar quem ele é ou onde mora, e não peça "
             "dados pessoais. Se ele pedir algo que dependa de dados dele (clima \"aqui\", lembrar algo, \"minhas\" coisas), "
             "explique que no modo anônimo você não usa esses dados e peça a informação só se for mesmo necessária.")


class Agent:
    def __init__(self):
        self.llm = LLMClient()
        self.history: list[dict] = []
        self.hist_anon: list[dict] = []   # conversa do modo anônimo: só dela, apagada ao ligar e ao desligar
        self.resumo = ""                  # resumo das mensagens antigas da conversa normal
        self._compactando = False

    def reset(self):
        self.history = []
        self.hist_anon = []
        self.resumo = ""

    def historico(self, anon: bool = False) -> list[dict]:
        return self.hist_anon if anon else self.history

    # ------------------------------------------------------------------
    # ask_stream: faz tudo e vai narrando. Gera dicionários:
    #   {"type": "step", "level": "info|ok|warn|err", "msg": ..., "label": ...}
    #   {"type": "start", "provider": ..., "model": ...}
    #   {"type": "token", "text": ...}
    #   {"type": "done", "result": {...mesmo formato do ask()...}}
    # ------------------------------------------------------------------
    def ask_stream(self, user_message: str, attachments: list[dict] | None = None,
                   web: bool = False, mode: str = "bom", nota_memoria: str = "", anon: bool = False, llm=None,
                   executar=None, falar: bool = False, contexto: list[str] | None = None,
                   blocos: list[str] | None = None, max_ferramentas: int = 0):
        """executar(c) → {"ok", "resumo", "payload", "events", …}: quem faz as ações de verdade (a interface web).
        blocos: instruções extras que ficam no começo fixo (ex.: as ferramentas do Modo Tor, quando ele está ligado).
        falar: o Senhor está ouvindo as respostas (pede também a versão falada). contexto: avisos só desta mensagem."""
        attachments = attachments or []
        hist = self.historico(anon)
        llm = llm or self.llm
        if anon:
            nota_memoria = ""
        sources: list[dict] = []
        images: list[dict] = []

        def step(level, msg, label=None):
            return {"type": "step", "level": level, "msg": msg, "label": label}


        # ---- anexos ----
        text_parts = [user_message]
        image_atts = []
        for att in attachments:
            if att["kind"] == "image":
                image_atts.append(att)
                yield step("info", f"imagem anexada: {att['name']}", "Analisando imagem")
            else:
                note = " (cortado no limite de tamanho)" if att.get("truncated") else ""
                text_parts.append(f"\n\n[Arquivo anexado: {att['name']}{note}]\n```\n{att['text']}\n```")
                yield step("info", f"arquivo lido: {att['name']} ({att['chars']} caracteres){note}", "Lendo arquivo")

        # ---- links colados na mensagem ----
        for url in links.find_urls(user_message):
            yield step("info", f"abrindo link: {url[:70]}", "Lendo link")
            t0 = time.time()
            try:
                page = links.fetch(url)
                text_parts.append(links.format_for_prompt(page))
                note = " (cortado)" if page["truncated"] else ""
                yield step("ok", f"link lido: {page['title'][:60]} ({len(page['text'])} caracteres{note}) "
                                 f"em {round(time.time() - t0, 2)}s")
            except Exception as e:
                text_parts.append(f"\n\n[Não foi possível abrir o link {url}: {e}. Avise o usuário.]")
                yield step("err", f"link {url[:60]}: {e}")

        # ---- cotações ----
        if QUOTE_RE.search(user_message):
            yield step("info", "consultando cotações", "Consultando cotações")
            data = quotes.get_quotes()
            text_parts.append("\n\n" + quotes.format_for_prompt(data))
            if data["items"]:
                yield step("ok", f"cotações anexadas ({len(data['items'])} moedas)")
            for err in data["errors"]:
                yield step("err", f"cotação {err}")

        # ---- mapa holográfico: "onde fica X", "distância entre A e B" ----
        map_data = None
        g_intent = geo.parse(user_message) if not attachments else None
        if g_intent:
            yield step("info", "localizando: " + " ↔ ".join(g_intent["queries"]), "Localizando")
            t0 = time.time()
            try:
                map_data = geo.lookup(g_intent)
                if anon:   # a cidade do Senhor não entra no anônimo
                    map_data["home"] = None
                    for p in map_data["places"]:
                        p.pop("distance_home_km", None)
            except Exception as e:
                map_data = {"kind": g_intent["kind"], "places": [], "missing": g_intent["queries"], "home": None}
                yield step("err", f"localização falhou: {e}")
            for p in map_data["places"]:
                extra_info = f" · {geo.fmt_km(p['distance_home_km'])} de {map_data['home']['name']}" if p.get("distance_home_km") is not None and map_data.get("home") else ""
                yield step("ok", f"{p['name']}: {p['lat']:.4f}, {p['lon']:.4f}{extra_info}")
            for q in map_data["missing"]:
                yield step("warn", f"não encontrei \"{q}\" no mapa")
            if map_data.get("distance_km") is not None:
                yield step("ok", f"distância: {geo.fmt_km(map_data['distance_km'])} (em {round(time.time() - t0, 2)}s)")
            text_parts.append(geo.for_prompt(map_data))
            if not map_data["places"]:
                map_data = None

        # ---- notícias do dia (quando a busca na web está desligada) ----
        if not web and news.wants_news(user_message):
            yield step("info", "carregando as manchetes de hoje", "Lendo as notícias")
            t0 = time.time()
            try:
                txt, sources = news.for_prompt(user_message)
            except Exception as e:
                txt, sources = f"\n\n[Não consegui carregar as notícias ({e}). Avise o usuário.]", []
            text_parts.append(txt)
            yield (step("ok", f"{len(sources)} manchetes anexadas em {round(time.time() - t0, 2)}s")
                   if sources else step("err", "notícias indisponíveis agora"))

        # ---- busca na web ----
        if web:
            t0 = time.time()
            yield step("info", f"pesquisando: \"{web_search.clean_query(user_message)}\"", "Pesquisando na web")
            try:
                found = web_search.search(user_message)
            except Exception as e:
                found = {"query": user_message, "results": [], "images": [], "errors": [str(e)], "image_note": ""}
            sources, images = found["results"], found["images"]
            for err in found["errors"]:
                yield step("err", f"busca falhou ({err})")
            yield step("ok", f"busca na web: {len(sources)} resultado(s) em {round(time.time() - t0, 2)}s")
            if found.get("image_note"):
                yield step("info", "imagens: " + found["image_note"])
            text_parts.append("\n\n" + web_search.format_for_prompt(found["query"], sources))

        full_text = "".join(text_parts)

        # ---- pedido de edição de foto (imagem anexada + "deixa estilo anime", "melhora a nitidez"...) ----
        want_edit = bool(image_atts) and image_edit.detect(user_message)
        if want_edit and mode != "evil":
            # fora do Evil, só "Melhorar nitidez" e "Ampliar 2K"
            pista = image_edit.estilo_do_texto(user_message)
            if not (pista and image_edit.permitido(pista, mode)):
                yield step("warn", "edição de fotos: no modo " + mode.capitalize() + " só nitidez e 2K; os outros estilos são do Evil")
                reply = image_edit.locked_line(mode)
                hist.append({"role": "user", "content": user_message + f"\n\n[foto anexada: {image_atts[0]['name']}]"})
                hist.append({"role": "assistant", "content": reply})
                yield {"type": "done", "result": {
                    "reply": reply, "shell_commands": [], "images": [], "generated": [], "sources": [], "events": [],
                    "edit_locked": True, "meta": {"model": "comando local (sem IA)", "elapsed": 0}}}
                return
        edit_atts = []
        if want_edit:
            yield step("info", f"pedido de edição de foto: {image_atts[0]['name']}", "Preparando a edição")
            # a foto não vai para o modelo de linguagem: ele só escreve a instrução
            edit_atts, image_atts = image_atts, []
            full_text += (f"\n\n[O usuário anexou a foto {edit_atts[0]['name']} para editar; "
                          "a interface envia a foto ao editor.]")

        # ---- pedido de geração de imagem ----
        want_image = image_gen.detect(user_message) and not want_edit
        extra = image_edit.instruction(mode) if want_edit else image_gen.instruction() if want_image else ""
        if want_image:
            yield step("info", "pedido de imagem detectado", "Imaginando a imagem")

        # Conteúdo enviado agora (com imagens) e versão guardada no histórico
        # (sem o base64 das imagens, para não reenviar megabytes a cada turno).
        if image_atts:
            content_now = [{"type": "text", "text": full_text + extra}] + [
                {"type": "image_url", "image_url": {"url": a["data_url"]}} for a in image_atts
            ]
        else:
            content_now = full_text + extra
        names = ", ".join(a["name"] for a in image_atts)
        content_hist = full_text + (f"\n\n[imagens anexadas: {names}]" if image_atts else "")

        # temperatura: conversa solta mais criativa (respostas variadas); dados, anexos, código e contas mais precisos
        precise = (full_text != user_message) or bool(image_atts) or want_edit or want_image or bool(_PRECISE_RE.search(user_message))
        temp = TEMP_PRECISE if precise else TEMP_CHAT

        # ---- o começo do pedido é SEMPRE igual (personalidade, jeito de conversar, ferramentas, voz):
        #      os provedores guardam esse trecho em cache e ele sai mais barato e mais rápido.
        #      Tudo que muda a cada mensagem (memória, avisos, "não se repita") vai no FIM, junto com a mensagem.
        estrito = modelos.estrito(llm)
        usar_ferr = executar is not None and not want_edit and not want_image
        sys_text = build_system_prompt(mode) + "\n\n" + ferramentas_ia.CONVERSAR
        if executar is not None:
            sys_text += "\n\n" + ferramentas_ia.BLOCO
            for b in blocos or []:
                sys_text += "\n\n" + b
        limite_ferr = max_ferramentas or MAX_FERRAMENTAS
        if falar:
            sys_text += "\n\n" + ferramentas_ia.FALA
        dyn: list[str] = []   # partes que mudam a cada mensagem
        # memória: o que ela sabe do Senhor que tem a ver com este pedido (nada, no modo anônimo)
        mem_txt, mem_n = "", 0
        if anon:
            sys_text += "\n\n" + ANON_NOTA
            yield step("info", "modo anônimo: sem memória, sem perfil e sem a sua cidade · só esta conversa vai para a IA")
        else:
            if self.resumo and not estrito:
                sys_text += "\n\n## Resumo do começo desta conversa (as mensagens antigas foram resumidas)\n" + self.resumo
            try:
                mem_txt, mem_n = memoria.contexto(user_message)
            except Exception as e:
                yield step("warn", f"memória indisponível ({e})")
        if mem_txt:
            dyn.append(mem_txt)
            yield step("info", f"🧠 memória: {mem_n} lembrança(s) sobre o Senhor junto com o pedido")
        if nota_memoria:
            dyn.append(nota_memoria)
        for c in contexto or []:
            dyn.append(c)
        recent = _recent_openers(hist)
        if recent:
            dyn.append("## Não se repita\nSuas últimas respostas começaram assim: " + " | ".join(f'"{r}"' for r in recent) +
                       ". Comece esta de um jeito diferente, com outras palavras.")
        dyn_fim = ("\n\n[Contexto desta mensagem — para você, não repita]\n" + "\n\n".join(dyn)) if dyn else ""
        if estrito:
            # DeepSeek no BeaverAI: pedidos pequenos e o histórico guarda exatamente o que foi enviado
            content_now, content_hist = _ajuste_estrito(sys_text, hist, user_message, content_now, content_hist, dyn)
            yield step("info", "DeepSeek: começo do pedido fixo (cache) · " +
                       f"~{round(_tokens(sys_text) + sum(_tokens(m['content']) for m in hist) + _tokens(content_now))} tokens no total",
                       "Pensando")
        elif dyn_fim:
            if isinstance(content_now, str):
                content_now += dyn_fim
            else:
                content_now = [{"type": "text", "text": content_now[0]["text"] + dyn_fim}] + content_now[1:]
        system = [{"role": "system", "content": sys_text}]
        yield step("info", f"enviando para o modelo (temperatura {temp})", "Pensando")
        t0 = time.time()

        turnos: list[dict] = []        # ferramentas usadas nesta mensagem (ficam no histórico)
        correcao: list[dict] = []      # puxão de orelha quando ela diz que fez sem fazer (não fica no histórico)
        acoes: list[dict] = []
        payload_acao: dict = {}
        uso = {"prompt_tokens": 0, "completion_tokens": 0, "total_tokens": 0}
        em_cache = 0
        chamadas = 0
        corrigiu = False

        def rodada(content, vision, segurar, voz):
            """Uma chamada à IA. O texto aparece conforme chega — menos a linha de ferramenta.
            A linha @@fala do começo vai saindo à parte (evento "fala"): a voz começa antes de a resposta terminar.
            voz = {"txt": o que desta rodada já foi para a voz}."""
            buf, enviado, tipo, fim = "", 0, None, None
            fala_st = None if falar else False     # None = ainda não sei; True = falando; "feito"; False = sem fala no começo
            base = 0
            msgs = system + hist + [{"role": "user", "content": content}] + turnos + correcao
            for kind, data in llm.chat_stream(msgs, temperature=temp, vision=vision):
                if kind == "skip":
                    yield step("warn", "provedor pulado — " + data)
                elif kind == "start":
                    yield {"type": "start", **data}
                elif kind == "token":
                    buf += data
                    if segurar:
                        continue
                    if fala_st is None:
                        c = ferramentas_ia.comeca_fala(buf)
                        if c is None:
                            continue
                        fala_st = bool(c)
                    if fala_st is True:
                        fi = ferramentas_ia.fala_inicio(buf)
                        acabou = fi[1] < len(buf)
                        txt = fi[0] if acabou else fi[0].rstrip("@").rstrip()
                        if txt.startswith(voz["txt"]) and len(txt) > len(voz["txt"]):
                            delta = txt[len(voz["txt"]):]
                            novo = not voz["txt"]
                            voz["txt"] = txt
                            yield {"type": "fala", "text": delta, "novo": novo}
                        if not acabou:
                            continue
                        if voz["txt"]:
                            yield {"type": "fala", "text": "", "fim": True}     # a linha falada acabou: a voz não espera mais nada dela
                        fala_st, base = "feito", fi[1]
                    resto = buf[base:]
                    if tipo is None:
                        if not resto.strip():
                            continue
                        tipo = ferramentas_ia.comeca_chamada(resto) if usar_ferr else False
                        if tipo is None:
                            continue
                        if tipo is False:              # a tela começa no primeiro caractere de verdade
                            base += len(resto) - len(resto.lstrip())
                            resto = buf[base:]
                    if tipo is False:
                        ate = ferramentas_ia.corte(resto)
                        if ate > enviado:
                            yield {"type": "token", "text": resto[enviado:ate]}
                            enviado = ate
                elif kind == "done":
                    fim = data
            return fim, enviado

        atual, visao = content_now, bool(image_atts)
        pede = usar_ferr and intencao.pede_acao(user_message)
        final, escrita, fala = None, "", ""
        falou: list[str] = []          # o que já foi para a voz nesta resposta (no streaming)
        fala_tela = False
        while True:
            # pedido de ação ainda sem ferramenta usada: seguro o texto até saber se ela agiu mesmo
            segurar = pede and not acoes
            voz = {"txt": ""}
            try:
                final, enviado = yield from rodada(atual, visao, segurar, voz)
            except LLMError as e:
                # Nenhum provedor com visão conseguiu (antes de começar a responder): tenta só com o texto.
                if visao and chamadas == 0 and "interrompida" not in str(e) and "caiu" not in str(e):
                    yield step("warn", f"nenhum provedor com visão conseguiu ver as imagens ({str(e)[:100]}); "
                                       f"reenviando só o texto")
                    content_hist = full_text + (f"\n\n[O usuário anexou as imagens {names}, mas o modelo "
                                                "atual não consegue vê-las. Avise isso na resposta.]")
                    atual, visao = content_hist + extra + dyn_fim, False
                    continue
                raise
            chamadas += 1
            u = final.get("usage") or {}
            for k in uso:
                uso[k] += u.get(k) or 0
            em_cache += ((u.get("prompt_tokens_details") or {}).get("cached_tokens") or 0)
            texto = final["content"] or ""

            if voz["txt"]:
                falou.append(voz["txt"])
            call = ferramentas_ia.extrair(texto) if usar_ferr else None
            if call and len(acoes) < limite_ferr:
                if enviado:
                    yield {"type": "reset"}
                if falar and not voz["txt"]:
                    antes = ferramentas_ia.separa_fala(texto[:texto.find(call["bruto"])] if call["bruto"] in texto else "")[1]
                    if antes and not intencao.afirma_acao(antes):
                        falou.append(antes)
                        yield {"type": "fala", "text": antes, "novo": True}
                c = ferramentas_ia.canonico(call["nome"], call["args"], user_message)
                if not c:
                    res = {"ok": False, "resumo": "faltou o essencial no pedido da ferramenta (o que tocar, abrir ou pesquisar). "
                                                    "Pergunte ao Senhor o que exatamente ele quer."}
                    rotulo = call["nome"]
                else:
                    rotulo = c["label"]
                    yield step("info", f"🛠 ferramenta: {rotulo}", "Executando")
                    demorada = "Navegando no Tor" if c["tool"].startswith("tor_") else \
                        "Escrevendo o arquivo" if c["tool"] in ("arquivo", "arquivo_editar") else ""
                    if demorada:
                        # ações demoradas (rede Tor, escrever um arquivo): rodam à parte e o andamento aparece ao vivo
                        fila_ev: queue.Queue = queue.Queue()
                        caixa: dict = {}

                        def roda(c=c):
                            try:
                                caixa["res"] = executar(c, fila_ev.put)
                            except Exception as e:
                                caixa["res"] = {"ok": False, "resumo": f"erro interno ao executar ({type(e).__name__}: {e})"}

                        th = threading.Thread(target=roda, daemon=True)
                        th.start()
                        while th.is_alive() or not fila_ev.empty():
                            try:
                                ev = fila_ev.get(timeout=0.25)
                                st = step(ev.get("type", "info"), ev.get("msg", ""), demorada)
                                if ev.get("progresso"):
                                    st["progresso"] = ev["progresso"]
                                yield st
                            except queue.Empty:
                                pass
                        res = caixa["res"]
                    else:
                        try:
                            res = executar(c)
                        except Exception as e:
                            res = {"ok": False, "resumo": f"erro interno ao executar ({type(e).__name__}: {e})"}
                    rotulo = res.get("label") or rotulo
                for ev in res.get("events") or []:
                    yield step(ev.get("type", "info"), ev.get("msg", ""))
                yield step("ok" if res["ok"] else "err", ("feito de verdade: " if res["ok"] else "não deu certo: ") + rotulo)
                if res.get("payload"):
                    antes_imgs = payload_acao.get("tor_imgs") or []
                    payload_acao.update(res["payload"])
                    if antes_imgs and res["payload"].get("tor_imgs") is not None:
                        payload_acao["tor_imgs"] = (antes_imgs + res["payload"]["tor_imgs"])[-24:]
                    yield {"type": "acao", "result": res["payload"], "label": rotulo, "tool": call["nome"]}
                sources = sources or res.get("sources") or []
                images = images or res.get("images") or []
                acoes.append({"tool": call["nome"], "label": rotulo, "ok": bool(res["ok"])})
                turnos.append({"role": "assistant", "content": "@@" + call["nome"] + " " + json.dumps(call["args"], ensure_ascii=False)})
                turnos.append({"role": "user", "content": f"[RESULTADO da ferramenta {call['nome']}: {'OK' if res['ok'] else 'FALHA'}]\n"
                                                           + str(res.get("resumo") or "")[:res.get("resumo_max") or MAX_RESULTADO]})
                correcao.clear()
                continue

            escrita, fala = ferramentas_ia.separa_fala(texto)
            escrita = ferramentas_ia.limpa(escrita) if usar_ferr else escrita
            fala_tela = not escrita and bool(fala)       # papo curto: a fala é a própria resposta
            if fala_tela:
                escrita, fala = fala, ""
            # "já está tocando!" sem ter usado ferramenta nenhuma: não passa
            if pede and not acoes and intencao.afirma_acao(escrita):
                if not corrigiu:
                    corrigiu = True
                    yield step("warn", "a IA disse que fez, mas não usou nenhuma ferramenta — mandei fazer de verdade")
                    correcao[:] = [{"role": "assistant", "content": texto},
                                   {"role": "user", "content": "[AVISO da Athena] Você respondeu como se tivesse feito, mas não usou nenhuma "
                                    "ferramenta: NADA aconteceu. Se é para agir, responda agora SOMENTE com a linha @@ferramenta {…}. "
                                    "Se não dá para fazer, diga ao Senhor com sinceridade que não fez e por quê."}]
                    continue
                escrita += "\n\n> **Aviso da Athena:** nenhuma ação foi executada de verdade nesta resposta."
                fala = "Senhor, preciso ser sincera: eu não consegui executar isso de verdade."
                yield step("err", "a IA insistiu em dizer que fez sem fazer: avisei o Senhor na resposta")
            if not escrita:
                ult = acoes[-1] if acoes else None
                escrita = ("Feito, Senhor." if ult and ult["ok"] else "Não consegui, Senhor." if ult else
                           "Não consegui formular a resposta, Senhor. Pode repetir?")
            break
        elapsed = round(time.time() - t0, 2)
        reply = escrita

        generated = []
        hist_reply = reply
        if want_edit:
            reply, prompt, style = image_edit.extract(reply, user_message, mode)
            if mode == "evil":     # no Evil, o DeepSeek reescreve a instrução sem censura (se estiver configurado)
                novo, quem = modelos.escrever_prompt(self.llm, "editar", user_message, mode, anon, base=prompt)
                if novo and quem:
                    prompt = image_edit.trava(novo, style, pediu=not prompt.endswith(image_edit.TRAVA_GLOBAL.strip()))
                    yield step("info", f"instrução da edição escrita pelo {quem}")
            cab, _, b64 = edit_atts[0]["data_url"].partition(",")
            gen = image_edit.criar(base64.b64decode(b64), cab[5:].split(";")[0] or "image/png", style, prompt,
                                   pedido=user_message, modo=mode, anon=anon)
            generated.append(gen)
            hist_reply = reply + f"\n\n[a interface começou a editar a foto: estilo {gen['estilo_nome']} — {prompt}]"
            yield step("ok", f"editando a foto ({gen['width']}×{gen['height']}) no estilo {gen['estilo_nome']}: "
                             f"\"{prompt[:70]}{'…' if len(prompt) > 70 else ''}\"")
        if want_image:
            reply, gen = image_gen.extract(reply, user_message)
            if mode == "evil":
                novo, quem = modelos.escrever_prompt(self.llm, "gerar", user_message, mode, anon)
                if novo and quem:
                    gen = image_gen.build(novo, user_message)
                    yield step("info", f"descrição da imagem escrita pelo {quem}")
            generated.append(gen)
            hist_reply = reply + f"\n\n[imagem gerada pela interface: {gen['prompt']}]"
            yield step("ok", f"gerando imagem {gen['width']}×{gen['height']}: "
                             f"\"{gen['prompt'][:70]}{'…' if len(gen['prompt']) > 70 else ''}\"")

        hist.append({"role": "user", "content": content_hist})
        for m in turnos:   # o que ela fez fica na conversa (resultado encurtado, menos no modelo estrito)
            hist.append(m if estrito or m["role"] != "user" else {"role": "user", "content": m["content"][:MAX_RESULTADO_HIST]})
        # com a voz ligada, o histórico guarda a linha @@fala (o modelo continua no mesmo formato)
        if falar and fala and not generated:
            hist_reply = "@@fala " + fala + "\n\n" + hist_reply
        elif falar and fala_tela and not generated:
            hist_reply = "@@fala " + hist_reply
        hist.append({"role": "assistant", "content": hist_reply})
        if anon or estrito:
            if len(hist) > HIST_MAX_SEM_RESUMO and not estrito:
                del hist[:len(hist) - HIST_MAX_SEM_RESUMO]
        else:
            self._compactar(hist)

        if chamadas > 1 or em_cache:
            yield step("info", f"{chamadas} chamada(s) à IA nesta resposta" + (f" · {em_cache} tokens vieram do cache" if em_cache else ""))
        result = {
            "reply": reply,
            "fala": fala if (falar and not generated) else "",
            "falou": " ".join(falou) if falar else "",       # o que já foi falado enquanto a resposta chegava
            "acoes": acoes,
            "shell_commands": [m.strip() for m in SHELL_BLOCK_RE.findall(reply)],
            "images": [] if (map_data or payload_acao) else images,   # o mapa/ação não pode ser coberto pelas imagens da busca
            "generated": generated,
            "map": map_data,
            "sources": sources,
            "events": [],
            "meta": {
                "model": f"{final.get('provider')} · {final.get('model')}",
                "elapsed": elapsed,
                "prompt_tokens": uso["prompt_tokens"] or None,
                "completion_tokens": uso["completion_tokens"] or None,
                "total_tokens": uso["total_tokens"] or None,
                "cached_tokens": em_cache or None,
                "chamadas": chamadas,
                "history_len": len(hist),
                "anonimo": anon,
            },
        }
        for k, v in payload_acao.items():   # o que as ferramentas abriram (música, clima, site…)
            if result.get(k) in (None, [], ""):
                result[k] = v
        yield {"type": "done", "result": result}

    # ------------------------------------------------------------------ histórico enxuto
    def _compactar(self, hist: list) -> None:
        """Conversa comprida: as mensagens mais antigas viram um resumo curto (feito em segundo plano por um
        modelo pequeno). As últimas trocas continuam inteiras — a IA lembra do começo sem reler tudo a cada pedido."""
        if len(hist) <= COMPACTA_APOS or self._compactando:
            return
        n = COMPACTA_TIRA
        while n < len(hist) - 8 and not (hist[n]["role"] == "user" and not str(hist[n]["content"]).startswith("[RESULTADO")):
            n += 1
        velhas = list(hist[:n])
        self._compactando = True

        def trabalho():
            try:
                trecho = "\n".join(("Senhor: " if m["role"] == "user" else "Athena: ") + str(m["content"])[:500] for m in velhas)
                msgs = [{"role": "system", "content": RESUMO_SYS},
                        {"role": "user", "content": (f"Resumo até aqui:\n{self.resumo}\n\n" if self.resumo else "") +
                                                    "Trecho novo da conversa:\n" + trecho}]
                novo = (self.llm.auxiliar().chat(msgs, temperature=0.2)["content"] or "").strip()[:1600]
                if novo and hist is self.history and len(hist) >= n and all(a is b for a, b in zip(hist[:n], velhas)):
                    del hist[:n]
                    self.resumo = novo
            except Exception as e:
                print(f"[histórico] não consegui resumir agora ({type(e).__name__}: {str(e)[:120]})")
                # sem cota para resumir e a conversa enorme: corta o mais antigo para o pedido não crescer sem fim
                if hist is self.history and len(hist) > HIST_MAX_SEM_RESUMO and all(a is b for a, b in zip(hist[:n], velhas)):
                    del hist[:n]
            finally:
                self._compactando = False

        threading.Thread(target=trabalho, daemon=True).start()

    def ask(self, user_message: str, attachments: list[dict] | None = None,
            web: bool = False, mode: str = "bom", nota_memoria: str = "", anon: bool = False, llm=None,
            executar=None, falar: bool = False, contexto: list[str] | None = None,
            blocos: list[str] | None = None, max_ferramentas: int = 0) -> dict:
        """Versão sem streaming: roda o ask_stream inteiro e devolve o resultado."""
        events, result = [], None
        for ev in self.ask_stream(user_message, attachments, web, mode, nota_memoria, anon=anon, llm=llm,
                                  executar=executar, falar=falar, contexto=contexto,
                                  blocos=blocos, max_ferramentas=max_ferramentas):
            if ev["type"] == "step":
                events.append({"type": ev["level"], "msg": ev["msg"]})
            elif ev["type"] == "done":
                result = ev["result"]
        result["events"] = events
        return result
