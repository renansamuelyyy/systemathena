"""
Arquivos que a Athena cria para o Senhor: PDF, Word, Excel, PowerPoint, HTML, ZIP, código, texto, SVG.

Como funciona:
  1. a IA da conversa chama @@arquivo {"tipo", "nome", "pedido"} (ou @@arquivo_editar {"pedido"});
  2. uma segunda chamada à IA (a "escritora") escreve a FONTE do arquivo — Markdown, JSON da planilha/slides,
     o HTML, o código, ou vários arquivos para o .zip — vendo a conversa recente;
  3. arquivos_formatos.construir() transforma a fonte no arquivo de verdade;
  4. o visualizador (web/js/24_arquivos.js) mostra a prévia, e cada mudança vira uma VERSÃO nova (dá para voltar).

Onde ficam: dados/arquivos/<id>/ (meta.json + v1.pdf + v1.fonte …). No modo anônimo, só na memória: dá para ver e
baixar, e tudo some quando o anônimo desliga ou a Athena fecha.
Nada é executado: código é só texto; HTML só roda isolado no visualizador.
"""
from __future__ import annotations

import io
import json
import os
import re
import shutil
import subprocess
import sys
import threading
import time
import uuid
import zipfile

import caminhos
import arquivos_formatos as F

DIR = os.path.join(caminhos.DADOS, "arquivos")
LIXEIRA = os.path.join(DIR, "_lixeira")
FONTE_MAX = 600_000
CONTINUAR_MAX = 3                       # resposta cortada no meio (limite do modelo): pede para continuar até 3 vezes

_lock = threading.RLock()
_mem: dict[str, dict] = {}             # modo anônimo: {id: {"meta": …, "v": {n: {"dados": bytes, "fonte": str}}}}


class ArquivoErro(Exception):
    pass


# ================================================================== tipos que o Senhor pede
APELIDOS = {"word": "docx", "doc": "docx", "documento": "docx", "excel": "xlsx", "planilha": "xlsx", "xls": "xlsx",
            "powerpoint": "pptx", "apresentacao": "pptx", "apresentação": "pptx", "slides": "pptx", "ppt": "pptx",
            "site": "html", "pagina": "html", "página": "html", "web": "html", "markdown": "md", "texto": "txt", "text": "txt",
            "python": "py", "javascript": "js", "typescript": "ts", "pacote": "zip", "projeto": "zip", "compactado": "zip",
            "imagem vetorial": "svg", "vetor": "svg", "json": "json", "csv": "csv", "pdf": "pdf", "c#": "cs", "c++": "cpp",
            "bash": "sh", "shell": "sh", "powershell": "ps1", "batch": "bat"}


def ext_de(tipo: str, nome: str = "") -> str:
    t = str(tipo or "").strip().lower().lstrip(".")
    if t in F.KIND:
        return t
    if t in APELIDOS:
        return APELIDOS[t]
    m = re.search(r"\.([A-Za-z0-9]{1,6})$", nome or "")
    if m and m.group(1).lower() in F.KIND:
        return m.group(1).lower()
    return t if re.fullmatch(r"[a-z0-9]{1,6}", t or "") else "md"


def nome_arquivo(nome: str, ext: str) -> str:
    n = re.sub(r"\.[A-Za-z0-9]{1,6}$", "", str(nome or "").strip())
    n = re.sub(r'[<>:"/\\|?*\x00-\x1f]+', " ", n).strip(" .")
    n = re.sub(r"\s+", " ", n)[:80] or "arquivo"
    if n.lower() in {"con", "prn", "aux", "nul"}:
        n = "_" + n
    return f"{n}.{ext}"


# ================================================================== a escritora (IA) — o formato de cada tipo
COMUM = """Você é a Athena escrevendo um ARQUIVO de verdade para o Senhor (o usuário).
Responda SOMENTE com o conteúdo, no formato abaixo — nada antes nem depois (nada de "Aqui está…"), sem ``` em volta.
O conteúdo é COMPLETO e real: nada de "lorem ipsum", "[preencha aqui]", "..." ou "etc." no lugar do que falta.
Escreva em português do Brasil, a menos que o Senhor peça outra língua. Use a conversa recente como contexto quando ele se
referir a ela ("resumo da nossa conversa", "aquilo que falamos")."""

FORMATO = {
    "documento": """FORMATO: Markdown, começando por este cabeçalho:
---
titulo: (título do documento)
subtitulo: (uma linha, opcional)
autor: Athena
data: (dd/mm/aaaa, opcional)
cor: (uma cor de destaque em #hex que combine com o assunto)
---
Depois, o corpo: # seções, ## subseções, parágrafos, listas (- ou 1.), **negrito**, *itálico*, tabelas Markdown
(| a | b | com a linha |---|---|), > citações, blocos de código com ```linguagem, e \\pagebreak numa linha sozinha para
começar uma página nova. Bem organizado, com começo, meio e fim.""",
    "texto": "FORMATO: texto puro (sem Markdown).",
    "planilha": """FORMATO: um JSON (só o JSON) assim:
{"cor": "#16a34a",
 "abas": [{"nome": "Gastos",
           "colunas": [{"titulo": "Data", "formato": "data"}, {"titulo": "Item"}, {"titulo": "Valor", "formato": "moeda"}],
           "linhas": [["2026-11-01", "Mercado", 250.5], ["", "Total", "=SUM(C2:C4)"]],
           "grafico": {"tipo": "barra", "titulo": "Gastos por item", "valores": "C2:C4", "categorias": "B2:B4"}}]}
Regras: números como números (250.5, nunca "R$ 250,50"); datas "AAAA-MM-DD"; fórmulas do Excel EM INGLÊS e com vírgula
(=SUM(C2:C9), =AVERAGE(...), =IF(C2>100,"alto","ok"), =C2*D2); a linha 1 é a das colunas, então os dados começam na linha 2.
formato: moeda, numero, inteiro, porcentagem (0.15 = 15%), data, texto. "grafico" é opcional (barra, linha ou pizza).""",
    "slides": """FORMATO: um JSON (só o JSON) assim:
{"titulo": "…", "tema": "escuro" ou "claro", "cor": "#38bdf8",
 "slides": [
  {"tipo": "capa", "titulo": "…", "subtitulo": "…"},
  {"tipo": "topicos", "titulo": "…", "topicos": ["frase curta", "…"], "notas": "o que falar neste slide"},
  {"tipo": "duas_colunas", "titulo": "…", "esquerda": {"titulo": "…", "topicos": ["…"]}, "direita": {"titulo": "…", "topicos": ["…"]}},
  {"tipo": "destaque", "titulo": "…", "numero": "19/11", "texto": "…"},
  {"tipo": "citacao", "texto": "…", "autor": "…"},
  {"tipo": "tabela", "titulo": "…", "cabecalho": ["…"], "linhas": [["…"]]},
  {"tipo": "secao", "titulo": "…"},
  {"tipo": "fim", "titulo": "Obrigada!", "subtitulo": "…"}]}
Regras: no máximo 6 tópicos por slide, frases curtas (até ~12 palavras); varie os tipos; comece com "capa" e termine com "fim".""",
    "html": """FORMATO: uma página HTML completa e bonita, num arquivo só (<!doctype html> … </html>), com o CSS em <style> e o
JavaScript em <script> dentro dela. Visual moderno e caprichado, responsivo (celular e PC), cores harmoniosas, boa tipografia
(pode usar Google Fonts) e interações que funcionem de verdade. Bibliotecas externas só de https://cdnjs.cloudflare.com ou
https://cdn.jsdelivr.net, se precisar. Nada de chamar endereços http:// do PC.""",
    "pacote": """FORMATO: vários arquivos de texto, cada um começando por uma linha assim (sozinha):
=== arquivo: caminho/do/arquivo.ext ===
seguida do conteúdo inteiro do arquivo. Exemplo:
=== arquivo: index.html ===
<!doctype html>…
=== arquivo: css/style.css ===
body { … }
Inclua um README.md curto explicando o projeto e como usar. Caminhos relativos e coerentes entre os arquivos.""",
    "codigo": """FORMATO: só o código do arquivo, completo e funcionando, bem organizado e com comentários curtos em português
onde ajudarem. Nada de explicação fora do código.""",
    "svg": """FORMATO: um SVG completo (<svg xmlns="http://www.w3.org/2000/svg" viewBox="…"> … </svg>), bonito, sem
imagens externas nem scripts.""",
}


def _instrucao(ext: str) -> str:
    kind = F.KIND.get(ext, "codigo")
    extra = ""
    if kind == "codigo":
        extra = f"\nLinguagem: {F.nome_tipo(ext)} (arquivo .{ext})."
    if ext == "md":
        extra = "\n(O arquivo final é o próprio Markdown.)"
    if ext == "csv":
        extra = "\n(Vira um CSV com a PRIMEIRA aba: faça uma aba só.)"
    return COMUM + "\n\n" + FORMATO.get(kind, FORMATO["codigo"]) + extra


def escrever(llm, ext: str, nome: str, pedido: str, conversa: str = "", atual: str = "", avisar=None) -> str:
    """A IA escreve a fonte do arquivo (com o andamento ao vivo). atual = a fonte da versão anterior (para editar)."""
    diz = avisar or (lambda e: None)
    kind = F.KIND.get(ext, "codigo")
    sistema = _instrucao(ext)
    if atual:
        sistema += ("\n\nVOCÊ ESTÁ EDITANDO um arquivo que já existe. Aplique SÓ a mudança que o Senhor pediu e mantenha todo o "
                    "resto igual. Devolva o arquivo INTEIRO atualizado, no mesmo formato.")
    partes = []
    if conversa:
        partes.append("CONVERSA RECENTE (contexto):\n" + conversa)
    if atual:
        partes.append(f"ARQUIVO ATUAL ({nome}):\n{atual}")
        partes.append(f"MUDANÇA QUE O SENHOR PEDIU: {pedido}")
    else:
        partes.append(f"ARQUIVO: {nome} ({F.nome_tipo(ext)})\nO QUE O SENHOR PEDIU: {pedido}")
    msgs = [{"role": "system", "content": sistema}, {"role": "user", "content": "\n\n".join(partes)}]
    tentativas = 0
    while True:
        texto = _corre(llm, msgs, diz, kind)
        texto = F.limpa_fonte(kind, texto)
        try:
            F.valida(kind, texto)
            return texto[:FONTE_MAX]
        except Exception as e:
            tentativas += 1
            if tentativas > 1:
                raise ArquivoErro(f"a IA não acertou o formato do arquivo ({e})")
            diz({"type": "warn", "msg": f"o formato veio errado ({str(e)[:80]}); pedindo de novo"})
            msgs = msgs + [{"role": "assistant", "content": texto[:6000]},
                           {"role": "user", "content": f"Isso não ficou no formato pedido ({e}). Escreva de novo, inteiro e SÓ no formato pedido."}]


def _corre(llm, msgs: list, diz, kind: str) -> str:
    """Uma escrita em streaming: conta o andamento e, se o modelo parar por limite de tamanho, pede a continuação."""
    out, cont = "", 0
    while True:
        t0, ult, final = time.time(), 0.0, None
        pedaco = ""
        for tipo, dado in llm.chat_stream(msgs, temperature=0.5):
            if tipo == "token":
                pedaco += dado
                agora = time.time()
                if agora - ult > 0.8:
                    ult = agora
                    tot = out + pedaco
                    secao = ""
                    hs = re.findall(r"(?m)^#{1,3}\s+(.+)$", tot) if kind == "documento" else \
                        re.findall(r"(?m)^=== arquivo:\s*(.+?)\s*===", tot) if kind == "pacote" else \
                        re.findall(r'"titulo"\s*:\s*"([^"]{1,60})"', tot) if kind == "slides" else []
                    if hs:
                        secao = " · " + ("escrevendo " if kind != "pacote" else "") + hs[-1][:50]
                    diz({"type": "info", "msg": f"escrevendo… {len(tot):,} caracteres".replace(",", ".") + secao,
                         "progresso": {"chars": len(tot), "secao": hs[-1][:60] if hs else "", "n": len(hs)}})
            elif tipo == "skip":
                diz({"type": "warn", "msg": "provedor pulado — " + str(dado)[:100]})
            elif tipo == "done":
                final = dado
        out += pedaco
        if not final or final.get("fim") != "length" or cont >= CONTINUAR_MAX or len(out) > FONTE_MAX:
            return out
        cont += 1
        diz({"type": "info", "msg": f"o arquivo é grande: continuando de onde parou (parte {cont + 1})"})
        msgs = msgs + [{"role": "assistant", "content": out},
                       {"role": "user", "content": "Continue EXATAMENTE de onde parou (sem repetir nada e sem comentários)."}]


# ================================================================== guardar e ler
def _pasta(aid: str) -> str:
    if not re.fullmatch(r"[0-9a-f]{12}", aid or ""):
        raise ArquivoErro("arquivo inválido")
    return os.path.join(DIR, aid)


def _salva_meta(meta: dict) -> None:
    p = _pasta(meta["id"])
    os.makedirs(p, exist_ok=True)
    tmp = os.path.join(p, "meta.json.tmp")
    with open(tmp, "w", encoding="utf-8") as f:
        json.dump(meta, f, ensure_ascii=False, indent=1)
    os.replace(tmp, os.path.join(p, "meta.json"))


def meta(aid: str) -> dict:
    with _lock:
        if aid in _mem:
            return _mem[aid]["meta"]
        try:
            with open(os.path.join(_pasta(aid), "meta.json"), encoding="utf-8") as f:
                return json.load(f)
        except (OSError, ValueError):
            raise ArquivoErro("esse arquivo não existe mais")


def _publico(m: dict) -> dict:
    v = next((x for x in m["versoes"] if x["n"] == m["atual"]), m["versoes"][-1])
    return {"id": m["id"], "nome": m["nome"], "ext": m["ext"], "tipo": F.nome_tipo(m["ext"]), "kind": F.KIND.get(m["ext"], "codigo"),
            "criado": m["criado"], "atualizado": v["criado"], "versao": m["atual"], "versoes": [
                {"n": x["n"], "criado": x["criado"], "pedido": x.get("pedido", "")[:140], "tamanho": x["tamanho"]} for x in m["versoes"]],
            "tamanho": v["tamanho"], "info": v.get("info") or {}, "anonimo": bool(m.get("anonimo")), "pedido": m.get("pedido", "")[:200]}


def guardar(ext: str, nome: str, fonte: str, pedido: str, anon: bool, aid: str | None = None) -> dict:
    """Constrói o arquivo e guarda (arquivo novo ou versão nova)."""
    dados, info = F.construir(ext, fonte)
    agora = time.time()
    with _lock:
        if aid:
            m = meta(aid)
            n = max(x["n"] for x in m["versoes"]) + 1
        else:
            aid = uuid.uuid4().hex[:12]
            m = {"id": aid, "nome": nome_arquivo(nome, ext), "ext": ext, "criado": agora, "versoes": [], "pedido": pedido, "anonimo": anon}
            n = 1
        v = {"n": n, "criado": agora, "pedido": pedido, "tamanho": len(dados), "info": info}
        m["versoes"].append(v)
        m["atual"] = n
        if anon or m.get("anonimo"):
            ent = _mem.setdefault(aid, {"meta": m, "v": {}})
            ent["meta"] = m
            ent["v"][n] = {"dados": dados, "fonte": fonte}
        else:
            p = _pasta(aid)
            os.makedirs(p, exist_ok=True)
            with open(os.path.join(p, f"v{n}.{ext}"), "wb") as f:
                f.write(dados)
            with open(os.path.join(p, f"v{n}.fonte"), "w", encoding="utf-8") as f:
                f.write(fonte)
            _salva_meta(m)
            _espelha(m)
    return _publico(m)


# ================================================================== Athena System: "Feitos pela Athena" de verdade
# No sistema, cada arquivo que a Athena faz também aparece como arquivo comum em ~/Feitos pela Athena (a versão atual),
# para o Senhor achar no gerenciador de arquivos do Linux, abrir em qualquer programa, anexar, copiar para o pendrive.
# É uma cópia: as versões e o histórico continuam guardados na Athena.
def pasta_feitos() -> str | None:
    if os.environ.get("ATHENA_SISTEMA") != "1":
        return None
    casa = os.environ.get("ATHENA_OS_CASA") or os.path.expanduser("~")
    return os.path.join(casa, "Feitos pela Athena")


def _espelha(m: dict) -> None:
    d = pasta_feitos()
    if not d or m.get("anonimo") or m.get("id") in _mem:
        return
    try:
        os.makedirs(d, exist_ok=True)
        nome = m.get("espelho")
        if not nome:
            limpo = re.sub(r'[\\/\x00-\x1f:*?"<>|]+', " ", str(m.get("nome") or "arquivo")).strip(" .") or "arquivo"
            base, ext = os.path.splitext(limpo if "." in limpo else f"{limpo}.{m['ext']}")
            ext = ext or "." + m["ext"]
            nome, i = base + ext, 2
            usados = {x.get("espelho") for x in (meta(a) for a in _ids_salvos() if a != m["id"]) if x.get("espelho")}
            while nome in usados or os.path.exists(os.path.join(d, nome)):
                nome, i = f"{base} ({i}){ext}", i + 1
            m["espelho"] = nome
            _salva_meta(m)
        shutil.copyfile(os.path.join(_pasta(m["id"]), f"v{m['atual']}.{m['ext']}"), os.path.join(d, nome))
    except Exception:
        pass


def _desespelha(m: dict) -> None:
    d = pasta_feitos()
    if d and m.get("espelho"):
        try:
            os.remove(os.path.join(d, m["espelho"]))
        except OSError:
            pass


def sincroniza_feitos() -> None:
    """Na partida do sistema: o que a Athena já tinha feito antes também aparece em ~/Feitos pela Athena."""
    if not pasta_feitos():
        return
    with _lock:
        for aid in _ids_salvos():
            try:
                m = meta(aid)
                # só os que nunca foram copiados: se o Senhor apagou um na pasta, ele não volta sozinho a cada partida
                if not m.get("espelho"):
                    _espelha(m)
            except Exception:
                continue


def _ids_salvos() -> list[str]:
    try:
        return [x for x in os.listdir(DIR) if re.fullmatch(r"[0-9a-f]{12}", x)]
    except OSError:
        return []


def _versao(aid: str, v: int | None = None) -> tuple[dict, int]:
    m = meta(aid)
    n = int(v or m["atual"])
    if not any(x["n"] == n for x in m["versoes"]):
        raise ArquivoErro("essa versão não existe")
    return m, n


def ler(aid: str, v: int | None = None) -> tuple[bytes, dict]:
    m, n = _versao(aid, v)
    with _lock:
        if aid in _mem:
            return _mem[aid]["v"][n]["dados"], m
    with open(os.path.join(_pasta(aid), f"v{n}.{m['ext']}"), "rb") as f:
        return f.read(), m


def fonte(aid: str, v: int | None = None) -> str:
    m, n = _versao(aid, v)
    with _lock:
        if aid in _mem:
            return _mem[aid]["v"][n]["fonte"]
    with open(os.path.join(_pasta(aid), f"v{n}.fonte"), encoding="utf-8") as f:
        return f.read()


def info(aid: str) -> dict:
    return _publico(meta(aid))


def usar_versao(aid: str, v: int) -> dict:
    """"Voltar para esta versão": a escolhida passa a ser a atual (as outras continuam guardadas)."""
    with _lock:
        m, n = _versao(aid, v)
        m["atual"] = n
        if aid not in _mem:
            _salva_meta(m)
            _espelha(m)
    return _publico(m)


def listar(anon: bool) -> list[dict]:
    out = []
    with _lock:
        if anon:
            out = [_publico(e["meta"]) for e in _mem.values()]
        else:
            try:
                ids = [d for d in os.listdir(DIR) if re.fullmatch(r"[0-9a-f]{12}", d)]
            except OSError:
                ids = []
            for d in ids:
                try:
                    out.append(_publico(meta(d)))
                except Exception:
                    continue
    return sorted(out, key=lambda x: x["atualizado"], reverse=True)


def apagar(aid: str) -> bool:
    """Vai para a lixeira da Athena (dados/arquivos/_lixeira), não some de vez; no anônimo, some."""
    with _lock:
        if aid in _mem:
            _mem.pop(aid, None)
            return True
        p = _pasta(aid)
        if not os.path.isdir(p):
            return False
        try:
            _desespelha(meta(aid))
        except Exception:
            pass
        os.makedirs(LIXEIRA, exist_ok=True)
        destino = os.path.join(LIXEIRA, aid)
        if os.path.exists(destino):
            shutil.rmtree(destino, ignore_errors=True)
        shutil.move(p, destino)
        return True


def restaurar(aid: str) -> bool:
    with _lock:
        src = os.path.join(LIXEIRA, aid)
        if not re.fullmatch(r"[0-9a-f]{12}", aid or "") or not os.path.isdir(src):
            return False
        shutil.move(src, os.path.join(DIR, aid))
        try:
            _espelha(meta(aid))
        except Exception:
            pass
        return True


def faxina_lixeira(dias: int = 30) -> None:
    try:
        for d in os.listdir(LIXEIRA):
            p = os.path.join(LIXEIRA, d)
            if time.time() - os.path.getmtime(p) > dias * 86400:
                shutil.rmtree(p, ignore_errors=True)
    except OSError:
        pass


def limpar_anonimo() -> None:
    with _lock:
        _mem.clear()


def caminho(aid: str) -> str:
    """O arquivo atual no disco (para "abrir a pasta")."""
    m = meta(aid)
    return os.path.join(_pasta(aid), f"v{m['atual']}.{m['ext']}")


def abrir_pasta(aid: str = "") -> bool:
    alvo = _pasta(aid) if aid and aid not in _mem else DIR
    if pasta_feitos() and aid not in _mem:   # no sistema: a pasta de verdade, no gerenciador de arquivos do Linux
        alvo = pasta_feitos()
    os.makedirs(alvo, exist_ok=True)
    try:
        if os.name == "nt":
            os.startfile(alvo)      # noqa: só a pasta; a Athena não abre os arquivos sozinha
        elif sys.platform == "darwin":
            subprocess.Popen(["open", alvo])
        else:
            subprocess.Popen(["xdg-open", alvo], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
        return True
    except Exception:
        return False


def previa(aid: str, v: int | None = None) -> dict:
    m, n = _versao(aid, v)
    return {**F.previa(m["ext"], fonte(aid, n)), "arquivo": _publico(m), "v": n}


def pacote_ler(aid: str, v: int | None, caminho_: str) -> tuple[bytes, str]:
    """Um arquivo de dentro do .zip (para o visualizador mostrar o site rodando ou o código)."""
    caminho_ = F.caminho_seguro(caminho_)
    for c, t in F.pacote_arquivos(fonte(aid, v)):
        if c == caminho_:
            ext = c.rsplit(".", 1)[-1].lower() if "." in c else ""
            return t.encode("utf-8"), F.mime_web(ext)
    raise ArquivoErro("esse arquivo não está no pacote")


# ================================================================== componentes (pip) que faltam
_inst = {"fase": "", "erro": "", "rodando": False}


def instalar(pacotes: list[str]) -> dict:
    """Instala no Python da própria Athena (o .venv) os pacotes que faltam (python-docx, openpyxl, python-pptx)."""
    ok = {"python-docx", "openpyxl", "python-pptx", "pygments"}
    pacotes = [p for p in pacotes if p in ok]
    if not pacotes or _inst["rodando"]:
        return dict(_inst)

    def roda():
        _inst.update(fase="instalando " + ", ".join(pacotes), erro="", rodando=True)
        try:
            import pip_extra
            r = subprocess.run([sys.executable, "-m", "pip", "install", "--disable-pip-version-check", *pip_extra.args(), *pacotes],
                               capture_output=True, text=True, timeout=600, creationflags=getattr(subprocess, "CREATE_NO_WINDOW", 0))
            if r.returncode != 0:
                raise RuntimeError(" | ".join((r.stderr or r.stdout).strip().splitlines()[-3:])[:400])
            _inst.update(fase="pronto")
        except Exception as e:
            _inst.update(fase="falhou", erro=str(e)[:400])
        finally:
            _inst["rodando"] = False
    threading.Thread(target=roda, daemon=True).start()
    return dict(_inst)


def estado_instalacao() -> dict:
    return dict(_inst)
