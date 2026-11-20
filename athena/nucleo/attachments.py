"""
Anexos: recebe arquivos enviados pela interface, extrai o texto e guarda
em memória para serem incluídos na próxima pergunta.

Formatos de texto: PDF, Word (.docx), planilhas (.xlsx/.csv), texto puro,
Markdown, JSON e código-fonte. Imagens são guardadas em base64 e enviadas
ao modelo no formato de visão da OpenAI — só funcionam com modelos que
enxergam imagens; nos outros, o agente avisa e segue só com o texto.
"""
import base64
import io
import os
import uuid

MAX_CHARS = 40_000  # limite de texto por arquivo enviado ao modelo

TEXT_EXTS = {
    ".txt", ".md", ".csv", ".json", ".py", ".js", ".ts", ".html", ".css",
    ".java", ".c", ".cpp", ".h", ".cs", ".go", ".rs", ".php", ".rb", ".sh",
    ".bat", ".ps1", ".yml", ".yaml", ".xml", ".ini", ".toml", ".sql", ".log",
}
IMAGE_EXTS = {".png": "image/png", ".jpg": "image/jpeg", ".jpeg": "image/jpeg",
              ".webp": "image/webp", ".gif": "image/gif"}

_STORE: dict[str, dict] = {}


class AttachmentError(Exception):
    pass


def _decode_text(data: bytes) -> str:
    for enc in ("utf-8", "utf-16", "latin-1"):
        try:
            return data.decode(enc)
        except UnicodeDecodeError:
            continue
    return data.decode("utf-8", errors="replace")


def _extract_pdf(data: bytes) -> str:
    from pypdf import PdfReader
    reader = PdfReader(io.BytesIO(data))
    pages = []
    for i, page in enumerate(reader.pages, 1):
        text = (page.extract_text() or "").strip()
        if text:
            pages.append(f"[página {i}]\n{text}")
    if not pages:
        raise AttachmentError("o PDF não tem texto selecionável (pode ser uma imagem escaneada)")
    return "\n\n".join(pages)


def _extract_docx(data: bytes) -> str:
    import docx
    doc = docx.Document(io.BytesIO(data))
    parts = [p.text for p in doc.paragraphs if p.text.strip()]
    for table in doc.tables:
        for row in table.rows:
            parts.append(" | ".join(c.text.strip() for c in row.cells))
    return "\n".join(parts)


def _extract_xlsx(data: bytes) -> str:
    import openpyxl
    wb = openpyxl.load_workbook(io.BytesIO(data), data_only=True, read_only=True)
    out = []
    for ws in wb.worksheets:
        out.append(f"[planilha: {ws.title}]")
        for row in ws.iter_rows(values_only=True):
            if any(v is not None for v in row):
                out.append(" | ".join("" if v is None else str(v) for v in row))
    return "\n".join(out)


def save_upload(filename: str, data: bytes) -> dict:
    """Extrai o conteúdo do arquivo e devolve um resumo para a interface."""
    ext = os.path.splitext(filename)[1].lower()
    att = {"id": uuid.uuid4().hex[:12], "name": filename, "kind": "text", "truncated": False}

    if ext in IMAGE_EXTS:
        att["kind"] = "image"
        att["data_url"] = f"data:{IMAGE_EXTS[ext]};base64," + base64.b64encode(data).decode()
        att["chars"] = 0
    else:
        if ext == ".pdf":
            text = _extract_pdf(data)
        elif ext == ".docx":
            text = _extract_docx(data)
        elif ext in (".xlsx", ".xlsm"):
            text = _extract_xlsx(data)
        elif ext in TEXT_EXTS or not ext:
            text = _decode_text(data)
        else:
            raise AttachmentError(f"formato {ext} ainda não é suportado")

        text = text.strip()
        if not text:
            raise AttachmentError("o arquivo está vazio")
        if len(text) > MAX_CHARS:
            text = text[:MAX_CHARS]
            att["truncated"] = True
        att["text"] = text
        att["chars"] = len(text)

    _STORE[att["id"]] = att
    return {k: att[k] for k in ("id", "name", "kind", "chars", "truncated")}


def pop(ids: list[str]) -> list[dict]:
    """Retira os anexos da memória (cada anexo é usado em uma pergunta)."""
    return [_STORE.pop(i) for i in ids if i in _STORE]


def get(aid: str) -> dict | None:
    """Lê um anexo sem tirá-lo da memória (o painel de edição usa a foto sem gastar o anexo)."""
    return _STORE.get(aid)


def take(aid: str) -> dict | None:
    return _STORE.pop(aid, None)
