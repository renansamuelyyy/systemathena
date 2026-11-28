"""Athena System · rotas do shell novo (barra, doca, camada, Configurações).

- GET/POST /api/os/shell/prefs  → preferências da barra (estilo, tema, tamanho…), salvas em ~/.config/athena-os/shell.json
- GET      /api/os/shell/eventos → SSE: "prefs" (mudaram), "comando" (atalhos de teclado), "status" (futuro)
- POST     /api/os/shell/comando → {comando, texto?}: os atalhos do sistema (Super, Super+A…) chegam por aqui
- GET      /api/os/shell/sistema → o que a janela "Sobre este sistema" e a busca mostram (textos prontos)
- GET      /api/os/shell/status  → Wi-Fi, Bluetooth, som, brilho, bateria, VPN, clima, mídia… (o SSE manda "status" quando muda)
- POST     /api/os/shell/acao    → {acao, valor?}: o que os botões da barra e da central fazem
- GET/POST /api/os/shell/host    → o athena-shell (barras de verdade) está rodando? (a tela da Athena vira área de trabalho)
- POST     /api/os/shell/athena  → a página da Athena conta o modo, a cor e se está falando/ouvindo (para a esfera da barra)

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
    "liquido": True, "mesa_nova": True,
}
_ESCOLHAS = {
    "estilo": ("athena", "mac"), "tema": ("claro", "escuro", "auto"), "icones": (None, "cor", "linha"),
    "vidro": ("translucido", "tonalizado"), "tamanho": ("p", "m", "g"), "alinhamento": ("centro", "esquerda"),
}
_BOOLS = ("rotulos", "agrupar", "doca_ampliar", "doca_ocultar", "mostrar_busca", "segundos_relogio", "liquido", "mesa_nova")
COMANDOS = ("menu_iniciar", "menu_iniciar_busca", "encaixe", "visao_tarefas", "central", "calendario", "fechar",
            "alternador", "alternador_voltar")
# a página da Athena (modo JARVIS) também ouve estes, pelo evento "athena"
COMANDOS_ATHENA = ("jarvis", "jarvis_alternar", "mesa")

_trava = threading.Lock()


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
    return p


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
        tmp = _arq() + ".tmp"
        with open(tmp, "w", encoding="utf-8") as f:
            json.dump(p, f, ensure_ascii=False, indent=1)
        os.chmod(tmp, 0o600)
        os.replace(tmp, _arq())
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
        self.athena = {"falando": False, "ouvindo": False, "modo": "bom"}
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
        if "acento" not in d:
            d["acento"] = self.acento
        d["hora_rede"] = d.get("hora_rede", True)
        return d

    def atual(self) -> dict:
        with self._t:
            if not self.ultimo:
                self.ultimo = self.montar()
            return dict(self.ultimo)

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
    if host_ativo() or os.environ.get("ATHENA_SISTEMA_SIMULA") or not os.path.exists(exe) or not os.environ.get("DISPLAY"):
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
        bp.before_request(guarda)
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
        for k in ("falando", "ouvindo"):
            if isinstance(d.get(k), bool):
                a[k] = d[k]
        if d.get("modo") in ("bom", "medio", "evil"):
            a["modo"] = d["modo"]
        if isinstance(d.get("acento"), str) and re.fullmatch(r"#[0-9a-fA-F]{6}", d["acento"]):
            estado.acento = d["acento"].lower()
        estado.atualizar()
        return jsonify({"ok": True})

    @bp.route("/prefs", methods=["GET", "POST"])
    def prefs():
        if request.method == "GET":
            return jsonify({"ok": True, **ler_prefs()})
        dados = request.get_json(silent=True)
        if not isinstance(dados, dict):
            return jsonify({"ok": False, "erro": "JSON inválido"}), 400
        p, erros = mudar_prefs(dados)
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
                yield f"event: prefs\ndata: {json.dumps(ler_prefs(), ensure_ascii=False)}\n\n"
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
