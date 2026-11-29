"""Athena System · rotas do shell novo (barra, doca, camada, Configurações).

- GET/POST /api/os/shell/prefs  → preferências da barra (estilo, tema, tamanho…), salvas em ~/.config/athena-os/shell.json
- GET      /api/os/shell/eventos → SSE: "prefs" (mudaram), "comando" (atalhos de teclado), "status" (futuro)
- POST     /api/os/shell/comando → {comando, texto?}: os atalhos do sistema (Super, Super+A…) chegam por aqui
- GET      /api/os/shell/sistema → o que a janela "Sobre este sistema" e a busca mostram (textos prontos)
- GET      /api/os/shell/status  → Wi-Fi, Bluetooth, som, brilho, bateria, VPN, clima, mídia… (o SSE manda "status" quando muda)
- POST     /api/os/shell/acao    → {acao, valor?}: o que os botões da barra e da central fazem
- GET/POST /api/os/shell/host    → o athena-shell (barras de verdade) está rodando? (a tela da Athena vira área de trabalho)
- POST     /api/os/shell/athena  → a página da Athena conta o modo, a cor e se está falando/ouvindo (para a esfera da barra)
- GET/POST /api/os/shell/musica  → o que o player da Athena está tocando (a página da Athena conta; o widget da mesa mostra)
- POST     /api/os/shell/musica/comando → {acao, valor?}: os botões do widget de música (o SSE "musica_cmd" leva à Athena)
- POST     /api/os/shell/papel   → {imagem: "data:image/…;base64,…"} vira o papel de parede "meu" (ou {remover: true})
- GET      /api/os/shell/papel/meu.jpg (e meu-mini.jpg) → a imagem do Senhor, já tratada (sem EXIF, no máximo 4K)

Nada aqui recebe ou devolve senha, chave ou caminho de arquivo pessoal.
"""
from __future__ import annotations

import json
import os
import platform
import pwd
import queue
import re
import shutil
import socket
import subprocess
import threading
import time

from flask import Blueprint, Response, jsonify, request

PADRAO = {
    "estilo": "athena", "tema": "claro", "icones": None, "vidro": "translucido", "tamanho": "m", "alinhamento": "centro",
    "rotulos": False, "agrupar": True, "doca_ampliar": True, "doca_ocultar": False, "mostrar_busca": True, "segundos_relogio": False,
    "liquido": True, "mesa_nova": True, "papel": "liquido", "material": "liquido",
}
# papéis de parede do sistema (web/shell/papeis/<nome>-<tema>.jpg, -fhd.jpg e -mini.jpg) + "meu" (a imagem do Senhor)
PAPEIS = ("liquido", "aurora", "mare", "orbita", "seda", "dunas", "meu")
_ESCOLHAS = {
    "estilo": ("athena", "mac"), "tema": ("claro", "escuro", "auto"), "icones": (None, "cor", "linha", "vidro", "tinta", "transparente"),
    "vidro": ("translucido", "tonalizado"), "tamanho": ("p", "m", "g"), "alinhamento": ("centro", "esquerda"),
    "papel": PAPEIS, "material": ("liquido", "fosco", "cristal"),
}
_BOOLS = ("rotulos", "agrupar", "doca_ampliar", "doca_ocultar", "mostrar_busca", "segundos_relogio", "liquido", "mesa_nova")
COMANDOS = ("menu_iniciar", "menu_iniciar_busca", "encaixe", "visao_tarefas", "central", "calendario", "fechar",
            "alternador", "alternador_voltar")
# a página da Athena (modo JARVIS) também ouve estes, pelo evento "athena"
COMANDOS_ATHENA = ("jarvis", "jarvis_alternar", "mesa")
# botões do widget de música (e da central, quando quem toca é a Athena)
COMANDOS_MUSICA = ("alternar", "tocar", "pausar", "anterior", "proxima", "buscar", "volume", "mudo", "aleatorio", "repetir",
                   "radio", "fila_tocar", "fechar", "video")
# capas só destes endereços (YouTube e Spotify): nada de URL qualquer vinda de fora indo para a área de trabalho
_CAPA_OK = re.compile(r"https://(?:i\.ytimg\.com/vi/[\w-]{6,20}/[a-z0-9_]{4,20}\.(?:jpg|webp)"
                      r"|(?:i|mosaic|image-cdn-[a-z0-9]+)\.(?:scdn\.co|spotifycdn\.com)/[\w./-]{4,200})")

_trava = threading.Lock()


def _txt(v, n: int = 140) -> str:
    return re.sub(r"[\x00-\x1f\x7f]", " ", v).strip()[:n] if isinstance(v, str) else ""


def _num(v, lo: float, hi: float, padrao: float = 0.0) -> float:
    try:
        f = float(v)
    except (TypeError, ValueError):
        return padrao
    return padrao if f != f else max(lo, min(hi, f))


def _capa(v) -> str:
    return v if isinstance(v, str) and len(v) < 300 and _CAPA_OK.fullmatch(v) else ""


def variante() -> str:
    """Qual dos dois sistemas é este: "system" (Athena System, a clássica em tela cheia) ou "os" (Athena OS, a área de
    trabalho nova). Vem da montagem da ISO (/etc/athena-variante) e as atualizações nunca mudam."""
    try:
        with open("/etc/athena-variante", encoding="utf-8") as f:
            v = f.read().strip()
    except OSError:
        return "os"
    return v if v in ("system", "os") else "os"


def limpar_musica(d) -> dict:
    """O estado do player, só com o que a mesa precisa (textos curtos, números com limite, capas de endereço conhecido)."""
    if not isinstance(d, dict) or not d.get("ativo"):
        return {"ativo": False}
    fila = []
    for x in (d.get("fila") if isinstance(d.get("fila"), list) else [])[:8]:
        if isinstance(x, dict):
            fila.append({"i": int(_num(x.get("i"), 0, 9999)), "titulo": _txt(x.get("titulo")), "artista": _txt(x.get("artista"), 80),
                         "capa": _capa(x.get("capa")), "duracao": _txt(x.get("duracao"), 10), "radio": bool(x.get("radio"))})
    return {
        "ativo": True, "fonte": "spotify" if d.get("fonte") == "spotify" else "youtube",
        "titulo": _txt(d.get("titulo")) or "—", "artista": _txt(d.get("artista"), 100), "capa": _capa(d.get("capa")),
        "tocando": bool(d.get("tocando")), "pos": _num(d.get("pos"), 0, 86400), "dur": _num(d.get("dur"), 0, 86400),
        "t": _num(d.get("t"), 0, 1e14), "volume": int(_num(d.get("volume"), 0, 100, 70)), "mudo": bool(d.get("mudo")),
        "tem_volume": bool(d.get("tem_volume")), "tem_video": bool(d.get("tem_video")), "video": bool(d.get("video")), "aleatorio": bool(d.get("aleatorio")),
        "repetir": d.get("repetir") if d.get("repetir") in ("off", "all", "one") else "off", "radio": bool(d.get("radio")),
        "tem_proxima": bool(d.get("tem_proxima")), "tem_anterior": d.get("tem_anterior") is not False, "embed": bool(d.get("embed")),
        "lista": _txt(d.get("lista"), 80), "posicao": _txt(d.get("posicao"), 12), "seguinte": _txt(d.get("seguinte"), 160),
        "qi": int(_num(d.get("qi"), 0, 9999)), "total": int(_num(d.get("total"), 0, 9999)), "fila": fila,
    }


def _pasta() -> str:
    p = os.environ.get("ATHENA_OS_DIR") or os.path.join(os.path.expanduser("~"), ".config", "athena-os")
    os.makedirs(p, mode=0o700, exist_ok=True)
    return p


def _arq() -> str:
    return os.path.join(_pasta(), "shell.json")


def ler_prefs() -> dict:
    try:
        with open(_arq(), encoding="utf-8") as f:
            d = json.load(f)
    except (OSError, ValueError):
        d = {}
    if not isinstance(d, dict):
        d = {}
    p = dict(PADRAO)
    for k, v in d.items():
        if k in _ESCOLHAS and v in _ESCOLHAS[k]:
            p[k] = v
        elif k in _BOOLS and isinstance(v, bool):
            p[k] = v
    if d.get("estilo") == "windows":   # nome antigo
        p["estilo"] = "athena"
    if isinstance(d.get("papel_v"), str) and re.fullmatch(r"[0-9a-f]{6,16}", d["papel_v"]):
        p["papel_v"] = d["papel_v"]   # versão da imagem própria (só o envio da imagem muda isto)
    return p


def _pasta_papel() -> str:
    p = os.path.join(_pasta(), "papel")
    os.makedirs(p, mode=0o700, exist_ok=True)
    return p


def papel_urls(p: dict) -> dict:
    """Os endereços do papel de parede escolhido, por tema: g (até 4K), m (Full HD, telas menores) e mini (prévia)."""
    nome = p.get("papel") if p.get("papel") in PAPEIS else "liquido"
    v = p.get("papel_v") or ""
    if nome == "meu" and not (v and os.path.exists(os.path.join(_pasta_papel(), "meu.jpg"))):
        nome = "liquido"
    out = {}
    for t in ("claro", "escuro"):
        if nome == "liquido":
            u = f"/static/shell/fundo-liquido-{t}.svg"
            out[t] = {"g": u, "m": u, "mini": f"/static/shell/papeis/liquido-{t}-mini.jpg"}
        elif nome == "meu":
            out[t] = {"g": f"/api/os/shell/papel/meu.jpg?v={v}", "m": f"/api/os/shell/papel/meu.jpg?v={v}",
                      "mini": f"/api/os/shell/papel/meu-mini.jpg?v={v}"}
        else:
            b = f"/static/shell/papeis/{nome}-{t}"
            out[t] = {"g": b + ".jpg", "m": b + "-fhd.jpg", "mini": b + "-mini.jpg"}
    out["nome"] = nome
    if v and os.path.exists(os.path.join(_pasta_papel(), "meu-mini.jpg")):
        out["meu_mini"] = f"/api/os/shell/papel/meu-mini.jpg?v={v}"
    return out


def com_papel(p: dict) -> dict:
    return {**p, "papel_urls": papel_urls(p)}


_TIPOS_IMG = ("JPEG", "PNG", "WEBP", "GIF", "BMP")


def salvar_papel(dados_url) -> tuple[dict | None, str]:
    """Recebe a imagem (data URL), confere que é imagem de verdade, tira os metadados (EXIF/GPS), endireita,
    limita a 3840 px e grava como JPEG. Devolve (prefs novas, erro)."""
    import base64
    import hashlib
    import io
    if not isinstance(dados_url, str):
        return None, "imagem inválida"
    m = re.fullmatch(r"data:image/[a-z0-9.+-]{2,20};base64,([A-Za-z0-9+/=\s]+)", dados_url[:30_000_000], re.S)
    if not m:
        return None, "imagem inválida"
    try:
        bruto = base64.b64decode(m.group(1), validate=False)
    except (ValueError, TypeError):
        return None, "imagem inválida"
    if len(bruto) > 15 * 1024 * 1024:
        return None, "imagem grande demais (máximo 15 MB)"
    try:
        from PIL import Image, ImageOps
    except ImportError:
        return None, "falta o Pillow no sistema"
    Image.MAX_IMAGE_PIXELS = 60_000_000
    try:
        im = Image.open(io.BytesIO(bruto))
        if im.format not in _TIPOS_IMG:
            return None, "formato não suportado (use JPG, PNG ou WEBP)"
        im.load()
        im = ImageOps.exif_transpose(im)
        if im.mode in ("RGBA", "LA", "P"):
            im = im.convert("RGBA")
            fundo = Image.new("RGB", im.size, (11, 26, 46))
            fundo.paste(im, mask=im.split()[-1])
            im = fundo
        else:
            im = im.convert("RGB")
    except Exception:  # noqa: BLE001  (arquivo estragado, bomba de descompressão…)
        return None, "não consegui abrir essa imagem"
    if im.width < 320 or im.height < 200:
        return None, "imagem pequena demais (mínimo 320 × 200)"
    im.thumbnail((3840, 3840), Image.LANCZOS)
    saida = io.BytesIO()
    im.save(saida, "JPEG", quality=92, subsampling=0, optimize=True, progressive=True)
    # prévia 16:9 (recorte do meio)
    pw, ph = 512, 288
    esc = max(pw / im.width, ph / im.height)
    mini = im.resize((max(pw, round(im.width * esc)), max(ph, round(im.height * esc))), Image.LANCZOS)
    x, y = (mini.width - pw) // 2, (mini.height - ph) // 2
    mini = mini.crop((x, y, x + pw, y + ph))
    smini = io.BytesIO()
    mini.save(smini, "JPEG", quality=86, optimize=True)
    pasta = _pasta_papel()
    for nome, b in (("meu.jpg", saida.getvalue()), ("meu-mini.jpg", smini.getvalue())):
        tmp = os.path.join(pasta, nome + ".tmp")
        with open(tmp, "wb") as f:
            f.write(b)
        os.chmod(tmp, 0o600)
        os.replace(tmp, os.path.join(pasta, nome))
    v = hashlib.sha1(saida.getvalue()).hexdigest()[:10]
    with _trava:
        p = ler_prefs()
        p["papel"], p["papel_v"] = "meu", v
        _gravar(p)
    return p, ""


def remover_papel() -> dict:
    pasta = _pasta_papel()
    for nome in ("meu.jpg", "meu-mini.jpg"):
        try:
            os.remove(os.path.join(pasta, nome))
        except OSError:
            pass
    with _trava:
        p = ler_prefs()
        p.pop("papel_v", None)
        if p.get("papel") == "meu":
            p["papel"] = "liquido"
        _gravar(p)
    return p


def _gravar(p: dict) -> None:
    tmp = _arq() + ".tmp"
    with open(tmp, "w", encoding="utf-8") as f:
        json.dump(p, f, ensure_ascii=False, indent=1)
    os.chmod(tmp, 0o600)
    os.replace(tmp, _arq())


def mudar_prefs(mudanca: dict) -> tuple[dict, list]:
    """Aplica só o que é válido. Devolve (prefs novas, lista de erros)."""
    erros = []
    with _trava:
        p = ler_prefs()
        for k, v in (mudanca or {}).items():
            if k == "estilo" and v == "windows":
                v = "athena"
            if k in _ESCOLHAS:
                if v in _ESCOLHAS[k]:
                    p[k] = v
                else:
                    erros.append(f"valor inválido para {k}")
            elif k in _BOOLS:
                if isinstance(v, bool):
                    p[k] = v
                else:
                    erros.append(f"{k} precisa ser verdadeiro ou falso")
            else:
                erros.append(f"preferência desconhecida: {k}")
        if p.get("papel") == "meu" and not p.get("papel_v"):
            p["papel"] = "liquido"
            erros.append("escolha uma imagem primeiro")
        _gravar(p)
    return p, erros


# ------------------------------------------------------------------ eventos (SSE)
class Difusor:
    """Fila por assinante; quem demora não trava os outros (fila cheia = evento descartado para ele)."""

    def __init__(self) -> None:
        self._subs: set[queue.Queue] = set()
        self._t = threading.Lock()

    def assinar(self) -> queue.Queue:
        q: queue.Queue = queue.Queue(maxsize=200)
        with self._t:
            self._subs.add(q)
        return q

    def sair(self, q: queue.Queue) -> None:
        with self._t:
            self._subs.discard(q)

    def emitir(self, evento: str, dados: dict) -> None:
        txt = f"event: {evento}\ndata: {json.dumps(dados, ensure_ascii=False)}\n\n"
        with self._t:
            subs = list(self._subs)
        for q in subs:
            try:
                q.put_nowait(txt)
            except queue.Full:
                pass

    @property
    def assinantes(self) -> int:
        with self._t:
            return len(self._subs)


difusor = Difusor()


# ------------------------------------------------------------------ status (o que a barra e a central mostram)
class Estado:
    """Junta o status das fontes do sistema (passadas pelo web_ui) e avisa pelo SSE quando muda.
    Só consulta enquanto alguém está ouvindo (a barra); fontes lentas (clima) têm intervalo próprio."""

    def __init__(self) -> None:
        self.fontes: dict = {}
        self.ultimo: dict = {}
        self.athena = {"falando": False, "ouvindo": False, "pensando": False, "modo": "bom"}
        self.musica: dict = {"ativo": False}
        self.acento = "#4fd8ff"
        self._t = threading.Lock()
        self._lento: dict = {}
        self._rodando = False

    def configurar(self, fontes: dict) -> None:
        self.fontes = fontes or {}

    def _fonte(self, nome: str, a_cada: float = 0.0):
        f = self.fontes.get(nome)
        if not f:
            return None
        if a_cada:
            v, t = self._lento.get(nome, (None, 0.0))
            if time.time() - t < a_cada:
                return v
        try:
            v = f()
        except Exception:
            v = None
        if a_cada:
            self._lento[nome] = (v, time.time())
        return v

    def montar(self) -> dict:
        d: dict = {}
        for nome, a_cada in (("wifi", 0), ("bluetooth", 6), ("volume", 0), ("brilho", 0), ("bateria", 20), ("vpn", 0),
                             ("notificacoes", 0), ("teclado", 30), ("usuario", 300), ("clima", 900), ("midia", 0), ("acento", 0)):
            v = self._fonte(nome, a_cada)
            if v is not None:
                d[nome] = v
        n = d.pop("notificacoes", None)
        if isinstance(n, dict):
            d["nao_perturbe"] = bool(n.get("nao_perturbe"))
            d["notificacoes"] = int(n.get("total") or 0)
        d["athena"] = dict(self.athena)
        self._com_musica(d)
        if "acento" not in d:
            d["acento"] = self.acento
        d["hora_rede"] = d.get("hora_rede", True)
        return d

    def _com_musica(self, d: dict) -> dict:
        """A música da Athena tem prioridade na central (os botões dela voltam para a Athena)."""
        m = self.musica
        if m.get("ativo"):
            d["midia"] = {"tem": True, "tocando": m["tocando"], "titulo": m["titulo"],
                          "artista": " · ".join(x for x in (m["artista"], "YouTube" if m["fonte"] == "youtube" else "Spotify") if x),
                          "app": "Athena", "capa": m["capa"], "cor": "#ff2d55" if m["fonte"] == "youtube" else "#1ed760", "athena": True}
        elif isinstance(d.get("midia"), dict) and d["midia"].get("athena"):
            d["midia"] = self._fonte("midia") or {"tem": False}
        return d

    def atual(self) -> dict:
        with self._t:
            if not self.ultimo:
                self.ultimo = self.montar()
            return self._com_musica(dict(self.ultimo))

    def atualizar(self, forcar: bool = False) -> None:
        novo = self.montar()
        with self._t:
            mudou = novo != self.ultimo
            self.ultimo = novo
        if mudou or forcar:
            difusor.emitir("status", novo)

    def iniciar(self) -> None:
        if self._rodando:
            return
        self._rodando = True

        def laco():
            while True:
                time.sleep(2.5)
                if difusor.assinantes:
                    try:
                        self.atualizar()
                    except Exception:
                        pass
        threading.Thread(target=laco, daemon=True, name="shell-status").start()


estado = Estado()
_HOST = {"pid": None}


def _ligar_host() -> None:
    """Voltou para a área de trabalho nova pelas Configurações: abre o athena-shell (ele mesmo avisa quando estiver pronto)."""
    exe = "/usr/local/bin/athena-shell"
    if variante() == "system" or host_ativo() or os.environ.get("ATHENA_SISTEMA_SIMULA") or not os.path.exists(exe) or not os.environ.get("DISPLAY"):
        return
    try:
        log = open(os.path.join(os.path.expanduser("~"), ".cache", "athena-shell.log"), "a")
        subprocess.Popen([exe], stdout=log, stderr=log, stdin=subprocess.DEVNULL, start_new_session=True)
    except OSError:
        pass


def host_ativo() -> bool:
    """O athena-shell (barras de verdade) está rodando? Lê o pid que ele deixa em ~/.cache."""
    pid = _HOST.get("pid")
    if not pid:
        try:
            pid = int(open(os.path.join(os.path.expanduser("~"), ".cache", "athena-shell.estado")).read().strip())
        except (OSError, ValueError):
            return False
    try:
        os.kill(int(pid), 0)
        return True
    except (OSError, ValueError):
        _HOST["pid"] = None
        return False


# ------------------------------------------------------------------ sistema ("Sobre este sistema")
def _cmd(args: list, tempo: float = 2.0) -> str:
    if not shutil.which(args[0]):
        return ""
    try:
        r = subprocess.run(args, capture_output=True, text=True, timeout=tempo, env={**os.environ, "LC_ALL": "C"})
        return r.stdout.strip()
    except (OSError, subprocess.SubprocessError):
        return ""


def _gb(b: float) -> str:
    g = b / 1024 ** 3
    return (f"{g:.1f}".replace(".", ",") if g < 10 else f"{g:.0f}") + " GB"


_cache_sistema: dict = {}


def sistema(versao: str = "") -> dict:
    agora = time.time()
    if _cache_sistema.get("_t", 0) > agora - 30:
        return {k: v for k, v in _cache_sistema.items() if not k.startswith("_")}
    d: dict = {"nome": "Athena System", "versao": versao}
    try:
        with open("/etc/os-release", encoding="utf-8") as f:
            osr = dict(l.strip().split("=", 1) for l in f if "=" in l)
        d["base"] = osr.get("PRETTY_NAME", "").strip('"')
    except OSError:
        d["base"] = ""
    d["kernel"] = platform.release()
    tipo = os.environ.get("XDG_SESSION_TYPE", "x11").upper()
    wm = "xfwm4" if _cmd(["pgrep", "-x", "xfwm4"]) else "openbox" if _cmd(["pgrep", "-x", "openbox"]) else ""
    d["sessao"] = tipo + (f" · {wm}" if wm else "")
    try:
        with open("/sys/class/dmi/id/product_name", encoding="utf-8") as f:
            prod = f.read().strip()
        with open("/sys/class/dmi/id/sys_vendor", encoding="utf-8") as f:
            fab = f.read().strip()
        d["maquina"] = " ".join(x for x in (fab, prod) if x and "to be filled" not in x.lower()) or socket.gethostname()
    except OSError:
        d["maquina"] = socket.gethostname()
    cpu = ""
    try:
        with open("/proc/cpuinfo", encoding="utf-8") as f:
            for l in f:
                if l.startswith("model name"):
                    cpu = re.sub(r"\s+", " ", l.split(":", 1)[1]).replace("(R)", "").replace("(TM)", "").replace(" CPU", "").strip()
                    break
    except OSError:
        pass
    d["cpu"] = f"{cpu} · {os.cpu_count()} núcleos" if cpu else f"{os.cpu_count()} núcleos"
    try:
        mem = {}
        with open("/proc/meminfo", encoding="utf-8") as f:
            for l in f:
                k, v = l.split(":", 1)
                mem[k] = int(v.split()[0]) * 1024
        d["ram_total"] = _gb(mem.get("MemTotal", 0))
        d["ram_livre"] = _gb(mem.get("MemAvailable", 0))
    except (OSError, ValueError):
        pass
    gpu = ""
    for l in _cmd(["lspci"]).splitlines():
        if re.search(r"VGA|3D controller|Display controller", l):
            gpu = re.sub(r"^.*?: ", "", l)
            gpu = re.sub(r"\s*\(rev [0-9a-f]+\)$", "", gpu).replace("Corporation ", "")
            break
    d["gpu"] = gpu
    try:
        u = shutil.disk_usage(os.path.expanduser("~"))
        d["disco_total"], d["disco_livre"] = _gb(u.total), _gb(u.free)
    except OSError:
        pass
    m = re.search(r"current (\d+) x (\d+)", _cmd(["xrandr", "--current"]))
    d["resolucao"] = f"{m.group(1)} × {m.group(2)}" if m else ""
    try:
        s = socket.socket(socket.AF_INET, socket.SOCK_DGRAM)
        s.settimeout(0.2)
        s.connect(("10.255.255.255", 1))   # não envia nada: só descobre o IP da rede local
        d["ip"] = s.getsockname()[0]
        s.close()
    except OSError:
        d["ip"] = ""
    try:
        with open("/proc/uptime", encoding="utf-8") as f:
            seg = int(float(f.read().split()[0]))
        h, mi = divmod(seg // 60, 60)
        d["uptime"] = (f"{h // 24} d " if h >= 24 else "") + f"{h % 24} h {mi:02d} min"
    except (OSError, ValueError):
        pass
    try:
        pw = pwd.getpwuid(os.getuid())
        d["usuario"] = pw.pw_name
        nome = (pw.pw_gecos or "").split(",")[0].strip()
        d["nome_usuario"] = nome or pw.pw_name.capitalize()
    except KeyError:
        d["usuario"] = d["nome_usuario"] = ""
    navs = [("chromium", "Chromium"), ("google-chrome", "Chrome"), ("firefox-esr", "Firefox ESR"), ("firefox", "Firefox")]
    for exe, nome in navs:
        if shutil.which(exe):
            v = re.search(r"(\d+(\.\d+)?)", _cmd([exe, "--version"], 4.0))
            d["navegador"] = f"{nome} {v.group(1)}" if v else nome
            break
    d["athena"] = "Athena (Groq · Gemini · OpenRouter)"
    _cache_sistema.clear()
    _cache_sistema.update(d, _t=agora)
    return d


# ------------------------------------------------------------------ rotas
def criar_blueprint(guarda=None, versao=lambda: "", fontes: dict | None = None, acao=None, ao_host=None, painel=None) -> Blueprint:
    bp = Blueprint("shell", __name__, url_prefix="/api/os/shell")
    if guarda:
        bp.before_request(lambda: None if request.endpoint == "shell.papel_img" and request.method == "GET" else guarda())
    estado.configurar(fontes or {})
    estado.iniciar()

    @bp.route("/status")
    def status():
        return jsonify({"ok": True, **estado.atual()})

    @bp.route("/acao", methods=["POST"])
    def acao_rota():
        d = request.get_json(silent=True) or {}
        nome = d.get("acao")
        if not isinstance(nome, str) or not re.fullmatch(r"[a-z_]{2,40}", nome):
            return jsonify({"ok": False, "erro": "ação inválida"}), 400
        if nome in ("midia_alternar", "midia_anterior", "midia_proxima") and estado.musica.get("ativo"):
            difusor.emitir("musica_cmd", {"acao": {"midia_alternar": "alternar", "midia_anterior": "anterior", "midia_proxima": "proxima"}[nome]})
            return jsonify({"ok": True})
        if not acao:
            return jsonify({"ok": False, "erro": "indisponível"})
        try:
            r = acao(nome, d.get("valor")) or {}
        except Exception as e:  # noqa: BLE001
            r = {"ok": False, "erro": f"não deu: {type(e).__name__}"}
        threading.Thread(target=lambda: (time.sleep(0.25), estado.atualizar()), daemon=True).start()
        return jsonify({"ok": True, **r} if "ok" not in r else r)

    @bp.route("/host", methods=["GET", "POST"])
    def host():
        if request.method == "POST":
            d = request.get_json(silent=True) or {}
            _HOST["pid"] = None
            ativo = bool(d.get("ativo")) and host_ativo()
            difusor.emitir("host", {"ativo": ativo})
            if ao_host:   # margens e atalhos do Openbox mudam junto (thread: o Openbox recarrega sem segurar o pedido)
                threading.Thread(target=ao_host, daemon=True).start()
        return jsonify({"ok": True, "ativo": host_ativo()})

    @bp.route("/painel", methods=["POST"])
    def painel_rota():
        """A página da Athena pede o tamanho/lugar da própria janela (painel compacto, grande, escondido ou tela)."""
        d = request.get_json(silent=True) or {}
        if not painel:
            return jsonify({"ok": False, "erro": "indisponível"})
        try:
            r = painel(str(d.get("estado") or ""), d.get("x", 0), d.get("y", 0), d.get("largura", 0), d.get("altura", 0))
        except (TypeError, ValueError):
            return jsonify({"ok": False, "erro": "medidas inválidas"}), 400
        if r.get("ok"):
            difusor.emitir("painel", {"estado": r.get("estado"), "x": d.get("x", 0), "y": d.get("y", 0), "largura": d.get("largura", 0), "altura": d.get("altura", 0)})
        return jsonify(r)

    @bp.route("/athena", methods=["POST"])
    def athena():
        d = request.get_json(silent=True) or {}
        a = estado.athena
        for k in ("falando", "ouvindo", "pensando"):
            if isinstance(d.get(k), bool):
                a[k] = d[k]
        if d.get("modo") in ("bom", "medio", "evil"):
            a["modo"] = d["modo"]
        if isinstance(d.get("acento"), str) and re.fullmatch(r"#[0-9a-fA-F]{6}", d["acento"]):
            estado.acento = d["acento"].lower()
        estado.atualizar()
        return jsonify({"ok": True})

    @bp.route("/athena/nivel", methods=["POST"])
    def athena_nivel():
        # o volume da voz (ouvindo ou falando), algumas vezes por segundo: a esfera da barra respira junto.
        # Não guarda nada: só repassa (número de 0 a 1 e o tipo).
        d = request.get_json(silent=True) or {}
        try:
            v = max(0.0, min(1.0, float(d.get("v", 0))))
        except (TypeError, ValueError):
            v = 0.0
        if v != v:
            v = 0.0
        tipo = d.get("tipo") if d.get("tipo") in ("ouvindo", "falando", "pensando") else ""
        difusor.emitir("nivel", {"v": round(v, 3), "tipo": tipo})
        return jsonify({"ok": True})

    _CHAVE_CENTRAL = ("ativo", "tocando", "titulo", "artista", "capa", "fonte")

    @bp.route("/musica", methods=["GET", "POST"])
    def musica():
        if request.method == "GET":
            return jsonify({"ok": True, **estado.musica})
        m = limpar_musica(request.get_json(silent=True))
        antes = estado.musica
        estado.musica = m
        difusor.emitir("musica", m)
        if any(antes.get(k) != m.get(k) for k in _CHAVE_CENTRAL):   # a central mostra o que toca: avisa já
            threading.Thread(target=estado.atualizar, daemon=True).start()
        return jsonify({"ok": True})

    @bp.route("/musica/comando", methods=["POST"])
    def musica_comando():
        d = request.get_json(silent=True) or {}
        a = d.get("acao")
        if a not in COMANDOS_MUSICA:
            return jsonify({"ok": False, "erro": "comando inválido"}), 400
        ev: dict = {"acao": a}
        v = d.get("valor")
        if a == "buscar":
            ev["valor"] = _num(v, 0, 86400)
        elif a == "volume":
            ev["valor"] = int(_num(v, 0, 100, 70))
        elif a == "fila_tocar":
            ev["valor"] = int(_num(v, 0, 9999))
        elif a == "mudo" and isinstance(v, bool):
            ev["valor"] = v
        difusor.emitir("musica_cmd", ev)
        return jsonify({"ok": True, "entregue": difusor.assinantes})

    @bp.route("/papel", methods=["POST"])
    def papel():
        d = request.get_json(silent=True) or {}
        if d.get("remover") is True:
            p = com_papel(remover_papel())
        else:
            p, erro = salvar_papel(d.get("imagem"))
            if erro:
                return jsonify({"ok": False, "erro": erro}), 400
            p = com_papel(p)
        difusor.emitir("prefs", p)
        return jsonify({"ok": True, **p})

    @bp.route("/papel/<arquivo>")
    def papel_img(arquivo):
        if arquivo not in ("meu.jpg", "meu-mini.jpg"):
            return jsonify({"ok": False}), 404
        from flask import send_from_directory
        r = send_from_directory(_pasta_papel(), arquivo, mimetype="image/jpeg", max_age=31536000)
        r.headers["X-Content-Type-Options"] = "nosniff"
        return r

    @bp.route("/prefs", methods=["GET", "POST"])
    def prefs():
        if request.method == "GET":
            return jsonify({"ok": True, **com_papel(ler_prefs()), "variante": variante()})
        dados = request.get_json(silent=True)
        if not isinstance(dados, dict):
            return jsonify({"ok": False, "erro": "JSON inválido"}), 400
        p, erros = mudar_prefs(dados)
        p = com_papel(p)
        difusor.emitir("prefs", p)
        if dados.get("mesa_nova") is True:
            _ligar_host()
        return jsonify({"ok": not erros, **p, **({"erro": "; ".join(erros)} if erros else {})})

    @bp.route("/comando", methods=["POST"])
    def comando():
        d = request.get_json(silent=True) or {}
        c = d.get("comando")
        if c in COMANDOS_ATHENA:
            difusor.emitir("athena", {"acao": c})
            return jsonify({"ok": True, "entregue": difusor.assinantes})
        if c not in COMANDOS:
            return jsonify({"ok": False, "erro": "comando inválido"}), 400
        ev = {"comando": c}
        if c == "menu_iniciar_busca" and isinstance(d.get("texto"), str):
            ev["texto"] = d["texto"][:200]
        if c.startswith("alternador") and d.get("alt") is False:
            ev["alt"] = False   # aberto sem o Alt apertado (ex.: por um botão): soltar o Alt não confirma
        difusor.emitir("comando", ev)
        return jsonify({"ok": True, "entregue": difusor.assinantes})

    @bp.route("/sistema")
    def sist():
        return jsonify({"ok": True, **sistema(versao() or "")})

    @bp.route("/eventos")
    def eventos():
        q = difusor.assinar()

        def gerar():
            try:
                yield f"event: prefs\ndata: {json.dumps(com_papel(ler_prefs()), ensure_ascii=False)}\n\n"
                while True:
                    try:
                        yield q.get(timeout=15)
                    except queue.Empty:
                        yield ": vivo\n\n"
            finally:
                difusor.sair(q)

        r = Response(gerar(), mimetype="text/event-stream")
        r.headers["Cache-Control"] = "no-cache"
        r.headers["X-Accel-Buffering"] = "no"
        return r

    return bp
