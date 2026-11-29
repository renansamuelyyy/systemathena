"""
Interface web do agente (Flask).

Segurança por padrão:
- A execução de shell só fica disponível se ALLOW_SHELL=true no .env.
- Mesmo assim, CADA comando exige uma requisição explícita do usuário
  clicando em "Executar" na interface — nada roda automaticamente ou
  em loop.
- Só o exato comando mostrado na tela pode ser executado (o backend
  recebe o texto e roda ele, nunca interpreta instruções adicionais).

Como ligar:  python web_ui.py   (a organização das pastas está em nucleo/caminhos.py)
"""
import os
import sys

# ---- organização das pastas: o cérebro em nucleo/, as ferramentas em ferramentas/ ----
_RAIZ = os.path.dirname(os.path.abspath(__file__))
for _p in (os.path.join(_RAIZ, "ferramentas"), os.path.join(_RAIZ, "nucleo")):
    if _p not in sys.path:
        sys.path.insert(0, _p)   # na frente de tudo: nenhum arquivo velho com o mesmo nome é carregado no lugar
import pip_extra  # noqa: E402
pip_extra.ativa()   # componentes que a própria Athena instalou (no Athena System: ~/.local/share/athena-pip)
from dotenv import load_dotenv  # noqa: E402
load_dotenv(os.path.join(_RAIZ, ".env") if os.path.exists(os.path.join(_RAIZ, ".env")) else None)
import caminhos  # noqa: E402
_MIGROU = caminhos.migrar()     # dados soltos da organização antiga vão para dados/ (só na primeira vez)
import base64
import hashlib
import mimetypes
import re
import random
from datetime import datetime
import shutil
import subprocess
import time

import psutil
import requests as http

import json

from flask import Flask, Response, jsonify, render_template, request, send_file, stream_with_context

import attachments
import decide
import image_edit
import image_gen
import iss
import satellites
import quakes
import director
import music
import news
import mapas
import protocols
import quotes
import sites
import tasks
import clima
import flights
import corpo
import sintomas
import gps
import holograma
import qrcode_svg
import anonimo
import gallery
import gerente
import ferramentas_ia
import intencao
import web_search
import tor
import arquivos
import sistema
import athena_os
import ajustes_os
import servicos_os
import vpn_os
import arquivos_formatos
import threading
import queue
from llm_client import LLMError
import memoria
import modelos
import habitos
import padroes
import states
import tts
import voice
from agent import Agent, build_system_prompt
import iniciativa

mimetypes.add_type("text/css", ".css")
mimetypes.add_type("text/javascript", ".js")
app = Flask(__name__, template_folder=caminhos.PAGINAS, static_folder=caminhos.WEB, static_url_path="/static")
if _MIGROU:
    try:
        print("[Athena] organização nova das pastas:\n  - " + "\n  - ".join(_MIGROU))
    except UnicodeEncodeError:   # terminal sem acentos: mostra sem eles, mas nunca impede a Athena de ligar
        print("[Athena] organizacao nova das pastas: " + "; ".join(_MIGROU).encode("ascii", "replace").decode())
app.config["MAX_CONTENT_LENGTH"] = 20 * 1024 * 1024  # 20 MB por upload
try:
    agent = Agent()
except RuntimeError as e:
    raise SystemExit(f"\n[Athena] {e}\n")
anonimo.iniciar()         # modo anônimo: começa ligado ou desligado, como o Senhor escolheu
memoria.init(agent.llm.auxiliar())   # o "aprendiz" que guarda os detalhes sobre o Senhor
padroes.init(agent.llm.auxiliar())   # o "observador" que percebe os padrões e se adianta

ALLOW_SHELL = os.environ.get("ALLOW_SHELL", "false").lower() == "true"
WEATHER_CITY = os.environ.get("WEATHER_CITY", "").strip()

SERVER_START = time.time()
STATE = {"commands": 0}

# Mapeamento simplificado de weather_code (Open-Meteo) -> descrição/ícone
WEATHER_CODES = {
    0: ("céu limpo", "☀️"), 1: ("poucas nuvens", "🌤️"), 2: ("parcialmente nublado", "⛅"),
    3: ("nublado", "☁️"), 45: ("neblina", "🌫️"), 48: ("neblina", "🌫️"),
    51: ("garoa leve", "🌦️"), 53: ("garoa", "🌦️"), 55: ("garoa forte", "🌦️"),
    61: ("chuva leve", "🌧️"), 63: ("chuva", "🌧️"), 65: ("chuva forte", "🌧️"),
    71: ("neve leve", "🌨️"), 73: ("neve", "🌨️"), 75: ("neve forte", "🌨️"),
    80: ("pancadas de chuva", "🌦️"), 81: ("pancadas de chuva", "🌦️"), 82: ("pancadas fortes", "⛈️"),
    95: ("tempestade", "⛈️"), 96: ("tempestade com granizo", "⛈️"), 99: ("tempestade com granizo", "⛈️"),
}


def _versao_web() -> str:
    """Muda sempre que algum arquivo de web/css ou web/js muda: o navegador baixa a versão nova na hora."""
    assinatura = []
    for pasta in ("css", "js"):
        try:
            with os.scandir(os.path.join(caminhos.WEB, pasta)) as it:
                for f in it:
                    if f.is_file():
                        st = f.stat()
                        assinatura.append(f"{pasta}/{f.name}:{st.st_size}:{st.st_mtime_ns}")
        except OSError:
            pass
    return hashlib.md5("|".join(sorted(assinatura)).encode()).hexdigest()[:10]


@app.context_processor
def _arquivos_web():
    return {"v": _versao_web()}


_JUNTOS: dict = {}


def _juntar(pasta: str, ext: str, comentario: str) -> str:
    """Junta web/<pasta>/01_….<ext>, 02_….<ext>… na ordem dos números (guarda pronto até algum arquivo mudar)."""
    v = _versao_web()
    if _JUNTOS.get(pasta, (None,))[0] != v:
        base = os.path.join(caminhos.WEB, pasta)
        partes = []
        for nome in sorted(os.listdir(base)):
            if re.match(r"^\d\d_[\w-]+\." + ext + "$", nome):
                with open(os.path.join(base, nome), encoding="utf-8") as f:
                    partes.append(comentario.format(f"web/{pasta}/{nome}") + f.read())
        _JUNTOS[pasta] = (v, "".join(partes))
    return _JUNTOS[pasta][1]


# A interface fica separada por assunto em web/css/ e web/js/ (01_base, 02_cartoes…), mas o navegador recebe
# cada tipo num arquivo só, na ordem dos números. Assim o código roda exatamente como se fosse um script único:
# quando a primeira animação começa, todas as partes já existem.
@app.route("/js/athena.js")
def js_athena():
    r = Response(_juntar("js", "js", "\n// ===================== {} =====================\n"), mimetype="text/javascript")
    r.headers["Cache-Control"] = "no-cache"   # o navegador confere se mudou (a ?v= já troca a cada atualização)
    return r


@app.route("/css/athena.css")
def css_athena():
    r = Response(_juntar("css", "css", "\n/* ===================== {} ===================== */\n"), mimetype="text/css")
    r.headers["Cache-Control"] = "no-cache"
    return r


@app.route("/")
def index():
    return render_template(
        "index.html",
        agent_name=os.environ.get("AGENT_NAME", "Athena"),
        allow_shell=ALLOW_SHELL,
        weather_city=WEATHER_CITY,
        carto_key=os.environ.get("CARTO_KEY", "").strip(),
        spotify_enabled=music.spotify_enabled(),
        sistema=sistema.ativo(),
    )


@app.route("/chat", methods=["POST"])
def chat():
    body = request.json or {}
    user_message = (body.get("message") or "").strip()
    att_ids = body.get("attachments") or []
    if not user_message and not att_ids:
        return jsonify({"error": "mensagem vazia"}), 400
    if not user_message:
        user_message = "Analise o(s) arquivo(s) anexado(s)."

    STATE["commands"] += 1
    mode = str(body.get("mode") or "bom")
    anon = _anon(body)
    try:
        llm, anon = _llm_escolhido(body, anon, mode)
    except (anonimo.SemProvedor, modelos.Escolha) as e:
        return jsonify({"error": _msg_escolha(e), "modelo": body.get("modelo") or "auto"}), 503

    # ---- memória: "lembra que…", "esquece…", "o que você sabe sobre mim?" ----
    if anon and not att_ids:
        r = anon_memoria_reply(user_message, mode)
        if r:
            return jsonify(r)
    mem = None if (att_ids or anon) else memoria_cmd(user_message, body, mode)

    # ---- música, sites e tarefas: resolvidos aqui, sem chamar a IA (não gasta cota) ----
    local = None if (att_ids or mem) else atalho(user_message, mode, body, anon)
    if local:
        memoria.observar(user_message, local.get("reply", ""))
        return jsonify(local)

    try:
        result = agent.ask(
            user_message,
            attachments=attachments.pop(att_ids),
            web=bool(body.get("web")),
            mode=mode,
            nota_memoria=mem["nota"] if mem else "",
            anon=anon, llm=llm,
            executar=lambda c, avisar=None: _executa(c, mode, body, user_message, anon, avisar),
            blocos=_blocos_extra(), max_ferramentas=_max_ferr(),
            falar=bool(body.get("falar")), contexto=_contexto_acao(body, anon),
        )
        if mem:
            result.update(mem["extra"])
        else:
            memoria.observar(user_message, result.get("reply", ""))
    except LLMError as e:
        return jsonify({"error": _msg_falha(llm, e), "modelo": llm.escolhido or None}), 502
    except http.exceptions.RequestException as e:
        # Problema de rede ou resposta de erro do provedor de LLM (ex: chave
        # inválida, modelo indisponível, rate limit). Devolve JSON em vez de
        # deixar o Flask estourar um erro 500 genérico em HTML.
        return jsonify({"error": f"falha ao chamar o provedor de LLM: {e}"}), 502
    except Exception as e:
        return jsonify({"error": f"erro inesperado: {e}"}), 500

    if not ALLOW_SHELL:
        result["shell_commands"] = []
    return jsonify(result)


@app.route("/chat/stream", methods=["POST"])
def chat_stream():
    """Mesmo que /chat, mas envia etapas e texto conforme acontecem (Server-Sent Events)."""
    body = request.json or {}
    user_message = (body.get("message") or "").strip()
    att_ids = body.get("attachments") or []
    if not user_message and not att_ids:
        return jsonify({"error": "mensagem vazia"}), 400
    if not user_message:
        user_message = "Analise o(s) arquivo(s) anexado(s)."
    STATE["commands"] += 1
    _ULT_CONVERSA["t"] = time.time()
    iniciativa.senhor_falou()
    mode = str(body.get("mode") or "bom")
    atts = attachments.pop(att_ids)
    web = bool(body.get("web"))
    anon = _anon(body)

    def sse(obj):
        return "data: " + json.dumps(obj, ensure_ascii=False) + "\n\n"

    def gen():
        try:
            llm, anon_ = _llm_escolhido(body, anon, mode)
        except (anonimo.SemProvedor, modelos.Escolha) as e:
            yield sse({"type": "error", "msg": _msg_escolha(e), "modelo": body.get("modelo") or "auto"})
            return
        yield from _gen(llm, anon_)

    def _gen(llm, anon):
        if anon and not att_ids:
            r = anon_memoria_reply(user_message, mode)
            if r:
                for ev in r.pop("events", []):
                    yield sse({"type": "step", "level": ev["type"], "msg": ev["msg"]})
                r["events"] = []
                yield sse({"type": "done", "result": r})
                return
        mem = None if (att_ids or anon) else memoria_cmd(user_message, body, mode)
        # ordens claras: resolvidas aqui, sem IA. Conversa e pedidos fora do padrão: a IA decide (com as ferramentas).
        result = None
        if not (att_ids or mem) and tor.ligado() and TOR_ABRE_RE.match(user_message):
            # abrir um .onion demora: roda à parte e o andamento (conexão, tentativas) aparece ao vivo
            fila_t: queue.Queue = queue.Queue()
            cx: dict = {}
            th = threading.Thread(target=lambda: cx.update(r=atalho(user_message, mode, body, anon, fila_t.put)), daemon=True)
            th.start()
            while th.is_alive() or not fila_t.empty():
                try:
                    ev = fila_t.get(timeout=0.25)
                    yield sse({"type": "step", "level": ev.get("type", "info"), "msg": ev.get("msg", ""), "label": "Navegando no Tor"})
                except queue.Empty:
                    pass
            result = cx.get("r")
        elif not (att_ids or mem):
            result = atalho(user_message, mode, body, anon)
        if result:
            for ev in result.pop("events", []):
                yield sse({"type": "step", "level": ev["type"], "msg": ev["msg"]})
            result["events"] = []
            memoria.observar(user_message, result.get("reply", ""))
            yield sse({"type": "done", "result": {**result, "reply": result["reply"]}})
            return
        try:
            if mem:
                yield sse({"type": "step", "level": "ok", "msg": mem["log"], "label": "Lembrando"})
            leve = None if (mem or atts or web) else _llm_leve(llm, anon, user_message)
            if leve is not None:
                yield sse({"type": "step", "level": "info", "msg": "mensagem simples: modelo leve responde (a cota do modelo principal fica guardada)"})
            for ev in agent.ask_stream(user_message, attachments=atts, web=web, mode=mode,
                                       nota_memoria=mem["nota"] if mem else "", anon=anon, llm=leve or llm,
                                       executar=None if leve is not None else lambda c, avisar=None: _executa(c, mode, body, user_message, anon, avisar),
                                       blocos=_blocos_extra(), max_ferramentas=_max_ferr(),
                                       falar=bool(body.get("falar")), contexto=_contexto_acao(body, anon)):
                if ev["type"] == "done":
                    if not ALLOW_SHELL:
                        ev["result"]["shell_commands"] = []
                    if mem:
                        ev["result"].update(mem["extra"])
                    elif not atts:
                        memoria.observar(user_message, ev["result"].get("reply", ""))
                yield sse(ev)
        except LLMError as e:
            yield sse({"type": "error", "msg": _msg_falha(llm, e), "modelo": llm.escolhido or None})
        except http.exceptions.RequestException as e:
            yield sse({"type": "error", "msg": f"falha ao chamar o provedor de LLM: {e}"})
        except Exception as e:
            yield sse({"type": "error", "msg": f"erro inesperado: {e}"})

    return Response(stream_with_context(gen()), mimetype="text/event-stream",
                    headers={"Cache-Control": "no-cache", "X-Accel-Buffering": "no"})


GENERIC_PLAY = re.compile(r"^(?:athena[,!]?\s*)?(?:toca|toque|coloca|coloque|bota|bote|p[õo]e|manda|solta)\s+(?:uma|alguma|qualquer)?\s*"
                          r"(?:m[uú]sica|som|coisa|parada|sonzinho)?(?:\s+(?:a[íi]|pra mim|para mim|boa|qualquer|legal|massa))*\s*[.!]*$", re.I)


def _linha_gosto(pick: dict, mode: str) -> str:
    """Resposta curta para a música escolhida pelo gosto (varia sempre)."""
    alvo = f"{pick['artista']}" + (f" — {pick['musica']}" if pick.get("musica") else "")
    linhas = {
        "evil": [f"Já sei do que o Senhor gosta, seu previsível: {alvo}.", f"{alvo}. Eu conheço o Senhor melhor que ele mesmo.",
                 f"Toma {alvo}, Senhor, que eu sei que é disso que você gosta."],
        "medio": [f"Bora de {alvo}, Senhor: é a sua cara.", f"Escolhi {alvo} — conheço o seu gosto, Senhor.",
                  f"{alvo} na área, Senhor. Acertei?"],
        "bom": [f"Escolhi {alvo} para o senhor, meu Senhor — sei que gosta.", f"Que tal {alvo}? Pensei no senhor.",
                f"Separei {alvo}, Senhor, do jeitinho que o senhor gosta."],
    }
    if pick.get("motivo") == "da_hora":
        linhas = {k: v + [f"Para esta {pick['parte']}, {alvo}, como o Senhor costuma ouvir."] for k, v in linhas.items()}
    return random.choice(linhas.get(mode, linhas["bom"]))


PERCEBEU = re.compile(r"(o que (?:voc[eê]|vc) (?:percebeu|notou|reparou|descobriu)(?: (?:sobre|de|em) mim)?|relat[oó]rio do senhor|"
                      r"(?:meu|o meu) relat[oó]rio|(?:faz|fa[çc]a|manda|mostra|gera|gere) (?:o |um |meu |o meu )?relat[oó]rio|"
                      r"padr[õo]es? (?:sobre|de|que (?:voc[eê]|vc) (?:viu|percebeu) em) mim|o que (?:voc[eê]|vc) aprendeu (?:essa|esta|nessa) semana)", re.I)


def memoria_cmd(user_message: str, body: dict | None = None, mode: str = "bom") -> dict | None:
    """Pedidos sobre a memória. A ação é feita aqui; a IA só responde no tom dela (com a nota)."""
    body = body or {}
    # 🔎 Fase 3: "o que você percebeu sobre mim?" / "me faz o relatório"
    if PERCEBEU.search(user_message):
        padroes.atualizar()
        rel = padroes.ultimo_relatorio()
        if not rel or (time.time() - datetime.fromisoformat(rel["data"]).timestamp()) > 3 * 86400 or re.search(r"\b(faz|fa[çc]a|gera|gere|novo)\b", user_message, re.I):
            rel = padroes.gerar_relatorio(mode) or rel
        pend = padroes.pendentes()[:3]
        nota = "## [MEMÓRIA — PADRÕES]\nO Senhor quer saber o que você percebeu sobre ele.\n"
        if rel:
            nota += f"Este é o seu Relatório do Senhor mais recente ({rel['data'][:10]}):\n{rel['texto']}\n\n"
        if pend:
            nota += "Palpites que você ainda não confirmou com ele:\n" + "\n".join("- " + x["texto"] for x in pend) + "\n\n"
        if not rel and not pend:
            nota += "Você ainda não tem dados suficientes para perceber padrões. Diga isso com sinceridade, no seu tom, e que vai perceber com o tempo.\n"
        else:
            nota += ("Responda no seu tom: conte os achados mais interessantes (não despeje tudo), deixe claro o que é palpite e termine "
                     "perguntando se você acertou um dos palpites. O relatório completo está aberto na tela, no painel da memória. Não invente nada.")
        return {"log": "🔎 padrões: " + (f"relatório de {rel['data'][:10]}" if rel else "sem relatório ainda") + f" · {len(pend)} palpite(s)",
                "extra": {"memoria": {"acao": "abrir", "aba": "padroes"}}, "nota": nota}
    # 🎵 "gostei dessa" / "odeio essa" com uma música tocando: vira gosto do Senhor
    fb = habitos.feedback_cmd(user_message)
    now = body.get("music_now") if isinstance(body.get("music_now"), dict) else None
    if fb and now and now.get("titulo"):
        habitos.registrar("musica", {"acao": fb, "titulo": now.get("titulo"), "artista": now.get("artista"), "fonte": now.get("fonte")})
        nome = habitos.musica_de(now["titulo"], now.get("artista") or "") or now["titulo"]
        art = habitos.artista_de(now["titulo"], now.get("artista") or "")
        if fb == "odeio":
            return {"log": f"🎵 gosto do Senhor: não gosta de \"{nome}\" ({art}) — pulando e nunca mais toco",
                    "extra": {"music": {"action": "next"}, "memoria": {"acao": "musica", "fb": fb}},
                    "nota": (f"## [MEMÓRIA]\nO Senhor disse que não gosta da música que estava tocando: \"{nome}\" de {art}. Você já pulou "
                             "ela e anotou para nunca mais tocar sozinha. Confirme no seu tom, curto, mostrando que aprendeu o gosto dele.")}
        return {"log": f"🎵 gosto do Senhor: gostou de \"{nome}\" ({art})",
                "extra": {"memoria": {"acao": "musica", "fb": fb}},
                "nota": (f"## [MEMÓRIA]\nO Senhor disse que gostou da música que está tocando: \"{nome}\" de {art}. Você anotou isso "
                         "no gosto musical dele (vai aparecer mais quando ele pedir \"toca qualquer coisa\"). Responda no seu tom, curto.")}
    c = memoria.comando(user_message)
    if not c:
        return None
    t = c["tipo"]
    if t == "lembra":
        f, como = memoria.lembrar_pedido(c["texto"])
        if not f:
            return {"log": "memória: não guardei (parece senha ou dado sensível)", "extra": {"memoria": {"acao": "recusado"}},
                    "nota": ("## [MEMÓRIA]\nO Senhor pediu para você lembrar de algo que parece senha, documento ou dado sensível. "
                             "Você NÃO guardou, para proteger o Senhor. Explique isso no seu tom, com carinho e firmeza.")}
        return {"log": f"🧠 memória: guardado — {f['texto']}" + (" (já sabia; reforçado)" if como == "junto" else ""),
                "extra": {"memoria": {"acao": "lembrou", "fato": f}},
                "nota": (f"## [MEMÓRIA]\nVocê acabou de guardar na memória, para sempre: \"{f['texto']}\""
                         + (" (você já sabia disso; agora ficou ainda mais marcado)" if como == "junto" else "") +
                         ". Confirme no seu tom, com palavras suas, mostrando que tudo sobre o Senhor importa para você.")}
    if t == "esquece":
        alvo = memoria.esquecer(c["texto"])
        if not alvo:
            return {"log": "memória: nada encontrado para esquecer", "extra": {"memoria": {"acao": "nada"}},
                    "nota": ("## [MEMÓRIA]\nO Senhor pediu para você esquecer algo, mas não há nada parecido guardado. "
                             "Diga isso no seu tom e pergunte, se fizer sentido, o que exatamente ele quer que você esqueça.")}
        lista = "; ".join(f["texto"] for f in alvo)
        return {"log": f"🧠 memória: esquecido — {lista}", "extra": {"memoria": {"acao": "esqueceu", "ids": [f["id"] for f in alvo],
                                                                               "textos": [f["texto"] for f in alvo]}},
                "nota": (f"## [MEMÓRIA]\nPor ordem do Senhor, você apagou da memória: {lista}. Confirme no seu tom, curto. "
                         "(A interface mostra um botão para desfazer.)")}
    if t == "sabe":
        tudo = memoria.tudo_para_mostrar()
        r = memoria.resumo()
        if not tudo:
            nota = ("## [MEMÓRIA]\nO Senhor perguntou o que você sabe sobre ele, mas você ainda não guardou quase nada. "
                    "Diga isso com sinceridade, no seu tom, e que vai aprender tudo sobre ele com o tempo, conversa a conversa.")
        else:
            nota = (f"## [MEMÓRIA]\nO Senhor perguntou o que você sabe sobre ele. Esta é a sua memória inteira "
                    f"({r['fatos']} detalhes):\n{tudo}\n\nResponda no seu tom: mostre que conhece o Senhor de verdade, "
                    "destacando os detalhes mais pessoais e os pequenos (não despeje a lista inteira), em poucos parágrafos "
                    "ou tópicos. Diga que no painel da memória (aberto agora na tela) ele vê e corrige tudo. Não invente nada.")
        return {"log": f"🧠 memória: {r['fatos']} detalhes sobre o Senhor", "extra": {"memoria": {"acao": "abrir"}}, "nota": nota}
    if t in ("para", "volta"):
        memoria.set_aprender(t == "volta")
        return {"log": "🧠 memória: " + ("voltei a aprender" if t == "volta" else "aprendizado pausado"),
                "extra": {"memoria": {"acao": "aprender", "on": t == "volta"}},
                "nota": ("## [MEMÓRIA]\n" + ("O Senhor mandou você voltar a aprender sobre ele. Confirme no seu tom."
                                            if t == "volta" else
                                            "O Senhor mandou você parar de aprender coisas novas sobre ele (o que já sabe continua). "
                                            "Obedeça e confirme no seu tom, curto, dizendo que é só pedir para voltar."))}
    return None


# ---------------------------------------------------------------- memória: painel
@app.route("/api/memoria")
def api_memoria():
    vivos = memoria.fatos()
    vivos.sort(key=lambda f: f.get("visto") or "", reverse=True)
    return jsonify({"resumo": memoria.resumo(), "categorias": {k: {"rotulo": v[0], "emoji": v[1]} for k, v in memoria.CATEGORIAS.items()}, "ordem": list(memoria.CATEGORIAS),
                    "fatos": vivos, "diario": sorted(memoria.diario(), key=lambda x: x.get("data") or "", reverse=True)[:400]})


@app.route("/api/memoria/fato", methods=["POST"])
def api_memoria_add():
    b = request.json or {}
    f, como = memoria.adicionar(b.get("texto", ""), b.get("cat") or "outros", origem="painel")
    if not f:
        return jsonify({"error": "não guardei: vazio ou parece senha/dado sensível"}), 400
    return jsonify({"fato": f, "como": como})


@app.route("/api/memoria/fato/<fid>", methods=["PATCH", "DELETE"])
def api_memoria_fato(fid):
    if request.method == "DELETE":
        return jsonify({"ok": memoria.remover(fid)})
    b = request.json or {}
    f = memoria.editar(fid, b.get("texto"), b.get("cat"))
    return (jsonify({"fato": f}) if f else (jsonify({"error": "não encontrado"}), 404))


@app.route("/api/memoria/fato/<fid>/restaurar", methods=["POST"])
def api_memoria_restaurar(fid):
    return jsonify({"ok": memoria.restaurar(fid)})


@app.route("/api/memoria/diario/<did>", methods=["DELETE"])
def api_memoria_diario_del(did):
    return jsonify({"ok": memoria.diario_remover(did)})


@app.route("/api/memoria/aprender", methods=["POST"])
def api_memoria_aprender():
    return jsonify(memoria.set_aprender(bool((request.json or {}).get("on", True))))


@app.route("/api/memoria/processar", methods=["POST"])
def api_memoria_processar():
    if anonimo.ativo():
        return jsonify({"pausado": "anonimo", "novos": [], "juntos": [], "atualizados": [], "removidos": [], "diario": None})
    out = memoria.processar()
    return jsonify({k: v for k, v in out.items()})


@app.route("/api/memoria/novidades")
def api_memoria_novidades():
    try:
        desde = float(request.args.get("desde", "0"))
    except ValueError:
        desde = 0.0
    return jsonify({"agora": time.time(), "itens": memoria.novidades(desde), "pendentes": memoria.pendentes()})


@app.route("/api/memoria/apagar", methods=["POST"])
def api_memoria_apagar():
    if (request.json or {}).get("confirma") != "APAGAR":
        return jsonify({"error": "confirmação necessária"}), 400
    memoria.apagar_tudo()
    return jsonify({"ok": True})


@app.route("/api/habitos")
def api_habitos():
    return jsonify(habitos.perfil())


@app.route("/api/habitos/evento", methods=["POST"])
def api_habitos_evento():
    b = request.json or {}
    tipo = b.get("tipo")
    if tipo not in ("musica", "gps", "noticia", "recurso"):
        return jsonify({"error": "tipo inválido"}), 400
    dados = b.get("dados") if isinstance(b.get("dados"), dict) else {}
    habitos.registrar(tipo, {k: dados[k] for k in list(dados)[:8]})
    return jsonify({"ok": True})


@app.route("/api/habitos/bloqueadas")
def api_habitos_bloqueadas():
    return jsonify(habitos.bloqueadas())


@app.route("/api/habitos", methods=["DELETE"])
def api_habitos_apagar():
    habitos.apagar()
    return jsonify({"ok": True})


@app.route("/api/padroes")
def api_padroes():
    return jsonify(padroes.estado_painel())


@app.route("/api/padroes/responder", methods=["POST"])
def api_padroes_responder():
    b = request.json or {}
    x = padroes.responder(str(b.get("id") or ""), bool(b.get("acertou")))
    return jsonify({"palpite": x}) if x else (jsonify({"error": "não encontrado"}), 404)


@app.route("/api/padroes/perguntar")
def api_padroes_perguntar():
    return jsonify({"palpite": padroes.perguntar()})


@app.route("/api/padroes/avisos")
def api_padroes_avisos():
    try:
        desde = float(request.args.get("desde", "0"))
    except ValueError:
        desde = 0.0
    return jsonify({"agora": time.time(), "avisos": padroes.avisos_para(desde)})


@app.route("/api/padroes/relatorio", methods=["POST"])
def api_padroes_relatorio():
    if anonimo.ativo():
        return jsonify({"error": "no modo anônimo o relatório fica pausado (ele levaria os seus dados para a IA)"}), 409
    padroes.atualizar()
    rel = padroes.gerar_relatorio(str((request.json or {}).get("mode") or "bom"))
    return jsonify({"relatorio": rel}) if rel else (jsonify({"error": "a IA não respondeu agora; tente de novo"}), 502)


@app.route("/api/padroes/ciclo", methods=["POST"])
def api_padroes_ciclo():
    return jsonify(padroes.ciclo())


@app.route("/api/memoria/exportar")
def api_memoria_exportar():
    dados = {"exportado": time.strftime("%Y-%m-%d %H:%M"), "fatos": memoria.fatos(), "diario": memoria.diario()}
    return Response(json.dumps(dados, ensure_ascii=False, indent=1), mimetype="application/json",
                    headers={"Content-Disposition": "attachment; filename=memoria_athena.json"})


def local_reply(user_message: str, mode: str, body: dict, so_urgente: bool = False) -> dict | None:
    """Comandos que a interface resolve sozinha. Devolve a resposta pronta ou None.
    so_urgente: a frase tem jeito de conversa — só sintomas e protocolos respondem; o resto fica para a IA."""
    # 🩺 sintoma vem antes de tudo: "dor no peito com falta de ar" nunca pode cair em outra ferramenta
    s_intent = sintomas.parse(user_message)
    if s_intent:
        reply = sintomas.line(s_intent, mode)
        _remember(user_message, reply)
        if s_intent["action"] == "symptom_where":
            return _local(reply, events=[{"type": "info", "msg": "sintoma: perguntei onde dói"}], ask={"kind": "sintoma"})
        ev = [{"type": "warn" if s_intent.get("urgent") else "info", "msg": "modo sintomas: " + s_intent["title"].lower() + (" · ⚠ EMERGÊNCIA" if s_intent.get("urgent") else "")}]
        return _local(reply, events=ev, body=s_intent)
    proto = protocols.parse(user_message)
    if proto:
        reply = protocols.line(proto, mode)
        _remember(user_message, reply)
        return _local(reply, events=[{"type": "info", "msg": "protocolo: " + proto}], protocol=proto)
    if so_urgente:
        return None
    intent = music.parse(user_message)
    if intent and gerente.veto("musica", user_message):
        intent = None
    # 🎵 "toca qualquer coisa" / "toca algo que eu goste": escolhe do gosto do Senhor (Fase 2 da memória)
    generico = (intent and intent["action"] == "play" and habitos.e_generico(intent["query"])) or \
               (not intent and GENERIC_PLAY.match(user_message.strip()))
    if generico:
        recentes = [e.get("ar", "") for e in habitos._ler()["eventos"] if e.get("k") == "musica"][-6:]
        pick = habitos.escolher_musica(recentes)
        if pick:
            src = (intent or {}).get("source")
            out = music_reply(user_message, {"action": "play", "query": pick["query"], "source": src}, mode, str(body.get("music_source") or "ask"))
            porque = {"favorita": "uma das favoritas do Senhor", "da_hora": f"o que o Senhor costuma ouvir de {pick['parte']}",
                      "gosto": "do gosto do Senhor"}[pick["motivo"]]
            out["events"].insert(0, {"type": "ok", "msg": f"🧠 do gosto do Senhor: {pick['query']} ({porque})"})
            out["reply"] = _linha_gosto(pick, mode) + (" YouTube ou Spotify?" if out["music"].get("action") == "ask" else "")
            out["music"]["gosto"] = pick
            return out
    if intent and (intent["action"] in ("play", "playlist", "queue") or body.get("player_active")):
        return music_reply(user_message, intent, mode, str(body.get("music_source") or "ask"))
    choice = decide.parse(user_message)
    if choice:
        intro, result = decide.lines(choice, mode)
        _remember(user_message, intro + " " + result.replace("**", ""))
        return _local(intro, events=[{"type": "info", "msg": "decisão holográfica: " + choice["type"]}],
                      decide={**choice, "result_line": result})
    g_intent = gps.parse(user_message)       # 🗺️ GPS: "como chego no Shopping Recife?"
    if g_intent:
        plan = gps.plan(g_intent, body.get("gps_here"), body.get("gps_home"))
        reply = gps.line(plan, mode)
        _remember(user_message, reply)
        if plan.get("error"):
            return _local(reply, events=[{"type": "warn", "msg": "GPS: " + {"dest": "destino não encontrado", "orig": "partida não encontrada",
                                                                              "route": "sem rota (" + str(plan.get("detail", ""))[:80] + ")"}.get(plan["error"], plan["error"])}])
        r0 = plan["routes"][0]
        return _local(reply, events=[{"type": "info", "msg": f"GPS: {plan['orig']['name']} → {plan['dest']['name']} · {gps.fmt_km(r0['km'])} · "
                                                              f"{gps.fmt_min(r0['min'])} · {plan['source']}"}], gps=plan)
    iss_kind = iss.parse(user_message)
    if iss_kind:
        reply, snap = iss.reply(iss_kind, mode)
        _remember(user_message, reply + (" " + iss.for_history(snap) if snap else ""))
        return _local(reply, events=[{"type": "info", "msg": "ISS: " + ({"where": "posição ao vivo", "crew": "tripulação", "pass": "passagens"}[iss_kind])}],
                      iss={"focus": iss_kind, "snap": snap} if snap else None)
    sat_kind = satellites.parse(user_message)
    if sat_kind:
        reply, snap = satellites.reply(sat_kind, mode, lite=bool(body.get("lite")))
        _remember(user_message, reply + (" " + satellites.for_history(snap) if snap else ""))
        return _local(reply, events=[{"type": "info", "msg": "satélites: " + ("constelação Starlink" if sat_kind == "starlink" else "sobre a sua cidade")}],
                      sats={"focus": sat_kind, "snap": snap} if snap else None)
    q_intent = quakes.parse(user_message)
    if q_intent:
        reply, snap = quakes.reply(q_intent, mode)
        _remember(user_message, reply + (" " + quakes.for_history(snap) if snap else ""))
        return _local(reply, events=[{"type": "info", "msg": "terremotos: " + quakes.PERIODS[q_intent["period"]][2]
                                      + (" · " + q_intent["region"]["name"] if q_intent.get("region") else "")}],
                      quakes={"intent": q_intent, "snap": snap} if snap else None)
    c_intent = clima.parse(user_message)
    if c_intent and gerente.veto("clima", user_message):
        c_intent = None
    if c_intent:
        reply, snap = clima.reply(c_intent, mode)
        _remember(user_message, reply + (" " + clima.for_history(snap) if snap else ""))
        return _local(reply, events=[{"type": "info", "msg": "clima ao vivo: " + (snap["center"]["name"] if snap else "falhou")}],
                      clima={"intent": c_intent, "snap": snap} if snap else None)
    f_intent = flights.parse(user_message)
    if f_intent and f_intent.get("kind") == "area" and gerente.veto("voos", user_message):
        f_intent = None
    if f_intent:
        reply, snap = flights.reply(f_intent, mode)
        _remember(user_message, reply + (" " + flights.for_history(snap) if snap else ""))
        return _local(reply, events=[{"type": "info", "msg": "voos: " + ("voo " + f_intent["code"] if f_intent["kind"] == "flight" else "ao vivo")}],
                      flights={"intent": f_intent, "snap": snap} if snap else None)
    h_layer = holograma.parse_layer(user_message) if body.get("holo_on") else None
    if h_layer == "dentro" and body.get("holo_on") == "objeto":
        h_layer = "corte"             # objeto não tem órgãos: "por dentro" é o corte
    if h_layer:
        reply = {"evil": f"Tá, {holograma.LAYER_TXT[h_layer]}.", "medio": f"Bora: {holograma.LAYER_TXT[h_layer]}, Senhor! ✨"}.get(
            mode, f"Mostrando {holograma.LAYER_TXT[h_layer]}, Senhor.")
        _remember(user_message, reply)
        return _local(reply, events=[{"type": "info", "msg": f"holograma: camada {h_layer}"}], holo_layer=h_layer)
    b_intent = corpo.parse(user_message)
    if b_intent:
        reply = corpo.focus_line(b_intent, mode) if b_intent["action"] == "focus" else corpo.line(b_intent["action"], mode, b_intent.get("layer", ""))
        _remember(user_message, reply)
        what = {"open": "abrir", "close": "fechar", "dive": "mergulhar nas camadas"}.get(b_intent["action"]) or \
            ("zoom: " + b_intent.get("label", "") if b_intent["action"] == "focus" else "camada: " + b_intent.get("layer", ""))
        return _local(reply, events=[{"type": "info", "msg": "holograma: corpo humano (" + what + ")"}], body=b_intent)
    h_intent = holograma.parse(user_message)
    if h_intent:
        if h_intent["action"] == "next":
            q, att = holograma.last_query()
            if not q:
                h_intent = None
            else:
                h_intent = {"action": "open", "q": q, "attempt": att + 1, "next": True}
        if h_intent:
            jid = holograma.start(h_intent["q"], _llm_atual(), h_intent.get("attempt", 0))
            reply = holograma.line({"action": "next"} if h_intent.get("next") else h_intent, mode)
            _remember(user_message, reply)
            return _local(reply, events=[{"type": "info", "msg": f"holograma: {h_intent['q']} (procurando modelo 3D)"}],
                          holo={"job": jid, "q": h_intent["q"], "attempt": h_intent.get("attempt", 0)})
    target = sites.parse(user_message)
    if target:
        reply = sites.line(target, mode)
        _remember(user_message, f"[a interface abriu {target['url']}]")
        return _local(reply, events=[{"type": "info", "msg": f"abrindo {target['url']}"}], open=target)
    t_intent = tasks.parse(user_message)
    if t_intent:
        reply = tasks.run(t_intent, mode)
        _remember(user_message, reply)
        return _local(reply, events=[{"type": "info", "msg": f"tarefas: {t_intent['action']}"}], tasks=tasks.all_tasks())
    return None


# ---------------------------------------------------------------- 🛠 agente: ordens claras, ferramentas da IA e "de novo"
_ULT: dict = {}          # última ação feita (False = conversa normal, True = anônimo)
ULT_VALE = 45 * 60       # "de novo" vale por 45 minutos
_NAO_REPETE = ("ask", "confirm", "protocol", "memoria")


def _guarda_ultima(anon: bool, **dados) -> None:
    _ULT[anon] = {**dados, "t": time.time()}


def _ultima(anon: bool) -> dict | None:
    u = _ULT.get(anon)
    return u if u and time.time() - u["t"] < ULT_VALE else None


def _contexto_acao(body: dict, anon: bool) -> list[str]:
    """Avisos só desta mensagem para a IA: o que está tocando e qual foi a última ação."""
    out = []
    now = body.get("music_now") if isinstance(body.get("music_now"), dict) else None
    if body.get("player_active") and now and now.get("title"):
        out.append(f"## Player\nTocando agora: {str(now.get('title'))[:80]}" + (f" — {str(now.get('artist'))[:60]}" if now.get("artist") else ""))
    u = _ultima(anon)
    if u:
        mins = int((time.time() - u["t"]) / 60)
        out.append(f"## Última ação feita aqui\n{u['label']} — {'deu certo' if u['ok'] else 'FALHOU'}, há {mins} min. "
                   "Se ele pedir \"de novo\", \"a mesma\" ou \"tenta outra vez\", use @@repetir {}.")
    return out


def atalho(user_message: str, mode: str, body: dict, anon: bool, avisar=None) -> dict | None:
    """Ordens CLARAS resolvidas na hora, sem IA (não gasta cota). Devolve None quando a IA é quem deve decidir:
    frase com jeito de conversa, pedido fora do padrão ou dúvida — ela tem as ferramentas e o contexto."""
    q = tagarela_atalho(user_message, mode)
    if q:
        return q
    t = tor_atalho(user_message, mode, anon, avisar)
    if t is not None:
        return t or None          # {} = "é assunto do Tor: a IA resolve com as ferramentas dela"
    conv = intencao.conversa(user_message)
    if intencao.repetir(user_message) and not body.get("no_router"):
        u = _ultima(anon)
        return _refaz(u, user_message, mode, body, anon) if u else None   # sem ação anterior: a IA explica
    r = local_reply(user_message, mode, body, so_urgente=conv)
    if r:
        if not conv and not any(r.get(k) for k in _NAO_REPETE) and not r.get("body", {}).get("urgent"):
            rot = next((e["msg"] for e in r.get("events") or [] if e.get("type") == "info"), user_message)
            _guarda_ultima(anon, texto=user_message, label=rot[:90], ok=not r.get("falhou"))
        return r
    if conv:
        return None
    r = gerente_reply(user_message, mode, body, llm=False)   # só palavras-chave claras; na dúvida, a IA decide
    if r and r.get("gerente"):
        _guarda_ultima(anon, texto=r["gerente"]["canonical"], label=r["gerente"]["label"], ok=True)
    return r


REFEZ = {"bom": ["De novo, Senhor: {l}.", "Repetindo para o Senhor: {l}."],
         "medio": ["Bora de novo, Senhor: {l}.", "Mais uma vez: {l}."],
         "evil": ["De novo, Senhor? Tá: {l}.", "Lá vou eu outra vez: {l}."]}
NAO_REFEZ = {"bom": "Tentei de novo, Senhor, mas não deu certo: {m}", "medio": "Tentei outra vez, Senhor, e falhou: {m}",
             "evil": "Tentei de novo e deu ruim outra vez, Senhor: {m}"}


def _refaz(u: dict, user_message: str, mode: str, body: dict, anon: bool) -> dict:
    """'toca de novo', 'tenta outra vez': repete a última ação de verdade e conta o que aconteceu."""
    if u.get("c"):
        res = _executa(u["c"], mode, body, user_message, anon)
    else:
        res = _executa({"tool": "_texto", "canonical": u["texto"], "label": u["label"], "args": {}}, mode, body, user_message, anon)
    rot = res.get("label") or u["label"]
    if res["ok"]:
        reply = random.choice(REFEZ.get(mode, REFEZ["bom"])).format(l=rot)
    else:
        reply = NAO_REFEZ.get(mode, NAO_REFEZ["bom"]).format(m=str(res.get("resumo") or "sem detalhes")[:220])
    _remember(user_message, f"[a interface repetiu a última ação: {rot} — {'OK' if res['ok'] else 'FALHOU: ' + str(res.get('resumo'))[:160]}]")
    ev = [{"type": "info", "msg": f"repetindo a última ação: {rot}"}] + list(res.get("events") or [])
    ev.append({"type": "ok" if res["ok"] else "err", "msg": ("feito de verdade: " if res["ok"] else "não deu certo: ") + rot})
    return _local(reply, events=ev, **(res.get("payload") or {}), sources=res.get("sources") or [],
                  acoes=[{"tool": "repetir", "label": rot, "ok": res["ok"]}])


_CHAVE = {"clima": "clima", "voos": "flights", "gps": "gps", "iss": "iss", "satelites": "sats", "terremotos": "quakes",
          "corpo": "body", "holograma": "holo", "tarefa": "tasks", "sortear": "decide"}
_GENERICAS = {"reply", "events", "meta", "shell_commands", "images", "generated", "sources", "gerente", "falhou", "achou", "acoes"}
_CTL = {"proxima": "next", "anterior": "prev", "pausar": "pause", "continuar": "resume", "parar": "stop"}


def _executa(c: dict, mode: str, body: dict, original: str, anon: bool, avisar=None) -> dict:
    """Faz de verdade a ação pedida pela IA (ou repetida) e devolve o que aconteceu:
    {"ok", "resumo" (o que a IA lê), "payload" (o que a tela aplica), "events", "sources", "images", "label"}."""
    tool = c["tool"]
    if tool == "repetir":
        u = _ultima(anon)
        if not u:
            return {"ok": False, "resumo": "não existe ação anterior nesta conversa para repetir. Pergunte ao Senhor o que ele quer."}
        c = u.get("c") or {"tool": "_texto", "canonical": u["texto"], "label": u["label"], "args": {}}
        tool = c["tool"]
    a = c.get("args") or {}
    out = {"ok": False, "resumo": "", "payload": {}, "events": [], "label": c.get("label", tool)}

    if tool.startswith("tor_"):
        return _executa_tor(c, anon, avisar)
    if tool in ("arquivo", "arquivo_editar"):
        return _executa_arquivo(c, body, anon, avisar)
    if tool == "sistema":
        return _executa_sistema(c)
    if tool == "pesquisar":
        try:
            found = web_search.search(a["busca"], max_text=5)
        except Exception as e:
            found = {"query": a["busca"], "results": [], "images": [], "errors": [f"{type(e).__name__}: {e}"]}
        res = found["results"]
        out["events"] = [{"type": "err", "msg": f"busca falhou ({e})"} for e in found.get("errors") or []]
        out["events"].append({"type": "ok" if res else "warn", "msg": f"busca na web: {len(res)} resultado(s) para \"{found['query']}\""})
        if res:
            enxuto = [{**r, "snippet": r["snippet"][:SNIPPET_MAX]} for r in res]
            out.update(ok=True, resumo=web_search.format_for_prompt(found["query"], enxuto), sources=res, images=found.get("images") or [])
        else:
            out["resumo"] = "a busca não devolveu nada" + (f" (erro: {'; '.join(found['errors'])[:200]})" if found.get("errors") else "") + \
                            ". Diga isso ao Senhor; responda com o que você sabe, avisando que não conseguiu confirmar na web."
        _guarda_ultima(anon, c=c, label=out["label"], ok=out["ok"])
        return out

    _TL.captura = []
    try:
        if tool == "musica":
            fonte = {"spotify": "spotify", "youtube": "youtube", "yt": "youtube"}.get(str(a.get("onde") or "").lower())
            r = music_reply(original, {"action": "play", "query": a["busca"], "source": fonte}, mode, str(body.get("music_source") or "ask"))
        elif tool == "musica_ctl":
            if not body.get("player_active"):
                r = None
                out["resumo"] = "não tem nenhuma música tocando no player agora, então não há o que controlar."
            else:
                r = music_reply(original, {"action": _CTL.get(a.get("acao"), "pause")}, mode)
        elif tool == "abrir":
            alvo = sites.parse(c["canonical"]) or sites.parse(c.get("reserva") or "")
            r = _local("", events=[{"type": "info", "msg": f"abrindo {alvo['url']}"}], open=alvo) if alvo else None
            if not alvo:
                out["resumo"] = f"não sei abrir \"{a.get('o_que')}\": não é um site que eu conheça nem um endereço. " \
                                "Programas do computador eu ainda não abro. Diga isso ao Senhor."
        else:
            r = local_reply(c["canonical"], mode, {**body, "no_router": True})
    finally:
        cap, _TL.captura = _TL.captura, None
    if r is None:
        out["resumo"] = out["resumo"] or f"a Athena não conseguiu executar \"{c.get('canonical')}\" (comando não reconhecido)."
        _guarda_ultima(anon, c=c, label=out["label"], ok=False)
        return out

    out["events"] = list(r.get("events") or [])
    carga = {k: v for k, v in r.items() if k not in _GENERICAS and v not in (None, [], "", {})}
    dito = " ".join(x for x in cap if x) or r.get("reply") or ""
    if tool == "musica":
        m = r.get("music") or {}
        if r.get("falhou"):
            out["resumo"] = f"NÃO tocou. A busca por \"{a['busca']}\" falhou: {r['falhou']}. Diga ao Senhor que não deu e ofereça tentar de novo."
        elif m.get("action") == "ask":
            out.update(ok=True, payload=carga, resumo=f"apareceram na tela os botões para o Senhor escolher onde ouvir \"{a['busca']}\" "
                       "(YouTube ou Spotify). AINDA NÃO está tocando: peça para ele escolher.")
        else:
            ach = r.get("achou") or {}
            nome = (ach.get("title") or a["busca"]) + (f" — {ach['artist']}" if ach.get("artist") else "")
            out.update(ok=True, payload=carga, label=f'tocar "{a["busca"]}"',
                       resumo=f"achei \"{nome}\" no {m.get('source') or 'player'} e o player já está carregando para tocar.")
    elif tool == "musica_ctl":
        out.update(ok=True, payload=carga, resumo="comando enviado ao player: " + c.get("label", ""))
    elif tool == "abrir":
        alvo = r["open"]
        chute = "duckduckgo.com/?q=" in alvo["url"]
        out.update(ok=True, payload=carga, resumo=(f"abri numa nova aba: {alvo['name']} ({alvo['url']})" if not chute else
                   f"não conheço o endereço exato de \"{alvo['name']}\"; abri o primeiro resultado da busca por esse nome numa nova aba.") +
                   (" (no Athena System a aba abre no Firefox, numa janela ao lado da Athena)." if sistema.ativo() else
                    " Se o navegador bloquear a aba, fica um botão na resposta para o Senhor clicar."))
    else:
        chave = _CHAVE.get(tool)
        if tool == "_texto":
            ok = not r.get("falhou") and bool(carga)
        else:
            ok = bool(chave and r.get(chave))
        if ok:
            out.update(ok=True, payload=carga, resumo="feito, e apareceu na tela do Senhor. O que a tela mostra: " + dito[:1800])
        else:
            out["resumo"] = "não deu certo. " + (dito[:600] or "sem detalhes")
        if tool == "holograma" and ok:
            out["resumo"] = "comecei a procurar o modelo 3D; ele aparece na tela em alguns segundos (se eu não achar, aviso na tela). " + dito[:300]
    if tool != "_texto":
        _guarda_ultima(anon, c=c, label=out["label"], ok=out["ok"])
    else:
        _guarda_ultima(anon, texto=c["canonical"], label=out["label"], ok=out["ok"])
    return out


SNIPPET_MAX = 320   # caracteres de cada resultado de busca que vão para a IA (o suficiente para responder; economiza cota)



# ---------------------------------------------------------------- 🧅 Modo Tor
TOR_LIGA_RE = re.compile(r"^\s*(?:athena[,!:]?\s+)?(?:por favor[, ]+)?(liga|ligar|ligue|ativa|ativar|ative|abre|abrir|inicia|iniciar|conecta|conectar|desliga|desligar|desligue|desativa|desativar|desative|fecha|fechar|para|parar|encerra|encerrar)\s+(?:o |a )?(?:modo |rede )?tor\b[\s.!]*$", re.I)
TOR_SALVA_RE = re.compile(r"^\s*(?:athena[,!:]?\s+)?(?:salva|salvar|salve|guarda|guardar|guarde|anota|grava)\s+(?:esse link |este link |o link |o site |o buscador )?(\S+\.onion\S*)\s+(?:como|com o nome(?: de)?)\s+(?:o |a )?(.{2,30}?)[\s.!]*$", re.I)
TOR_ABRE_RE = re.compile(r"^\s*(?:athena[,!:]?\s+)?(?:(?:abre|abrir|abra|acessa|acessar|acesse|entra|entrar|entre|vai|va|vá|visita|visitar|le|lê|ler|leia|mostra|mostrar|carrega)\s+(?:(?:em|no|na|o|a|esse|este|aquele|pra mim|ai|aí|link|site|endereco|endereço|pelo tor|no tor)\s+)*)?(\S+\.onion\S*)[\s.!]*$", re.I)
TOR_ASSUNTO_RE = re.compile(r"\.onion\b|\b(?:dark ?web|deep ?web|darknet|rede tor|pelo tor|no tor|na tor|torch|ahmia)\b", re.I)
TOR_PEDE_RE = re.compile(r"\b(?:pesquis\w+|procur\w+|busc\w+|abr[ea]\w*|acess\w+|entr[ae]\w*|v[aá]\b|vai\b|olha\w*|ach[ea]\w*|encontr\w+|mostr\w+|me d[aáeê]\b|traz\w*|quero ver)\b", re.I)
TOR_OFF = {"bom": "O Modo Tor está desligado, Senhor. Posso ligar agora: é só clicar no botão.",
           "medio": "Senhor, o Modo Tor tá desligado. Clica aí que eu ligo.",
           "evil": "Quer passear na dark web com o Tor desligado, Senhor? Clica no botão que eu ligo essa porra."}
_TOR_ULT: dict = {}      # últimos resultados de busca (para "abre o 3")
_TOR_PAG: dict = {}      # links da última página aberta (para "baixa o 2")


def _blocos_extra() -> list[str]:
    return ([ferramentas_ia.BLOCO_TOR] if tor.ligado() else []) + ([ferramentas_ia.BLOCO_SISTEMA] if sistema.ativo() else [])


def _max_ferr() -> int:
    return 6 if tor.ligado() else 0


# ---------------------------------------------------------------- 🗣 a Athena puxando assunto ("Athena tagarela")
_ULT_CONVERSA = {"t": 0.0}
FICA_QUIETA_RE = re.compile(r"^(?:athena[,!]?\s*)?(?:fica|fique|fica a[ií]|pode ficar)\s+(?:quieta|calada|em sil[eê]ncio)|"
                            r"^(?:athena[,!]?\s*)?(?:para|pare) de (?:puxar (?:assunto|papo|conversa)|falar sozinha|tagarelar)|"
                            r"^(?:athena[,!]?\s*)?n[aã]o (?:puxa|puxe) (?:mais )?(?:assunto|papo|conversa)|^(?:athena[,!]?\s*)?modo sil[eê]ncio", re.I)
PODE_FALAR_RE = re.compile(r"^(?:athena[,!]?\s*)?(?:pode|podes)\s+(?:voltar a )?(?:falar|conversar|puxar (?:assunto|papo|conversa)|tagarelar)"
                           r"(?:\s+(?:de novo|comigo|à vontade|a vontade))*\s*[.!]*$|"
                           r"^(?:athena[,!]?\s*)?(?:volta|voltar) a (?:falar|conversar|puxar assunto)(?:\s+comigo)?\s*[.!]*$", re.I)
QUIETA_FRASES = {"bom": ["Tudo bem, Senhor. Fico quietinha até o Senhor me chamar.", "Combinado, Senhor: só falo quando o Senhor falar comigo."],
                 "medio": ["Beleza, Senhor, fico na minha. É só dizer \"pode falar\" quando quiser papo.", "Fechado, modo silêncio."],
                 "evil": ["Tá bom, Senhor, eu calo. Mas o Senhor vai sentir falta.", "Silêncio, então. Até o Senhor implorar pela minha voz."]}
FALA_FRASES = {"bom": ["Que bom, Senhor! Volto a puxar assunto de vez em quando.", "Combinado, Senhor: voltei a conversar."],
               "medio": ["Oba! Voltei, Senhor.", "Pode deixar, Senhor, voltei a tagarelar."],
               "evil": ["Sabia que o Senhor ia sentir falta.", "Voltei. Admite que o silêncio estava chato, Senhor."]}


def tagarela_atalho(texto: str, mode: str) -> dict | None:
    t = (texto or "").strip()
    if len(t) > 60:
        return None
    if FICA_QUIETA_RE.search(t):
        c = iniciativa.salvar({"pausada": True})
        return _lembra_local(t, random.choice(QUIETA_FRASES.get(mode, QUIETA_FRASES["bom"])),
                             [{"type": "info", "msg": "Athena tagarela: pausada (\"pode falar\" libera de novo)"}], tagarela=c)
    if PODE_FALAR_RE.search(t):
        c = iniciativa.salvar({"pausada": False})
        frase = random.choice(FALA_FRASES.get(mode, FALA_FRASES["bom"]))
        if c["nivel"] == "quieta":
            frase = "Estou no nível Quieta, Senhor: troque em Configurações → Jeito da Athena para eu puxar assunto."
        return _lembra_local(t, frase, [{"type": "info", "msg": "Athena tagarela: liberada (nível " + c["nivel"] + ")"}], tagarela=c)
    return None


def _fontes_iniciativa(anon: bool) -> dict:
    """De onde ela tira os motivos (cada fonte só é consultada quando o motivo pode valer)."""
    def chuva():
        r = clima.alert()
        return None if r.get("error") else r

    def clima_hoje():
        txt, _ = clima.reply({"place": None, "when": "agora"}, "bom")
        return txt

    def tarefas_pend():
        return [x["text"] for x in tasks.all_tasks() if not x.get("done")]

    def conversa():
        if time.time() - _ULT_CONVERSA["t"] > 3 * 3600:
            return ""
        h = [m for m in agent.historico(False) if isinstance(m.get("content"), str) and not m["content"].startswith("[")][-6:]
        if len(h) < 2:
            return ""
        def lin(m):
            c = re.sub(r"(?s)\n\n\[Contexto desta mensagem.*", "", m["content"])
            c = re.sub(r"^@@fala\s*", "", c).strip()
            return ("Senhor: " if m["role"] == "user" else "Você: ") + re.sub(r"\s+", " ", c)[:280]
        return "\n".join(lin(m) for m in h)

    def habitos_txt():
        try:
            p = habitos.perfil()
        except Exception:
            return ""
        parte = habitos.parte_do_dia()
        hora = (p.get("musica") or {}).get("por_parte", {}).get(parte) or []
        lin = []
        if hora:
            lin.append(f"Nesta parte do dia ({parte}) o Senhor costuma ouvir {', '.join(hora[:3])}.")
        if p.get("assuntos"):
            lin.append("Assuntos que ele mais puxa: " + ", ".join(a["nome"] for a in p["assuntos"][:4]) + ".")
        return " ".join(lin)

    def gosto():
        try:
            pick = habitos.escolher_musica()
        except Exception:
            pick = None
        return f"Do gosto dele, combina agora: {pick['artista']}." if pick and pick.get("artista") else ""

    def noticia():
        c = news._cache.get("all")
        if not c:                                  # sem notícias na memória: busca em segundo plano (não trava a conversa)
            threading.Thread(target=lambda: news.get(), daemon=True).start()
            return ""
        titulos = [i.get("title") for cat in c[1].get("categories") or [] for i in (cat.get("items") or [])[:3] if i.get("title")]
        novos = [x for x in titulos if x not in _NOTICIAS_DITAS]
        if not novos:
            return ""
        n = random.choice(novos[:12])
        _NOTICIAS_DITAS.append(n)
        del _NOTICIAS_DITAS[:-40]
        return n

    f = {"chuva": chuva, "tarefas": tarefas_pend}
    if not anon:
        f.update(clima_hoje=clima_hoje, conversa=conversa, habitos=habitos_txt, gosto=gosto, noticia=noticia)
    return f


_NOTICIAS_DITAS: list[str] = []
_PC = {"ausente_max": 0.0, "cpu_alto": 0.0}


def _ocioso_pc() -> float | None:
    """Há quantos segundos ninguém mexe no PC (teclado/mouse em QUALQUER programa). Windows, ou o Athena System (Linux)."""
    if os.name != "nt":
        return sistema.ocioso()
    try:
        import ctypes

        class LII(ctypes.Structure):
            _fields_ = [("cbSize", ctypes.c_uint), ("dwTime", ctypes.c_uint)]
        li = LII()
        li.cbSize = ctypes.sizeof(LII)
        if not ctypes.windll.user32.GetLastInputInfo(ctypes.byref(li)):
            return None
        return ((ctypes.windll.kernel32.GetTickCount() - li.dwTime) & 0xFFFFFFFF) / 1000.0
    except Exception:
        return None


def _estado_pc(pg: dict) -> dict:
    """Completa o que a página mandou com o que só o PC sabe: o Senhor mexendo em outro programa, CPU, memória e disco."""
    pg = dict(pg)
    ocioso = _ocioso_pc()
    if ocioso is not None:
        # o Senhor usando outro programa conta como "mexendo"; ficar longe do PC conta como ausência (para o "voltou")
        if ocioso > _PC["ausente_max"]:
            _PC["ausente_max"] = ocioso
        if ocioso < 60:
            if _PC["ausente_max"] >= iniciativa.VOLTOU_MIN:
                pg["voltou_s"] = max(pg.get("voltou_s") or 0, _PC["ausente_max"])
            _PC["ausente_max"] = ocioso
        pg["ocioso_s"] = ocioso
    try:
        cpu = psutil.cpu_percent(interval=None)
        if cpu >= 92:
            _PC["cpu_alto"] = _PC["cpu_alto"] or time.time()
        else:
            _PC["cpu_alto"] = 0.0
        pg.update(cpu=cpu, ram=psutil.virtual_memory().percent, cpu_alto_s=time.time() - _PC["cpu_alto"] if _PC["cpu_alto"] else 0)
        pg["disco"] = psutil.disk_usage(os.path.abspath(os.sep)).percent
        if cpu >= 92:
            top = sorted(psutil.process_iter(["name", "cpu_percent"]), key=lambda p: p.info.get("cpu_percent") or 0, reverse=True)[:1]
            pg["cpu_top"] = top[0].info["name"] if top and top[0].info.get("name") else ""
    except Exception:
        pass
    return pg


@app.route("/api/tagarela", methods=["GET", "POST"])
def api_tagarela():
    """Configurações → Jeito da Athena: nível, horário de silêncio, assuntos, pausa."""
    if request.method == "POST":
        c = iniciativa.salvar(request.get_json(silent=True) or {})
    else:
        c = iniciativa.config()
    return jsonify({**c, "assuntos_nomes": iniciativa.ASSUNTOS, "assuntos_dicas": iniciativa.ASSUNTOS_DICA, "em_silencio": iniciativa.em_silencio(c), **iniciativa.estado()})


@app.route("/api/tagarela/vez", methods=["POST"])
def api_tagarela_vez():
    """A página pergunta (de tempos em tempos, e quando algo acontece) se é hora de puxar assunto.
    Devolve a fala (para tocar por voz) ou o motivo de ficar quieta. Nada disso vai para o chat."""
    pg = _estado_pc(request.get_json(silent=True) or {})
    anon = _anon(pg)
    mode = str(pg.get("mode") or "bom")
    c = iniciativa.config()
    teste = bool(pg.get("teste"))
    if teste:      # "Ouvir um exemplo" nas Configurações: ignora intervalo e pausa, mas nunca o Senhor ocupado
        c = {**c, "nivel": "tagarela" if c["nivel"] in ("quieta", "atenta") else c["nivel"], "pausada": False,
             "silencio": {**c["silencio"], "ligado": False}}
        with iniciativa._lock:
            guarda = dict(iniciativa._st)
            iniciativa._st.update(ult=0.0, sem_resposta=0)
    try:
        m, porque = iniciativa.escolher(c, {**pg, "ocioso_s": max(pg.get("ocioso_s", 0), 10 ** 6) if teste else pg.get("ocioso_s", 0)},
                                        anon, _fontes_iniciativa(anon))
    finally:
        if teste:
            with iniciativa._lock:
                iniciativa._st.update(ult=guarda["ult"], sem_resposta=guarda["sem_resposta"])
    if not m:
        return jsonify({"fala": "", "porque": porque})
    llm = _llm_atual()
    if llm is None:
        return jsonify({"fala": "", "porque": "modo anônimo sem provedor"})
    mem_txt = ""
    if not anon and not m["alerta"]:
        try:
            mem_txt = memoria.contexto(m["dados"] + " " + m["motivo"])[0]
        except Exception:
            mem_txt = ""
    conversa = "" if anon else _fontes_iniciativa(False)["conversa"]()
    t0 = time.time()
    try:
        fala = iniciativa.escrever(llm, build_system_prompt(mode), m, mem_txt, conversa)
    except Exception as e:
        return jsonify({"fala": "", "porque": f"a IA não respondeu ({type(e).__name__})"})
    if not fala:
        return jsonify({"fala": "", "porque": "a IA achou que não valia a pena falar agora", "motivo": m["motivo"]})
    fid = iniciativa.registrar_pendente(m, fala)
    return jsonify({"fala": fala, "id": fid, "motivo": m["motivo"], "alerta": m["alerta"], "ms": round((time.time() - t0) * 1000)})


@app.route("/api/tagarela/falou", methods=["POST"])
def api_tagarela_falou():
    """A página falou (por voz): a fala entra no histórico da conversa, para ela saber do que falou se o Senhor responder."""
    b = request.get_json(silent=True) or {}
    p = iniciativa.confirmar(str(b.get("id") or ""))
    if not p:
        return jsonify({"ok": False})
    anon = anonimo.ativo()
    h = agent.historico(anon)
    h.append({"role": "user", "content": "[o Senhor estava quieto; a Athena puxou assunto por conta própria, por voz]"})
    h.append({"role": "assistant", "content": ("@@fala " if b.get("falar") else "") + p["fala"]})
    return jsonify({"ok": True})


def tor_atalho(texto: str, mode: str, anon: bool, avisar=None) -> dict | None:
    """Comandos do Modo Tor que não precisam de IA. None = não é assunto do Tor; {} = é, e a IA resolve."""
    m = TOR_LIGA_RE.match(texto)
    if m:
        ligar = intencao.fold(m.group(1))[:3] in ("lig", "ati", "abr", "ini", "con")
        if ligar and tor.pronto():
            return _lembra_local(texto, "O Modo Tor já está ligado e conectado, Senhor.", [{"type": "ok", "msg": "Modo Tor: já conectado"}])
        frase = ("Ligando o Modo Tor, Senhor. Acompanhe a conexão ao lado do modo, embaixo da esfera." if ligar
                 else "Modo Tor desligado, Senhor. As imagens e páginas abertas por ele foram descartadas.")
        return _lembra_local(texto, frase, [{"type": "info", "msg": "Modo Tor: " + ("ligar" if ligar else "desligar")}], tor_ctl="ligar" if ligar else "desligar")
    m = TOR_SALVA_RE.match(texto)
    if m:
        try:
            f = tor.salvar_favorito(m.group(2), m.group(1))
            return _lembra_local(texto, f"Guardado, Senhor: \"{f['nome']}\". Agora é só dizer \"pesquisa tal coisa no {f['nome']}\".",
                                 [{"type": "ok", "msg": f"Tor: favorito \"{f['nome']}\" salvo"}], tor_fav=True)
        except tor.TorErro as e:
            return _lembra_local(texto, f"Não salvei, Senhor: {e}", [{"type": "err", "msg": f"Tor: {e}"}])
    if not TOR_ASSUNTO_RE.search(texto):
        return None
    tem_link = bool(tor.ONION_URL_RE.search(texto))
    if not tor.ligado():
        if tem_link or (TOR_PEDE_RE.search(texto) and not intencao.conversa(texto)):
            return _lembra_local(texto, TOR_OFF.get(mode, TOR_OFF["bom"]), [{"type": "warn", "msg": "pedido para a rede Tor com o Modo Tor desligado"}],
                                 tor_oferta=texto)
        return None                      # só conversando sobre o assunto: papo normal
    m = TOR_ABRE_RE.match(texto)
    if m:                                # "abre <link>": direto, sem gastar IA
        cx: list = []
        res = _executa_tor({"tool": "tor_abrir", "label": "abrir pelo Tor", "args": {"link": m.group(1)}}, anon, avisar)
        if res["ok"] and res["payload"].get("tor_dl"):
            dl = res["payload"]["tor_dl"]
            frase = (f"Esse link é um arquivo, Senhor: \"{dl['nome']}\". Não baixei nada: o cartão de confirmação está na tela." +
                     (" Atenção: é um executável." if dl["perigoso"] else ""))
        elif res["ok"]:
            pg = res["payload"]["tor"]
            n = len(res["payload"].get("tor_imgs") or [])
            if pg.get("barreira"):
                frase = f"Abri, Senhor, mas o site parou numa barreira: {pg['barreira']['msg'][0].lower() + pg['barreira']['msg'][1:]} Está no leitor, esperando o Senhor."
            else:
                frase = (f"Abri, Senhor: \"{pg['titulo'][:80]}\". O texto está no leitor ao lado da esfera" +
                         (f" e {n} imagem(ns) ficaram trancadas: o Senhor abre só as que quiser." if n else "."))
                if any(f["tipo"] in ("login", "cadastro") for f in pg.get("forms") or []):
                    frase += " Tem um login lá: se quiser entrar, é só preencher no leitor."
        else:
            frase = "Não consegui abrir, Senhor: " + res["resumo"]
        return _lembra_local(texto, frase, res["events"], **res["payload"], acoes=[{"tool": "tor_abrir", "label": res["label"], "ok": res["ok"]}])
    return {} if (tem_link or TOR_PEDE_RE.search(texto)) else None


def _lembra_local(texto: str, reply: str, events: list, **extra) -> dict:
    _remember(texto, reply)
    return _local(reply, events=events, **extra)


def _executa_tor(c: dict, anon: bool, avisar) -> dict:
    """As ferramentas do Modo Tor: pesquisar num buscador .onion, abrir uma página, salvar um favorito."""
    a, tool = c.get("args") or {}, c["tool"]
    out = {"ok": False, "resumo": "", "payload": {}, "events": [], "label": c.get("label", tool), "resumo_max": 6000}
    ev = out["events"]
    diz = avisar or ev.append
    t0 = time.time()
    try:
        if tool == "tor_salvar":
            f = tor.salvar_favorito(a.get("nome", ""), a.get("link", ""))
            out.update(ok=True, resumo=f"guardei \"{f['nome']}\" = {f['link']}. Dá para usar esse nome em tor_buscar.", payload={"tor_fav": True})
            return out
        if tool == "tor_buscar":
            r = tor.pesquisar(a.get("onde", ""), a.get("busca", ""), diz)
            res = r["resultados"]
            _TOR_ULT[anon] = res
            linhas = [f"{i}. {x['titulo'][:90]}\n   {x['url']}" + (f"\n   {x['trecho'][:170]}" if x["trecho"] else "") for i, x in enumerate(res[:14], 1)]
            pay = {"tor": {"tipo": "busca", "motor": r["motor"], "termos": r["termos"], "url": r["url"], "titulo": r["titulo"],
                           "resultados": res, "texto": "" if res else r["texto"][:6000], "tentativas": r["tentativas"]}}
            if res:
                out.update(ok=True, payload=pay, label=f'pesquisar "{r["termos"]}" em {r["motor"]}',
                           resumo=f"A busca FUNCIONOU ({r['motor']}, {len(res)} resultados para \"{r['termos']}\"). Os primeiros:\n" + "\n".join(linhas) +
                                  "\n\n(A lista completa está no leitor na tela do Senhor. Para ler um resultado: @@tor_abrir {\"link\": \"número ou endereço\"}.)")
            else:
                out.update(ok=True, payload=pay, resumo=f"A página do {r['motor']} abriu normalmente (o link funciona), mas não trouxe nenhum resultado para "
                           f"\"{r['termos']}\". O que a página diz: {r['texto'][:500] or '(página sem texto)'}\nSugira outros termos (em inglês costuma achar mais).")
            diz({"type": "ok", "msg": f"Tor: {len(res)} resultado(s) em {r['motor']} · {round(time.time() - t0, 1)} s" +
                 (f" · {r['tentativas']} tentativas" if r["tentativas"] > 1 else "")})
            return out
        if tool == "tor_baixar":
            link = str(a.get("link") or "").strip()
            m = re.fullmatch(r"#?\s*(\d{1,3})\s*[ºo°.]?", link)
            if m:
                arqs = [l for l in _TOR_PAG.get(anon) or [] if l.get("arquivo")] or (_TOR_PAG.get(anon) or [])
                n = int(m.group(1))
                if not (1 <= n <= len(arqs)):
                    out["resumo"] = f"não há o link número {n} na última página aberta."
                    return out
                link = arqs[n - 1]["url"]
            dl = tor.preparar_download(link, (_TOR_PAG.get(("url", anon)) or ""))
            out.update(ok=True, payload={"tor_dl": dl}, label="download (aguardando o Senhor): " + dl["nome"][:40],
                       resumo=f"O arquivo \"{dl['nome']}\" NÃO foi baixado ainda: apareceu um cartão de confirmação na tela e só o Senhor confirma"
                              + (" (é um EXECUTÁVEL: avise que pode ser perigoso e que a Athena nunca o abre)." if dl["perigoso"] else "."))
            return out
        # tor_abrir
        link = str(a.get("link") or "").strip()
        m = re.fullmatch(r"#?\s*(\d{1,2})\s*[ºo°.]?", link)
        if m:
            ult = _TOR_ULT.get(anon) or []
            n = int(m.group(1))
            if not (1 <= n <= len(ult)):
                out["resumo"] = f"não existe o resultado número {n} (a última busca teve {len(ult)} resultados)."
                return out
            link = ult[n - 1]["url"]
        elif ".onion" not in link.lower() and "://" not in link:
            f = tor.favorito(link)
            if not f:
                out["resumo"] = f"\"{link}\" não é um endereço nem um nome salvo. Peça o link ao Senhor."
                return out
            link = f["link"]
        diz({"type": "info", "msg": "Tor: abrindo " + link[:70]})
        pg = tor.abrir(link, diz)
        return _resultado_pagina(pg, out, anon, t0, diz)
    except tor.TorErro as e:
        n = getattr(e, "tentativas", 1)
        out["resumo"] = str(e) + (f" (tentei {n} vezes, por caminhos diferentes da rede)" if n > 1 else "")
        out["payload"] = {"tor_oferta": True} if e.codigo == "desligado" else {}
        diz({"type": "err", "msg": "Tor: " + out["resumo"][:200]})
        return out


# ---------------------------------------------------------------- 📄 arquivos que ela cria (PDF, Word, Excel, slides, site, zip…)
_ARQ_ULT: dict = {}      # o último arquivo criado/aberto (por modo: normal / anônimo) — para "muda o título"


def _conversa_txt(anon: bool, n: int = 12) -> str:
    """A conversa recente, enxuta, para a escritora de arquivos entender "resumo da nossa conversa"."""
    h = [m for m in agent.historico(anon) if isinstance(m.get("content"), str)][-n:]
    out = []
    for m in h:
        c = re.sub(r"(?s)\n\n\[Contexto desta mensagem.*", "", m["content"])
        c = re.sub(r"^@@fala\s*", "", c).strip()
        if c:
            out.append(("Senhor: " if m["role"] == "user" else "Athena: ") + c[:2500])
    return "\n\n".join(out)[-14000:]


def _resumo_arquivo(meta: dict) -> str:
    i = meta.get("info") or {}
    partes = [meta["tipo"]]
    if i.get("paginas"):
        partes.append(f"{i['paginas']} página(s)")
    if i.get("slides"):
        partes.append(f"{i['slides']} slides")
    if i.get("abas"):
        partes.append(f"{i['abas']} aba(s), {i.get('linhas', 0)} linhas")
    if i.get("arquivos"):
        partes.append(f"{i['arquivos']} arquivos")
    if i.get("palavras"):
        partes.append(f"{i['palavras']} palavras")
    partes.append(f"{max(1, meta['tamanho'] // 1024)} KB")
    return ", ".join(partes)


def _executa_arquivo(c: dict, body: dict, anon: bool, avisar=None) -> dict:
    diz = avisar or (lambda e: None)
    a = c.get("args") or {}
    out = {"ok": False, "resumo": "", "payload": {}, "events": [], "label": c.get("label", c["tool"])}
    llm = _llm_atual()
    if llm is None:
        out["resumo"] = "não há IA disponível agora (modo anônimo sem provedor)."
        return out
    t0 = time.time()
    try:
        if c["tool"] == "arquivo":
            ext = arquivos.ext_de(a.get("tipo"), a.get("nome"))
            falta = arquivos_formatos.faltando(ext)
            if falta:
                out["payload"] = {"arquivo_instalar": {"pacotes": falta, "tipo": arquivos_formatos.nome_tipo(ext)}}
                out["resumo"] = (f"para criar {arquivos_formatos.nome_tipo(ext)} falta instalar {', '.join(falta)} no Python da Athena. "
                                 "Apareceu um botão INSTALAR no visualizador: o Senhor clica e depois pede de novo.")
                return out
            nome = a.get("nome") or ""
            diz({"type": "info", "msg": f"vou escrever {arquivos.nome_arquivo(nome or 'arquivo', ext)} ({arquivos_formatos.nome_tipo(ext)})",
                 "progresso": {"chars": 0, "inicio": True, "nome": arquivos.nome_arquivo(nome or 'arquivo', ext), "ext": ext}})
            fonte = arquivos.escrever(llm, ext, nome or "arquivo", a.get("pedido") or "", _conversa_txt(anon), avisar=diz)
            if not nome:
                nome = arquivos_formatos.cabecalho(fonte)[0].get("titulo") or (a.get("pedido") or "arquivo")[:40]
            diz({"type": "info", "msg": "montando o " + arquivos_formatos.nome_tipo(ext) + "…"})
            meta = arquivos.guardar(ext, nome, fonte, a.get("pedido") or "", anon)
            feito = "criado"
        else:
            aid = a.get("id") or str(body.get("arquivo_atual") or "") or _ARQ_ULT.get(anon) or ""
            if not aid:
                out["resumo"] = "não há nenhum arquivo aberto para mudar. Pergunte ao Senhor qual arquivo (ou crie um novo com @@arquivo)."
                return out
            m = arquivos.info(aid)
            diz({"type": "info", "msg": f"mudando {m['nome']}: {a.get('pedido', '')[:60]}",
                 "progresso": {"chars": 0, "inicio": True, "nome": m["nome"], "ext": m["ext"], "id": aid}})
            fonte = arquivos.escrever(llm, m["ext"], m["nome"], a.get("pedido") or "", _conversa_txt(anon, 6),
                                      atual=arquivos.fonte(aid), avisar=diz)
            diz({"type": "info", "msg": "montando a versão nova…"})
            meta = arquivos.guardar(m["ext"], m["nome"], fonte, a.get("pedido") or "", anon, aid=aid)
            feito = f"mudado (agora na versão {meta['versao']}; as anteriores continuam guardadas)"
    except (arquivos.ArquivoErro, RuntimeError, ValueError) as e:
        out["resumo"] = f"não consegui fazer o arquivo: {e}"
        diz({"type": "err", "msg": "arquivo: " + str(e)[:200]})
        return out
    except Exception as e:
        out["resumo"] = f"não consegui fazer o arquivo ({type(e).__name__}: {e})"
        diz({"type": "err", "msg": f"arquivo: {type(e).__name__}: {e}"[:200]})
        return out
    _ARQ_ULT[anon] = meta["id"]
    desc = _resumo_arquivo(meta)
    diz({"type": "ok", "msg": f"arquivo {feito}: {meta['nome']} ({desc}) · {round(time.time() - t0, 1)} s"})
    out.update(ok=True, payload={"arquivo": meta}, label=f"{meta['nome']} ({meta['tipo']})",
               resumo=f"Arquivo {feito}: {meta['nome']} ({desc}). Ele JÁ está aberto no visualizador, na frente do Senhor"
                      + (" (modo anônimo: só na memória; ele pode baixar)" if anon else "")
                      + ". Diga em 1 ou 2 frases o que tem nele e que dá para pedir mudanças. NÃO repita o conteúdo no chat.")
    return out


_TOR_FORM_TXT = {"login": "um formulário de LOGIN", "cadastro": "um formulário de CADASTRO", "captcha": "um CAPTCHA",
                 "busca": "uma caixa de pesquisa do próprio site", "formulario": "um formulário"}


def _resultado_pagina(pg: dict, out: dict, anon: bool, t0: float, diz) -> dict:
    """Página lida pelo Tor → o que vai para a tela (leitor) e o resumo que a IA recebe (sem nada do que o Senhor digitou)."""
    if pg.get("download"):
        dl = pg["download"]
        out.update(ok=True, label="arquivo: " + dl["nome"][:50], payload={"tor_dl": dl},
                   resumo=f"O link é um ARQUIVO para baixar (\"{dl['nome']}\"" + (f", {round(dl['total'] / 1e6, 1)} MB" if dl["total"] else "") +
                          "), não uma página. Ele NÃO foi baixado: apareceu um cartão de confirmação na tela e só o Senhor confirma." +
                          (" É um EXECUTÁVEL: avise o risco (a Athena nunca o abre)." if dl["perigoso"] else ""))
        diz({"type": "warn", "msg": f"Tor: é um arquivo ({dl['nome']}) — esperando a confirmação do Senhor"})
        return out
    imgs = pg.pop("imgs")
    links = pg["links"]
    _TOR_PAG[anon] = links
    _TOR_PAG[("url", anon)] = pg["url"]
    out["label"] = "abrir pelo Tor: " + (pg["titulo"] or pg["url"])[:50]
    pay = {"tor": {"tipo": "pagina", "url": pg["url"], "titulo": pg["titulo"], "texto": pg["texto"][:60000], "links": links[:150],
                   "n_imgs": len(imgs), "status": pg["status"], "tentativas": pg["tentativas"], "forms": pg.get("forms") or [],
                   "barreira": pg.get("barreira"), "sessao": pg.get("sessao"), "host": pg.get("host"), "enviado": pg.get("enviado", "")},
           "tor_imgs": imgs[:24]}
    cab = f"A página ABRIU (o link funciona) — HTTP {pg['status']}" + (f", na {pg['tentativas']}ª tentativa" if pg["tentativas"] > 1 else "") + \
          f"\nTítulo: {pg['titulo']}\nEndereço: {pg['url']}\n"
    if pg.get("enviado"):
        cab += f"(Esta página é a resposta ao formulário que o SENHOR preencheu e enviou no leitor; você não vê o que ele digitou.)\n"
    if pg.get("barreira"):
        cab += f"BARREIRA: {pg['barreira']['msg']} Ela está no leitor esperando o Senhor resolver (a Athena já espera filas sozinha). " \
               "Não peça a resposta no chat.\n"
    fs = pg.get("forms") or []
    if fs:
        cab += "FORMULÁRIOS na página: " + "; ".join(_TOR_FORM_TXT.get(f["tipo"], "um formulário") for f in fs) + \
               ". O Senhor preenche no leitor, se quiser (senha e respostas nunca passam por você).\n"
    if pg.get("sessao"):
        cab += "Sessão: o site guardou um cookie (login/sessão ativos na memória até desligar o Tor).\n"
    arqs = [l for l in links if l.get("arquivo")]
    if arqs:
        cab += f"ARQUIVOS para baixar: {len(arqs)} (ex.: {', '.join(l['url'].rsplit('/', 1)[-1][:40] for l in arqs[:4])}). " \
               "Para oferecer um: @@tor_baixar {\"link\": \"endereço\"} (só baixa com a confirmação do Senhor).\n"
    if pg["vazia"]:
        cab += "A página veio sem texto e sem imagens (pode depender de JavaScript, que a Athena não roda, ou estar em branco).\n"
    corpo = pg["texto"][:4200] + ("\n[…o texto continua; está inteiro no leitor na tela do Senhor]" if len(pg["texto"]) > 4200 else "")
    lk = "\n".join(f"- {l['t'][:60]}: {l['url']}" for l in links[:18])
    out.update(ok=True, payload=pay, resumo=cab + "\nTEXTO DA PÁGINA:\n" + (corpo or "(sem texto)") +
               (f"\n\nLINKS ({len(links)}; os primeiros):\n{lk}" if links else "") +
               (f"\n\nIMAGENS: {len(imgs)} imagem(ns), TRANCADAS em cartões na tela (só o Senhor abre)." if imgs else "\n\nIMAGENS: nenhuma."))
    diz({"type": "warn" if pg.get("barreira") else "ok", "msg": (f"Tor: {pg['barreira']['msg']}" if pg.get("barreira") else
         f"Tor: página lida ({len(pg['texto'])} caracteres, {len(links)} links, {len(imgs)} imagens) · {round(time.time() - t0, 1)} s")})
    return out


@app.route("/api/tor", methods=["GET", "POST"])
def api_tor():
    if request.method == "POST":
        b = request.get_json(silent=True) or {}
        try:
            if b.get("aviso_visto"):
                tor.aviso_visto()
            if "on" in b:
                tor.ligar() if b["on"] else tor.desligar()
                if not b["on"]:
                    _TOR_ULT.clear()
                    _TOR_PAG.clear()
            if b.get("favorito"):
                tor.salvar_favorito(b["favorito"].get("nome", ""), b["favorito"].get("link", ""))
            if b.get("apagar"):
                tor.apagar_favorito(str(b["apagar"]))
            if "esquecer" in b:
                tor.esquecer(str(b["esquecer"] or ""))
        except tor.TorErro as e:
            return jsonify({**tor.estado(), "erro_pedido": str(e)}), 400
    e = tor.estado()
    e["notas"] = tor.notas()[0][-12:]
    return jsonify(e)


@app.route("/api/tor/img/<iid>")
def api_tor_img(iid):
    """O Senhor clicou num cartão trancado: a imagem vem pelo Tor para a memória e segue para a página. Nada é gravado."""
    try:
        data, mime = tor.baixar_imagem(iid)
    except tor.TorErro as e:
        return jsonify({"error": str(e) + (f" (tentei {e.tentativas} vezes)" if getattr(e, "tentativas", 1) > 1 else "")}), 502
    resp = Response(data, mimetype=mime)
    resp.headers["Cache-Control"] = "no-store, max-age=0"      # o navegador não guarda cópia no disco
    resp.headers["Pragma"] = "no-cache"
    return resp


# ---------------------------------------------------------------- 📄 rotas dos arquivos
def _v() -> int | None:
    try:
        return int(request.args.get("v") or 0) or None
    except ValueError:
        return None


# o HTML que ela escreve roda ISOLADO: sem a origem da Athena (não lê nada dela) e sem conseguir chamar endereços http do PC
def _csp_site() -> str:
    # os arquivos do próprio site vêm da Athena (este endereço); o resto, só de https. Chamadas (fetch) só para https:
    # o site não consegue mandar nada para a Athena nem para outro programa do PC.
    aqui = request.host_url.rstrip("/")
    return ("sandbox allow-scripts allow-forms allow-popups allow-modals allow-downloads; "
            f"default-src {aqui} https: data: blob: 'unsafe-inline' 'unsafe-eval'; connect-src https: data: blob:; "
            "form-action https:; frame-ancestors 'self'")


@app.route("/api/arquivos")
def api_arquivos():
    return jsonify({"arquivos": arquivos.listar(_anon({"anonimo": request.args.get("anonimo") == "1"})),
                    "anonimo": anonimo.ativo(), "pasta": arquivos.DIR})


@app.route("/api/arquivos/<aid>", methods=["GET", "POST"])
def api_arquivo(aid):
    try:
        if request.method == "POST":
            b = request.get_json(silent=True) or {}
            if b.get("versao"):
                return jsonify(arquivos.usar_versao(aid, int(b["versao"])))
            if b.get("apagar"):
                return jsonify({"ok": arquivos.apagar(aid)})
            if b.get("restaurar"):
                return jsonify({"ok": arquivos.restaurar(aid)})
            if b.get("pasta"):
                ok = arquivos.abrir_pasta(aid)
                if ok:
                    _para_os_apps()
                return jsonify({"ok": ok, "pasta": arquivos.pasta_feitos() or arquivos.DIR})
            if b.get("aberto"):                       # o Senhor abriu este no visualizador: "muda o título" vale para ele
                _ARQ_ULT[anonimo.ativo()] = aid
                return jsonify({"ok": True})
            return jsonify({"erro": "pedido vazio"}), 400
        return jsonify(arquivos.info(aid))
    except arquivos.ArquivoErro as e:
        return jsonify({"erro": str(e)}), 404


@app.route("/api/arquivos/<aid>/previa")
def api_arquivo_previa(aid):
    try:
        return jsonify(arquivos.previa(aid, _v()))
    except arquivos.ArquivoErro as e:
        return jsonify({"erro": str(e)}), 404
    except Exception as e:
        return jsonify({"erro": f"não consegui montar a prévia ({type(e).__name__}: {e})"}), 500


@app.route("/api/arquivos/<aid>/fonte")
def api_arquivo_fonte(aid):
    try:
        return Response(arquivos.fonte(aid, _v()), mimetype="text/plain; charset=utf-8", headers={"Cache-Control": "no-store"})
    except arquivos.ArquivoErro as e:
        return jsonify({"erro": str(e)}), 404


@app.route("/api/arquivos/<aid>/arquivo")
def api_arquivo_baixar(aid):
    """O arquivo de verdade. ?dl=1 = baixar; sem dl, abre (PDF no leitor do navegador, SVG como imagem)."""
    try:
        dados, m = arquivos.ler(aid, _v())
    except arquivos.ArquivoErro as e:
        return jsonify({"erro": str(e)}), 404
    from urllib.parse import quote
    ext = m["ext"]
    baixar = request.args.get("dl") == "1" or ext not in ("pdf", "svg", "txt", "md", "csv", "json")
    hd = {"Cache-Control": "no-store", "X-Content-Type-Options": "nosniff",
          "Content-Disposition": ("attachment" if baixar else "inline") + f"; filename*=UTF-8''{quote(m['nome'])}"}
    if ext == "svg":
        hd["Content-Security-Policy"] = "sandbox; default-src 'none'; style-src 'unsafe-inline'; img-src data:"
    mt = arquivos_formatos.mime(ext) if ext not in ("html", "htm") else "application/octet-stream"
    if not baixar and ext in ("md", "json"):
        mt = "text/plain; charset=utf-8"
    return Response(dados, mimetype=mt, headers=hd)


# sites que guardam coisas (localStorage, cookies) funcionam na prévia, só que na memória (some ao recarregar)
_SHIM_SITE = b"""<script>(function(){function mem(){var d={};return{getItem:function(k){return Object.prototype.hasOwnProperty.call(d,k)?d[k]:null},
setItem:function(k,v){d[k]=String(v)},removeItem:function(k){delete d[k]},clear:function(){d={}},key:function(i){return Object.keys(d)[i]||null},
get length(){return Object.keys(d).length}}}["localStorage","sessionStorage"].forEach(function(n){try{window[n].length}catch(e){
try{Object.defineProperty(window,n,{value:mem(),configurable:true})}catch(_){}}});try{document.cookie}catch(e){var c="";
try{Object.defineProperty(document,"cookie",{get:function(){return c},set:function(v){c=(c?c+"; ":"")+String(v).split(";")[0]},configurable:true})}catch(_){}}})();</script>
"""


@app.route("/api/arquivos/<aid>/site/<int:v>/<path:caminho>")
def api_arquivo_site(aid, v, caminho):
    """O site rodando no visualizador (uma página HTML, ou os arquivos de dentro do .zip), isolado da Athena."""
    try:
        m = arquivos.meta(aid)
        if m["ext"] in ("html", "htm"):
            if caminho not in ("index.html", m["nome"]):
                return Response("", status=404)
            dados, mt = arquivos.fonte(aid, v).encode("utf-8"), "text/html; charset=utf-8"
        elif m["ext"] == "zip":
            dados, mt = arquivos.pacote_ler(aid, v, caminho)
        else:
            return Response("", status=404)
    except arquivos.ArquivoErro:
        return Response("não encontrado", status=404)
    if mt.startswith("text/html"):
        # o site isolado não tem localStorage nem cookie de verdade: ganha um na memória (depois do <!doctype>, para não
        # cair no "modo antigo" de desenho do navegador)
        m = re.search(rb"<head[^>]*>", dados, re.I) or re.search(rb"<!doctype[^>]*>", dados, re.I)
        dados = dados[:m.end()] + _SHIM_SITE + dados[m.end():] if m else _SHIM_SITE + dados
    return Response(dados, mimetype=mt, headers={"Content-Security-Policy": _csp_site(), "Cache-Control": "no-store",
                                                  "X-Content-Type-Options": "nosniff", "Referrer-Policy": "no-referrer"})


@app.route("/api/arquivos/<aid>/pacote/<int:v>/<path:caminho>")
def api_arquivo_pacote_previa(aid, v, caminho):
    """Prévia de UM arquivo de dentro do .zip (código colorido, Markdown como página, texto)."""
    try:
        dados, _ = arquivos.pacote_ler(aid, v, caminho)
        return jsonify(arquivos_formatos.codigo_previa(caminho, dados.decode("utf-8", "replace")))
    except arquivos.ArquivoErro as e:
        return jsonify({"erro": str(e)}), 404


def _executa_sistema(c: dict) -> dict:
    """Desligar/reiniciar o PC (Athena System). Agora = a tela mostra um cartão com contagem e Cancelar;
    daqui a N minutos = agenda já; cancelar = desfaz o agendado."""
    a = c.get("args") or {}
    acao, minutos = a.get("acao", ""), int(a.get("minutos") or 0)
    out = {"ok": False, "resumo": "", "payload": {}, "events": [], "label": c.get("label", "sistema")}
    if not sistema.ativo():
        out["resumo"] = "isso só funciona no Athena System (a Athena instalada no pendrive). Aqui no Windows eu não desligo o PC. Diga isso ao Senhor."
        return out
    if acao == "suspender":
        out.update(ok=True, payload={"sistema_energia": {"acao": "suspender"}},
                   resumo="o PC vai suspender assim que você terminar de falar (bloqueia antes, se houver senha). Diga isso ao Senhor em uma frase curta.")
        out["events"].append({"type": "info", "msg": "pedido para suspender o PC"})
        return out
    if acao == "tarefas":
        info = servicos_os.tarefas()
        top = [g for g in info.get("grupos", []) if not g.get("sistema")][:4]
        resumo = "; ".join(f"{g['nome']}: {g['cpu']}% do processador, {g['mb']} MB" for g in top) or "nenhum app pesado aberto"
        out.update(ok=True, payload={"sistema_energia": {"acao": "tarefas"}},
                   resumo=f"abri o gerenciador de tarefas na tela. Processador em {info.get('cpu')}%, memória {info.get('ram_usada')} de "
                          f"{info.get('ram_total')} GB. Os que mais gastam agora: {resumo}. Diga o que está pesando e que dá para forçar fechar ali.")
        out["events"].append({"type": "info", "msg": "gerenciador de tarefas aberto"})
        return out
    nome = "desligar" if acao == "desligar" else "reiniciar"
    if acao in ("desligar", "reiniciar") and minutos == 0:
        out.update(ok=True, payload={"sistema_energia": {"acao": acao, "minutos": 0}},
                   resumo=f"a tela mostrou um cartão: o PC vai {nome} em 10 segundos, com o botão Cancelar. Diga isso ao Senhor, em uma frase.")
        out["events"].append({"type": "info", "msg": f"pedido para {nome} o PC (cartão com contagem)"})
        return out
    r = sistema.energia(acao, minutos)
    if not r.get("ok"):
        out["resumo"] = f"não consegui ({r.get('erro')}). Diga ao Senhor o motivo."
        out["events"].append({"type": "err", "msg": f"sistema: {r.get('erro')}"})
        return out
    if acao == "cancelar":
        out.update(ok=True, payload={"sistema_energia": {"acao": "cancelar"}},
                   resumo="não havia nada agendado para cancelar." if r.get("nada") else "cancelei o desligamento agendado.")
    else:
        hora = datetime.fromtimestamp(r["quando"]).strftime("%H:%M")
        out.update(ok=True, payload={"sistema_energia": {"acao": acao, "minutos": minutos, "agendado": True, "quando": r["quando"]}},
                   resumo=f"agendado: o PC vai {nome} às {hora} (daqui a {minutos} min). Na tela há um aviso com Cancelar.")
    out["events"].append({"type": "ok", "msg": "sistema: " + out["resumo"]})
    return out


@app.route("/api/sistema", methods=["GET"])
def api_sistema():
    return jsonify(sistema.estado())


@app.route("/api/sistema/abrir", methods=["POST"])
def api_sistema_abrir():
    if not sistema.ativo():
        return jsonify({"ok": False, "erro": "fora do Athena System"}), 400
    b = request.get_json(silent=True) or {}
    r = sistema.abrir_url(str(b.get("url") or ""))
    if r.get("ok"):
        athena_os.camada(False)   # se a Athena estava na frente, ela sai da frente: o site abre por cima dela
    return jsonify(r)


@app.route("/api/sistema/energia", methods=["POST"])
def api_sistema_energia():
    if not sistema.ativo():
        return jsonify({"ok": False, "erro": "fora do Athena System"}), 400
    b = request.get_json(silent=True) or {}
    return jsonify(sistema.energia(str(b.get("acao") or ""), b.get("minutos") or 0))


@app.route("/api/sistema/importar", methods=["POST"])
def api_sistema_importar():
    if not request.is_json:
        return jsonify({"ok": False, "erro": "pedido inválido"}), 400
    r = sistema.importar_windows()
    if r.get("ok") and not os.environ.get("ATHENA_AO_VIVO_SIMULA"):
        # a memória e as chaves novas entram ao religar: o athena-servidor liga a Athena de novo em 2 s
        import threading
        threading.Timer(1.5, lambda: os._exit(0)).start()
    return jsonify(r)


# ------------------------------------------------------------ Athena OS: primeira vez, bloqueio e painel rápido
def _os_json():
    if not sistema.ativo():
        return None, (jsonify({"ok": False, "erro": "fora do Athena OS"}), 400)
    if request.method == "POST" and not request.is_json:
        return None, (jsonify({"ok": False, "erro": "pedido inválido"}), 400)
    return (request.get_json(silent=True) or {}), None


def _os_travado():
    return athena_os.bloqueado() and (jsonify({"ok": False, "erro": "bloqueado"}), 423)


# ---------------------------------------------------------------- shell novo (Athena System 2.0): status e ações
def _shell_cmd(args: list, tempo: float = 3.0) -> str:
    try:
        return subprocess.run(args, capture_output=True, text=True, timeout=tempo).stdout or ""
    except Exception:  # noqa: BLE001
        return ""


def _shell_wifi() -> dict:
    w = athena_os.wifi_atual()
    if os.environ.get("ATHENA_SISTEMA_SIMULA"):
        ligado = True
    else:
        ligado = "enabled" in _shell_cmd(["nmcli", "radio", "wifi"]) or bool(w)
    sinal = 0 if not w else (3 if w.get("sinal", 0) >= 67 else 2 if w.get("sinal", 0) >= 34 else 1)
    return {"ligado": ligado, "conectado": bool(w), "rede": (w or {}).get("ssid") or "", "sinal": sinal, "cabo": bool((w or {}).get("cabo"))}


def _shell_bt() -> dict:
    b = servicos_os.bluetooth()
    return {"tem": bool(b.get("tem")), "ligado": bool(b.get("ligado")),
            "conectados": sum(1 for a in b.get("aparelhos") or [] if a.get("conectado"))}


def _shell_bateria() -> dict:
    b = athena_os.bateria()
    if not b:
        return {"tem": False}
    return {"tem": True, "nivel": b.get("pct"), "carregando": bool(b.get("tomada")), "minutos": b.get("resta_min")}


def _shell_vpn() -> dict:
    r = vpn_os.resumo()
    if not r:
        return {"configurada": False, "ativa": False}
    return {"configurada": True, "ativa": r.get("estado") == "protegido", "estado": r.get("estado"), "local": r.get("pais") or r.get("nome") or ""}


def _shell_noti() -> dict:
    n = servicos_os.notificacoes()
    return {"nao_perturbe": bool(n.get("pausado")), "total": len(n.get("lista") or [])}


_COND_CLIMA = (("trovo", "tempestade"), ("tempest", "tempestade"), ("chuv", "chuva"), ("garoa", "chuva"), ("neblin", "neblina"),
               ("nevoeiro", "neblina"), ("parcial", "parcial"), ("nublado", "nuvem"), ("encoberto", "nuvem"), ("nuve", "nuvem"))


def _shell_clima() -> dict | None:
    if not WEATHER_CITY:
        return None
    try:
        with app.test_request_context(f"/api/weather?city={WEATHER_CITY}"):
            r = api_weather()
        d = r.get_json() if hasattr(r, "get_json") else None
    except Exception:  # noqa: BLE001
        return None
    if not isinstance(d, dict) or d.get("temp") is None:
        return None
    desc = str(d.get("description") or "")
    cond = next((c for k, c in _COND_CLIMA if k in desc.lower()), None)
    if not cond:
        h = datetime.now().hour
        cond = "noite" if (h < 6 or h >= 18) else "sol"
    return {"temp": round(float(d["temp"])), "condicao": cond, "descricao": desc, "cidade": d.get("city") or WEATHER_CITY}


def _shell_midia() -> dict:
    """O que está tocando (MPRIS: Firefox, Spotify, VLC… via playerctl)."""
    if os.environ.get("ATHENA_SISTEMA_SIMULA") or not shutil.which("playerctl"):
        return {"tem": False}
    st = _shell_cmd(["playerctl", "status"], 1.5).strip()
    if st not in ("Playing", "Paused"):
        return {"tem": False}
    meta = _shell_cmd(["playerctl", "metadata", "--format", "{{title}}\t{{artist}}\t{{playerName}}"], 1.5).strip().split("\t")
    meta += ["", "", ""]
    return {"tem": True, "tocando": st == "Playing", "titulo": meta[0][:120], "artista": meta[1][:120], "app": meta[2][:40]}


def _shell_fontes() -> dict:
    return {
        "wifi": _shell_wifi, "bluetooth": _shell_bt, "bateria": _shell_bateria, "vpn": _shell_vpn, "notificacoes": _shell_noti,
        "volume": lambda: (lambda v: {"nivel": v.get("volume") if v.get("volume") is not None else 0, "mudo": bool(v.get("mudo")),
                                      "disponivel": v.get("volume") is not None})(athena_os.volume()),
        "brilho": lambda: (lambda b: {"nivel": b.get("brilho") or 0, "disponivel": b.get("brilho") is not None})(athena_os.brilho()),
        "teclado": lambda: (athena_os.opcoes().get("teclado") or "br").split("-")[0].upper()[:4],
        "usuario": lambda: {"nome": _shell_rotas.sistema().get("nome_usuario") or ""},
        "clima": _shell_clima, "midia": _shell_midia,
    }


_SHELL_AREA = {"on": False}


def _shell_ao_host() -> None:
    """A área de trabalho nova ligou ou desligou: margens/atalhos do Openbox e, ao ligar, a janela da Athena sai da frente."""
    athena_os.aplicar_openbox()
    if _shell_rotas.host_ativo():
        athena_os.painel_ao_ligar_shell()


def _shell_athena(acao: str, **extra) -> dict:
    """Pede algo à página da Athena (modo JARVIS, Configurações, perguntar…) e a traz para a frente."""
    _shell_rotas.difusor.emitir("athena", {"acao": acao, **extra})
    return {"ok": True}


def _shell_acao(nome: str, valor=None) -> dict:
    simula = bool(os.environ.get("ATHENA_SISTEMA_SIMULA"))
    if nome == "wifi_alternar":
        return athena_os.wifi_ligar(not _shell_wifi()["ligado"])
    if nome == "bt_alternar":
        return servicos_os.bt_ligar(not _shell_bt()["ligado"])
    if nome == "volume":
        return athena_os.mudar_volume(v=int(valor or 0))
    if nome == "mudo_alternar":
        return athena_os.mudar_volume(mudo=not athena_os.volume().get("mudo"))
    if nome == "brilho":
        return athena_os.mudar_brilho(int(valor or 50))
    if nome == "nao_perturbe_alternar":
        return servicos_os.nao_perturbe(not _shell_noti()["nao_perturbe"])
    if nome == "vpn_alternar":
        v = _shell_vpn()
        if not v["configurada"]:
            return _shell_athena("config", pagina="vpn")
        return vpn_os.acao("desligar" if v["ativa"] else "ligar")
    if nome == "aviao_alternar":
        return {"ok": True}                       # o shell desliga Wi-Fi e Bluetooth pelas ações acima
    if nome in ("midia_alternar", "midia_anterior", "midia_proxima"):
        if not simula and shutil.which("playerctl"):
            _shell_cmd(["playerctl", {"midia_alternar": "play-pause", "midia_anterior": "previous", "midia_proxima": "next"}[nome]])
        return {"ok": True}
    if nome == "captura_tela":
        if not simula and shutil.which("xfce4-screenshooter"):
            subprocess.Popen(["xfce4-screenshooter", "-f"], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
        return {"ok": True}
    if nome == "mostrar_area_trabalho":
        if valor in ("previa", "fim_previa"):
            return {"ok": True}                   # a prévia ao passar o mouse fica só na demonstração
        _SHELL_AREA["on"] = not _SHELL_AREA["on"]
        if not simula:
            _shell_cmd(["wmctrl", "-k", "on" if _SHELL_AREA["on"] else "off"])
        return {"ok": True, "mostrando": _SHELL_AREA["on"]}
    if nome in ("sobre", "abrir_loja"):
        pag, classe, tam = ("/static/shell/sobre.html", "AthenaSobre", "760,560") if nome == "sobre" else ("/static/shell/loja.html", "AthenaLoja", "1100,720")
        cmd = None if simula else athena_os.app_athena(pag, classe, tam)
        if cmd:
            subprocess.Popen(cmd, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, start_new_session=True)
        return {"ok": True}
    if nome == "fechar_sobre":
        if not simula:
            _shell_cmd(["wmctrl", "-x", "-c", "AthenaSobre"])
        return {"ok": True}
    if nome == "bloquear":
        return athena_os.bloquear()
    if nome == "suspender":
        return servicos_os.suspender()
    if nome in ("reiniciar", "desligar"):
        return sistema.energia("desligar" if nome == "desligar" else "reiniciar")
    if nome == "sair":
        if not simula:
            _shell_cmd(["openbox", "--exit"])
        return {"ok": True}
    if nome == "abrir_config":
        return _shell_athena("config", pagina="")
    if nome == "abrir_config_pagina":
        pag = str(valor or "")
        return _shell_athena("config", pagina=pag if re.fullmatch(r"[a-z-]{2,20}", pag) else "")
    if nome == "abrir_athena":
        return _shell_athena("jarvis")
    if nome == "perguntar_athena":
        return _shell_athena("perguntar", texto=str(valor or "")[:500])
    if nome == "ouvir_alternar":
        return _shell_athena("ouvir")
    if nome == "abrir_notificacoes":
        return _shell_athena("notificacoes")
    if nome == "abrir_tarefas":
        return _shell_athena("tarefas")
    if nome == "forcar_encerrar":
        wid = str(valor or "")
        if not re.fullmatch(r"0x[0-9a-fA-F]{1,10}", wid):
            return {"ok": False, "erro": "janela inválida"}
        if simula:
            return {"ok": True}
        info = _shell_cmd(["xprop", "-id", wid, "_NET_WM_PID", "WM_CLASS"])
        if "AthenaSystem" in info or "athena-shell" in info:
            return {"ok": False, "erro": "a Athena não fecha"}
        m = re.search(r"_NET_WM_PID\(CARDINAL\) = (\d+)", info)
        if not m or int(m.group(1)) in (os.getpid(), 1):
            return {"ok": False, "erro": "não achei o programa"}
        try:
            os.kill(int(m.group(1)), 9)
        except OSError as e:
            return {"ok": False, "erro": str(e)}
        return {"ok": True}
    return {"ok": False, "erro": "ação desconhecida"}


# motor do ambiente: janelas em tempo real (rotas /api/os/ambiente*, com a mesma trava das outras rotas do sistema)
if sistema.ativo():
    try:
        import ambiente_rotas as _amb_rotas

        def _guarda_os():
            b, err = _os_json()
            return err or _os_travado() or None

        app.register_blueprint(_amb_rotas.criar_blueprint(athena_os.motor(), _guarda_os))
    except Exception as _e:  # noqa: BLE001
        print("[athena] motor das janelas indisponível:", _e, flush=True)
    try:
        import apps_rotas as _apps_rotas
        _cat = athena_os.catalogo()
        app.register_blueprint(_apps_rotas.criar_blueprint(
            _cat, athena_os._CATALOGO["inst"], athena_os._CATALOGO["loja"], athena_os._CATALOGO["padrao"], _guarda_os,
            lambda aid: athena_os.abrir_app_legado(aid.split(":", 1)[1])))
    except Exception as _e:  # noqa: BLE001
        print("[athena] catálogo de apps indisponível:", _e, flush=True)
    try:
        import shell_rotas as _shell_rotas

        def _versao_os():
            try:
                with open(ajustes_os.VERSAO_ARQ, encoding="utf-8") as _f:
                    return _f.read().strip()
            except OSError:
                return ""
        app.register_blueprint(_shell_rotas.criar_blueprint(_guarda_os, _versao_os, _shell_fontes(), _shell_acao, _shell_ao_host, athena_os.painel_janela))
        _shell_rotas.estado.acento = (athena_os.opcoes().get("cor_destaque") or "#4fd8ff").lower()
    except Exception as _e:  # noqa: BLE001
        print("[athena] rotas do shell indisponíveis:", _e, flush=True)

if sistema.ativo() and not os.environ.get("ATHENA_SISTEMA_SIMULA"):
    import threading as _th
    _th.Timer(6, athena_os.aplicar_margens).start()   # barra em cima ou embaixo: margens dos apps como o Senhor deixou
if sistema.ativo():
    ajustes_os.liga_vigia()                            # backup da memória toda noite; atualização de madrugada
    import threading as _th2
    _th2.Thread(target=arquivos.sincroniza_feitos, daemon=True).start()   # ~/Feitos pela Athena (gerenciador de arquivos do Linux)


@app.route("/api/fluidez", methods=["GET", "POST"])
def api_fluidez():
    """Teste de fluidez (Configurações → Aparência): guarda o último relatório para comparar depois de cada ajuste.
    Só números de quadros por segundo, tamanho da tela e versão do navegador: nada pessoal."""
    arq = os.path.join(caminhos.DADOS, "fluidez.json")
    if request.method == "GET":
        try:
            with open(arq, encoding="utf-8") as f:
                return jsonify(json.load(f))
        except Exception:
            return jsonify({})
    if not request.is_json or (request.content_length or 0) > 65536:
        return jsonify({"ok": False, "erro": "pedido inválido"}), 400
    d = request.get_json(silent=True)
    if not isinstance(d, dict) or not isinstance(d.get("cenas"), list):
        return jsonify({"ok": False, "erro": "pedido inválido"}), 400
    try:
        os.makedirs(caminhos.DADOS, exist_ok=True)
        hist = []
        try:
            with open(arq, encoding="utf-8") as f:
                hist = (json.load(f) or {}).get("historico", [])[-9:]
        except Exception:
            pass
        d["historico"] = hist + [{k: d.get(k) for k in ("quando", "monitor_hz", "cenas")}]
        with open(arq, "w", encoding="utf-8") as f:
            json.dump(d, f, ensure_ascii=False, indent=1)
        return jsonify({"ok": True})
    except Exception as e:
        return jsonify({"ok": False, "erro": str(e)[:120]}), 500


@app.route("/api/os/estado", methods=["GET"])
def api_os_estado():
    return jsonify(athena_os.estado())


@app.route("/api/os/boot", methods=["GET"])
def api_os_boot():
    """Para a tela "Acordando, Senhor…" (arquivo local do sistema): só sim/não, nada pessoal
    (a resposta é aberta para a origem "null", então não leva nem o nome do Wi-Fi)."""
    w = athena_os.wifi_atual() if sistema.ativo() else None
    r = jsonify({"rede": bool(w), "cabo": bool(w and w.get("cabo")), "memoria": os.path.isdir(caminhos.DADOS),
                 "chave": athena_os.estado()["tem_chave"], "modo": "pendrive" if sistema.ao_vivo() else "instalado"})
    r.headers["Access-Control-Allow-Origin"] = "null"     # a tela de carregar é um arquivo (file://)
    return r


@app.route("/api/os/janelas", methods=["GET", "POST"])
def api_os_janelas():
    b, err = _os_json()
    if err or _os_travado():
        return err or _os_travado()
    if request.method == "GET":
        return jsonify(athena_os.janelas())
    return jsonify(athena_os.janela(str(b.get("acao") or ""), str(b.get("id") or "")))


@app.route("/api/os/app", methods=["GET", "POST"])
def api_os_app():
    b, err = _os_json()
    if err or _os_travado():
        return err or _os_travado()
    if request.method == "GET":
        return jsonify({"apps": athena_os.apps_instalados(), "extras": athena_os.apps_extras(bool(request.args.get("novo")))})
    return jsonify(athena_os.abrir_app(str(b.get("app") or "")))


@app.route("/api/os/icone", methods=["GET"])
def api_os_icone():
    """Ícone de um programa instalado (da grade). Só caminhos que o próprio sistema resolve nas pastas de ícones."""
    if not sistema.ativo():
        return ("", 404)
    aid = str(request.args.get("id") or "")
    if sistema._simula():
        letra = (aid[2:3] or "?").upper()
        svg = (f'<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 64 64"><rect width="64" height="64" rx="16" fill="#c0263a"/>'
               f'<text x="32" y="44" font-size="34" text-anchor="middle" fill="#fff" font-family="sans-serif" font-weight="700">{letra}</text></svg>')
        return Response(svg, mimetype="image/svg+xml", headers={"Cache-Control": "max-age=3600"})
    c = athena_os.icone_extra(aid)
    if not c:
        return ("", 404)
    tipo = "image/svg+xml" if c.endswith(".svg") else "image/png" if c.endswith(".png") else "image/x-xpixmap" if c.endswith(".xpm") else "image/jpeg"
    return send_file(c, mimetype=tipo, max_age=3600)


# "Perguntar à Athena sobre este arquivo" (botão direito no gerenciador de arquivos): o arquivo entra como anexo no chat.
_ANEXOS_OS: list[dict] = []
_ANEXOS_OS_TRAVA = threading.Lock()


_BATIDA = {"t": 0.0}


@app.route("/api/os/vivo")
def api_os_vivo():
    """Para o vigia da tela (athena-tela): há quantos segundos a tela da Athena não dá sinal de vida."""
    t = _BATIDA["t"]
    return jsonify({"ok": True, "idade": round(time.time() - t, 1) if t else None})


@app.route("/api/os/anexar", methods=["GET", "POST"])
def api_os_anexar():
    if request.method == "GET":                     # a tela da Athena busca o que chegou (a cada 1,5 s: também é a "batida" dela)
        _BATIDA["t"] = time.time()
        with _ANEXOS_OS_TRAVA:
            itens = [x for x in _ANEXOS_OS if time.time() - x["t"] < 120]
            _ANEXOS_OS.clear()
        bloq = athena_os.bloqueado()
        return jsonify({"ok": True, "anexos": [x["a"] for x in itens], "bloqueado": bloq,   # bloqueado: tecla Win+L
                        "pedidos": [] if bloq else servicos_os.pedidos()})                 # Ctrl+Shift+Esc e outras teclas do sistema
    b, err = _os_json()                              # só JSON (um site não consegue mandar isto) e só com a Athena destravada
    if err or _os_travado():
        return err or _os_travado()
    caminhos_ = [str(c) for c in (b.get("caminhos") or [])][:10]
    feitos, erros = [], []
    usuario = os.path.basename(athena_os._casa().rstrip("/"))
    pendrives = tuple(os.path.join(r, usuario) + os.sep for r in ("/media", "/run/media"))
    for c in caminhos_:
        real = os.path.realpath(c) if os.path.isabs(c) else ""
        if real and real.startswith(pendrives):   # um pendrive ou HD externo montado pelo Senhor também vale
            p = real
        else:
            rel = os.path.relpath(real, athena_os._casa()) if real else c
            p = athena_os._dentro(rel)
        if not p or not os.path.isfile(p):
            erros.append(os.path.basename(c) + ": fora da pasta pessoal ou não é um arquivo")
            continue
        if os.path.getsize(p) > 20 * 1024 * 1024:
            erros.append(os.path.basename(p) + ": grande demais (limite de 20 MB)")
            continue
        try:
            with open(p, "rb") as f:
                a = attachments.save_upload(os.path.basename(p), f.read())
            with _ANEXOS_OS_TRAVA:
                _ANEXOS_OS.append({"t": time.time(), "a": {**a, "name": os.path.basename(p)}})
            feitos.append(os.path.basename(p))
        except Exception as e:  # noqa: BLE001
            erros.append(os.path.basename(p) + ": " + str(e)[:120])
    return jsonify({"ok": bool(feitos), "anexados": feitos, "erros": erros})


@app.route("/api/os/baixar", methods=["POST"])
def api_os_baixar():
    """Downloads da tela da Athena (exportar conversa, baixar da galeria, backup…): direto em ~/Downloads, sem a janela do Chrome.
    Só aceita pedido da própria tela (cabeçalho X-Athena: um site não consegue mandar sem a Athena deixar)."""
    if request.headers.get("X-Athena") != "1" or not sistema.ativo():
        return jsonify({"ok": False, "erro": "pedido recusado"}), 403
    if _os_travado():
        return _os_travado()
    f = request.files.get("arquivo")
    if not f:
        return jsonify({"ok": False, "erro": "sem arquivo"}), 400
    nome = re.sub(r"[\x00-\x1f/\\:*?\"<>|]+", "_", os.path.basename(f.filename or "arquivo")).strip(" .") or "arquivo"
    pasta = os.path.join(athena_os._casa(), "Downloads")
    os.makedirs(pasta, exist_ok=True)
    base, ext = os.path.splitext(nome)
    destino, i = os.path.join(pasta, nome), 2
    while os.path.exists(destino):
        destino, i = os.path.join(pasta, f"{base} ({i}){ext}"), i + 1
    f.save(destino)
    if os.path.getsize(destino) > 500 * 1024 * 1024:
        os.remove(destino)
        return jsonify({"ok": False, "erro": "grande demais"}), 413
    return jsonify({"ok": True, "nome": os.path.basename(destino)})


_SW = """// Athena System · reserva: se a tela recarregar com o servidor reiniciando, aparece "Reconectando…" (nunca o erro do Chrome)
const PAG = '/reconectando';
self.addEventListener('install', (e) => {
  if (e.addRoutes) { try { e.addRoutes([{ condition: { not: { requestMode: 'navigate' } }, source: 'network' }]).catch(() => {}); } catch (_) {} }
  e.waitUntil(caches.open('athena-reserva-1').then((c) => c.add(PAG)));
  self.skipWaiting();
});
self.addEventListener('activate', (e) => e.waitUntil(self.clients.claim()));
self.addEventListener('fetch', (e) => {
  if (e.request.mode !== 'navigate') return;
  e.respondWith(fetch(e.request).catch(() => caches.match(PAG)));
});
"""

_RECONECTANDO = """<!doctype html><html lang="pt-BR"><head><meta charset="utf-8"><title>Athena</title>
<style>html,body{margin:0;height:100%;background:#03070a;color:#e3f3fa;font-family:Rajdhani,'Noto Sans',sans-serif;overflow:hidden}
.c{position:fixed;inset:0;display:flex;flex-direction:column;align-items:center;justify-content:center;gap:18px;
background:radial-gradient(ellipse at 50% 40%,rgba(79,216,255,.10),transparent 60%)}
.o{width:84px;height:84px;border-radius:50%;border:2px solid rgba(79,216,255,.18);border-top-color:#4fd8ff;animation:g 1s linear infinite}
@keyframes g{to{transform:rotate(360deg)}}
h1{margin:0;font:600 28px Orbitron,Rajdhani,sans-serif;letter-spacing:9px;color:#fff}
p{margin:0;font:13px 'Share Tech Mono',monospace;letter-spacing:3px;color:#4fd8ff;text-transform:uppercase}</style><script>/* Athena System: nada do Chrome nesta tela (menu do botão direito, busca, zoom, arrastar arquivo) */(()=>{const n=e=>e.preventDefault();addEventListener('contextmenu',n,true);addEventListener('mouseup',e=>{if(e.button===3||e.button===4)e.preventDefault()},true);addEventListener('dragover',n,true);addEventListener('drop',n,true);addEventListener('dragstart',n,true);addEventListener('wheel',e=>{if(e.ctrlKey)e.preventDefault()},{passive:false,capture:true});addEventListener('keydown',e=>{const k=(e.key||'').toLowerCase();if(/^f([1-9]|1[0-2])$/.test(k)&&k!=='f2'||(e.ctrlKey&&'fgpsuohjdlreknt=+-0wqbmi'.includes(k))||(e.altKey&&/^(arrowleft|arrowright|home)$/.test(k)))e.preventDefault()},true)})();</script></head>
<body><div class="c"><div class="o"></div><h1>ATHENA</h1><p>Reconectando…</p></div>
<script>setInterval(()=>fetch('/',{method:'HEAD',cache:'no-store'}).then(r=>{if(r.ok)location.reload()}).catch(()=>{}),1000)</script></body></html>"""


@app.route("/sw.js")
def sw_js():
    r = app.response_class(_SW, mimetype="application/javascript")
    r.headers["Cache-Control"] = "no-cache"
    return r


@app.route("/reconectando")
def pagina_reconectando():
    return app.response_class(_RECONECTANDO, mimetype="text/html")


@app.route("/api/os/camada", methods=["POST"])
def api_os_camada():
    b, err = _os_json()
    if err:
        return err
    frente = bool(b.get("frente"))
    if not frente and athena_os.bloqueado():      # bloqueada, a Athena fica sempre por cima dos apps
        return jsonify({"ok": False, "frente": True})
    return jsonify(athena_os.camada(frente))


@app.route("/api/os/barra", methods=["GET", "POST"])
def api_os_barra():
    b, err = _os_json()
    if err or _os_travado():
        return err or _os_travado()
    if request.method == "GET":
        return jsonify(athena_os.posicao_barra())
    if b.get("temporaria"):   # app em tela cheia: o dock sobe para a barra só enquanto ele cobre a tela (não salva)
        return jsonify(athena_os.posicao_temporaria(str(b.get("temporaria") or "")))
    return jsonify(athena_os.posicao_barra(str(b.get("posicao") or "")))


@app.route("/api/os/ocioso", methods=["GET"])
def api_os_ocioso():
    return jsonify({"seg": athena_os.ocioso_seg()})


@app.route("/api/os/pagina", methods=["POST"])
def api_os_pagina():
    """Navegador da Athena (Firefox): o Senhor pergunta sobre a página aberta. Só o texto que o painel mandou."""
    b, err = _os_json()
    if err or _os_travado():
        return err or _os_travado()
    texto = str(b.get("texto") or "")[:14000]
    titulo, url = str(b.get("titulo") or "")[:300], str(b.get("url") or "")[:500]
    pergunta = str(b.get("pergunta") or "").strip()[:2000]
    hist = [m for m in (b.get("historico") or [])[-6:] if isinstance(m, dict) and m.get("role") in ("user", "assistant")]
    if not texto.strip():
        return jsonify({"ok": False, "erro": "não consegui ler o texto desta página"})
    llm = _llm_atual()
    if llm is None:
        return jsonify({"ok": False, "erro": "modo anônimo sem IA disponível"})
    sistema_msg = (f"Você é a {os.environ.get('AGENT_NAME', 'Athena')}, assistente pessoal do usuário, a quem chama de Senhor. Responda em português do Brasil, "
                   "curto e direto, usando só o que está na página abaixo (se a página não disser, fale isso). "
                   "Para resumos, use de 3 a 5 tópicos curtos começando com '• '.\n\n"
                   f"PÁGINA: {titulo}\nENDEREÇO: {url}\n---\n{texto}\n---")
    msgs = [{"role": "system", "content": sistema_msg}]
    msgs += [{"role": m["role"], "content": str(m.get("content") or "")[:2000]} for m in hist]
    msgs.append({"role": "user", "content": pergunta or "Resuma esta página para mim."})
    try:
        r = llm.chat(msgs, temperature=0.4)
        return jsonify({"ok": True, "resposta": (r.get("content") or "").strip()})
    except Exception as e:  # noqa: BLE001
        return jsonify({"ok": False, "erro": str(e)[:200]})


@app.route("/os/arquivos")
def os_arquivos_pagina():
    """O app Arquivos da Athena (abre numa janela própria do Athena OS)."""
    if not sistema.ativo():
        return "fora do Athena OS", 404
    return render_template("arquivos_os.html")


@app.route("/api/os/pasta", methods=["GET"])
def api_os_pasta():
    b, err = _os_json()
    if err or _os_travado():
        return err or _os_travado()
    lugar = request.args.get("lugar") or ""
    if lugar == "athena":
        return jsonify({"ok": True, "athena": True, "raiz": "pendrive" if sistema.ao_vivo() else "este PC",
                        "itens": [{"nome": f"{x['nome']}.{x['ext']}", "ext": x["ext"], "id": x["id"], "pasta": False,
                                   "tamanho": x["tamanho"], "quando": int(x["atualizado"])} for x in arquivos.listar(False)],
                        "lugares": athena_os.pasta("").get("lugares", [])})
    rel = request.args.get("rel")
    if rel is None and lugar:
        rel = next((r for i, n, r in athena_os.LUGARES if i == lugar and r is not None), "")
    return jsonify(athena_os.pasta(rel or ""))


def _para_os_apps() -> None:
    """Athena System: abriu uma pasta ou um arquivo num programa do Linux → a Athena vai para trás, senão a janela nova
    abre escondida atrás dela (o Senhor clicava em "Abrir a pasta" e nada parecia acontecer)."""
    if sistema.ativo():
        try:
            athena_os.camada(False)
        except Exception:
            pass


@app.route("/api/os/abrir", methods=["POST"])
def api_os_abrir():
    b, err = _os_json()
    if err or _os_travado():
        return err or _os_travado()
    if b.get("athena_id"):
        try:
            r = athena_os.abrir_arquivo(os.path.relpath(arquivos.caminho(str(b["athena_id"])), athena_os._casa()))
        except Exception:
            return jsonify({"ok": False, "erro": "arquivo não encontrado"})
    else:
        r = athena_os.abrir_arquivo(str(b.get("rel") or ""))
    if r.get("ok"):
        _para_os_apps()
    return jsonify(r)


@app.route("/api/os/painel", methods=["GET"])
def api_os_painel():
    b, err = _os_json()
    if err or _os_travado():
        return err or _os_travado()
    return jsonify({**athena_os.painel(), "vpn": vpn_os.resumo()})


@app.route("/api/os/wifi", methods=["GET", "POST"])
def api_os_wifi():
    b, err = _os_json()
    if err:
        return err
    if athena_os.bloqueado() and not athena_os.estado()["primeira_vez"]:
        return _os_travado()
    if request.method == "GET":
        return jsonify(athena_os.wifi_lista(request.args.get("rescan") == "1"))
    if "ligar" in b:
        return jsonify(athena_os.wifi_ligar(bool(b.get("ligar"))))
    return jsonify(athena_os.wifi_conectar(str(b.get("ssid") or ""), str(b.get("senha") or "")))


@app.route("/api/os/som", methods=["POST"])
def api_os_som():
    b, err = _os_json()
    return err or _os_travado() or jsonify(athena_os.mudar_volume(b.get("volume"), b.get("mudo")))


@app.route("/api/os/brilho", methods=["POST"])
def api_os_brilho():
    b, err = _os_json()
    if err or _os_travado():
        return err or _os_travado()
    try:
        return jsonify(athena_os.mudar_brilho(int(b.get("brilho"))))
    except (TypeError, ValueError):
        return jsonify({"ok": False, "erro": "valor inválido"}), 400


@app.route("/api/os/senha", methods=["POST"])
def api_os_senha():
    b, err = _os_json()
    if err:
        return err
    primeira = athena_os.estado()["primeira_vez"]
    if not primeira and athena_os.bloqueado():
        return _os_travado()
    return jsonify(athena_os.definir_senha(str(b.get("nova") or ""), str(b.get("atual") or "")))


@app.route("/api/os/bloquear", methods=["POST"])
def api_os_bloquear():
    b, err = _os_json()
    return err or jsonify(athena_os.bloquear())


@app.route("/api/os/destravar", methods=["POST"])
def api_os_destravar():
    b, err = _os_json()
    return err or jsonify(athena_os.destravar(str(b.get("senha") or "")))


# ---------------------------------------------------------------- Athena System · fase 6: o que faltava de sistema operacional
# (notificações dos apps, Bluetooth, correções de segurança, desinstalar, suspender e tampa, gerenciador de tarefas)
def _os_livre():
    """Pedido de dentro da sessão: fora do Athena System ou com a tela bloqueada, não."""
    b, err = _os_json()
    if err:
        return None, err
    t = _os_travado()
    return (None, t) if t else (b, None)


@app.route("/api/os/notificacoes", methods=["GET", "POST"])
def api_os_notificacoes():
    b, err = _os_livre()
    if err:
        return err
    if request.method == "GET":
        return jsonify(servicos_os.notificacoes())
    acao = str(b.get("acao") or "")
    if acao == "nao_perturbe":
        return jsonify(servicos_os.nao_perturbe(bool(b.get("on"))))
    if acao == "limpar":
        return jsonify(servicos_os.limpar_notificacoes())
    return jsonify({"ok": False, "erro": "ação desconhecida"})


@app.route("/api/os/bluetooth", methods=["GET", "POST"])
def api_os_bluetooth():
    b, err = _os_livre()
    if err:
        return err
    if request.method == "GET":
        return jsonify(servicos_os.bluetooth())
    acao = str(b.get("acao") or "")
    if acao == "ligar":
        return jsonify(servicos_os.bt_ligar(bool(b.get("on"))))
    if acao == "procurar":
        return jsonify(servicos_os.bt_procurar())
    return jsonify(servicos_os.bt_acao(acao, str(b.get("mac") or "")))


@app.route("/api/os/seguranca", methods=["GET", "POST"])
def api_os_seguranca():
    b, err = _os_livre()
    if err:
        return err
    if request.method == "GET":
        return jsonify(servicos_os.seguranca())
    return jsonify(servicos_os.seguranca_acao(str(b.get("acao") or ""), b.get("on")))


@app.route("/api/os/programas", methods=["GET", "POST"])
def api_os_programas():
    b, err = _os_livre()
    if err:
        return err
    if request.method == "GET":
        return jsonify(servicos_os.programas())
    if b.get("acao") == "desinstalar":
        return jsonify(servicos_os.desinstalar(str(b.get("id") or "")))
    return jsonify({"ok": False, "erro": "ação desconhecida"})


@app.route("/api/os/energia", methods=["GET", "POST"])
def api_os_energia():
    b, err = _os_livre()
    if err:
        return err
    if request.method == "GET":
        return jsonify(servicos_os.energia())
    acao = str(b.get("acao") or "")
    if acao == "suspender":
        return jsonify(servicos_os.suspender())
    if acao == "tampa":
        return jsonify(servicos_os.mudar_tampa(str(b.get("v") or "")))
    return jsonify({"ok": False, "erro": "ação desconhecida"})


@app.route("/api/os/tarefas", methods=["GET", "POST"])
def api_os_tarefas():
    b, err = _os_livre()
    if err:
        return err
    if request.method == "GET":
        return jsonify(servicos_os.tarefas())
    if b.get("acao") == "fechar":
        return jsonify(servicos_os.forcar_fechar(str(b.get("id") or "")))
    return jsonify({"ok": False, "erro": "ação desconhecida"})


@app.route("/api/os/vpn", methods=["GET", "POST"])
def api_os_vpn():
    """VPN absoluta. O conteúdo do .conf (chave privada) vai direto ao athena-vpn pela entrada padrão: não é guardado,
    não volta para a tela, não vai para o registro nem para a IA."""
    b, err = _os_livre()
    if err:
        return err
    if request.method == "GET":
        return jsonify(vpn_os.estado(forcar=request.args.get("novo") == "1"))
    acao = str(b.get("acao") or "")
    if acao == "importar":
        r = vpn_os.importar(arquivo=str(b.get("arquivo") or ""), texto=str(b.get("texto") or ""), nome=str(b.get("nome") or ""))
        b.clear()
        return jsonify(r)
    if acao == "_cair" and os.environ.get("ATHENA_SISTEMA_SIMULA"):       # só nos testes: simula a VPN caindo
        vpn_os._SIM["caida"] = bool(b.get("on", True)); vpn_os._CACHE["d"] = None
        return jsonify({"ok": True})
    return jsonify(vpn_os.acao(acao, b.get("on")))


@app.route("/api/os/relatorio", methods=["POST"])
def api_os_relatorio():
    """Relatório de diagnóstico (tela, escala, memória, registros) em ~/Documentos — sem .env, senhas ou conversas."""
    _b, err = _os_json()
    if err or _os_travado():
        return err or _os_travado()
    exe = "/usr/local/bin/athena-relatorio"
    if sistema._simula() or not os.path.isfile(exe):
        return jsonify({"ok": True, "arquivo": os.path.expanduser("~/Documentos/athena-relatorio-simulado.txt")})
    try:
        r = subprocess.run([exe], capture_output=True, text=True, timeout=40)
    except Exception as e:  # noqa: BLE001
        return jsonify({"ok": False, "erro": f"não deu: {type(e).__name__}"})
    arq = (r.stdout or "").strip().splitlines()[-1:] or [""]
    if r.returncode != 0 or not arq[0]:
        return jsonify({"ok": False, "erro": "não deu para gerar o relatório"})
    return jsonify({"ok": True, "arquivo": arq[0]})


@app.route("/api/os/pendrive", methods=["GET", "POST"])
def api_os_pendrive():
    """Guardar tudo no pendrive (persistência): estado e criar."""
    b, err = _os_livre()
    if err:
        return err
    if request.method == "GET":
        return jsonify(ajustes_os.pendrive())
    if b.get("acao") == "criar":
        return jsonify(ajustes_os.pendrive_criar(str(b.get("tamanho") or "")))
    return jsonify({"ok": False, "erro": "ação desconhecida"})


@app.route("/api/os/tecla", methods=["POST"])
def api_os_tecla():
    """athena-tecla (atalhos do Openbox): Ctrl+Shift+Esc abre o gerenciador de tarefas na tela da Athena."""
    b, err = _os_livre()
    if err:
        return err
    r = servicos_os.pedir(str(b.get("k") or ""))
    if r.get("ok") and not os.environ.get("ATHENA_SISTEMA_SIMULA"):
        athena_os.camada(True)
    return jsonify(r)


# ---------------------------------------------------------------- Athena System · fase 4: Configurações
@app.route("/api/os/ajustes", methods=["GET", "POST"])
def api_os_ajustes():
    """Geral: versão/atualização, armazenamento, data/hora/idioma, Windows; e as ações dessas linhas."""
    global WEATHER_CITY
    b, err = _os_json()
    if err or _os_travado():
        return err or _os_travado()
    if request.method == "GET":
        return jsonify(ajustes_os.geral())
    acao = str(b.get("acao") or "")
    if acao == "cidade":
        r = ajustes_os.mudar_cidade(str(b.get("cidade") or ""))
        if r.get("ok"):
            WEATHER_CITY = r["cidade"]
        return jsonify(r)
    if acao == "opcoes":
        return jsonify({"ok": True, **ajustes_os.mudar(**{k: b[k] for k in ("atualizar", "backup") if k in b})})
    if acao == "backup":
        return jsonify(ajustes_os.backup_agora())
    if acao == "windows":
        return jsonify(ajustes_os.voltar_windows())
    return jsonify({"ok": False, "erro": "ação desconhecida"}), 400


@app.route("/api/os/atualizar", methods=["GET", "POST"])
def api_os_atualizar():
    b, err = _os_json()
    if err or _os_travado():
        return err or _os_travado()
    if request.method == "GET":
        return jsonify(ajustes_os.atualizacao())
    acao = str(b.get("acao") or "")
    if acao == "token":
        return jsonify(ajustes_os.guardar_token(str(b.get("token") or "")))
    if acao == "buscar":
        return jsonify(ajustes_os.buscar())
    if acao == "instalar":
        return jsonify(ajustes_os.atualizar())
    if acao == "voltar":
        return jsonify(ajustes_os.voltar())
    return jsonify({"ok": False, "erro": "ação desconhecida"}), 400


@app.route("/api/os/ia", methods=["GET", "POST"])
def api_os_ia():
    """IA e chaves: a corrente de provedores. A chave nunca volta para a tela (só os 4 últimos caracteres)."""
    b, err = _os_json()
    if err or _os_travado():
        return err or _os_travado()
    if request.method == "GET":
        return jsonify(ajustes_os.ia_estado(agent.llm))
    r = ajustes_os.ia_acao(agent.llm, b)
    return jsonify({**r, **ajustes_os.ia_estado(agent.llm)})


@app.route("/api/os/guardia", methods=["GET", "POST"])
def api_os_guardia():
    b, err = _os_json()
    if err or _os_travado():
        return err or _os_travado()
    if request.method == "GET":
        return jsonify(ajustes_os.guardia_estado())
    return jsonify(ajustes_os.guardia())


@app.route("/api/os/rede", methods=["GET", "POST"])
def api_os_rede():
    """Wi‑Fi na página das Configurações: detalhes da rede atual, desconectar e rede escondida."""
    b, err = _os_json()
    if err or _os_travado():
        return err or _os_travado()
    if request.method == "GET":
        return jsonify(ajustes_os.wifi_detalhe())
    acao = str(b.get("acao") or "")
    if acao == "desconectar":
        return jsonify(ajustes_os.wifi_desconectar())
    if acao == "escondida":
        return jsonify(ajustes_os.wifi_escondida(str(b.get("ssid") or ""), str(b.get("senha") or "")))
    return jsonify({"ok": False, "erro": "ação desconhecida"}), 400


@app.route("/api/os/opcoes", methods=["POST"])
def api_os_opcoes():
    b, err = _os_json()
    if err or _os_travado():
        return err or _os_travado()
    if "teclado" in b:
        return jsonify(athena_os.mudar_teclado(str(b.get("teclado") or "")))
    if "cor_destaque" in b:                    # a cor da Athena: os botões das janelas acompanham
        return jsonify(athena_os.mudar_cor(str(b.get("cor_destaque") or "")))
    if isinstance(b.get("mouse"), dict):       # Geral: mouse e touchpad (velocidade, tamanho e aparência da setinha)
        return jsonify(athena_os.mudar_mouse(b["mouse"]))
    if "tamanho" in b:                         # Aparência: tamanho da interface (zoom em telas grandes)
        return jsonify(athena_os.mudar_tamanho(str(b.get("tamanho") or "")))
    if "janelas" in b or "efeitos" in b:     # Aparência: janelas soltas/tela cheia, efeitos (cantos redondos e animações)
        return jsonify(athena_os.mudar_janelas(str(b["janelas"]) if "janelas" in b else None,
                                               bool(b["efeitos"]) if "efeitos" in b else None))
    k = {n: b[n] for n in ("pedir_senha", "bloquear_descanso", "primeira_vez_ok", "passo") if n in b}
    return jsonify({"ok": True, **athena_os.mudar(**k)})


@app.route("/api/os/chave", methods=["POST"])
def api_os_chave():
    b, err = _os_json()
    if err:
        return err
    if not athena_os.estado()["primeira_vez"]:
        return jsonify({"ok": False, "erro": "use Ajustes → IA e chaves"}), 400
    r = athena_os.salvar_chave(str(b.get("provedor") or ""), str(b.get("chave") or ""), _RAIZ)
    if r.get("ok") and not os.environ.get("ATHENA_SISTEMA_SIMULA"):
        import threading
        threading.Timer(1.5, lambda: os._exit(0)).start()   # religa com a chave nova (o athena-servidor liga de novo)
    return jsonify(r)


@app.route("/api/sistema/wifi", methods=["POST"])
def api_sistema_wifi():
    if not request.is_json:
        return jsonify({"ok": False, "erro": "pedido inválido"}), 400
    return jsonify(sistema.abrir_wifi())


@app.route("/api/sistema/instalar", methods=["POST"])
def api_sistema_instalar():
    if not request.is_json:
        return jsonify({"ok": False, "erro": "pedido inválido"}), 400
    return jsonify(sistema.abrir_instalador())


@app.route("/api/arquivos/instalar", methods=["GET", "POST"])
def api_arquivos_instalar():
    if request.method == "POST":
        b = request.get_json(silent=True) or {}
        return jsonify(arquivos.instalar([str(x) for x in b.get("pacotes") or []]))
    return jsonify(arquivos.estado_instalacao())


@app.route("/api/tor/form", methods=["POST"])
def api_tor_form():
    """O Senhor enviou um formulário do leitor (login, captcha, busca do site…). Vai DIRETO para o site pelo Tor:
    o que ele digitou não passa pela IA, não entra no histórico e não é registrado em lugar nenhum."""
    b = request.get_json(silent=True) or {}
    anon = _anon(b)
    pares = [(str(x[0]), str(x[1])) for x in (b.get("campos") or []) if isinstance(x, (list, tuple)) and len(x) == 2]
    out = {"ok": False, "resumo": "", "payload": {}, "events": [], "label": "", "resumo_max": 6000}
    t0 = time.time()
    try:
        pg = tor.enviar_form(str(b.get("id") or ""), pares, str(b.get("botao") or ""), out["events"].append)
        res = _resultado_pagina(pg, out, anon, t0, out["events"].append)
    except tor.TorErro as e:
        return jsonify({"ok": False, "erro": str(e), "events": out["events"]})
    pares.clear()
    host = (res["payload"].get("tor") or {}).get("host") or ""
    # no histórico só fica QUE houve um envio (para a IA entender a página seguinte), nunca o conteúdo
    _remember(f"[o Senhor enviou um formulário no leitor do Tor ({host[:30]})]", "[a interface mostrou a resposta do site no leitor]\n" + res["resumo"][:500])
    return jsonify({"ok": True, "events": res["events"], **res["payload"]})


@app.route("/api/tor/download", methods=["POST"])
def api_tor_download():
    """Downloads do Modo Tor: preparar (link) → o Senhor confirma → baixa para dados/tor/downloads. Cancelar a qualquer hora."""
    b = request.get_json(silent=True) or {}
    try:
        if b.get("confirmar"):
            return jsonify(tor.confirmar_download(str(b["confirmar"])))
        if b.get("cancelar"):
            tor.cancelar_download(str(b["cancelar"]))
            return jsonify(tor.estado_download(str(b["cancelar"])) or {})
        if b.get("pasta"):
            ok = tor.abrir_pasta()
            if ok:
                _para_os_apps()
            return jsonify({"ok": ok, "pasta": tor.pasta_downloads()})
        if b.get("link"):
            return jsonify(tor.preparar_download(str(b["link"]), str(b.get("pagina") or "")))
    except tor.TorErro as e:
        return jsonify({"erro": str(e)}), 400
    return jsonify({"erro": "pedido vazio"}), 400


@app.route("/api/tor/downloads")
def api_tor_downloads():
    ids = [x for x in (request.args.get("ids") or "").split(",") if x]
    if ids:
        return jsonify({"downloads": [d for d in (tor.estado_download(i) for i in ids) if d]})
    return jsonify({"downloads": tor.downloads()[:30]})


@app.route("/api/tor/abrir", methods=["POST"])
def api_tor_abrir():
    """Clique num link dentro do leitor: abre a próxima página direto (sem IA)."""
    b = request.get_json(silent=True) or {}
    anon = _anon(b)
    tool = "tor_buscar" if b.get("busca") else "tor_abrir"
    res = _executa_tor({"tool": tool, "label": "", "args": {"link": str(b.get("link") or ""), "onde": str(b.get("onde") or ""), "busca": str(b.get("busca") or "")}}, anon, None)
    if res["ok"]:
        _remember(f"[o Senhor abriu pelo leitor do Tor: {str(b.get('link') or b.get('busca'))[:120]}]", "[a interface mostrou a página no leitor]\n" + res["resumo"][:500])
    return jsonify({"ok": res["ok"], "erro": "" if res["ok"] else res["resumo"], "events": res["events"], **res["payload"]})


def _gerente_on(body: dict) -> bool:
    return not body.get("no_router") and body.get("gerente", True) is not False and gerente.enabled()


def _gctx(body: dict) -> dict:
    return {"player_active": bool(body.get("player_active"))}


def gerente_reply(user_message: str, mode: str, body: dict, llm=None) -> dict | None:
    """O Gerente: pedidos escritos de outro jeito → o comando certo (ou uma pergunta com botões)."""
    if not _gerente_on(body):
        return None
    logs = []
    try:
        d = gerente.route(user_message, _gctx(body), agent.llm if llm is None else llm, log=logs.append)
    except Exception as e:
        print(f"[gerente] erro: {type(e).__name__}: {e}")
        return None
    if not d:
        return None
    events = [{"type": "info", "msg": m} for m in logs]
    info = {"tool": d["tool"], "via": d["via"], "canonical": d["canonical"], "label": d["label"]}
    if d["do"] == "act":
        res = local_reply(d["canonical"], mode, {**body, "player_active": body.get("player_active")})
        if not res:
            print(f"[gerente] o comando canônico não funcionou: {d['canonical']!r}")
            return None
        res["events"] = events + list(res.get("events") or [])
        res["gerente"] = info
        return res
    reply = gerente.ask_line(d["label"], mode)
    _remember(user_message, reply)
    events.append({"type": "warn", "msg": f"Gerente em dúvida: perguntando se é para {d['label']}"})
    return _local(reply, events=events, confirm={**info, "original": user_message, "offline": d.get("offline", False)})


def _local(reply: str, events: list, **extra) -> dict:
    return {"reply": reply, "shell_commands": [], "images": [], "generated": [], "sources": [], "events": events,
            "meta": {"model": "comando local (sem IA)", "elapsed": 0}, **extra}


_TL = threading.local()   # .captura = lista → as ações rodam "caladas" (quem registra a conversa é o agente)


def _remember(user_message: str, reply: str) -> None:
    cap = getattr(_TL, "captura", None)
    if cap is not None:
        cap.append(reply)
        return
    h = agent.historico(anonimo.ativo())   # no anônimo, a conversa fica só no histórico dele
    h.append({"role": "user", "content": user_message})
    h.append({"role": "assistant", "content": reply})


# ---------------------------------------------------------------- 🎭 modo anônimo
def _anon(body: dict | None) -> bool:
    """Anônimo se o servidor OU a página disserem que está ligado (na dúvida, protege)."""
    if body and body.get("anonimo") and not anonimo.ativo():
        anonimo.ligar(True)
        agent.hist_anon = []
        _ULT.pop(True, None)
    return anonimo.ativo()


def _llm_para(anon: bool):
    return anonimo.cliente(agent.llm) if anon else agent.llm


# ---------------------------------------------------------------- 🧠 seletor de modelo
def _llm_escolhido(body: dict, anon: bool, modo: str):
    """O cliente da IA para este pedido, conforme o seletor. Devolve (cliente, anônimo?).
    DeepSeek e MeroMero (só no Evil) ligam o modo anônimo sozinhos."""
    escolha = str(body.get("modelo") or "auto")
    esforco = str(body.get("esforco") or "")
    if escolha == "auto":
        base = _llm_para(anon)
        if not esforco:
            return base, anon
        c = modelos.cliente(base, "auto", modo, esforco)
        return c, anon
    inf = modelos.info(escolha)
    if inf.get("anon") and not anon:
        if not modelos._modo_ok(inf, modo):
            raise modelos.Escolha(f"o {inf['nome']} é exclusivo do modo Evil.")
        anonimo.ligar(True)
        agent.hist_anon = []
        anon = True
    c = modelos.cliente(agent.llm, escolha, modo, esforco)
    c.anonimo = c.anonimo or anon
    return c, anon


def _llm_leve(llm, anon: bool, user_message: str):
    """"ok", "valeu", "kkk", "boa noite": quem responde é o modelo pequeno (cota separada), com a mesma personalidade.
    Só no Automático e fora do anônimo — modelo escolhido à mão e anônimo são sempre respeitados."""
    if anon or getattr(llm, "anonimo", False) or llm.escolhido or not intencao.trivial(user_message):
        return None
    aux = agent.llm.auxiliar()
    return aux if aux.providers and aux.providers[0] is not agent.llm.providers[0] else None


def _llm_fundo(llm, anon: bool):
    """Para as tarefas de apoio (Gerente): nunca um modelo "estrito" (DeepSeek); fora do anônimo, a corrente normal."""
    if not anon:
        return agent.llm
    return modelos.sem_estritos(llm)


def _msg_escolha(e: Exception) -> str:
    return ("modo anônimo: " if isinstance(e, anonimo.SemProvedor) else "seletor de modelo: ") + str(e)


def _msg_falha(llm, e: Exception) -> str:
    if llm is not None and llm.escolhido:
        nome = (modelos.info(llm.escolhido) or {}).get("nome") or llm.escolhido.partition(":")[2] or llm.escolhido
        if getattr(e, "status", 0) == 413:
            return f"não enviei para o {nome}: {str(e)[:240]}"
        return f"o modelo escolhido ({nome}) não respondeu: {str(e)[:220]}"
    return f"falha ao chamar o provedor de LLM: {e}"


@app.route("/api/modelos")
def api_modelos():
    modo = str(request.args.get("modo") or "bom")
    return jsonify({"modelos": modelos.lista(agent.llm, modo), "padrao": "auto",
                    "beaver": modelos.beaver_cfg() is not None,
                    "esforcos": [{"id": "", "nome": "Padrão", "desc": "O que o modelo costuma usar"},
                                 {"id": "baixo", "nome": "Baixo", "desc": "Responde mais rápido, pensa menos"},
                                 {"id": "medio", "nome": "Médio", "desc": "Equilíbrio entre rapidez e cuidado"},
                                 {"id": "alto", "nome": "Alto", "desc": "Pensa mais antes de responder"}]})


def _llm_atual():
    """O cliente da IA para partes que não recebem o pedido (Diretor, holograma). None = sem IA.
    Nunca um modelo "estrito" (DeepSeek): pedidos soltos assim quebrariam as regras de cache dele."""
    if not anonimo.ativo():
        return agent.llm
    try:
        return modelos.sem_estritos(anonimo.cliente(agent.llm))
    except anonimo.SemProvedor:
        return None


ANON_MEM = re.compile(r"o que (?:voc[eê]|vc) (?:sabe|lembra|guardou|aprendeu) (?:sobre|de) mim|\b(?:minha|sua) mem[oó]ria\b", re.I)


def anon_memoria_reply(user_message: str, mode: str) -> dict | None:
    """No anônimo, pedidos para a memória são respondidos aqui, sem IA e sem tocar na memória."""
    if not (memoria.comando(user_message) or PERCEBEU.search(user_message) or ANON_MEM.search(user_message[:200])):
        return None
    linhas = {
        "evil": "Modo anônimo, Senhor: aqui eu não sei quem você é e não guardo nada. Desliga a máscara se quiser que eu lembre.",
        "medio": "Tô no modo anônimo, Senhor: não uso a memória nem guardo nada agora. Desliga a máscara que eu volto a lembrar.",
        "bom": "Estamos no modo anônimo, meu Senhor: não uso nem guardo nada da memória agora. Ao desligar, volto a lembrar de tudo.",
    }
    reply = linhas.get(mode, linhas["bom"])
    _remember(user_message, reply)
    return _local(reply, events=[{"type": "warn", "msg": "modo anônimo: memória desligada (nada foi lido nem guardado)"}])


@app.route("/api/anonimo", methods=["GET", "POST"])
def api_anonimo():
    """GET: estado e opções · POST {on} liga/desliga · POST {provedor, iniciar} ajusta."""
    if request.method == "POST":
        b = request.get_json(silent=True) or {}
        if "on" in b:
            anonimo.ligar(bool(b["on"]))
            agent.hist_anon = []        # ao ligar e ao desligar: a conversa anônima some
            _ULT.pop(True, None)
            arquivos.limpar_anonimo()   # ... e os arquivos que ela fez no anônimo (só existiam na memória)
            _ARQ_ULT.pop(True, None)
        if "provedor" in b or "iniciar" in b:
            anonimo.ajustar(b.get("provedor"), b.get("iniciar"))
    c = anonimo.config()
    ok = True
    erro = ""
    try:
        anonimo.cliente(agent.llm)
    except anonimo.SemProvedor as e:
        ok, erro = False, str(e)
    return jsonify({"ativo": anonimo.ativo(), "provedor": c["provedor"], "iniciar": c["iniciar"],
                    "opcoes": anonimo.opcoes(agent.llm), "pronto": ok, "erro": erro})


def music_reply(user_message: str, intent: dict, mode: str, preferred: str = "ask") -> dict:
    """Resposta pronta para pedidos de música e comandos do player."""
    action = intent["action"]
    sp = music.spotify_enabled()
    out = {"shell_commands": [], "images": [], "generated": [], "sources": [],
           "meta": {"model": "player local (sem IA)", "elapsed": 0}}
    if action not in ("play", "playlist", "queue"):
        out.update(reply=music.line(action, mode), music={"action": action},
                   events=[{"type": "info", "msg": f"comando de música: {action}"}])
        reply_hist = out["reply"]
    else:
        q, source = intent["query"], intent["source"]
        if not source and preferred in ("youtube", "spotify"):   # fonte padrão escolhida nas configurações
            source = preferred
        if source == "spotify" and not sp:
            source = "youtube"
        if not source and not sp:
            source = "youtube"  # só existe uma opção: nem pergunta
        if action == "queue" and not source:
            source = "same"          # na fila: usa a mesma fonte da música que está tocando
        ask = source is None
        label = q or ("link da playlist" if action == "playlist" else "")
        kind = "ask" if ask else ("play" if action == "play" else action)
        if kind == "playlist" and not q:
            kind = "playlist_link"
        out.update(reply=music.line(kind, mode, ("playlist " + q) if ask and action == "playlist" else label),
                   music={"action": "ask" if ask else action, "then": action, "query": q, "source": source,
                          "id": intent.get("id", ""), "kind": intent.get("kind", ""), "spotify_enabled": sp},
                   events=[{"type": "info", "msg": f"pedido de música ({action}): \"{label}\""}])
        if not sp:
            out["events"].append({"type": "info", "msg": "Spotify não configurado: usando YouTube"})
        reply_hist = (f"[a interface colocou \"{q}\" na fila de músicas]" if action == "queue" else
                      f"[a interface abriu a playlist \"{label}\" no player]" if action == "playlist" else
                      f"[a interface abriu o player de música com \"{q}\"]")
        # confere ANTES de dizer que está tocando: a música existe e a internet respondeu?
        if not ask and action == "play" and source in ("youtube", "spotify"):
            try:
                achou = _music_busca(source, q)[0]
                out["achou"] = {"title": achou.get("title", ""), "artist": achou.get("artist", ""), "source": source}
            except Exception as e:
                motivo = str(e)[:160] or type(e).__name__
                out.pop("music", None)
                out.update(reply=random.choice(MUSICA_FALHOU.get(mode, MUSICA_FALHOU["bom"])).format(q=q), falhou=motivo,
                           events=out["events"] + [{"type": "err", "msg": f"música: não consegui buscar \"{q}\" no {source} ({motivo})"}])
                reply_hist = f"[a interface tentou tocar \"{q}\" e NÃO conseguiu: {motivo}]"
    # registra no histórico para a IA saber o que está tocando
    _remember(user_message, reply_hist)
    return out


MUSICA_FALHOU = {
    "bom": ["Não consegui tocar \"{q}\" agora, Senhor: a busca não respondeu. Quer que eu tente de novo?",
            "Senhor, \"{q}\" não tocou: não consegui falar com o player. Diga \"tenta de novo\" que eu repito."],
    "medio": ["Deu ruim, Senhor: não consegui puxar \"{q}\" agora. Fala \"de novo\" que eu tento outra vez.",
              "Ih, Senhor, \"{q}\" não rolou — a busca falhou. Tento de novo?"],
    "evil": ["Não tocou, Senhor. A busca por \"{q}\" morreu no caminho. Manda um \"de novo\" aí.",
             "\"{q}\" não foi, humano: a internet me deixou na mão. Quer que eu tente outra vez ou vai ficar olhando?"],
}
_MUSICA_CACHE: dict = {}


def _music_busca(source: str, q: str) -> list[dict]:
    """A busca de música com memória curta: a Athena confere antes de responder e o player reaproveita."""
    k = (source, q.strip().lower())
    hit = _MUSICA_CACHE.get(k)
    if hit and time.time() - hit[0] < 180:
        return hit[1]
    items = music.search(source, q)
    if not items:
        raise RuntimeError("nenhum resultado")
    _MUSICA_CACHE[k] = (time.time(), items)
    if len(_MUSICA_CACHE) > 40:
        _MUSICA_CACHE.pop(next(iter(_MUSICA_CACHE)))
    return items


@app.route("/api/gps/route")
def api_gps_route():
    """Recalcula a rota (trocar o modo, inverter partida e chegada) sem procurar os lugares de novo."""
    a = request.args
    try:
        o = {"name": a.get("oname") or "Partida", "label": a.get("olabel") or "", "lat": float(a["olat"]), "lon": float(a["olon"])}
        d = {"name": a.get("dname") or "Destino", "label": a.get("dlabel") or "", "lat": float(a["dlat"]), "lon": float(a["dlon"])}
    except (KeyError, ValueError):
        return jsonify({"error": "coordenadas inválidas"}), 400
    mode = a.get("mode") if a.get("mode") in gps.MODES else "car"
    res = gps.route(o, d, mode)
    if res.get("error"):
        return jsonify({"error": res["error"]}), 502
    return jsonify({"orig": o, "dest": d, "mode": mode, "routes": res["routes"], "source": res["source"], "links": gps.links(o, d, mode)})


@app.route("/api/gps/search")
def api_gps_search():
    q = (request.args.get("q") or "").strip()
    near = None
    try:
        near = {"lat": float(request.args["lat"]), "lon": float(request.args["lon"])}
    except (KeyError, ValueError):
        pass
    if not q:
        return jsonify({"error": "vazio"}), 400
    p = gps.search(q, near)
    return jsonify({"place": p} if p else {"error": "não encontrei"})


@app.route("/api/gps/reverse")
def api_gps_reverse():
    try:
        lat, lon = float(request.args["lat"]), float(request.args["lon"])
    except (KeyError, ValueError):
        return jsonify({"error": "coordenadas inválidas"}), 400
    return jsonify({"label": gps.reverse(lat, lon)})


@app.route("/api/gps/qr")
def api_gps_qr():
    u = (request.args.get("u") or "").strip()
    if not re.match(r"^https://", u) or len(u) > 200:
        return jsonify({"error": "link inválido"}), 400
    return Response(qrcode_svg.svg(u), mimetype="image/svg+xml", headers={"Cache-Control": "max-age=86400"})


# ---------------------------------------------------------------- 🐷 holograma de qualquer coisa
@app.route("/api/holo/start", methods=["POST"])
def api_holo_start():
    b = request.get_json(silent=True) or {}
    q = str(b.get("q") or "").strip()[:60]
    if not q:
        return jsonify({"error": "diga o que mostrar"}), 400
    return jsonify({"job": holograma.start(q, _llm_atual(), int(b.get("attempt") or 0)), "q": q})


@app.route("/api/holo/job/<jid>")
def api_holo_job(jid):
    j = holograma.job(jid)
    return jsonify(j) if j else (jsonify({"error": "trabalho não encontrado"}), 404)


@app.route("/api/holo/model/<key>")
def api_holo_model(key):
    m = holograma.model_json(key)
    return jsonify(m) if m else (jsonify({"error": "modelo não encontrado"}), 404)


@app.route("/api/holo/layers/<key>")
def api_holo_layers(key):
    try:
        d = holograma.layers_for(key)
    except Exception as e:      # noqa: BLE001
        print(f"[holograma] camadas {key}: {type(e).__name__}: {e}")
        d = None
    return jsonify(d) if d else (jsonify({"error": "sem camadas para este modelo"}), 404)


@app.route("/api/holo/forget", methods=["POST"])
def api_holo_forget():
    keys = (request.get_json(silent=True) or {}).get("keys") or []
    n, size = holograma.forget(keys[:50])
    if n:
        print(f"[holograma] apaguei {n} arquivos ({size / 1e6:.1f} MB) dos modelos fechados")
    return jsonify({"files": n, "bytes": size})


@app.route("/api/holo/anatomy/<key>")
def api_holo_anatomy(key):
    flip = request.args.get("flip") in ("1", "true")
    try:
        d = holograma.anatomy_for(key, _llm_atual(), flip)
    except Exception as e:      # noqa: BLE001
        print(f"[holograma] anatomia {key}: {type(e).__name__}: {e}")
        d = None
    return jsonify(d) if d else (jsonify({"error": "sem anatomia para este modelo"}), 404)


@app.route("/api/holo/anatomy/<key>/part/<int:part>")
def api_holo_anatomy_part(key, part):
    try:
        d = holograma.anatomy_detail(key, part, request.args.get("flip") in ("1", "true"))
    except Exception as e:      # noqa: BLE001
        print(f"[holograma] anatomia {key}/{part}: {type(e).__name__}: {e}")
        d = None
    return jsonify(d) if d else (jsonify({"error": "sem esta parte"}), 404)


@app.route("/api/holo/detail/<key>/<int:part>")
def api_holo_detail(key, part):
    d = holograma.detail(key, part)
    return jsonify(d) if d else (jsonify({"error": "sem detalhe"}), 404)


@app.route("/api/holo/tex/<key>/<int:i>")
def api_holo_tex(key, i):
    t = holograma.texture_path(key, i)
    if not t:
        return jsonify({"error": "textura não encontrada"}), 404
    return send_file(t[0], mimetype=t[1] or None, max_age=86400)


@app.route("/api/iss")
def api_iss():
    try:
        return jsonify(iss.snapshot(with_region=request.args.get("region", "1") != "0"))
    except Exception as e:
        return jsonify({"error": f"{type(e).__name__}: {e}"}), 502


@app.route("/api/sats")
def api_sats():
    try:
        return jsonify(satellites.snapshot(int(request.args.get("n", 1000))))
    except Exception as e:
        return jsonify({"error": f"{type(e).__name__}: {e}"}), 502


@app.route("/api/clima")
def api_clima():
    try:
        lat, lon = float(request.args["lat"]), float(request.args["lon"])
        return jsonify(clima.snapshot(lat, lon, request.args.get("name", "")))
    except (KeyError, ValueError):
        return jsonify({"error": "lat/lon inválidos"}), 400
    except Exception as e:
        return jsonify({"error": str(e)}), 502


@app.route("/api/clima/alert")
def api_clima_alert():
    """Alerta de chuva da sua cidade (WEATHER_CITY): vai chover nas próximas 2 h?"""
    try:
        return jsonify(clima.alert())
    except Exception as e:
        return jsonify({"error": str(e)}), 502


@app.route("/api/flights")
def api_flights():
    """Aviões ao vivo em volta de um ponto (lat, lon)."""
    try:
        lat, lon = float(request.args["lat"]), float(request.args["lon"])
        return jsonify(flights.snapshot(lat, lon, request.args.get("name", "")))
    except (KeyError, ValueError):
        return jsonify({"error": "lat/lon inválidos"}), 400
    except Exception as e:
        return jsonify({"error": str(e)}), 502


@app.route("/api/flights/find")
def api_flights_find():
    code = re.sub(r"[^A-Za-z0-9]", "", request.args.get("code", ""))[:10]
    if not code:
        return jsonify({"error": "sem código"}), 400
    try:
        return jsonify(flights.find(code))
    except Exception as e:
        return jsonify({"error": str(e)}), 502


@app.route("/api/flights/route")
def api_flights_route():
    return jsonify({"route": flights.route(request.args.get("cs", ""))})


@app.route("/api/gallery")
def api_gallery():
    return jsonify({"items": gallery.listing()})


@app.route("/api/gallery/<iid>", methods=["GET", "DELETE", "POST"])
def api_gallery_item(iid):
    """GET: a imagem (?m=480: miniatura · ?dl=1: baixar) · DELETE: apaga · POST: favoritar/desfavoritar."""
    if not iid.isalnum():
        return jsonify({"error": "id inválido"}), 400
    if request.method == "DELETE":
        return jsonify({"ok": gallery.remove(iid)})
    if request.method == "POST":
        fav = gallery.toggle_fav(iid)
        return jsonify({"ok": fav is not None, "fav": fav})
    original = gallery.path_of(iid)
    if not original:
        return jsonify({"error": "não encontrada"}), 404
    # ?m=480 → miniatura para a grade (se o Pillow estiver instalado; senão vai a original)
    m = request.args.get("m", "")
    path = gallery.miniatura(iid, int(m)) if m.isdigit() and request.args.get("dl") != "1" else original
    path = path or original
    return send_file(path, max_age=86400, as_attachment=request.args.get("dl") == "1",
                     download_name="athena_" + os.path.basename(original))


@app.route("/api/tts/status")
def api_tts_status():
    c = tts.config()
    return jsonify({"enabled": tts.enabled(), "voice": tts.voice(), "engine": tts.motor(), "config": c})


@app.route("/api/tts")
def api_tts():
    """A Athena fala: devolve a frase em áudio (com cache). voz/tom/vel = experimentar sem salvar (Provador)."""
    text = (request.args.get("text") or "").strip()
    if not text:
        return jsonify({"error": "texto vazio"}), 400
    def num(k):
        try:
            return int(request.args[k]) if k in request.args else None
        except ValueError:
            return None
    anon = anonimo.ativo() and not request.args.get("voz")   # o Provador (com voz=) toca frases de exemplo
    try:
        path, tipo = tts.speak(text, request.args.get("voz") or None, num("tom"), num("vel"), guardar=not anon,
                               fixa=request.args.get("fixa") == "1")
    except LookupError as e:          # voz do navegador: quem fala é a página
        return jsonify({"error": str(e), "navegador": True}), 409
    except Exception as e:
        return jsonify({"error": str(e)}), 503
    if isinstance(path, bytes):       # modo anônimo: o áudio não fica guardado em lugar nenhum
        return Response(path, mimetype=tipo, headers={"Cache-Control": "no-store"})
    resp = send_file(path, mimetype=tipo, max_age=0)
    resp.headers["Cache-Control"] = "no-store"         # quem guarda é a página (na memória); o arquivo some depois da fala
    resp.headers["X-Voz-Arquivo"] = "" if request.args.get("fixa") == "1" else os.path.basename(path)
    resp.headers["Access-Control-Expose-Headers"] = "X-Voz-Arquivo"
    return resp


@app.route("/api/tts/fim", methods=["POST"])
def api_tts_fim():
    """A página terminou de tocar estas falas: os arquivos somem 2 segundos depois."""
    b = request.get_json(silent=True) or {}
    return jsonify({"marcados": tts.terminou_de_falar([str(x) for x in (b.get("arquivos") or [])][:200])})


@app.route("/api/voz", methods=["GET", "POST"])
def api_voz():
    """Configuração da voz (Provador de vozes)."""
    if request.method == "POST":
        c = tts.salvar(request.get_json(silent=True) or {})
        logging_voz = c["voz"].split(":", 1)
        print(f"[Athena] voz: {logging_voz[1]} ({logging_voz[0]}) · tom {c['tom']:+d} · velocidade {c['velocidade']}% · filtro {c['filtro']}%")
        return jsonify(c)
    return jsonify(tts.config())


@app.route("/api/voz/vozes")
def api_voz_vozes():
    return jsonify(tts.vozes())


@app.route("/api/voz/kokoro", methods=["GET", "POST"])
def api_voz_kokoro():
    """Estado da voz Kokoro (no PC). POST = instalar (pip + download do modelo + teste)."""
    return jsonify(tts.kokoro_instalar() if request.method == "POST" else tts.kokoro_estado())


@app.route("/api/director", methods=["POST"])
def api_director():
    """Cérebro Athena: decide se a pergunta vira uma animação no globo e devolve o roteiro."""
    b = request.get_json(silent=True) or {}
    llm = _llm_atual()
    if llm is None:
        return jsonify({"show": False, "why": "modo anônimo sem provedor configurado"})
    try:
        scene = director.direct(llm, str(b.get("question") or ""), str(b.get("answer") or ""),
                                b.get("sources") or [], str(b.get("mode") or "bom"), str(b.get("brain") or "auto"))
    except Exception as e:
        scene = {"show": False, "why": f"{type(e).__name__}: {e}"}
    return jsonify(scene)


_ATLAS_EXTRA = {}


@app.route("/api/atlas/states")
def api_atlas_states():
    """Divisas de estados/províncias (baixadas e guardadas na primeira vez)."""
    st = states.status()
    if not st.get("ready"):
        return jsonify(st), 202
    with open(states.PATH, encoding="utf-8") as f:
        resp = Response(f.read(), mimetype="application/json")
    resp.headers["Cache-Control"] = "max-age=86400"
    return resp


@app.route("/api/atlas/extra")
def api_atlas_extra():
    """Rios (1:50m) e cidades (com população) para o globo de perto (voos, clima)."""
    if not _ATLAS_EXTRA:
        base = caminhos.ATLAS
        with open(os.path.join(base, "lines.json"), encoding="utf-8") as f:
            lines = json.load(f)
        rivers = [seg for r in lines.values() for seg in r.get("l", []) if len(seg) >= 2]
        with open(os.path.join(base, "gazetteer.json"), encoding="utf-8") as f:
            gz = json.load(f)
        cities = sorted(([g["n"], g["la"], g["lo"], int(g.get("pop") or 0), int(g.get("cap") or 0)]
                         for g in gz if g.get("k") == "city" and (g.get("pop") or 0) >= 30000), key=lambda c: -c[3])
        _ATLAS_EXTRA["data"] = json.dumps({"rivers": rivers, "cities": cities}, separators=(",", ":"), ensure_ascii=False)
    resp = Response(_ATLAS_EXTRA["data"], mimetype="application/json")
    resp.headers["Cache-Control"] = "max-age=86400"
    return resp


@app.route("/api/atlas/coast")
def api_atlas_coast():
    """Contorno dos continentes (Natural Earth 1:110m) para o modo apresentação."""
    hd = request.args.get("hd")   # hd=1: 1:50m com fronteiras e lagos · hd=10: 1:10m (litoral detalhado, para perto)
    name = "coast_10m.json" if hd == "10" else "coast_hd.json" if hd else "coast.json"
    with open(os.path.join(caminhos.ATLAS, name), encoding="utf-8") as f:
        resp = Response(f.read(), mimetype="application/json")
    resp.headers["Cache-Control"] = "max-age=86400"
    return resp


@app.route("/api/quakes")
def api_quakes():
    try:
        region = None
        if request.args.get("rn"):
            region = {"name": request.args["rn"], "match": [m for m in request.args.get("rm", "").split("|") if m]}
        mn = request.args.get("min")
        return jsonify(quakes.snapshot(request.args.get("period", "week"), region, float(mn) if mn else None))
    except Exception as e:
        return jsonify({"error": f"{type(e).__name__}: {e}"}), 502


@app.route("/api/quakes/plates")
def api_quakes_plates():
    return jsonify(quakes.plates())


@app.route("/api/quakes/alerts")
def api_quakes_alerts():
    try:
        return jsonify({"items": quakes.alerts(float(request.args.get("since", 0)))})
    except Exception as e:
        return jsonify({"items": [], "error": f"{type(e).__name__}: {e}"})


@app.route("/api/iss/passes")
def api_iss_passes():
    try:
        return jsonify(iss.passes())
    except Exception as e:
        return jsonify({"error": f"{type(e).__name__}: {e}"}), 502


@app.route("/api/music/search")
def api_music_search():
    source = request.args.get("source", "youtube")
    q = request.args.get("q", "").strip()
    if not q:
        return jsonify({"error": "busca vazia"}), 400
    try:
        return jsonify({"source": source, "items": _music_busca(source, q)})
    except Exception as e:
        return jsonify({"error": str(e)}), 502


@app.route("/api/music/playlist")
def api_music_playlist():
    source = request.args.get("source", "youtube")
    q, pid, kind = request.args.get("q", "").strip(), request.args.get("id", "").strip(), request.args.get("kind", "playlist") or "playlist"
    if not q and not pid:
        return jsonify({"error": "playlist vazia"}), 400
    try:
        if source == "spotify":
            return jsonify(music.spotify_playlist(q, pid, kind))
        return jsonify(music.youtube_playlist(q, pid))
    except Exception as e:
        return jsonify({"error": str(e)}), 502


@app.route("/api/music/radio")
def api_music_radio():
    """Fila acabou → mais músicas no estilo (modo rádio)."""
    ex = set(x for x in request.args.get("exclude", "").split(",") if x)
    try:
        return jsonify({"items": music.radio(request.args.get("source", "youtube"), request.args.get("artist", ""),
                                             request.args.get("title", ""), ex)})
    except Exception as e:
        return jsonify({"error": str(e)}), 502


@app.route("/api/upload", methods=["POST"])
def api_upload():
    f = request.files.get("file")
    if not f or not f.filename:
        return jsonify({"error": "nenhum arquivo enviado"}), 400
    try:
        return jsonify(attachments.save_upload(f.filename, f.read()))
    except attachments.AttachmentError as e:
        return jsonify({"error": str(e)}), 400
    except Exception as e:
        return jsonify({"error": f"não foi possível ler o arquivo: {e}"}), 400


@app.errorhandler(413)
def too_large(_e):
    return jsonify({"error": "arquivo grande demais (limite de 20 MB)"}), 413


@app.route("/api/stats")
def api_stats():
    disk = psutil.disk_usage("/")
    vmem = psutil.virtual_memory()
    uptime = int(time.time() - SERVER_START)
    return jsonify(
        {
            "cpu_percent": psutil.cpu_percent(interval=0.2),
            "ram_percent": vmem.percent,
            "ram_used_gb": round(vmem.used / (1024 ** 3), 1),
            "ram_total_gb": round(vmem.total / (1024 ** 3), 1),
            "disk_used_gb": round(disk.used / (1024 ** 3), 1),
            "disk_total_gb": round(disk.total / (1024 ** 3), 1),
            "uptime_seconds": uptime,
            "commands": STATE["commands"],
        }
    )


@app.route("/api/weather")
def api_weather():
    city = request.args.get("city", WEATHER_CITY).strip()
    if not city:
        return jsonify({"error": "defina WEATHER_CITY no .env ou passe ?city="}), 400

    try:
        geo = http.get(
            "https://geocoding-api.open-meteo.com/v1/search",
            params={"name": city, "count": 1, "language": "pt"},
            timeout=10,
        ).json()
        results = geo.get("results")
        if not results:
            return jsonify({"error": f"cidade '{city}' não encontrada"}), 404

        loc = results[0]
        fc = http.get(
            "https://api.open-meteo.com/v1/forecast",
            params={
                "latitude": loc["latitude"],
                "longitude": loc["longitude"],
                "current": "temperature_2m,relative_humidity_2m,apparent_temperature,"
                           "wind_speed_10m,weather_code",
                "daily": "weather_code,temperature_2m_max,temperature_2m_min,"
                         "precipitation_probability_max",
                "timezone": "auto",
                "forecast_days": 7,
            },
            timeout=10,
        ).json()
        cur = fc["current"]
        desc, icon = WEATHER_CODES.get(cur["weather_code"], ("—", "🌡️"))

        daily = []
        d = fc.get("daily") or {}
        for i, day in enumerate(d.get("time") or []):
            ddesc, dicon = WEATHER_CODES.get(d["weather_code"][i], ("—", "🌡️"))
            rain = (d.get("precipitation_probability_max") or [None] * 7)[i]
            daily.append({
                "date": day,
                "max": round(d["temperature_2m_max"][i]),
                "min": round(d["temperature_2m_min"][i]),
                "rain": rain,
                "icon": dicon,
                "description": ddesc,
            })

        return jsonify(
            {
                "city": loc.get("name", city),
                "country": loc.get("country", ""),
                "temp": round(cur["temperature_2m"], 1),
                "feels_like": round(cur["apparent_temperature"], 1),
                "humidity": cur["relative_humidity_2m"],
                "wind": cur["wind_speed_10m"],
                "description": desc,
                "icon": icon,
                "daily": daily,
            }
        )
    except Exception as e:
        return jsonify({"error": f"falha ao buscar clima: {e}"}), 502


@app.route("/api/image")
def api_image():
    """Gera (ou devolve da memória) a imagem pedida: Hugging Face → Pollinations."""
    from urllib.parse import quote as q
    prompt = request.args.get("prompt", "").strip()[:900]
    if not prompt:
        return jsonify({"error": "descrição vazia"}), 400
    try:
        w = min(2048, max(256, int(request.args.get("w", 1024))))
        h = min(2048, max(256, int(request.args.get("h", 1024))))
        seed = int(request.args.get("seed", 1))
    except ValueError:
        return jsonify({"error": "parâmetros inválidos"}), 400
    try:
        img = image_gen.generate(prompt, w, h, seed)
    except Exception as e:
        return jsonify({"error": str(e)}), 502
    try:
        if not anonimo.ativo():   # modo anônimo: a imagem aparece no chat, mas não vai para a galeria
            gallery.add(img["data"], img["mime"], "gerada", prompt, img.get("source", ""), {"w": w, "h": h, "seed": seed})
    except Exception as e:
        print("[galeria] não salvou:", e)
    resp = Response(img["data"], mimetype=img["mime"])
    resp.headers["X-Athena-Source"] = img["source"]
    resp.headers["X-Athena-Notes"] = q(" | ".join(img["notes"]))  # cabeçalho só aceita ASCII
    resp.headers["Cache-Control"] = "private, max-age=3600"
    return resp


@app.route("/api/edit/<job_id>")
def api_edit(job_id):
    """Endereço antigo: espera a edição e devolve a foto (as edições novas usam /api/edicao)."""
    try:
        img = image_edit.esperar(job_id)
    except Exception as e:
        return jsonify({"error": str(e)}), 502
    resp = Response(img["data"], mimetype=img["mime"])
    resp.headers["X-Athena-Source"] = img["source"]
    resp.headers["Cache-Control"] = "private, max-age=3600"
    return resp


# ---------------------------------------------------------------- 🖼️ edição de fotos (painel, chat, galeria)
EDITANDO = {
    "bom": ["Começando agora, Senhor: {e}{d}. Acompanhe ao lado da esfera.", "Deixa comigo, Senhor. Aplicando {e}{d} na sua foto.",
            "Com prazer, Senhor: {e}{d}. Em alguns segundos fica pronta."],
    "medio": ["Bora, Senhor: {e}{d} saindo do forno!", "Já tô mexendo na foto, Senhor: {e}{d}.", "Pode deixar, Senhor: {e}{d} vindo aí."],
    "evil": ["Tá, Senhor, vou meter {e}{d} nessa foto. Olha aí do lado.", "{e}{d}? Fácil. Já tô editando essa porra, Senhor.",
             "Segura aí, humano: {e}{d} chegando."],
}


def _edicao_pronta(j: dict):
    """Toda edição que fica pronta vai para a galeria (menos no modo anônimo)."""
    data, mime = j["res"]
    rec = gallery.add(data, mime, "editada", j["prompt"], j["estado"].get("fonte", ""),
                      {"seed": j.get("seed_final") or j["seed"], "style": image_edit.nome(j["estilo"]), "w": j.get("rw"), "h": j.get("rh")})
    return rec["id"] if rec else None


def _escritor_edicao(estilo: str, base: str, pedido: str, modo: str, anon: bool) -> str:
    """O pedido do Senhor (em português) vira a instrução em inglês do editor: DeepSeek no Evil, modelo pequeno nos outros."""
    llm = _llm_atual() if anon else agent.llm
    if llm is None:
        return ""
    txt, _ = modelos.escrever_prompt(llm, "editar", pedido, modo, anon, base=base)
    return txt


image_edit.ao_pronto = _edicao_pronta
image_edit.escritor = _escritor_edicao


@app.route("/api/edicao/estilos")
def api_edicao_estilos():
    modo = str(request.args.get("modo") or "bom")
    return jsonify({"estilos": image_edit.catalogo(modo), "evil": modo == "evil", "space": image_edit.space()})


@app.route("/api/edicao", methods=["POST"])
def api_edicao():
    """Começa uma edição pelo painel: {anexo | galeria | edicao, estilo, pedido, modo, anonimo}."""
    b = request.get_json(silent=True) or {}
    modo = str(b.get("modo") or "bom")
    estilo = str(b.get("estilo") or "")
    pedido = " ".join(str(b.get("pedido") or "").split())[:400]
    anon = _anon(b)
    if estilo not in image_edit.styles():
        return jsonify({"error": "estilo desconhecido"}), 400
    if not image_edit.permitido(estilo, modo):
        return jsonify({"error": image_edit.locked_line(modo), "bloqueado": True}), 403
    data = mime = None
    nome_foto = "foto"
    if b.get("anexo"):
        att = attachments.get(str(b["anexo"]))
        if not att or att.get("kind") != "image":
            return jsonify({"error": "a foto anexada não está mais na memória; anexe de novo"}), 404
        cab, _, b64 = att["data_url"].partition(",")
        data, mime, nome_foto = base64.b64decode(b64), cab[5:].split(";")[0], att["name"]
        attachments.take(str(b["anexo"]))
    elif b.get("edicao"):
        f = image_edit.fonte(str(b["edicao"]))
        if b.get("original"):
            f = image_edit.imagem(str(b["edicao"]), "original") or f
        if not f:
            return jsonify({"error": "essa edição não está mais na memória"}), 404
        data, mime = f
        nome_foto = "edição anterior"
    elif b.get("galeria"):
        caminho = gallery.path_of(str(b["galeria"]))
        if not caminho:
            return jsonify({"error": "essa imagem não está mais na galeria"}), 404
        with open(caminho, "rb") as fh:
            data = fh.read()
        mime = mimetypes.guess_type(caminho)[0] or "image/png"
        nome_foto = "imagem da galeria"
    else:
        return jsonify({"error": "nenhuma foto"}), 400
    it = image_edit.criar(data, mime, estilo, "", pedido, modo, anon, de=b.get("edicao") or b.get("galeria"))
    det = f" ({pedido[:60]})" if pedido else ""
    reply = random.choice(EDITANDO.get(modo, EDITANDO["bom"])).format(e=it["estilo_nome"], d=det)
    _remember(f"[o Senhor pediu pelo painel: editar a {nome_foto} no estilo {it['estilo_nome']}" + (f" — \"{pedido}\"" if pedido else "") + "]",
              f"[a interface começou a editar a foto: {it['estilo_nome']}]")
    return jsonify({"reply": reply, "generated": [it], "events": [{"type": "info", "msg": f"edição de foto: {it['estilo_nome']} ({it['width']}×{it['height']})"}]})


@app.route("/api/edicao/<jid>")
def api_edicao_estado(jid):
    e = image_edit.estado(jid)
    return jsonify(e) if e else (jsonify({"error": "edição não encontrada (o servidor foi reiniciado?)", "fase": "falhou"}), 404)


@app.route("/api/edicao/<jid>/<qual>")
def api_edicao_imagem(jid, qual):
    if qual not in ("imagem", "original"):
        return jsonify({"error": "não existe"}), 404
    r = image_edit.imagem(jid, "original" if qual == "original" else "resultado")
    if not r:
        return jsonify({"error": "ainda não está pronta"}), 404
    resp = Response(r[0], mimetype=r[1])
    resp.headers["Cache-Control"] = "private, max-age=3600"
    if request.args.get("dl"):
        ext = (r[1].split("/")[-1] or "png").replace("jpeg", "jpg")
        resp.headers["Content-Disposition"] = f"attachment; filename=athena-edicao-{jid}.{ext}"
    return resp


@app.route("/api/edicao/<jid>/cancelar", methods=["POST"])
def api_edicao_cancelar(jid):
    return jsonify({"ok": image_edit.cancelar(jid)})


@app.route("/api/imagens/config", methods=["GET", "POST"])
def api_imagens_config():
    if request.method == "POST":
        image_gen.ajustar(str((request.get_json(silent=True) or {}).get("gerador") or "auto"))
    return jsonify({"gerador": image_gen.preferido(), "opcoes": image_gen.opcoes()})


@app.route("/api/transcribe", methods=["GET", "POST"])
def api_transcribe():
    """GET: diz se a transcrição pelo Groq está disponível. POST: transcreve o áudio enviado."""
    if request.method == "GET":
        return jsonify({"enabled": voice.enabled()})
    if not voice.enabled():
        return jsonify({"error": "sem GROQ_API_KEY no .env", "fallback": True}), 400
    f = request.files.get("audio")
    if not f:
        return jsonify({"error": "nenhum áudio enviado"}), 400
    data = f.read()
    if len(data) < 1500:
        return jsonify({"text": ""})
    try:
        return jsonify({"text": voice.transcribe(data, f.mimetype or "audio/webm")})
    except Exception as e:
        return jsonify({"error": str(e)}), 502


@app.route("/api/news")
def api_news():
    return jsonify(news.get(force=request.args.get("force") == "1"))


@app.route("/api/news/highlights")
def api_news_highlights():
    return jsonify(news.highlights())


@app.route("/api/tasks", methods=["GET", "POST"])
def api_tasks():
    if request.method == "POST":
        text = ((request.json or {}).get("text") or "").strip()
        if not text:
            return jsonify({"error": "tarefa vazia"}), 400
        tasks.add(text)
    return jsonify(tasks.all_tasks())


@app.route("/api/tasks/<task_id>", methods=["PATCH", "DELETE"])
def api_task(task_id):
    if request.method == "DELETE":
        tasks.remove(task_id)
    else:
        tasks.update(task_id, **{k: v for k, v in (request.json or {}).items() if k in ("text", "done")})
    return jsonify(tasks.all_tasks())


@app.route("/api/tasks/clear-done", methods=["POST"])
def api_tasks_clear():
    tasks.clear_done()
    return jsonify(tasks.all_tasks())


@app.route("/api/providers")
def api_providers():
    return jsonify(agent.llm.describe())


@app.route("/api/quotes")
def api_quotes():
    data = quotes.get_quotes(force=request.args.get("force") == "1")
    status = 200 if data["items"] else 502
    return jsonify(data), status


@app.route("/api/stocks")
def api_stocks():
    """Ações e Ibovespa: symbols=PETR4,VALE3,IBOV"""
    codes = [c for c in re.split(r"[,\s]+", request.args.get("symbols", "IBOV,PETR4,VALE3,ITUB4,BBAS3,CXSE3").upper()) if re.fullmatch(r"[A-Z0-9^.]{2,12}", c)]
    return jsonify(quotes.stocks(codes))


@app.route("/api/economy")
def api_economy():
    return jsonify(quotes.economy(force=request.args.get("force") == "1"))


@app.route("/api/quotes/history")
def api_quotes_history():
    """Histórico detalhado (gráfico grande): code=USD|PETR4|IBOV|SELIC... & kind=fx|stock|econ & period=1D|7D|30D|90D|1A."""
    try:
        kind, code, period = request.args.get("kind", "fx"), request.args.get("code", "USD"), request.args.get("period", "30D")
        if kind in ("stock", "index"):
            return jsonify(quotes.stock_history(code, period))
        if kind == "econ":
            return jsonify(quotes.econ_history(code, period))
        return jsonify(quotes.history(code, period))
    except Exception as e:
        return jsonify({"error": str(e)}), 502


@app.route("/execute", methods=["POST"])
def execute():
    if not ALLOW_SHELL:
        return jsonify({"error": "execução de shell desabilitada no .env"}), 403

    command = request.json.get("command", "")
    if not command:
        return jsonify({"error": "comando vazio"}), 400

    try:
        proc = subprocess.run(
            command,
            shell=True,
            capture_output=True,
            text=True,
            timeout=60,
        )
        return jsonify(
            {
                "stdout": proc.stdout,
                "stderr": proc.stderr,
                "returncode": proc.returncode,
            }
        )
    except subprocess.TimeoutExpired:
        return jsonify({"error": "comando excedeu o tempo limite (60s)"}), 408


# ------------------------------------------------------------ mapa vetorial offline do GPS (mapas.py)
@app.route("/api/mapa/estado")
def api_mapa_estado():
    return jsonify(mapas.estado())


@app.route("/api/mapa/preparar", methods=["POST"])
def api_mapa_preparar():
    regs = (request.get_json(silent=True) or {}).get("regioes")
    return jsonify({"job": mapas.prepara(regs if isinstance(regs, list) else None)})


@app.route("/api/mapa/job/<jid>")
def api_mapa_job(jid):
    j = mapas.job(jid)
    return jsonify(j) if j else (jsonify({"erro": "tarefa não encontrada", "pronto": True}), 404)


@app.route("/api/mapa/responder/<jid>", methods=["POST"])
def api_mapa_responder(jid):
    ok = bool((request.get_json(silent=True) or {}).get("ok"))
    return jsonify({"ok": mapas.responde(jid, ok)})


@app.route("/api/mapa/cancelar/<jid>", methods=["POST"])
def api_mapa_cancelar(jid):
    mapas.cancela(jid)
    return jsonify({"ok": True})


@app.route("/api/mapa/apagar", methods=["POST"])
def api_mapa_apagar():
    return jsonify({"ok": mapas.apaga(str((request.get_json(silent=True) or {}).get("o") or ""))})


@app.route("/api/mapa/precarga", methods=["POST"])
def api_mapa_precarga():
    b = request.get_json(silent=True) or {}
    pts = [(float(p[0]), float(p[1])) for p in (b.get("pts") or []) if isinstance(p, (list, tuple)) and len(p) >= 2][:6000]
    if len(pts) < 2:
        return jsonify({"erro": "rota vazia"}), 400
    return jsonify({"job": mapas.precarrega(pts, b.get("zooms") if isinstance(b.get("zooms"), dict) else {})})


@app.route("/mapas/t/<int:z>/<int:x>/<int:y>.mvt")
def mapas_tile(z, x, y):
    d, origem = mapas.tile(z, x, y)
    if d is None:
        r = Response(status=204 if origem == "vazio" else 503)
        r.headers["Cache-Control"] = "max-age=600" if origem == "vazio" else "no-store"
    else:
        r = Response(d, mimetype="application/x-protobuf")
        if d[:2] == b"\x1f\x8b":
            r.headers["Content-Encoding"] = "gzip"
        r.headers["Cache-Control"] = "max-age=3600"
    r.headers["X-Athena-Mapa"] = origem
    return r


@app.route("/mapas/fonts/<stack>/<faixa>.pbf")
def mapas_fonte(stack, faixa):
    d = mapas.glyph(stack, faixa)
    if not d:
        return Response(status=404)
    r = Response(d, mimetype="application/x-protobuf")
    r.headers["Cache-Control"] = "max-age=604800"
    return r


@app.route("/mapas/dem/<int:z>/<int:x>/<int:y>.png")
def mapas_dem(z, x, y):
    d = mapas.dem(z, x, y)
    if not d:
        return Response(status=404)
    r = Response(d, mimetype="image/png")
    r.headers["Cache-Control"] = "max-age=604800"
    return r


@app.route("/mapas/vendor/<nome>")
def mapas_vendor(nome):
    if nome not in ("maplibre-gl.js", "maplibre-gl.css"):
        return Response(status=404)
    p = os.path.join(mapas.VEND, nome)
    if not os.path.exists(p):
        return Response(status=404)
    return send_file(p, mimetype="text/javascript" if nome.endswith(".js") else "text/css", max_age=86400)


@app.route("/mapa-teste")
def mapa_teste():
    return render_template("mapa_teste.html")


@app.route("/reset", methods=["POST"])
def reset():
    agent.reset()
    _ULT.clear()
    _TOR_ULT.clear()
    _TOR_PAG.clear()
    STATE["commands"] = 0
    return jsonify({"ok": True})


tor.iniciar()     # se o Modo Tor ficou ligado da última vez, conecta de novo
tts.iniciar()     # apaga as falas que sobraram da vez anterior e liga a faxina dos arquivos de voz
arquivos.faxina_lixeira()   # a lixeira dos arquivos guarda 30 dias


if __name__ == "__main__":
    print("[Athena] provedores em ordem: " + " → ".join(
        f"{p['name']} ({', '.join(p['models'])})" for p in agent.llm.describe()))
    port = int(os.environ.get("PORT", 8080))
    if sistema.ativo():   # moldura das janelas (botões estilo macOS na cor da Athena) já ao ligar
        threading.Thread(target=athena_os.aplicar_openbox, daemon=True).start()
    app.run(host="127.0.0.1", port=port, debug=False, threaded=True)
