"""
Galeria de imagens da Athena.

Toda imagem gerada (/api/image) ou editada (/api/edit) é guardada em
galeria/, com um índice (galeria/index.json) contendo a descrição, a origem,
o tipo (gerada/editada/print) e a data. Imagens iguais não se repetem.

A interface lista, amplia, baixa, favorita e apaga pela rota /api/gallery.
As miniaturas da grade (galeria/miniaturas/) são feitas na hora e guardadas, se o Pillow
estiver instalado; sem ele, a grade usa a imagem original (funciona igual, só mais pesado).
"""
import hashlib
import json
import os
import threading
import time
import caminhos

DIR = os.path.join(caminhos.DADOS, "galeria")
INDEX = os.path.join(DIR, "index.json")
MINI = os.path.join(DIR, "miniaturas")
LADOS_MINI = (240, 480, 720)
EXT = {"image/png": "png", "image/jpeg": "jpg", "image/webp": "webp", "image/gif": "gif"}
MAX_ITEMS = int(os.environ.get("GALLERY_MAX", "500") or 500)
_lock = threading.Lock()


def _load() -> list:
    try:
        with open(INDEX, encoding="utf-8") as f:
            items = json.load(f)
        return items if isinstance(items, list) else []
    except (OSError, ValueError):
        return []


def _save(items: list) -> None:
    os.makedirs(DIR, exist_ok=True)
    tmp = INDEX + ".tmp"
    with open(tmp, "w", encoding="utf-8") as f:
        json.dump(items, f, ensure_ascii=False, indent=1)
    os.replace(tmp, INDEX)


def add(data: bytes, mime: str, kind: str, prompt: str = "", source: str = "", extra: dict | None = None) -> dict | None:
    """Guarda a imagem (se ainda não estiver na galeria) e devolve o registro."""
    if not data or len(data) < 200:
        return None
    mime = (mime or "image/png").split(";")[0].strip()
    ext = EXT.get(mime, "png")
    iid = hashlib.sha1(data).hexdigest()[:16]
    with _lock:
        items = _load()
        for it in items:
            if it["id"] == iid:
                return it
        os.makedirs(DIR, exist_ok=True)
        name = f"{iid}.{ext}"
        with open(os.path.join(DIR, name), "wb") as f:
            f.write(data)
        rec = {"id": iid, "file": name, "kind": kind, "prompt": (prompt or "").strip()[:900],
               "source": (source or "")[:80], "t": int(time.time()), "fav": False, "bytes": len(data)}
        if extra:
            rec.update({k: v for k, v in extra.items() if k in ("w", "h", "seed", "style")})
        items.insert(0, rec)
        # limite: os mais antigos que não são favoritos saem primeiro
        while len(items) > MAX_ITEMS:
            old = next((i for i in reversed(items) if not i.get("fav")), None)
            if not old:
                break
            items.remove(old)
            try:
                os.remove(os.path.join(DIR, old["file"]))
            except OSError:
                pass
            _apaga_miniaturas(old["id"])
        _save(items)
        return rec


def listing() -> list:
    with _lock:
        items = _load()
    return [i for i in items if os.path.exists(os.path.join(DIR, i["file"]))]


def path_of(iid: str) -> str | None:
    for it in listing():
        if it["id"] == iid:
            return os.path.join(DIR, it["file"])
    return None


def remove(iid: str) -> bool:
    with _lock:
        items = _load()
        it = next((i for i in items if i["id"] == iid), None)
        if not it:
            return False
        items.remove(it)
        _save(items)
    try:
        os.remove(os.path.join(DIR, it["file"]))
    except OSError:
        pass
    _apaga_miniaturas(iid)
    return True


def _apaga_miniaturas(iid: str) -> None:
    for lado in LADOS_MINI:
        for ext in ("jpg", "png"):
            try:
                os.remove(os.path.join(MINI, f"{iid}_{lado}.{ext}"))
            except OSError:
                pass


def miniatura(iid: str, lado: int = 480) -> str | None:
    """Versão pequena da imagem (o lado menor fica com `lado` px). Sem Pillow, devolve a original."""
    path = path_of(iid)
    if not path:
        return None
    if lado not in LADOS_MINI:
        return path
    for ext in ("jpg", "png"):
        pronta = os.path.join(MINI, f"{iid}_{lado}.{ext}")
        if os.path.exists(pronta):
            return pronta
    try:
        from PIL import Image
    except ImportError:
        return path
    try:
        with Image.open(path) as im:
            w, h = im.size
            if min(w, h) <= lado * 1.15:
                return path                      # já é pequena: não vale a pena
            esc = lado / min(w, h)
            im.draft("RGB", (int(w * esc) + 1, int(h * esc) + 1))   # JPEG: decodifica já reduzida (mais rápido)
            alfa = im.mode in ("RGBA", "LA", "P") and ("A" in im.mode or "transparency" in im.info)
            im = im.convert("RGBA" if alfa else "RGB")
            w, h = im.size
            esc = lado / min(w, h)
            im = im.resize((max(1, round(w * esc)), max(1, round(h * esc))), Image.LANCZOS)
            os.makedirs(MINI, exist_ok=True)
            ext = "png" if alfa else "jpg"
            dest = os.path.join(MINI, f"{iid}_{lado}.{ext}")
            tmp = dest + ".tmp"
            if alfa:
                im.save(tmp, "PNG", optimize=True)
            else:
                im.save(tmp, "JPEG", quality=84, optimize=True, progressive=True)
            os.replace(tmp, dest)
            return dest
    except Exception:
        return path


def toggle_fav(iid: str) -> bool | None:
    with _lock:
        items = _load()
        it = next((i for i in items if i["id"] == iid), None)
        if not it:
            return None
        it["fav"] = not it.get("fav")
        _save(items)
        return it["fav"]
