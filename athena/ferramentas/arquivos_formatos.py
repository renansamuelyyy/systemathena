"""
Os formatos dos arquivos que a Athena cria: da "fonte" que a IA escreve até o arquivo de verdade, e a prévia que o
visualizador mostra.

  documento  (pdf, docx, md)  fonte: Markdown com um cabeçalho opcional (--- titulo / subtitulo / autor / cor ---)
  planilha   (xlsx, csv)      fonte: JSON {abas: [{nome, colunas, linhas, grafico?}], cor?}  (fórmulas em inglês: =SUM(C2:C9))
  slides     (pptx)           fonte: JSON {titulo, tema, cor, slides: [{tipo, titulo, ...}]}
  html                        fonte: a página inteira (um arquivo só, CSS e JS dentro)
  pacote     (zip)            fonte: vários arquivos de texto, cada um depois de "=== arquivo: caminho ==="
  codigo / texto / svg        fonte: o próprio conteúdo

Nada aqui roda o que a IA escreveu: código é só texto; o HTML só roda no visualizador, isolado (sem acesso à Athena).
"""
from __future__ import annotations

import csv
import html as H
import io
import json
import math
import os
import re
import shutil
import subprocess
import sys
import tempfile
import zipfile
from datetime import date, datetime

# ------------------------------------------------------------------ tipos
CODIGO_EXT = {
    "py": "python", "js": "javascript", "mjs": "javascript", "ts": "typescript", "jsx": "jsx", "tsx": "tsx", "css": "css",
    "scss": "scss", "json": "json", "java": "java", "c": "c", "h": "c", "cpp": "cpp", "hpp": "cpp", "cs": "csharp", "go": "go",
    "rs": "rust", "php": "php", "rb": "ruby", "sh": "bash", "bat": "batch", "cmd": "batch", "ps1": "powershell", "sql": "sql",
    "xml": "xml", "yaml": "yaml", "yml": "yaml", "toml": "toml", "ini": "ini", "kt": "kotlin", "swift": "swift", "lua": "lua",
    "r": "r", "dart": "dart", "vue": "vue", "env": "ini", "dockerfile": "docker", "gd": "gdscript", "ino": "cpp", "asm": "nasm",
}
KIND = {"pdf": "documento", "docx": "documento", "md": "documento", "txt": "texto", "xlsx": "planilha", "csv": "planilha",
        "pptx": "slides", "html": "html", "htm": "html", "zip": "pacote", "svg": "svg", **{k: "codigo" for k in CODIGO_EXT}}
MIME = {"pdf": "application/pdf", "docx": "application/vnd.openxmlformats-officedocument.wordprocessingml.document",
        "xlsx": "application/vnd.openxmlformats-officedocument.spreadsheetml.sheet",
        "pptx": "application/vnd.openxmlformats-officedocument.presentationml.presentation", "zip": "application/zip",
        "html": "text/html; charset=utf-8", "htm": "text/html; charset=utf-8", "svg": "image/svg+xml", "csv": "text/csv; charset=utf-8",
        "md": "text/markdown; charset=utf-8", "txt": "text/plain; charset=utf-8", "json": "application/json; charset=utf-8"}
NOME_TIPO = {"pdf": "PDF", "docx": "Word", "md": "Markdown", "txt": "Texto", "xlsx": "Excel", "csv": "CSV", "pptx": "PowerPoint",
             "html": "Página HTML", "htm": "Página HTML", "zip": "Pacote ZIP", "svg": "Imagem SVG"}
ACENTO = "#2563eb"


WEB_MIME = {"css": "text/css; charset=utf-8", "js": "text/javascript; charset=utf-8", "mjs": "text/javascript; charset=utf-8",
            "json": "application/json; charset=utf-8", "html": "text/html; charset=utf-8", "htm": "text/html; charset=utf-8",
            "svg": "image/svg+xml", "txt": "text/plain; charset=utf-8", "md": "text/plain; charset=utf-8", "xml": "application/xml; charset=utf-8"}


def mime(ext: str) -> str:
    return MIME.get(ext, "text/plain; charset=utf-8" if ext in CODIGO_EXT else "application/octet-stream")


def mime_web(ext: str) -> str:
    """Para o site rodando no visualizador: o tipo que o navegador precisa para carregar CSS e JS."""
    return WEB_MIME.get(ext, "text/plain; charset=utf-8")


def nome_tipo(ext: str) -> str:
    if ext in NOME_TIPO:
        return NOME_TIPO[ext]
    if ext in CODIGO_EXT:
        return "Código " + {"python": "Python", "javascript": "JavaScript", "typescript": "TypeScript", "csharp": "C#", "cpp": "C++"}.get(
            CODIGO_EXT[ext], CODIGO_EXT[ext].capitalize())
    return ext.upper()


def faltando(ext: str) -> list[str]:
    """Pacotes do Python que faltam para criar este tipo (o botão "Instalar" do visualizador põe)."""
    precisa = {"docx": [("docx", "python-docx")], "xlsx": [("openpyxl", "openpyxl")], "pptx": [("pptx", "python-pptx")]}.get(ext, [])
    out = []
    for mod, pacote in precisa:
        try:
            __import__(mod)
        except Exception:
            out.append(pacote)
    return out


def _cor(c: str | None, padrao: str = ACENTO) -> str:
    c = str(c or "").strip()
    return c if re.fullmatch(r"#[0-9a-fA-F]{6}", c) else padrao


def _rgb(c: str) -> tuple[int, int, int]:
    c = _cor(c).lstrip("#")
    return int(c[0:2], 16), int(c[2:4], 16), int(c[4:6], 16)


# ================================================================== Markdown (o próprio leitor: igual na prévia, no PDF e no Word)
def cabecalho(md: str) -> tuple[dict, str]:
    """--- titulo: … / subtitulo: … / autor: … / cor: #hex --- no começo → (meta, resto)."""
    m = re.match(r"﻿?\s*---\s*\n(.*?)\n---\s*\n", md or "", re.S)
    if not m:
        return {}, md or ""
    meta = {}
    for ln in m.group(1).splitlines():
        if ":" in ln:
            k, v = ln.split(":", 1)
            meta[k.strip().lower()] = v.strip().strip('"').strip("'")
    return meta, md[m.end():]


_QUEBRA = re.compile(r"^\s*(?:\\pagebreak|\\newpage|<!--\s*quebra(?:\s+de\s+p[aá]gina)?\s*-->|---\s*quebra\s*---)\s*$", re.I)


def blocos(md: str) -> list[tuple]:
    """Markdown → blocos: ("h", n, txt) ("p", txt) ("ul"/"ol", [(nivel, txt, marcado)]) ("tabela", cab, linhas, alinhamentos)
    ("codigo", ling, txt) ("citacao", txt) ("hr",) ("quebra",)."""
    linhas = (md or "").replace("\r\n", "\n").replace("\t", "    ").split("\n")
    out, i, par = [], 0, []

    def fecha_par():
        if par:
            out.append(("p", " ".join(x.strip() for x in par)))
            par.clear()
    while i < len(linhas):
        ln = linhas[i]
        s = ln.strip()
        if not s:
            fecha_par(); i += 1; continue
        if _QUEBRA.match(ln):
            fecha_par(); out.append(("quebra",)); i += 1; continue
        m = re.match(r"^(`{3,}|~{3,})\s*([\w+#.-]*)", s)
        if m:
            fecha_par()
            cerca, ling, cod = m.group(1), m.group(2), []
            i += 1
            while i < len(linhas) and not linhas[i].strip().startswith(cerca[:3]):
                cod.append(linhas[i]); i += 1
            out.append(("codigo", ling, "\n".join(cod))); i += 1; continue
        m = re.match(r"^(#{1,6})\s+(.*?)\s*#*$", s)
        if m:
            fecha_par(); out.append(("h", len(m.group(1)), m.group(2))); i += 1; continue
        if re.fullmatch(r"(?:-\s*){3,}|(?:\*\s*){3,}|(?:_\s*){3,}", s):
            fecha_par(); out.append(("hr",)); i += 1; continue
        if s.startswith(">"):
            fecha_par()
            q = []
            while i < len(linhas) and linhas[i].strip().startswith(">"):
                q.append(linhas[i].strip()[1:].strip()); i += 1
            out.append(("citacao", " ".join(q))); continue
        if "|" in s and i + 1 < len(linhas) and re.fullmatch(r"\|?\s*:?-+:?\s*(?:\|\s*:?-+:?\s*)*\|?", linhas[i + 1].strip()) and "-" in linhas[i + 1]:
            fecha_par()
            cel = lambda x: [c.strip() for c in x.strip().strip("|").split("|")]
            cab = cel(s)
            al = ["c" if a.strip().startswith(":") and a.strip().endswith(":") else "d" if a.strip().endswith(":") else "e"
                  for a in cel(linhas[i + 1])]
            i += 2
            rows = []
            while i < len(linhas) and "|" in linhas[i] and linhas[i].strip():
                r = cel(linhas[i]); rows.append((r + [""] * len(cab))[:len(cab)]); i += 1
            out.append(("tabela", cab, rows, (al + ["e"] * len(cab))[:len(cab)])); continue
        m = re.match(r"^(\s*)([-*+]|\d{1,3}[.)])\s+(.*)$", ln)
        if m:
            fecha_par()
            ordenada = m.group(2)[0].isdigit()
            itens = []
            while i < len(linhas):
                m2 = re.match(r"^(\s*)([-*+]|\d{1,3}[.)])\s+(.*)$", linhas[i])
                if not m2:
                    if linhas[i].strip() and linhas[i].startswith("  ") and itens:      # continuação do item
                        itens[-1] = (itens[-1][0], itens[-1][1] + " " + linhas[i].strip(), itens[-1][2]); i += 1; continue
                    break
                nivel = min(4, len(m2.group(1)) // 2)
                txt, marc = m2.group(3), None
                mc = re.match(r"\[([ xX])\]\s+(.*)", txt)
                if mc:
                    marc, txt = mc.group(1).lower() == "x", mc.group(2)
                itens.append((nivel, txt, marc)); i += 1
            out.append(("ol" if ordenada else "ul", itens)); continue
        par.append(ln); i += 1
    fecha_par()
    return out


def inline_html(t: str) -> str:
    t = H.escape(t or "", quote=False)
    cods = []
    t = re.sub(r"`([^`]+)`", lambda m: cods.append(m.group(1)) or f"\x00{len(cods) - 1}\x00", t)
    t = re.sub(r"!\[([^\]]*)\]\(([^)\s]+)\)", lambda m: f'<img alt="{m.group(1)}" src="{m.group(2)}">' if m.group(2).startswith(("http", "data:image")) else "", t)
    t = re.sub(r"\[([^\]]+)\]\(([^)\s]+)\)", r'<a href="\2">\1</a>', t)
    t = re.sub(r"\*\*(.+?)\*\*|__(.+?)__", lambda m: f"<strong>{m.group(1) or m.group(2)}</strong>", t)
    t = re.sub(r"(?<![\w*])\*(?!\s)(.+?)(?<!\s)\*(?!\w)|(?<![\w_])_(?!\s)(.+?)(?<!\s)_(?!\w)", lambda m: f"<em>{m.group(1) or m.group(2)}</em>", t)
    t = re.sub(r"~~(.+?)~~", r"<del>\1</del>", t)
    t = re.sub(r"\x00(\d+)\x00", lambda m: f"<code>{cods[int(m.group(1))]}</code>", t)
    return t


def _lista_html(tag: str, itens: list) -> str:
    out, pilha = [], []
    for nivel, txt, marc in itens:
        while len(pilha) <= nivel:
            out.append(f"<{tag}>"); pilha.append(tag)
        while len(pilha) > nivel + 1:
            out.append(f"</{pilha.pop()}>")
        caixa = "" if marc is None else f'<span class="caixa{" ok" if marc else ""}">{"✓" if marc else ""}</span>'
        out.append(f"<li{' class=\"tarefa\"' if marc is not None else ''}>{caixa}{inline_html(txt)}</li>")
    while pilha:
        out.append(f"</{pilha.pop()}>")
    return "".join(out)


def realce(codigo: str, ling: str = "") -> str:
    """Código colorido (Pygments, se estiver instalado) — classes "tk-*" pintadas pelo tema do visualizador/documento."""
    try:
        from pygments import lex
        from pygments.lexers import get_lexer_by_name, guess_lexer
        from pygments.token import Token
        try:
            lx = get_lexer_by_name(ling) if ling else guess_lexer(codigo)
        except Exception:
            lx = get_lexer_by_name("text")
        mapa = [(Token.Comment, "c"), (Token.Keyword, "k"), (Token.Name.Builtin, "b"), (Token.Name.Function, "f"), (Token.Name.Class, "f"),
                (Token.Name.Decorator, "d"), (Token.Name.Tag, "k"), (Token.Name.Attribute, "a"), (Token.Literal.String, "s"),
                (Token.Literal.Number, "n"), (Token.Operator, "o"), (Token.Punctuation, "p")]
        out = []
        for tt, val in lex(codigo, lx):
            cls = next((c for t, c in mapa if tt in t), "")
            v = H.escape(val, quote=False)
            out.append(f'<span class="tk-{cls}">{v}</span>' if cls else v)
        return "".join(out)
    except Exception:
        return H.escape(codigo, quote=False)


def doc_html_corpo(md: str) -> tuple[dict, str]:
    meta, corpo = cabecalho(md)
    out = []
    for b in blocos(corpo):
        k = b[0]
        if k == "h":
            out.append(f"<h{b[1]}>{inline_html(b[2])}</h{b[1]}>")
        elif k == "p":
            out.append(f"<p>{inline_html(b[1])}</p>")
        elif k in ("ul", "ol"):
            out.append(_lista_html(k, b[1]))
        elif k == "tabela":
            al = {"c": ' style="text-align:center"', "d": ' style="text-align:right"', "e": ""}
            th = "".join(f"<th{al[a]}>{inline_html(c)}</th>" for c, a in zip(b[1], b[3]))
            trs = "".join("<tr>" + "".join(f"<td{al[a]}>{inline_html(c)}</td>" for c, a in zip(r, b[3])) + "</tr>" for r in b[2])
            out.append(f"<table><thead><tr>{th}</tr></thead><tbody>{trs}</tbody></table>")
        elif k == "codigo":
            out.append(f'<pre><code>{realce(b[2], b[1])}</code></pre>')
        elif k == "citacao":
            out.append(f"<blockquote>{inline_html(b[1])}</blockquote>")
        elif k == "hr":
            out.append("<hr>")
        elif k == "quebra":
            out.append('<div class="quebra"></div>')
    return meta, "\n".join(out)


def doc_html(md: str, para_pdf: bool = False) -> str:
    """O documento como uma página (A4) — a mesma no PDF e na prévia do Word/Markdown."""
    meta, corpo = doc_html_corpo(md)
    cor = _cor(meta.get("cor"))
    titulo = meta.get("titulo") or ""
    capa = ""
    if titulo:
        sub = meta.get("subtitulo") or ""
        linha = " · ".join(x for x in (meta.get("autor"), meta.get("data")) if x)
        capa = (f'<header class="capa"><div class="faixa"></div><h1 class="titulo">{inline_html(titulo)}</h1>'
                + (f'<p class="sub">{inline_html(sub)}</p>' if sub else "") + (f'<p class="autor">{H.escape(linha)}</p>' if linha else "") + "</header>")
    pagina = "" if not para_pdf else f"""
@page {{ size: A4; margin: 22mm 20mm 22mm 20mm;
  @bottom-right {{ content: counter(page) " / " counter(pages); font: 9pt 'Segoe UI', Arial, sans-serif; color: #8a94a6; }} }}"""
    return f"""<!doctype html><html lang="pt-BR"><head><meta charset="utf-8"><title>{H.escape(titulo or 'Documento')}</title>
<style>{pagina}
:root {{ --cor: {cor}; }}
* {{ box-sizing: border-box; }}
html {{ -webkit-print-color-adjust: exact; print-color-adjust: exact; }}
body {{ margin: 0; color: #1d2433; font: 11pt/1.62 'Segoe UI', 'Inter', 'Helvetica Neue', Arial, sans-serif; background: #fff; }}
.doc {{ max-width: 760px; margin: 0 auto; {'' if para_pdf else 'padding: 56px 64px 72px;'} }}
.capa {{ margin: 0 0 30px; padding-bottom: 18px; border-bottom: 1px solid #e3e8f0; }}
.capa .faixa {{ width: 64px; height: 5px; border-radius: 3px; background: var(--cor); margin-bottom: 18px; }}
.capa .titulo {{ font-size: 26pt; line-height: 1.15; margin: 0 0 8px; color: #0f172a; letter-spacing: -.5px; border: 0; padding: 0; }}
.capa .sub {{ font-size: 13pt; color: #475569; margin: 0 0 6px; }}
.capa .autor {{ font-size: 9.5pt; color: #8a94a6; margin: 0; text-transform: uppercase; letter-spacing: 1px; }}
h1, h2, h3, h4 {{ color: #0f172a; line-height: 1.25; margin: 1.5em 0 .5em; break-after: avoid; }}
h1 {{ font-size: 19pt; padding-bottom: 6px; border-bottom: 2px solid var(--cor); }}
h2 {{ font-size: 15pt; color: var(--cor); }}
h3 {{ font-size: 12.5pt; }} h4 {{ font-size: 11pt; text-transform: uppercase; letter-spacing: .6px; color: #475569; }}
p {{ margin: 0 0 .8em; }} a {{ color: var(--cor); }}
ul, ol {{ margin: 0 0 .9em; padding-left: 1.4em; }} li {{ margin: .2em 0; }} li::marker {{ color: var(--cor); }}
.caixa {{ display: inline-flex; align-items: center; justify-content: center; width: 13px; height: 13px; border: 1.5px solid #94a3b8;
  border-radius: 3px; margin-right: 7px; font-size: 9px; vertical-align: -1px; color: #fff; }}
.caixa.ok {{ background: var(--cor); border-color: var(--cor); }}
li.tarefa {{ list-style: none; margin-left: -1.2em; }}
table {{ width: 100%; border-collapse: collapse; margin: .6em 0 1.2em; font-size: 10pt; break-inside: auto; }}
thead th {{ background: var(--cor); color: #fff; font-weight: 600; text-align: left; padding: 7px 10px; }}
td {{ padding: 6px 10px; border-bottom: 1px solid #e5eaf2; }} tbody tr:nth-child(even) td {{ background: #f6f8fc; }}
tr {{ break-inside: avoid; }}
blockquote {{ margin: 1em 0; padding: 10px 16px; border-left: 4px solid var(--cor); background: #f4f7fd; color: #334155; border-radius: 0 8px 8px 0; }}
code {{ font: 9.5pt 'Cascadia Code', Consolas, 'Courier New', monospace; background: #eef2f8; padding: 1px 5px; border-radius: 4px; }}
pre {{ background: #0f172a; color: #e2e8f0; padding: 14px 16px; border-radius: 10px; overflow-x: auto; font-size: 9pt; line-height: 1.5; break-inside: avoid; }}
pre code {{ background: none; padding: 0; color: inherit; }}
.tk-k {{ color: #c792ea; }} .tk-s {{ color: #c3e88d; }} .tk-c {{ color: #697098; font-style: italic; }} .tk-n {{ color: #f78c6c; }}
.tk-f {{ color: #82aaff; }} .tk-b {{ color: #ffcb6b; }} .tk-d {{ color: #ffcb6b; }} .tk-a {{ color: #ffcb6b; }} .tk-o, .tk-p {{ color: #89ddff; }}
hr {{ border: 0; height: 1px; background: #e3e8f0; margin: 1.6em 0; }}
img {{ max-width: 100%; border-radius: 8px; }}
.quebra {{ break-after: page; height: 0; }}
</style></head><body><div class="doc">{capa}{corpo}</div></body></html>"""


# ================================================================== PDF (pelo Chrome ou pelo Edge do próprio PC)
def navegadores() -> list[str]:
    """Chrome e Edge do PC (o Edge sempre existe no Windows): imprimem o documento em PDF, igualzinho à prévia."""
    out = []
    env = os.environ.get("ATHENA_CHROME")
    if env and os.path.exists(env):
        out.append(env)
    cands = []
    if os.name == "nt":
        for base in filter(None, (os.environ.get("PROGRAMFILES"), os.environ.get("PROGRAMFILES(X86)"), os.environ.get("LOCALAPPDATA"))):
            cands += [os.path.join(base, "Google", "Chrome", "Application", "chrome.exe"),
                      os.path.join(base, "Microsoft", "Edge", "Application", "msedge.exe")]
    elif sys.platform == "darwin":
        cands += ["/Applications/Google Chrome.app/Contents/MacOS/Google Chrome", "/Applications/Microsoft Edge.app/Contents/MacOS/Microsoft Edge"]
    cands += [p for p in (shutil.which(n) for n in ("google-chrome", "google-chrome-stable", "chromium", "chromium-browser",
                                                     "microsoft-edge", "msedge", "chrome")) if p]
    for c in cands:
        if os.path.exists(c) and c not in out:
            out.append(c)
    return out


def navegador() -> str | None:
    n = navegadores()
    return n[0] if n else None


def _imprime(exe: str, src: str, out: str, perfil: str, limite: float = 60.0) -> bool:
    """Um navegador imprime o HTML em PDF. Alguns terminam de escrever e demoram para fechar: assim que o PDF fica pronto
    (do mesmo tamanho por meio segundo), segue em frente e fecha o navegador."""
    import time
    args = [exe, "--headless=new", "--disable-gpu", "--no-first-run", "--no-default-browser-check", "--disable-extensions",
            "--disable-background-networking", "--disable-component-update", "--disable-sync", "--no-pdf-header-footer",
            f"--user-data-dir={perfil}", f"--print-to-pdf={out}", "file:///" + src.replace("\\", "/").lstrip("/")]
    if os.name != "nt" and hasattr(os, "geteuid") and os.geteuid() == 0:
        args.insert(1, "--no-sandbox")
    try:
        pr = subprocess.Popen(args, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, creationflags=getattr(subprocess, "CREATE_NO_WINDOW", 0))
    except OSError:
        return False
    t0, ult = time.time(), -1
    try:
        while time.time() - t0 < limite:
            fim = pr.poll() is not None
            tam = os.path.getsize(out) if os.path.exists(out) else -1
            if tam > 200 and (fim or tam == ult):
                return True
            if fim:
                return tam > 200
            ult = tam
            time.sleep(0.5)
        return os.path.exists(out) and os.path.getsize(out) > 200
    finally:
        if pr.poll() is None:
            pr.kill()


def html_para_pdf(html: str) -> bytes:
    exes = navegadores()
    if not exes:
        raise RuntimeError("para fazer PDF eu uso o Chrome ou o Edge do PC, e não encontrei nenhum (ATHENA_CHROME no .env aponta o caminho)")
    with tempfile.TemporaryDirectory(prefix="athena_pdf_") as d:
        src = os.path.join(d, "doc.html")
        with open(src, "w", encoding="utf-8") as f:
            f.write(html)
        for k, exe in enumerate(exes[:3]):                      # o Chrome não deu? tenta o Edge
            out = os.path.join(d, f"doc{k}.pdf")
            if _imprime(exe, src, out, os.path.join(d, f"perfil{k}")):
                import time
                time.sleep(0.2)
                with open(out, "rb") as f:
                    return f.read()
        raise RuntimeError("o navegador não conseguiu imprimir o PDF (feche e abra o Chrome/Edge e tente de novo)")


def paginas_pdf(dados: bytes) -> int:
    try:
        from pypdf import PdfReader
        return len(PdfReader(io.BytesIO(dados)).pages)
    except Exception:
        return len(re.findall(rb"/Type\s*/Page[^s]", dados)) or 0


# ================================================================== Word
def md_para_docx(md: str) -> bytes:
    from docx import Document
    from docx.enum.table import WD_TABLE_ALIGNMENT
    from docx.enum.text import WD_ALIGN_PARAGRAPH, WD_BREAK
    from docx.oxml import OxmlElement
    from docx.oxml.ns import qn
    from docx.shared import Pt, RGBColor, Cm

    meta, corpo = cabecalho(md)
    cor = RGBColor(*_rgb(meta.get("cor")))
    d = Document()
    for s in d.sections:
        s.left_margin = s.right_margin = Cm(2.2)
        s.top_margin = s.bottom_margin = Cm(2.2)
    st = d.styles["Normal"]
    st.font.name, st.font.size = "Segoe UI", Pt(11)
    st.element.rPr.rFonts.set(qn("w:eastAsia"), "Segoe UI")
    st.paragraph_format.space_after = Pt(6)
    st.paragraph_format.line_spacing = 1.25
    for n, tam in ((1, 19), (2, 15), (3, 12.5), (4, 11)):
        hs = d.styles[f"Heading {n}"]
        hs.font.name, hs.font.size, hs.font.bold = "Segoe UI Semibold", Pt(tam), True
        hs.font.color.rgb = cor if n == 2 else RGBColor(0x0F, 0x17, 0x2A)
        hs.element.rPr.rFonts.set(qn("w:eastAsia"), "Segoe UI Semibold")

    def runs(p, t):
        """**negrito**, *itálico*, `código`, [link](url) → pedaços com o estilo certo."""
        pos = 0
        for m in re.finditer(r"\*\*(.+?)\*\*|__(.+?)__|`([^`]+)`|\[([^\]]+)\]\(([^)\s]+)\)|(?<![\w*])\*(?!\s)(.+?)(?<!\s)\*(?!\w)|~~(.+?)~~", t):
            if m.start() > pos:
                p.add_run(t[pos:m.start()])
            if m.group(1) or m.group(2):
                p.add_run(m.group(1) or m.group(2)).bold = True
            elif m.group(3):
                r = p.add_run(m.group(3)); r.font.name = "Consolas"; r.font.size = Pt(9.5)
            elif m.group(4):
                r = p.add_run(m.group(4)); r.font.color.rgb = cor; r.underline = True
            elif m.group(6):
                p.add_run(m.group(6)).italic = True
            elif m.group(7):
                p.add_run(m.group(7)).font.strike = True
            pos = m.end()
        if pos < len(t):
            p.add_run(t[pos:])

    def sombreia(cel, hexcor):
        tc = cel._tc.get_or_add_tcPr()
        sh = OxmlElement("w:shd"); sh.set(qn("w:val"), "clear"); sh.set(qn("w:color"), "auto"); sh.set(qn("w:fill"), hexcor)
        tc.append(sh)

    if meta.get("titulo"):
        p = d.add_paragraph(); r = p.add_run(meta["titulo"]); r.bold = True; r.font.size = Pt(26); r.font.color.rgb = RGBColor(0x0F, 0x17, 0x2A)
        if meta.get("subtitulo"):
            p = d.add_paragraph(); r = p.add_run(meta["subtitulo"]); r.font.size = Pt(13); r.font.color.rgb = RGBColor(0x47, 0x55, 0x69)
        linha = " · ".join(x for x in (meta.get("autor"), meta.get("data")) if x)
        if linha:
            p = d.add_paragraph(); r = p.add_run(linha.upper()); r.font.size = Pt(9); r.font.color.rgb = RGBColor(0x8A, 0x94, 0xA6)
        p = d.add_paragraph(); r = p.add_run("━" * 6); r.font.color.rgb = cor
    for b in blocos(corpo):
        k = b[0]
        if k == "h":
            runs(d.add_heading(level=min(4, b[1])), b[2])
        elif k == "p":
            runs(d.add_paragraph(), b[1])
        elif k in ("ul", "ol"):
            for nivel, txt, marc in b[1]:
                estilo = ("List Number" if k == "ol" else "List Bullet") + (f" {nivel + 1}" if nivel else "")
                try:
                    p = d.add_paragraph(style=estilo)
                except KeyError:
                    p = d.add_paragraph(style="List Number" if k == "ol" else "List Bullet")
                runs(p, ("☑ " if marc else "☐ ") + txt if marc is not None else txt)
        elif k == "tabela":
            t = d.add_table(rows=1, cols=len(b[1]))
            t.style = "Table Grid"; t.alignment = WD_TABLE_ALIGNMENT.CENTER
            hexc = "%02X%02X%02X" % _rgb(meta.get("cor"))
            for j, c in enumerate(b[1]):
                cel = t.rows[0].cells[j]; cel.text = ""
                r = cel.paragraphs[0].add_run(re.sub(r"[*_`]", "", c)); r.bold = True; r.font.color.rgb = RGBColor(255, 255, 255)
                sombreia(cel, hexc)
            for ri, row in enumerate(b[2]):
                cels = t.add_row().cells
                for j, c in enumerate(row):
                    cels[j].text = ""
                    runs(cels[j].paragraphs[0], c)
                    if b[3][j] == "d":
                        cels[j].paragraphs[0].alignment = WD_ALIGN_PARAGRAPH.RIGHT
                    elif b[3][j] == "c":
                        cels[j].paragraphs[0].alignment = WD_ALIGN_PARAGRAPH.CENTER
                    if ri % 2:
                        sombreia(cels[j], "F6F8FC")
            d.add_paragraph()
        elif k == "codigo":
            p = d.add_paragraph()
            r = p.add_run(b[2]); r.font.name = "Consolas"; r.font.size = Pt(9); r.font.color.rgb = RGBColor(0x1E, 0x29, 0x3B)
            p.paragraph_format.left_indent = Cm(0.3)
            ppr = p._p.get_or_add_pPr()
            sh = OxmlElement("w:shd"); sh.set(qn("w:val"), "clear"); sh.set(qn("w:color"), "auto"); sh.set(qn("w:fill"), "EEF2F8")
            ppr.append(sh)
        elif k == "citacao":
            p = d.add_paragraph(); runs(p, b[1])
            p.paragraph_format.left_indent = Cm(0.8)
            for r in p.runs:
                r.italic = True; r.font.color.rgb = RGBColor(0x33, 0x41, 0x55)
        elif k == "hr":
            p = d.add_paragraph(); r = p.add_run("―" * 30); r.font.color.rgb = RGBColor(0xCB, 0xD5, 0xE1)
        elif k == "quebra":
            d.add_paragraph().add_run().add_break(WD_BREAK.PAGE)
    bio = io.BytesIO()
    d.save(bio)
    return bio.getvalue()


# ================================================================== planilhas
FORMATOS = {"moeda": 'R$ #,##0.00', "dinheiro": 'R$ #,##0.00', "real": 'R$ #,##0.00', "dolar": '"US$" #,##0.00', "euro": '€ #,##0.00',
            "numero": '#,##0.00', "decimal": '#,##0.00', "inteiro": '#,##0', "porcentagem": '0.0%', "percentual": '0.0%',
            "data": 'DD/MM/YYYY', "hora": 'HH:MM', "texto": '@'}


def json_solto(t: str):
    """JSON de dentro da resposta da IA (com ``` em volta, vírgula sobrando, comentário) → objeto."""
    t = (t or "").strip()
    t = re.sub(r"^```\w*\s*|\s*```$", "", t)
    a, b = t.find("{"), t.rfind("}")
    if a < 0 or b < a:
        raise ValueError("não veio um JSON")
    t = t[a:b + 1]
    try:
        return json.loads(t)
    except ValueError:
        t2 = re.sub(r",\s*([}\]])", r"\1", re.sub(r"(?m)^\s*//.*$", "", t))
        return json.loads(t2)


def _col(n: int) -> str:
    s = ""
    while n:
        n, r = divmod(n - 1, 26)
        s = chr(65 + r) + s
    return s


def _ref(r: str) -> tuple[int, int]:
    m = re.fullmatch(r"\$?([A-Za-z]{1,3})\$?(\d+)", r.strip())
    if not m:
        raise ValueError(r)
    c = 0
    for ch in m.group(1).upper():
        c = c * 26 + (ord(ch) - 64)
    return int(m.group(2)), c


def _valor_celula(v, formato: str = ""):
    """O que vai para a célula: número, data, fórmula ou texto."""
    if isinstance(v, bool) or v is None:
        return v
    if isinstance(v, (int, float)):
        return v
    s = str(v).strip()
    if s.startswith("="):
        return s
    if formato in ("data",) or re.fullmatch(r"\d{4}-\d{2}-\d{2}", s):
        try:
            return datetime.strptime(s[:10], "%Y-%m-%d").date()
        except ValueError:
            pass
    m = re.fullmatch(r"(?:R\$|US\$|€)?\s*(-?[\d.]+,\d+|-?\d+(?:\.\d+)?)\s*(%)?", s)
    if m and formato not in ("texto",):
        num = m.group(1)
        num = float(num.replace(".", "").replace(",", ".")) if "," in num else float(num)
        if m.group(2):
            num /= 100
        return int(num) if num.is_integer() and not m.group(2) and "." not in m.group(1) and "," not in m.group(1) else num
    return s


def normaliza_planilha(spec: dict) -> dict:
    abas = spec.get("abas") or spec.get("sheets") or []
    if not abas and spec.get("linhas"):
        abas = [spec]
    out = []
    for k, a in enumerate(abas[:12]):
        cols = a.get("colunas") or []
        cols = [c if isinstance(c, dict) else {"titulo": str(c)} for c in cols]
        linhas = [list(r) if isinstance(r, (list, tuple)) else [r] for r in (a.get("linhas") or [])][:5000]
        out.append({"nome": re.sub(r"[\[\]:*?/\\]", "", str(a.get("nome") or f"Aba {k + 1}"))[:31] or f"Aba {k + 1}",
                    "colunas": cols, "linhas": linhas, "grafico": a.get("grafico") if isinstance(a.get("grafico"), dict) else None})
    if not out:
        raise ValueError("a planilha veio sem abas")
    return {"abas": out, "cor": _cor(spec.get("cor"))}


def planilha_grade(aba: dict) -> list[list]:
    """A aba como grade de valores (linha 1 = títulos das colunas, se houver)."""
    g = []
    if aba["colunas"]:
        g.append([c.get("titulo", "") for c in aba["colunas"]])
    for r in aba["linhas"]:
        g.append([_valor_celula(v, (aba["colunas"][j].get("formato") if j < len(aba["colunas"]) else "") or "") for j, v in enumerate(r)])
    return g


def planilha_para_xlsx(spec: dict) -> bytes:
    from openpyxl import Workbook
    from openpyxl.chart import BarChart, LineChart, PieChart, Reference
    from openpyxl.styles import Alignment, Border, Font, PatternFill, Side
    from openpyxl.utils import get_column_letter

    sp = normaliza_planilha(spec)
    cor = sp["cor"].lstrip("#").upper()
    wb = Workbook()
    wb.remove(wb.active)
    fino = Side(style="thin", color="DCE3EE")
    for aba in sp["abas"]:
        ws = wb.create_sheet(aba["nome"])
        g = planilha_grade(aba)
        for i, row in enumerate(g, 1):
            for j, v in enumerate(row, 1):
                c = ws.cell(row=i, column=j, value=v)
                c.border = Border(bottom=fino)
                if i == 1 and aba["colunas"]:
                    c.font = Font(bold=True, color="FFFFFF", name="Segoe UI")
                    c.fill = PatternFill("solid", fgColor=cor)
                    c.alignment = Alignment(vertical="center")
                else:
                    fmt = (aba["colunas"][j - 1].get("formato") if j - 1 < len(aba["colunas"]) else "") or ""
                    if fmt in FORMATOS:
                        c.number_format = FORMATOS[fmt]
                    elif isinstance(v, date):
                        c.number_format = FORMATOS["data"]
                    c.font = Font(name="Segoe UI", bold=isinstance(v, str) and v.startswith("=") and j > 1 and i == len(g) and len(g) > 3)
                    if i % 2 == 1 and aba["colunas"]:
                        c.fill = PatternFill("solid", fgColor="F6F8FC")
        if aba["colunas"]:
            ws.freeze_panes = "A2"
            ws.row_dimensions[1].height = 22
            ws.auto_filter.ref = f"A1:{get_column_letter(max(1, len(aba['colunas'])))}{max(1, len(g))}"
        for j in range(1, max((len(r) for r in g), default=0) + 1):
            larg = (aba["colunas"][j - 1].get("largura") if j - 1 < len(aba["colunas"]) else None)
            if not larg:
                larg = min(48, max(9, max((len(str(r[j - 1])) if j - 1 < len(r) and not str(r[j - 1]).startswith("=") else 10)
                                           for r in g) + 3))
            ws.column_dimensions[get_column_letter(j)].width = float(larg)
        gr = aba.get("grafico")
        if gr and gr.get("valores"):
            try:
                tipo = str(gr.get("tipo") or "barra").lower()
                ch = PieChart() if "pizza" in tipo or "pie" in tipo else LineChart() if "linha" in tipo or "line" in tipo else BarChart()
                ch.title = gr.get("titulo") or None
                (r1, c1), (r2, c2) = [_ref(x) for x in str(gr["valores"]).split(":")]
                dados = Reference(ws, min_col=c1, min_row=max(1, r1 - 1) if aba["colunas"] else r1, max_col=c2, max_row=r2)
                ch.add_data(dados, titles_from_data=bool(aba["colunas"]))
                if gr.get("categorias"):
                    (q1, d1), (q2, d2) = [_ref(x) for x in str(gr["categorias"]).split(":")]
                    ch.set_categories(Reference(ws, min_col=d1, min_row=q1, max_col=d2, max_row=q2))
                ch.width, ch.height = 18, 9
                ws.add_chart(ch, str(gr.get("onde") or f"{get_column_letter(len(g[0]) + 2 if g else 6)}2"))
            except Exception:
                pass
    wb.calculation.fullCalcOnLoad = True           # o Excel recalcula tudo ao abrir
    bio = io.BytesIO()
    wb.save(bio)
    return bio.getvalue()


# -------- fórmulas: o cálculo da prévia (o Excel recalcula de verdade ao abrir)
class _Formula:
    FUNCS = {"SUM": "soma", "SOMA": "soma", "AVERAGE": "media", "MÉDIA": "media", "MEDIA": "media", "MIN": "min", "MÍNIMO": "min",
             "MINIMO": "min", "MAX": "max", "MÁXIMO": "max", "MAXIMO": "max", "COUNT": "cont", "CONT.NÚM": "cont", "CONT.NUM": "cont",
             "COUNTA": "conta", "CONT.VALORES": "conta", "ROUND": "arred", "ARRED": "arred", "ABS": "abs", "IF": "se", "SE": "se",
             "PRODUCT": "prod", "MULT": "prod", "SUMIF": "somase", "SOMASE": "somase", "TODAY": "hoje", "HOJE": "hoje",
             "AND": "e", "E": "e", "OR": "ou", "OU": "ou", "NOT": "nao", "NÃO": "nao", "SQRT": "raiz", "RAIZ": "raiz",
             "POWER": "pot", "POTÊNCIA": "pot", "CONCATENATE": "junta", "CONCATENAR": "junta", "IFERROR": "seerro", "SEERRO": "seerro"}

    def __init__(self, grades: dict, aba: str):
        self.grades, self.aba, self.cache, self.visit = grades, aba, {}, set()

    def celula(self, aba: str, r: int, c: int):
        k = (aba, r, c)
        if k in self.cache:
            return self.cache[k]
        g = self.grades.get(aba) or []
        v = g[r - 1][c - 1] if 0 < r <= len(g) and 0 < c <= len(g[r - 1]) else None
        if isinstance(v, str) and v.startswith("="):
            if k in self.visit:
                return "#CIRC"
            self.visit.add(k)
            try:
                v = _Formula(self.grades, aba).avalia_em(v[1:], self)
            except Exception:
                v = "#ERRO"
            self.visit.discard(k)
        self.cache[k] = v
        return v

    def avalia_em(self, f: str, raiz):
        self.cache, self.visit = raiz.cache, raiz.visit
        self.toks = re.findall(r"\s*(\"[^\"]*\"|'[^']+'!\$?[A-Za-z]{1,3}\$?\d+(?::\$?[A-Za-z]{1,3}\$?\d+)?|[A-Za-z_][\w.]*!\$?[A-Za-z]{1,3}\$?\d+(?::\$?[A-Za-z]{1,3}\$?\d+)?|"
                               r"\$?[A-Za-z]{1,3}\$?\d+:\$?[A-Za-z]{1,3}\$?\d+|\$?[A-Za-z]{1,3}\$?\d+(?![\w(])|\d+(?:\.\d+)?%?|[A-Za-zÀ-ú_][\wÀ-ú.]*(?=\s*\()|"
                               r"TRUE|FALSE|<=|>=|<>|[-+*/^&(),;:=<>%])", f)
        self.i = 0
        v = self.comp()
        return v

    # gramática: comp → soma (op soma)? ; soma → termo ((+|-|&) termo)* ; termo → pot ((*|/) pot)* ; pot → un (^ un)* ; un → -un | prim
    def pega(self):
        t = self.toks[self.i] if self.i < len(self.toks) else None
        return t.strip() if t else None

    def anda(self):
        t = self.pega(); self.i += 1; return t

    def num(self, v):
        if isinstance(v, list):
            v = v[0] if v else 0
        if v in (None, ""):
            return 0
        if isinstance(v, bool):
            return int(v)
        if isinstance(v, (int, float)):
            return v
        if isinstance(v, date):
            return (v - date(1899, 12, 30)).days
        try:
            return float(str(v).replace(",", "."))
        except ValueError:
            raise ValueError("#VALOR")

    def comp(self):
        a = self.soma()
        op = self.pega()
        if op in ("=", "<>", "<", ">", "<=", ">="):
            self.anda(); b = self.soma()
            try:
                x, y = self.num(a), self.num(b)
            except ValueError:
                x, y = str(a), str(b)
            return {"=": x == y, "<>": x != y, "<": x < y, ">": x > y, "<=": x <= y, ">=": x >= y}[op]
        return a

    def soma(self):
        a = self.termo()
        while self.pega() in ("+", "-", "&"):
            op = self.anda(); b = self.termo()
            a = (str(a if a is not None else "") + str(b if b is not None else "")) if op == "&" else (self.num(a) + self.num(b) if op == "+" else self.num(a) - self.num(b))
        return a

    def termo(self):
        a = self.pot()
        while self.pega() in ("*", "/"):
            op = self.anda(); b = self.pot()
            a = self.num(a) * self.num(b) if op == "*" else (self.num(a) / self.num(b) if self.num(b) else "#DIV/0!")
        return a

    def pot(self):
        a = self.un()
        while self.pega() == "^":
            self.anda(); a = self.num(a) ** self.num(self.un())
        return a

    def un(self):
        if self.pega() == "-":
            self.anda(); return -self.num(self.un())
        if self.pega() == "+":
            self.anda(); return self.un()
        v = self.prim()
        if self.pega() == "%":
            self.anda(); v = self.num(v) / 100
        return v

    def faixa(self, t):
        aba = self.aba
        if "!" in t:
            aba, t = t.rsplit("!", 1)
            aba = aba.strip("'")
        if ":" in t:
            (r1, c1), (r2, c2) = [_ref(x) for x in t.split(":")]
            return [self.celula(aba, r, c) for r in range(min(r1, r2), max(r1, r2) + 1) for c in range(min(c1, c2), max(c1, c2) + 1)]
        r, c = _ref(t)
        return self.celula(aba, r, c)

    def prim(self):
        t = self.anda()
        if t is None:
            raise ValueError("fim")
        if t == "(":
            v = self.comp(); self.anda(); return v
        if t.startswith('"'):
            return t[1:-1]
        if t in ("TRUE", "FALSE"):
            return t == "TRUE"
        if re.fullmatch(r"\d+(?:\.\d+)?%?", t):
            return float(t[:-1]) / 100 if t.endswith("%") else (float(t) if "." in t else int(t))
        if self.pega() == "(":
            self.anda()
            args = []
            if self.pega() != ")":
                while True:
                    args.append(self.comp())
                    if self.pega() in (",", ";"):
                        self.anda(); continue
                    break
            self.anda()
            return self.chama(t.upper(), args)
        return self.faixa(t)

    def chama(self, nome, args):
        f = self.FUNCS.get(nome)
        plano = lambda: [x for a in args for x in (a if isinstance(a, list) else [a])]
        nums = lambda: [self.num(x) for x in plano() if isinstance(x, (int, float, bool, date)) and not isinstance(x, str)]
        if f == "soma":
            return sum(nums())
        if f == "media":
            n = nums(); return sum(n) / len(n) if n else "#DIV/0!"
        if f == "min":
            return min(nums(), default=0)
        if f == "max":
            return max(nums(), default=0)
        if f == "cont":
            return len(nums())
        if f == "conta":
            return len([x for x in plano() if x not in (None, "")])
        if f == "prod":
            return math.prod(nums()) if nums() else 0
        if f == "arred":
            return round(self.num(args[0]), int(self.num(args[1])) if len(args) > 1 else 0)
        if f == "abs":
            return abs(self.num(args[0]))
        if f == "raiz":
            return math.sqrt(self.num(args[0]))
        if f == "pot":
            return self.num(args[0]) ** self.num(args[1])
        if f == "se":
            return args[1] if args[0] else (args[2] if len(args) > 2 else False)
        if f == "seerro":
            return args[1] if isinstance(args[0], str) and args[0].startswith("#") else args[0]
        if f == "e":
            return all(plano())
        if f == "ou":
            return any(plano())
        if f == "nao":
            return not args[0]
        if f == "hoje":
            return date.today()
        if f == "junta":
            return "".join("" if x is None else str(x) for x in plano())
        if f == "somase":
            faixa, crit = args[0] if isinstance(args[0], list) else [args[0]], args[1]
            soma = args[2] if len(args) > 2 else faixa
            soma = soma if isinstance(soma, list) else [soma]
            m = re.match(r"^(<=|>=|<>|<|>|=)?(.*)$", str(crit))
            op, alvo = m.group(1) or "=", m.group(2)

            def bate(x):
                try:
                    a, b = float(x), float(alvo)
                except (TypeError, ValueError):
                    a, b = str(x).lower(), str(alvo).lower()
                return {"=": a == b, "<>": a != b, "<": a < b, ">": a > b, "<=": a <= b, ">=": a >= b}[op]
            return sum(self.num(s) for x, s in zip(faixa, soma) if bate(x))
        raise ValueError("#NOME?")


def _mostra(v, fmt: str) -> str:
    if v is None:
        return ""
    if isinstance(v, bool):
        return "VERDADEIRO" if v else "FALSO"
    if isinstance(v, date):
        return v.strftime("%d/%m/%Y")
    if isinstance(v, (int, float)):
        br = lambda x, casas: f"{x:,.{casas}f}".replace(",", "X").replace(".", ",").replace("X", ".")
        if fmt in ("moeda", "dinheiro", "real"):
            return "R$ " + br(v, 2)
        if fmt == "dolar":
            return "US$ " + br(v, 2)
        if fmt == "euro":
            return "€ " + br(v, 2)
        if fmt in ("porcentagem", "percentual"):
            return br(v * 100, 1) + "%"
        if fmt == "inteiro":
            return br(v, 0)
        if fmt in ("numero", "decimal"):
            return br(v, 2)
        if isinstance(v, float) and not v.is_integer():
            return br(v, 2)
        return br(v, 0)
    return str(v)


def planilha_previa(spec: dict) -> dict:
    sp = normaliza_planilha(spec)
    grades = {a["nome"]: planilha_grade(a) for a in sp["abas"]}
    out = []
    for a in sp["abas"]:
        g = grades[a["nome"]]
        ev = _Formula(grades, a["nome"])
        linhas = []
        for i, row in enumerate(g, 1):
            cel = []
            for j, v in enumerate(row, 1):
                fmt = (a["colunas"][j - 1].get("formato") if j - 1 < len(a["colunas"]) else "") or ""
                f = v if isinstance(v, str) and v.startswith("=") else None
                val = ev.celula(a["nome"], i, j) if f else v
                cel.append({"v": _mostra(val, "" if (i == 1 and a["colunas"]) else fmt), "f": f,
                            "n": isinstance(val, (int, float)) and not isinstance(val, bool)})
            linhas.append(cel)
        out.append({"nome": a["nome"], "cab": bool(a["colunas"]), "linhas": linhas,
                    "larguras": [c.get("largura") for c in a["colunas"]], "grafico": a.get("grafico")})
    return {"abas": out, "cor": sp["cor"]}


def planilha_para_csv(spec: dict) -> bytes:
    pv = planilha_previa(spec)
    bio = io.StringIO()
    w = csv.writer(bio, delimiter=";")
    for row in pv["abas"][0]["linhas"]:
        w.writerow([c["v"] for c in row])
    return ("﻿" + bio.getvalue()).encode("utf-8")     # BOM: o Excel abre com os acentos certos


# ================================================================== apresentações
def normaliza_slides(spec: dict) -> dict:
    ss = spec.get("slides") or []
    if not ss:
        raise ValueError("a apresentação veio sem slides")
    out = []
    for s in ss[:60]:
        if not isinstance(s, dict):
            continue
        t = str(s.get("tipo") or "topicos").lower()
        out.append({**s, "tipo": t if t in ("capa", "topicos", "duas_colunas", "destaque", "citacao", "tabela", "fim", "secao") else "topicos"})
    tema = str(spec.get("tema") or "escuro").lower()
    return {"titulo": spec.get("titulo") or (out[0].get("titulo") if out else "Apresentação"), "tema": "claro" if "clar" in tema else "escuro",
            "cor": _cor(spec.get("cor"), "#38bdf8"), "slides": out}


def slides_para_pptx(spec: dict) -> bytes:
    from pptx import Presentation
    from pptx.dml.color import RGBColor
    from pptx.enum.shapes import MSO_SHAPE
    from pptx.enum.text import MSO_ANCHOR, PP_ALIGN
    from pptx.util import Emu, Pt

    sp = normaliza_slides(spec)
    escuro = sp["tema"] == "escuro"
    FUNDO = RGBColor(0x0B, 0x12, 0x20) if escuro else RGBColor(0xFF, 0xFF, 0xFF)
    TXT = RGBColor(0xF1, 0xF5, 0xF9) if escuro else RGBColor(0x0F, 0x17, 0x2A)
    SUAVE = RGBColor(0x94, 0xA3, 0xB8) if escuro else RGBColor(0x47, 0x55, 0x69)
    COR = RGBColor(*_rgb(sp["cor"]))
    prs = Presentation()
    prs.slide_width, prs.slide_height = Emu(12192000), Emu(6858000)
    W, Hh = prs.slide_width, prs.slide_height
    vazio = prs.slide_layouts[6]
    pol = lambda v: Emu(int(v * 914400))

    def caixa(sl, x, y, w, h, texto, tam, cor=TXT, negrito=False, alinh=PP_ALIGN.LEFT, ancora=MSO_ANCHOR.TOP, fonte="Segoe UI"):
        tb = sl.shapes.add_textbox(pol(x), pol(y), pol(w), pol(h))
        tf = tb.text_frame; tf.word_wrap = True; tf.vertical_anchor = ancora
        tf.margin_left = tf.margin_right = pol(0.05)
        linhas = texto if isinstance(texto, list) else [texto]
        for k, ln in enumerate(linhas):
            p = tf.paragraphs[0] if k == 0 else tf.add_paragraph()
            p.alignment = alinh
            r = p.add_run(); r.text = str(ln)
            r.font.size, r.font.bold, r.font.name = Pt(tam), negrito, fonte
            r.font.color.rgb = cor
        return tb

    def fundo(sl):
        f = sl.background.fill; f.solid(); f.fore_color.rgb = FUNDO

    def barra(sl, x=0.6, y=0.55, w=0.9):
        s = sl.shapes.add_shape(MSO_SHAPE.ROUNDED_RECTANGLE, pol(x), pol(y), pol(w), pol(0.09))
        s.fill.solid(); s.fill.fore_color.rgb = COR; s.line.fill.background()

    def topicos(sl, x, y, w, h, itens, tam=20):
        tb = sl.shapes.add_textbox(pol(x), pol(y), pol(w), pol(h))
        tf = tb.text_frame; tf.word_wrap = True
        for k, it in enumerate(itens or []):
            p = tf.paragraphs[0] if k == 0 else tf.add_paragraph()
            p.space_after = Pt(10)
            r = p.add_run(); r.text = "●  "; r.font.size = Pt(tam * 0.6); r.font.color.rgb = COR
            r2 = p.add_run(); r2.text = str(it); r2.font.size = Pt(tam); r2.font.color.rgb = TXT; r2.font.name = "Segoe UI"

    total = len(sp["slides"])
    for n, s in enumerate(sp["slides"], 1):
        sl = prs.slides.add_slide(vazio); fundo(sl)
        t = s["tipo"]
        if t in ("capa", "fim", "secao"):
            faixa = sl.shapes.add_shape(MSO_SHAPE.RECTANGLE, 0, 0, pol(0.28), Hh)
            faixa.fill.solid(); faixa.fill.fore_color.rgb = COR; faixa.line.fill.background()
            barra(sl, 1.1, 2.55, 1.2)
            caixa(sl, 1.1, 2.75, 11.4, 1.8, s.get("titulo") or "", 54 if t != "secao" else 44, negrito=True)
            if s.get("subtitulo"):
                caixa(sl, 1.1, 4.45, 11.4, 1.2, s["subtitulo"], 24, SUAVE)
        elif t == "destaque":
            barra(sl)
            if s.get("titulo"):
                caixa(sl, 0.6, 0.75, 12, 0.8, s["titulo"], 22, SUAVE, True)
            caixa(sl, 0.6, 1.9, 12.1, 2.4, s.get("numero") or "", 96, COR, True, PP_ALIGN.CENTER, MSO_ANCHOR.MIDDLE)
            caixa(sl, 1.2, 4.4, 10.9, 1.6, s.get("texto") or "", 28, TXT, False, PP_ALIGN.CENTER)
        elif t == "citacao":
            caixa(sl, 0.9, 0.9, 1.5, 1.5, "“", 120, COR, True)
            caixa(sl, 1.5, 2.0, 10.3, 2.8, s.get("texto") or "", 36, TXT, False, PP_ALIGN.LEFT, MSO_ANCHOR.MIDDLE)
            if s.get("autor"):
                caixa(sl, 1.5, 5.0, 10, 0.7, "— " + str(s["autor"]), 22, SUAVE)
        else:
            barra(sl)
            caixa(sl, 0.6, 0.75, 12.1, 1.0, s.get("titulo") or "", 38, TXT, True)
            if t == "duas_colunas":
                for k, lado in enumerate(("esquerda", "direita")):
                    col = s.get(lado) or {}
                    x = 0.6 + k * 6.25
                    if col.get("titulo"):
                        caixa(sl, x, 2.0, 5.9, 0.7, col["titulo"], 26, COR, True)
                    topicos(sl, x, 2.8, 5.9, 4.0, col.get("topicos"), 21)
            elif t == "tabela":
                cab, linhas = s.get("cabecalho") or [], s.get("linhas") or []
                nc = max([len(cab)] + [len(r) for r in linhas]) or 1
                tb = sl.shapes.add_table(len(linhas) + (1 if cab else 0), nc, pol(0.6), pol(2.0), pol(12.1), pol(0.5 * (len(linhas) + 1))).table
                for j in range(nc):
                    if cab:
                        c = tb.cell(0, j); c.text = str(cab[j]) if j < len(cab) else ""
                        c.fill.solid(); c.fill.fore_color.rgb = COR
                        for p in c.text_frame.paragraphs:
                            for r in p.runs:
                                r.font.bold, r.font.size, r.font.color.rgb = True, Pt(18), RGBColor(255, 255, 255)
                for i, row in enumerate(linhas):
                    for j in range(nc):
                        c = tb.cell(i + (1 if cab else 0), j); c.text = str(row[j]) if j < len(row) else ""
                        c.fill.solid(); c.fill.fore_color.rgb = (RGBColor(0x13, 0x1D, 0x30) if i % 2 else RGBColor(0x0F, 0x18, 0x29)) if escuro else (RGBColor(0xF6, 0xF8, 0xFC) if i % 2 else RGBColor(0xFF, 0xFF, 0xFF))
                        for p in c.text_frame.paragraphs:
                            for r in p.runs:
                                r.font.size, r.font.color.rgb = Pt(17), TXT
            else:
                topicos(sl, 0.6, 2.1, 12.1, 4.8, s.get("topicos"), 28 if len(s.get("topicos") or []) <= 4 else 24 if len(s.get("topicos") or []) <= 6 else 20)
        if t not in ("capa",):
            caixa(sl, 11.6, 7.0, 1.2, 0.4, f"{n} / {total}", 11, SUAVE, False, PP_ALIGN.RIGHT)
        if s.get("notas"):
            sl.notes_slide.notes_text_frame.text = str(s["notas"])
    bio = io.BytesIO()
    prs.save(bio)
    return bio.getvalue()


# ================================================================== pacotes (vários arquivos num .zip)
_MARCA = re.compile(r"^\s*={3,}\s*(?:arquivo|file)\s*:\s*(.+?)\s*={3,}\s*$", re.I | re.M)


def caminho_seguro(c: str) -> str:
    c = (c or "").replace("\\", "/").strip().strip("`'\"")
    partes = [p for p in c.split("/") if p not in ("", ".", "..")]
    partes = [re.sub(r'[<>:"|?*\x00-\x1f]', "_", p)[:80] for p in partes][:8]
    return "/".join(partes) or "arquivo.txt"


def pacote_arquivos(fonte: str) -> list[tuple[str, str]]:
    """=== arquivo: index.html === … → [(caminho, conteúdo)]."""
    marcas = list(_MARCA.finditer(fonte or ""))
    if not marcas:
        raise ValueError('o pacote veio sem nenhum "=== arquivo: … ==="')
    out, vistos = [], set()
    for k, m in enumerate(marcas):
        fim = marcas[k + 1].start() if k + 1 < len(marcas) else len(fonte)
        corpo = fonte[m.end():fim].strip("\n")
        corpo = re.sub(r"^```[\w+-]*\n|\n?```\s*$", "", corpo)
        cam = caminho_seguro(m.group(1))
        while cam in vistos:
            raiz, ext = os.path.splitext(cam); cam = raiz + "_2" + ext
        vistos.add(cam)
        out.append((cam, corpo.rstrip() + "\n"))
    return out[:200]


def pacote_para_zip(fonte: str, raiz: str = "") -> bytes:
    bio = io.BytesIO()
    with zipfile.ZipFile(bio, "w", zipfile.ZIP_DEFLATED) as z:
        for cam, conteudo in pacote_arquivos(fonte):
            z.writestr((raiz + "/" if raiz else "") + cam, conteudo)
    return bio.getvalue()


# ================================================================== limpeza do que a IA escreveu
def limpa_fonte(kind: str, t: str) -> str:
    t = (t or "").replace("\r\n", "\n")
    t = re.sub(r"(?is)<think>.*?</think>", "", t).strip()
    if kind in ("documento", "texto", "codigo", "html", "svg"):
        m = re.match(r"^```[\w+#.-]*\s*\n(.*?)\n```\s*$", t, re.S)        # tudo dentro de um bloco ``` só
        if m:
            t = m.group(1)
        elif kind != "documento":
            t = re.sub(r"^```[\w+#.-]*\s*\n", "", t)
            t = re.sub(r"\n```\s*$", "", t)
    if kind == "html":
        a = re.search(r"<!doctype html|<html", t, re.I)
        if a:
            t = t[a.start():]
        z = t.lower().rfind("</html>")
        if z > 0:
            t = t[:z + 7]
    if kind == "svg":
        a, z = t.find("<svg"), t.rfind("</svg>")
        if a >= 0 and z > a:
            t = t[a:z + 6]
    return t.strip() + ("\n" if kind in ("codigo", "texto", "documento") else "")


def valida(kind: str, fonte: str) -> None:
    """Confere se a fonte tem o formato certo (senão a IA tenta de novo)."""
    if kind == "planilha":
        normaliza_planilha(json_solto(fonte))
    elif kind == "slides":
        normaliza_slides(json_solto(fonte))
    elif kind == "pacote":
        pacote_arquivos(fonte)
    elif kind == "html":
        if not re.search(r"<(?:body|div|main|section|html)\b", fonte, re.I):
            raise ValueError("não veio uma página HTML")
    elif kind == "svg":
        if not fonte.startswith("<svg"):
            raise ValueError("não veio um SVG")
    elif not fonte.strip():
        raise ValueError("veio vazio")


def construir(ext: str, fonte: str) -> tuple[bytes, dict]:
    """Fonte → bytes do arquivo + informações (páginas, abas, slides, arquivos)."""
    kind = KIND.get(ext, "codigo")
    info: dict = {}
    if kind == "documento":
        if ext == "pdf":
            dados = html_para_pdf(doc_html(fonte, para_pdf=True))
            info["paginas"] = paginas_pdf(dados)
        elif ext == "docx":
            dados = md_para_docx(fonte)
        else:
            dados = fonte.encode("utf-8")
        info["titulo"] = cabecalho(fonte)[0].get("titulo") or ""
        info["palavras"] = len(re.findall(r"\w+", cabecalho(fonte)[1]))
    elif kind == "planilha":
        spec = json_solto(fonte)
        dados = planilha_para_xlsx(spec) if ext == "xlsx" else planilha_para_csv(spec)
        sp = normaliza_planilha(spec)
        info["abas"] = len(sp["abas"]); info["linhas"] = sum(len(a["linhas"]) for a in sp["abas"])
    elif kind == "slides":
        spec = json_solto(fonte)
        dados = slides_para_pptx(spec)
        info["slides"] = len(normaliza_slides(spec)["slides"])
    elif kind == "pacote":
        arqs = pacote_arquivos(fonte)
        dados = pacote_para_zip(fonte)
        info["arquivos"] = len(arqs)
    else:
        dados = fonte.encode("utf-8")
        info["linhas"] = len(fonte.rstrip("\n").split("\n"))
    return dados, info


def previa(ext: str, fonte: str, dados: bytes | None = None) -> dict:
    """O que o visualizador mostra (o arquivo mesmo vai pelo endereço do arquivo)."""
    kind = KIND.get(ext, "codigo")
    if kind == "documento":
        return {"modo": "pdf" if ext == "pdf" else "pagina", "html": doc_html(fonte)}
    if kind == "planilha":
        return {"modo": "planilha", **planilha_previa(json_solto(fonte))}
    if kind == "slides":
        return {"modo": "slides", **normaliza_slides(json_solto(fonte))}
    if kind == "html":
        return {"modo": "site", "inicio": "index.html"}
    if kind == "pacote":
        arqs = pacote_arquivos(fonte)
        inicio = next((c for c, _ in arqs if c.lower().endswith("index.html")), next((c for c, _ in arqs if c.lower().endswith(".html")), ""))
        return {"modo": "pacote", "inicio": inicio,
                "arvore": [{"caminho": c, "tamanho": len(t.encode("utf-8")), "ext": c.rsplit(".", 1)[-1].lower() if "." in c else ""} for c, t in arqs]}
    if kind == "svg":
        return {"modo": "imagem"}
    if kind == "texto":
        return {"modo": "texto", "texto": fonte}
    return {"modo": "codigo", "html": realce(fonte, CODIGO_EXT.get(ext, "")), "linhas": len(fonte.rstrip("\n").split("\n")), "linguagem": nome_tipo(ext)}


def codigo_previa(caminho: str, texto: str) -> dict:
    ext = caminho.rsplit(".", 1)[-1].lower() if "." in caminho else ""
    if ext in ("md",):
        return {"modo": "pagina", "html": doc_html(texto)}
    if ext in ("txt", "csv", ""):
        return {"modo": "texto", "texto": texto}
    return {"modo": "codigo", "html": realce(texto, CODIGO_EXT.get(ext, "")), "linhas": texto.count("\n") + 1, "linguagem": nome_tipo(ext)}
