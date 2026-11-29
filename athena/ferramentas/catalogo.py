"""
ferramentas/catalogo.py
Índice de apps do Athena System: .desktop, ícones, vigia, janelas,
instância única, fixados, busca, frequência, arquivos recentes, monogramas.
"""

from __future__ import annotations

import ctypes
import ctypes.util
import fnmatch
import json
import logging
import os
import re
import select
import struct
import threading
import time
from collections import OrderedDict
from datetime import datetime, timezone
from pathlib import Path
from typing import Any, Callable, Optional, Union

import unicodedata

logger = logging.getLogger("athena.apps")

# ---------------------------------------------------------------------------
# Constantes
# ---------------------------------------------------------------------------

_PASTAS_ICONES_PADRAO = [
    os.path.expanduser("~/.local/share/icons"),
    os.path.expanduser("~/.icons"),
]

_TAMANHOS_ICONE = ["scalable", "256x256", "128x128", "96x96", "64x64", "48x48"]
_SUBPASTAS_ICONE = ["apps", "places", "devices", "mimetypes"]

_TEMAS_ICONE = ["Papirus-Dark", "Papirus", "Adwaita", "AdwaitaLegacy", "hicolor"]

_PASTAS_APPS_PADRAO = (
    [
        os.path.join("~", ".local", "share", "applications"),
        os.path.join("~", ".local", "share", "flatpak", "exports", "share", "applications"),
        "/var/lib/flatpak/exports/share/applications",
    ]
    + [
        os.path.join(d, "applications")
        for d in (os.environ.get("XDG_DATA_DIRS", "/usr/local/share:/usr/share") or "/usr/local/share:/usr/share").split(":")
    ]
    + [
        "/var/lib/snapd/desktop/applications",
    ]
)

_PASTAS_APPS_PADRAO = [os.path.expanduser(p) for p in _PASTAS_APPS_PADRAO]

_XDG_CURRENT_DESKTOP = os.environ.get("XDG_CURRENT_DESKTOP", "Athena")

# Códigos de campo obsoletos que devem ser removidos do Exec
_CODS_OBSOLETOS = {"%d", "%D", "%n", "%N", "%v", "%m"}

# Paleta de cores frias para monogramas (sem amarelo/laranja)
_PALETA_CORES = [
    "#1A6B7A",  # azul-petróleo
    "#2E8B8B",  # ciano
    "#3A9D8F",  # verde-água
    "#5B7FA5",  # azul-acinzentado
    "#6B7FB8",  # azul-violeta
    "#7E6BA5",  # violeta suave
    "#4A8B9A",  # teal
    "#5A8FA0",  # azul-petróleo claro
]

# Regex para nomes internos do sistema a esconder no autostart
_OCULTAR_AUTOSTART_RE = re.compile(
    r"^(athena|picom|xfwm4|xfce4-|nm-applet|polkit|at-spi|xdg-user-dirs|"
    r"pulseaudio|pipewire|blueman|gnome-keyring|geoclue|print-applet|zeitgeist)"
)

# ---------------------------------------------------------------------------
# Helpers
# ---------------------------------------------------------------------------


def _normalizar(texto: str) -> str:
    """Remove acentos para comparação."""
    if not texto:
        return ""
    nfkd = unicodedata.normalize("NFKD", texto)
    return "".join(c for c in nfkd if not unicodedata.combining(c))


def _parse_id_arquivo(caminho_rel: str) -> str:
    return caminho_rel.replace("/", "-")


def _slug(texto: str) -> str:
    return re.sub(r"[^a-z0-9-]+", "-", texto.lower()).strip("-")


def _escapes_desktop(valor: str) -> str:
    """Aplica escapes do Desktop Entry: \\s \\n \\t \\r \\\\"""
    return (
        valor.replace("\\\\", "\x00")
        .replace("\\s", " ")
        .replace("\\n", "\n")
        .replace("\\t", "\t")
        .replace("\\r", "\r")
        .replace("\x00", "\\")
    )


def _unescape_desktop(valor: str) -> str:
    """Inverso: trata escapes do Desktop Entry."""
    resultado = []
    i = 0
    while i < len(valor):
        if valor[i] == "\\" and i + 1 < len(valor):
            c = valor[i + 1]
            if c == "s":
                resultado.append(" ")
            elif c == "n":
                resultado.append("\n")
            elif c == "t":
                resultado.append("\t")
            elif c == "r":
                resultado.append("\r")
            elif c == "\\":
                resultado.append("\\")
            elif c == ";":
                resultado.append(";")
            else:
                resultado.append("\\")
                resultado.append(c)
            i += 2
        else:
            resultado.append(valor[i])
            i += 1
    return "".join(resultado)


def _split_lista_desktop(valor: str) -> list[str]:
    """Split de lista separada por ; com \\; escapado."""
    resultado = []
    atual = []
    i = 0
    while i < len(valor):
        if valor[i] == "\\" and i + 1 < len(valor) and valor[i + 1] == ";":
            atual.append(";")
            i += 2
        elif valor[i] == ";":
            resultado.append("".join(atual).strip())
            atual = []
            i += 1
        else:
            atual.append(valor[i])
            i += 1
    if atual:
        resultado.append("".join(atual).strip())
    return [x for x in resultado if x]


def _localized_key(linhas: list[str], key: str, locale: str) -> str:
    """Busca chave localizada: nome[locale], nome[locale_incompleto], nome."""
    # Usa o idioma do sistema (LANG/LANGUAGE) para busca, e XDG_CURRENT_DESKTOP
    # apenas como filtro de visibilidade.
    locale_do_sistema = _obter_locale_sistema()
    locale_re = re.compile(rf"^{re.escape(key)}\[{re.escape(locale_do_sistema)}(_[A-Za-z]+)?\]$", re.IGNORECASE)
    locale_curto = locale_do_sistema.split("_")[0]
    locale_curto_re = re.compile(rf"^{re.escape(key)}\[{re.escape(locale_curto)}(_[A-Za-z]+)?\]$", re.IGNORECASE)
    base_re = re.compile(rf"^{re.escape(key)}$", re.IGNORECASE)

    for linha in linhas:
        if "=" not in linha:
            continue
        k, _, v = linha.partition("=")
        if locale_re.match(k):
            return _unescape_desktop(v)
    for linha in linhas:
        if "=" not in linha:
            continue
        k, _, v = linha.partition("=")
        if locale_curto_re.match(k):
            return _unescape_desktop(v)
    for linha in linhas:
        if "=" not in linha:
            continue
        k, _, v = linha.partition("=")
        if base_re.match(k):
            return _unescape_desktop(v)
    return ""


def _obter_locale_sistema() -> str:
    """Obtém o locale do sistema a partir das variáveis de ambiente."""
    lang = os.environ.get("LANGUAGE", "")
    if lang:
        return lang.split(":")[0].split(".")[0]
    lang = os.environ.get("LANG", "") or os.environ.get("LC_ALL", "")
    if lang:
        return lang.split(".")[0]
    return "en_US"


def _ler_desktop(caminho: str) -> dict[str, Any] | None:
    """Lê um arquivo .desktop e devolve o dict do app ou None."""
    try:
        texto = Path(caminho).read_text(encoding="utf-8", errors="replace")
    except Exception:
        return None

    linhas = texto.splitlines()
    # Encontra [Desktop Entry]
    ini = None
    fim = None
    grupos_acoes: dict[str, list[str]] = {}
    grupo_atual: list[str] | None = None

    for i, linha in enumerate(linhas):
        if not linha.strip() or linha.strip().startswith("#"):
            continue
        if linha.strip().lower() == "[desktop entry]":
            ini = i
            grupo_atual = []
            fim = len(linhas)
            continue
        if ini is not None:
            m = re.match(r"^\[Desktop Action\s+(\w+)\]", linha, re.IGNORECASE)
            if m:
                if grupo_atual is not None:
                    # Salva tupla: (linhas Desktop Entry, linhas próprias do action)
                    grupos_acoes[m.group(1)] = (list(grupo_atual), [])
                else:
                    grupos_acoes[m.group(1)] = ([], [])
                grupo_atual = grupos_acoes[m.group(1)][1]  # aponta para lista própria
                continue
            if linha.startswith("[") and linha.endswith("]"):
                if grupo_atual is not None and grupo_atual is not []:
                    grupo_atual = None
                continue
            if grupo_atual is not None:
                grupo_atual.append(linha)
            if linha.startswith("[") and linha.endswith("]"):
                if grupo_atual is not None and grupo_atual is not []:
                    grupo_atual = None
                continue
            if grupo_atual is not None:
                grupo_atual.append(linha)

    if ini is None:
        return None

    grupo = linhas[ini:fim] if fim else linhas[ini:]

    def get(key: str) -> str:
        return _localized_key(grupo, key, _XDG_CURRENT_DESKTOP)

    # Filtros
    tipo = get("Type")
    if tipo and tipo.lower() != "application":
        return None

    if get("Hidden").lower() == "true":
        return None
    if get("NoDisplay").lower() == "true":
        return None

    only_show = get("OnlyShowIn")
    if only_show:
        desks = [d.strip() for d in only_show.split(";") if d.strip()]
        if _XDG_CURRENT_DESKTOP not in desks:
            return None

    not_show = get("NotShowIn")
    if not_show:
        desks = [d.strip() for d in not_show.split(";") if d.strip()]
        if _XDG_CURRENT_DESKTOP in desks:
            return None

    try_exec = get("TryExec")
    if try_exec:
        if not os.path.isabs(try_exec):
            # procura no PATH
            path_dirs = os.environ.get("PATH", "").split(":")
            found = any(
                os.path.isfile(os.path.join(d, try_exec)) and os.access(os.path.join(d, try_exec), os.X_OK)
                for d in path_dirs
            )
            if not found:
                return None

    nome = get("Name")
    if not nome:
        return None

    nome_generico = get("GenericName")
    descricao = get("Comment")
    icone = get("Icon")
    exec_raw = get("Exec")
    terminal = get("Terminal").lower() == "true"
    categoria_str = get("Categories")
    categorias = _split_lista_desktop(categoria_str) if categoria_str else []
    mime_str = get("MimeType")
    mime_types = _split_lista_desktop(mime_str) if mime_str else []
    startup_wm = get("StartupWMClass")
    path_dir = get("Path") or os.path.expanduser("~")
    actions_str = get("Actions")
    acoes_raw = _split_lista_desktop(actions_str) if actions_str else []
    acoes = []
    for acao_id in acoes_raw:
        acao_grupo_info = grupos_acoes.get(acao_id)
        if not acao_grupo_info:
            continue
        acao_grupo, acao_proprias = acao_grupo_info  # (entry lines, action's own lines)
        acao_nome = _localized_key(acao_proprias, "Name", _XDG_CURRENT_DESKTOP) or acao_id
        acao_exec = _localized_key(acao_proprias, "Exec", _XDG_CURRENT_DESKTOP)
        if acao_exec:
            acoes.append({"id": acao_id, "nome": acao_nome})

    flatpak_id = None
    x_flatpak = get("X-Flatpak")
    if x_flatpak:
        flatpak_id = x_flatpak

    return {
        "nome": nome,
        "nome_generico": nome_generico,
        "descricao": descricao,
        "icone": icone,
        "exec_raw": exec_raw,
        "terminal": terminal,
        "categorias": categorias,
        "mime_types": mime_types,
        "startup_wm": startup_wm,
        "path_dir": path_dir,
        "acoes": acoes,
        "flatpak_id": flatpak_id,
        # marcas do instalador da Athena (revisão: não eram lidas, e o app baixado não era reconhecido como tal)
        "_x_athena_origem": get("X-Athena-Origem") or None,
        "_x_athena_pasta": get("X-Athena-Pasta") or None,
        "_x_athena_arquivo": get("X-Athena-Arquivo") or None,
    }


def get_from_group(grupo: list[str], key: str) -> str:
    return _localized_key(grupo, key, _XDG_CURRENT_DESKTOP)


# ---------------------------------------------------------------------------
# Ícones
# ---------------------------------------------------------------------------


class _CacheIcones:
    """Cache thread-safe para caminhos de ícones resolvidos."""

    def __init__(self):
        self._cache: dict[tuple[str, str], tuple[str, str] | None] = {}
        self._lock = threading.Lock()

    def get(self, nome: str, tema: str) -> tuple[str, str] | None:
        k = (nome, tema)
        with self._lock:
            return self._cache.get(k)

    def put(self, nome: str, tema: str, valor: tuple[str, str] | None):
        k = (nome, tema)
        with self._lock:
            self._cache[k] = valor


def _resolver_icone(
    nome_icone: str | None,
    pastas_icones: list[str],
    cache: _CacheIcones,
) -> tuple[str, str] | None:
    """Resolve um ícone pelo nome ou caminho."""
    if not nome_icone:
        return None

    # Caminho absoluto
    if os.path.isabs(nome_icone):
        try:
            alvo = os.path.realpath(nome_icone)
        except Exception:
            return None
        permitidos = ("/usr/", "/opt/", "/var/lib/flatpak/", "/snap/",
                       os.path.expanduser("~/.local/"), os.path.expanduser("~/Aplicativos/"))
        if any(alvo.startswith(p) for p in permitidos):
            if alvo.lower().endswith((".png", ".svg", ".xpm")):
                return alvo, "image/png" if alvo.lower().endswith(".png") else "image/svg+xml"
        return None

    # Procura nos temas
    tema_usado = _TEMAS_ICONE[0]
    for tema in _TEMAS_ICONE:
        resultado = cache.get(nome_icone, tema)
        if resultado is not None:
            return resultado
        # Busca de verdade
        achado = _buscar_icone_tema(nome_icone, tema, pastas_icones)
        cache.put(nome_icone, tema, achado)
        if achado:
            return achado

    return None


def _buscar_icone_tema(
    nome: str, tema: str, pastas: list[str]
) -> tuple[str, str] | None:
    """Busca ícone num tema específico."""
    for tamanho in _TAMANHOS_ICONE:
        for sub in _SUBPASTAS_ICONE:
            for pasta in pastas:
                # ícone SVG em scalable
                if tamanho == "scalable":
                    for ext in (".svg", ".svgz"):
                        caminho = os.path.join(pasta, tema, sub, nome + ext)
                        if os.path.isfile(caminho):
                            return caminho, "image/svg+xml"
                # ícones PNG em tamanhos fixos
                for ext in (".png", ".xpm"):
                    caminho = os.path.join(pasta, tema, sub, tamanho, nome + ext)
                    if os.path.isfile(caminho):
                        mime = "image/png" if ext == ".png" else "image/png"
                        return caminho, mime
                # tamanho genérico (não escalável) para tamanhos escaláveis
                if tamanho != "scalable":
                    for ext in (".png",):
                        caminho = os.path.join(pasta, tema, sub, nome + ext)
                        if os.path.isfile(caminho):
                            return caminho, "image/png"

    # Último recurso: pixmaps
    for pasta in pastas:
        for base in ("/usr/share/pixmaps",):
            for ext in (".png", ".svg", ".xpm"):
                caminho = os.path.join(base, nome + ext)
                if os.path.isfile(caminho):
                    return caminho, "image/png" if ext == ".png" else "image/svg+xml"
    return None


def _icone_reserva(app_id: str, nome: str) -> str:
    """Gera SVG de monograma."""
    palavras = nome.strip().split()
    if len(palavras) >= 2:
        letras = (palavras[0][0] + palavras[1][0]).upper()
    else:
        letras = nome[:2].upper() if nome else "?"

    cor = _PALETA_CORES[hash(app_id) % len(_PALETA_CORES)]
    svg = (
        f'<svg xmlns="http://www.w3.org/2000/svg" width="128" height="128" viewBox="0 0 128 128">'
        f'<rect width="128" height="128" rx="24" fill="{cor}"/>'
        f'<text x="64" y="76" text-anchor="middle" font-family="sans-serif" '
        f'font-size="52" font-weight="600" fill="white">{letras}</text>'
        f'</svg>'
    )
    return svg


# ---------------------------------------------------------------------------
# Vigia de pastas (inotify via ctypes)
# ---------------------------------------------------------------------------

_LIBC = ctypes.util.find_library("c") or "libc.so.6"

# Valores reais de <sys/inotify.h> (revisão: os anteriores eram IN_ACCESS/IN_MODIFY/IN_CLOSE_NOWRITE, que
# disparavam a cada LEITURA dos próprios .desktop pelo catálogo, e não pegavam remoção nem renomeação).
IN_ATTRIB = 0x00000004
IN_CLOSE_WRITE = 0x00000008
IN_MOVED_FROM = 0x00000040
IN_MOVED_TO = 0x00000080
IN_CREATE = 0x00000100
IN_DELETE = 0x00000200
IN_ISDIR = 0x40000000
INOTIFY_EVENTS = IN_ATTRIB | IN_CLOSE_WRITE | IN_MOVED_FROM | IN_MOVED_TO | IN_CREATE | IN_DELETE


class _InotifyWatch:
    """Watch de inotify para uma pasta."""

    def __init__(self, wd: int, caminho: str):
        self.wd = wd
        self.caminho = caminho


class VigiaPastas:
    """Thread de vigia de pastas usando inotify via ctypes."""

    def __init__(self, pastas: list[str], callback: Callable[[], None], debounce_ms: int = 400):
        self._pastas = list(pastas)
        self._callback = callback
        self._debounce = debounce_ms / 1000.0
        self._lock = threading.Lock()
        self._rodando = False
        self._thread: threading.Thread | None = None
        self._fd: int = -1
        self._watches: dict[int, _InotifyWatch] = {}
        self._ultimo_evento: float = 0.0

    def iniciar(self):
        with self._lock:
            if self._rodando:
                return
            self._rodando = True
            self._ultimo_evento = 0.0
            self._thread = threading.Thread(target=self._loop, daemon=True)
            self._thread.start()

    def parar(self):
        with self._lock:
            if not self._rodando:
                return
            self._rodando = False
        if self._thread:
            self._thread.join(timeout=2.0)

    def _loop(self):
        try:
            try:
                self._abrir()
            except OSError as e:
                # Sem inotify (raro): reserva pedida no prompt, confere o mtime das pastas a cada 10 s.
                logger.warning("inotify indisponível (%s): conferindo as pastas a cada 10 s", e)
                self._laco_reserva()
                return
            self._adicionar_pastas()
            rlist = [self._fd]
            buf = ctypes.create_string_buffer(4096)

            while self._rodando:
                try:
                    # Com evento pendente, acorda exatamente no fim do debounce (revisão: antes só conferia o
                    # debounce quando chegava OUTRO evento, e o último lote nunca era avisado).
                    espera = 0.5
                    if self._ultimo_evento > 0:
                        espera = max(0.0, self._debounce - (time.monotonic() - self._ultimo_evento))
                    ready, _, _ = select.select(rlist, [], [], espera)
                    if not ready:
                        if self._ultimo_evento > 0 and (time.monotonic() - self._ultimo_evento) >= self._debounce:
                            self._ultimo_evento = 0.0
                            self._callback()
                        continue
                    n = os.read(self._fd, 65536)
                    # Processa eventos...
                    offset = 0
                    while offset < len(n):
                        if len(n) - offset < 16:
                            break
                        header = struct.unpack_from("iIII", n, offset)
                        wd, mask, cookie, leng = header
                        offset += 16
                        nome_bytes = n[offset:offset + leng]
                        nome = nome_bytes.decode("utf-8", errors="replace").rstrip("\x00")
                        offset += leng

                        if nome:
                            watch = self._watches.get(wd)
                            if watch:
                                caminho_completo = os.path.join(watch.caminho, nome)
                                # Se for pasta criada, adiciona watch
                                if mask & (IN_CREATE | IN_MOVED_TO) and mask & IN_ISDIR and os.path.isdir(caminho_completo):
                                    self._adicionar_watch(caminho_completo)
                        self._ultimo_evento = time.monotonic()

                    agora = time.monotonic()
                    if self._ultimo_evento > 0 and (agora - self._ultimo_evento) >= self._debounce:
                        self._callback()
                        self._ultimo_evento = 0.0
                except OSError:
                    if self._rodando:
                        time.sleep(0.1)
        except Exception as e:
            logger.debug("VigiaPastas erro: %s", e)
        finally:
            self._fechar()

    def _laco_reserva(self):
        def foto():
            marcas = {}
            for p in self._pastas:
                try:
                    marcas[p] = os.stat(p).st_mtime_ns
                except OSError:
                    marcas[p] = None
            return marcas
        antes = foto()
        while self._rodando:
            for _ in range(100):
                if not self._rodando:
                    return
                time.sleep(0.1)
            agora = foto()
            if agora != antes:
                antes = agora
                self._callback()

    def _abrir(self):
        try:
            libc = ctypes.CDLL(_LIBC, use_errno=True)
            inotify_init1 = libc.inotify_init1
            inotify_init1.argtypes = [ctypes.c_int]
            inotify_init1.restype = ctypes.c_int
            # IN_NONBLOCK = O_NONBLOCK (0o4000) e IN_CLOEXEC = O_CLOEXEC (0o2000000). (revisão: o valor anterior,
            # 0x8000, não é uma opção válida: o Linux recusava e a vigia nunca funcionou)
            self._fd = inotify_init1(ctypes.c_int(0o4000 | 0o2000000))
            if self._fd < 0:
                raise OSError("inotify_init1 falhou")
        except Exception:
            self._fd = -1
            raise

    def _adicionar_pastas(self):
        for p in list(self._pastas):
            if os.path.isdir(p):
                self._adicionar_watch(p)

    def _adicionar_watch(self, caminho: str):
        if self._fd < 0:
            return
        try:
            libc = ctypes.CDLL(_LIBC, use_errno=True)
            inotify_add_watch = libc.inotify_add_watch
            inotify_add_watch.argtypes = [ctypes.c_int, ctypes.c_char_p, ctypes.c_uint32]
            inotify_add_watch.restype = ctypes.c_int
            caminho_b = caminho.encode("utf-8")
            wd = inotify_add_watch(
                ctypes.c_int(self._fd),
                caminho_b,
                ctypes.c_uint32(INOTIFY_EVENTS),
            )
            if wd >= 0:
                self._watches[wd] = _InotifyWatch(wd, caminho)
        except Exception:
            pass

    def _fechar(self):
        if self._fd >= 0:
            try:
                os.close(self._fd)
            except OSError:
                pass
            self._fd = -1
        self._watches.clear()


# ---------------------------------------------------------------------------
# Assinaturas
# ---------------------------------------------------------------------------


class _Assinatura:
    """Gerenciador de assinaturas com filas bounded."""

    def __init__(self, max_ass: int = 16):
        self._filas: list[tuple[queue.Queue, set]] = []  # [(fila, cancel_event)]
        self._lock = threading.Lock()
        self._max = max_ass

    def assinar(self) -> queue.Queue:
        import queue
        with self._lock:
            if len(self._filas) >= self._max:
                # Descarta o mais antigo
                self._filas.pop(0)
            ev = set()
            q: queue.Queue = queue.Queue(maxsize=16)
            self._filas.append((q, ev))
            return q

    def cancelar(self, q: queue.Queue):
        with self._lock:
            self._filas = [(fq, ev) for fq, ev in self._filas if fq is not q]

    def publicar(self, evento: dict):
        with self._lock:
        # Cópia para iterar sem lock
            filas = list(self._filas)
        for q, _ in filas:
            try:
                q.put_nowait(evento)
            except __import__("queue").Full:
                pass  # descarta o mais antigo (já está na fila)


# ---------------------------------------------------------------------------
# Classe principal do Catálogo
# ---------------------------------------------------------------------------


class Catalogo:
    """Índice de apps do sistema."""

    def __init__(
        self,
        embutidos: list[dict],
        janelas: Callable[[], list[dict]],
        ativar_janela: Callable[[str], bool],
        pasta_config: str | None = None,
        pastas_apps: list[str] | None = None,
        pastas_icones: list[str] | None = None,
        executar: Callable[[list[str], dict], int] | None = None,
        ocultar: re.Pattern | None = None,
        simulado: bool | None = None,
    ):
        self._embutidos = list(embutidos)
        self._janelas_cb = janelas
        self._ativar_janela_cb = ativar_janela
        self._pasta_config = pasta_config or os.path.join(os.path.expanduser("~"), ".config", "athena-os")
        self._pasta_apps = pastas_apps or list(_PASTAS_APPS_PADRAO)
        self._pasta_icones = pastas_icones or list(_PASTAS_ICONES_PADRAO)
        self._executar = executar
        self._ocultar = ocultar
        self._simulado = simulado if simulado is not None else (os.environ.get("ATHENA_SISTEMA_SIMULA") == "1")

        # Cria pastas: só as do próprio usuário. As do sistema (/usr/share, /var/lib/flatpak, /var/lib/snapd) podem nem
        # existir (sem Flatpak/Snap instalados) e o usuário comum não pode criá-las — antes isso derrubava o catálogo
        # inteiro e o menu e a barra ficavam sem nenhum app.
        os.makedirs(self._pasta_config, exist_ok=True)
        casa = os.path.expanduser("~")
        for p in self._pasta_apps:
            if not p.startswith(casa + os.sep):
                continue
            try:
                os.makedirs(p, exist_ok=True)
            except OSError as e:
                logger.debug("Não deu para criar %s: %s", p, e)

        # Estado
        self._apps: dict[str, dict] = {}
        self._apps_lock = threading.RLock()
        self._assinaturas = _Assinatura()
        self._cache_icones = _CacheIcones()
        self._aberturas_recentes: list[dict] = []
        self._frequencia: dict[str, float] = {}  # app_id -> pontuacao
        self._fixados_barra: list[str] = []
        self._fixados_menu: list[str] = []
        self._aberturas_em_andamento: dict[str, float] = {}  # app_id -> timestamp
        self._aberturas_em_andamento_lock = threading.Lock()
        self._janelas_cache: tuple[float, dict[str, str]] = (0.0, {})  # (ts, {janela_id -> app_id})
        self._jobs: dict[str, dict] = {}
        self._jobs_lock = threading.Lock()
        self._recentes_xbel_cache: tuple[float, list[dict]] = (0.0, [])
        self._recentes_xbel_path = os.path.expanduser("~/.local/share/recently-used.xbel")

        # Vigia
        self._vigia = VigiaPastas(self._pasta_apps, self._reconstruir_indice)
        self._vigia_icones = VigiaPastas(
            [p for p in self._pasta_icones if os.path.isdir(p)],
            self._limpar_cache_icones,
        )
        self._vigia_recentes = VigiaPastas(
            [os.path.dirname(self._recentes_xbel_path)],
            self._limpar_cache_recentes,
        )

        # Carrega estado persistido
        self._carregar_estado()
        self._reconstruir_indice()
        self._atualizar_janelas_cache()

        # App simulados
        if self._simulado:
            self._simular_apps()

    # ------------------------------------------------------------------
    # Propriedades públicas
    # ------------------------------------------------------------------

    @property
    def apps(self) -> dict[str, dict]:
        with self._apps_lock:
            return dict(self._apps)

    @property
    def fixados(self) -> dict[str, list[str]]:
        return {"barra": list(self._fixados_barra), "menu": list(self._fixados_menu)}

    @property
    def recentes(self) -> list[dict]:
        return list(self._aberturas_recentes[-12:])

    @property
    def versao(self) -> int:
        with self._apps_lock:
            return hash(tuple(sorted(self._apps.keys())))

    # ------------------------------------------------------------------
    # Persistência
    # ------------------------------------------------------------------

    def _caminho_estado(self) -> str:
        return os.path.join(self._pasta_config, "apps.json")

    def _carregar_estado(self):
        caminho = self._caminho_estado()
        if not os.path.isfile(caminho):
            self._inicializar_fixados_padrao()
            return
        try:
            with open(caminho, "r", encoding="utf-8") as f:
                dados = json.load(f)
            self._aberturas_recentes = dados.get("recentes", [])[-30:]
            self._frequencia = dados.get("frequencia", {})
            self._fixados_barra = dados.get("fixados_barra", [])
            self._fixados_menu = dados.get("fixados_menu", [])
        except Exception as e:
            logger.debug("Erro ao carregar estado: %s", e)
            self._inicializar_fixados_padrao()

    def _salvar_estado(self):
        caminho = self._caminho_estado()
        tmp = caminho + ".tmp"
        try:
            dados = {
                "recentes": self._aberturas_recentes[-30:],
                "frequencia": self._frequencia,
                "fixados_barra": self._fixados_barra,
                "fixados_menu": self._fixados_menu,
            }
            with open(tmp, "w", encoding="utf-8") as f:
                json.dump(dados, f, ensure_ascii=False)
                f.flush()
                os.fsync(f.fileno())
            os.replace(tmp, caminho)
        except Exception as e:
            logger.debug("Erro ao salvar estado: %s", e)

    def _inicializar_fixados_padrao(self):
        padrao_barra = ["athena:navegador", "athena:arquivos", "athena:terminal"]
        padrao_menu = [
            "athena:navegador", "athena:arquivos", "athena:terminal",
            "athena:notas", "athena:fotos", "athena:codigo", "athena:som", "athena:tor",
        ]
        existentes = set(self._apps.keys()) | {e["id"] for e in self._embutidos}
        self._fixados_barra = [a for a in padrao_barra if a in existentes]
        self._fixados_menu = [a for a in padrao_menu if a in existentes]

    # ------------------------------------------------------------------
    # Reconstrução do índice
    # ------------------------------------------------------------------

    def _reconstruir_indice(self):
        """Reconstrói o índice de apps a partir dos .desktop."""
        apps_encontrados: dict[str, dict] = {}
        # Coleciona embutidos primeiro
        for emb in self._embutidos:
            aid = emb["id"]
            apps_encontrados[aid] = {
                "id": aid,
                "nome": emb["nome"],
                "nome_generico": "",
                "descricao": "",
                "icone_url": None,
                "icone_chave": emb.get("icone_chave"),
                "categorias": emb.get("categorias", []),
                "palavras": [],
                "classe_janela": None,
                "origem": "athena",
                "acoes": emb.get("acoes", []),
                "terminal": False,
                "novo": False,
                "removivel": False,
                "instalado_em": None,
                "abertas": 0,
                "exec_raw": None,
                "_argv": emb.get("argv"),
                "_classes": emb.get("classes", []),
            }

        # Lê .desktop
        vistos_ids: set[str] = set()
        for pasta in self._pasta_apps:
            if not os.path.isdir(pasta):
                continue
            try:
                arquivos = os.listdir(pasta)
            except OSError:
                continue
            for arq in arquivos:
                if not arq.endswith(".desktop"):
                    continue
                if self._ocultar and self._ocultar.match(arq):
                    continue
                caminho = os.path.join(pasta, arq)
                # ID único: caminho relativo à pasta com / → -
                try:
                    rel = os.path.relpath(caminho, pasta)
                    app_id = _parse_id_arquivo(rel)
                except ValueError:
                    app_id = arq

                if app_id in vistos_ids:
                    continue
                vistos_ids.add(app_id)

                info = _ler_desktop(caminho)
                if info is None:
                    continue

                # Verifica duplicata com embutido
                dup = self._embutido_duplicado(app_id, info)
                if dup:
                    continue

                # Origem
                origem = "sistema"
                x_origem = info.get("_x_athena_origem")
                if x_origem == "appimage":
                    origem = "appimage"
                elif x_origem == "baixado":
                    origem = "baixado"
                elif "flatpak" in (pasta or ""):
                    origem = "flatpak"
                elif "/.local/share/applications" in pasta:
                    origem = "usuario"
                elif "/snap" in pasta:
                    origem = "snap"

                mtime = os.path.getmtime(caminho) if os.path.exists(caminho) else 0
                novo = (time.time() - mtime) < 3 * 86400
                removivel = origem in ("appimage", "baixado", "flatpak")

                app = {
                    "id": app_id,
                    "nome": info["nome"],
                    "nome_generico": info["nome_generico"],
                    "descricao": info["descricao"],
                    "icone_url": None,
                    "icone_chave": None,
                    "categorias": info["categorias"],
                    "palavras": _extrair_palavras(info["nome"], info["nome_generico"], info["descricao"]),
                    "classe_janela": info["startup_wm"],
                    "origem": origem,
                    "acoes": info["acoes"],
                    "terminal": info["terminal"],
                    "novo": novo,
                    "removivel": removivel,
                    "instalado_em": mtime if mtime > 0 else None,
                    "abertas": 0,
                    "exec_raw": info["exec_raw"],
                    "_path": caminho,
                    "_path_dir": info["path_dir"],
                    "_argv": _parse_exec(info["exec_raw"]),
                    "_classes": [info["startup_wm"]] if info["startup_wm"] else [],
                    "_mime_types": info.get("mime_types", []),
                    "_flatpak_id": info.get("flatpak_id"),
                    "_x_origem": x_origem,
                    "_x_athena_pasta": info.get("_x_athena_pasta"),
                    "_x_athena_arquivo": info.get("_x_athena_arquivo"),
                    "_icone_nome": info.get("icone"),
                }
                apps_encontrados[app_id] = app

        # Conta janelas abertas
        janelas = self._janelas_cb()
        janelas_por_app: dict[str, int] = {}
        for j in janelas:
            app_id = self.app_da_janela(j)
            if app_id:
                janelas_por_app[app_id] = janelas_por_app.get(app_id, 0) + 1

        with self._apps_lock:
            self._apps = apps_encontrados

        # Resolve ícones
        for app_id, app in self._apps.items():
            icone_caminho = _resolver_icone(
                app.get("icone_chave") or app.get("_path"),
                self._pasta_icones,
                self._cache_icones,
            )
            if icone_caminho:
                app["icone_url"] = f"/api/os/apps/icone/{app_id}"
            else:
                # Reserva SVG
                app["icone_url"] = f"/api/os/apps/icone/{app_id}"
            app["abertas"] = janelas_por_app.get(app_id, 0)

        self._notificar({"tipo": "apps", "versao": self.versao})

    def _embutido_duplicado(self, app_id: str, info: dict) -> bool:
        """Verifica se um .desktop é duplicata de um embutido."""
        argv_primeiro = ""
        if info["exec_raw"]:
            argv_primeiro = info["exec_raw"].strip().split()[0].strip('"').strip("'")
        for emb in self._embutidos:
            if not emb.get("argv"):
                continue
            if argv_primeiro and emb["argv"][0] == argv_primeiro:
                return True
            classes_emb = [c.lower() for c in emb.get("classes", [])]
            if info["startup_wm"] and info["startup_wm"].lower() in classes_emb:
                return True
            nome_sem_ext = app_id.replace(".desktop", "")
            partes = nome_sem_ext.split(".")
            ultima = partes[-1].lower() if partes else ""
            if ultima in classes_emb or nome_sem_ext.lower() in classes_emb:
                return True
        return False

    def _limpar_cache_icones(self):
        with self._cache_icones._lock:
            self._cache_icones._cache.clear()

    def _limpar_cache_recentes(self):
        self._recentes_xbel_cache = (0.0, [])

    def _notificar(self, evento: dict):
        self._assinaturas.publicar(evento)

    # ------------------------------------------------------------------
    # Ícone
    # ------------------------------------------------------------------

    def icone_arquivo(self, app_id: str) -> tuple[str, str] | None:
        app = self._apps.get(app_id)
        if not app:
            return None
        nome = app.get("icone_chave") or app.get("_path")
        return _resolver_icone(nome, self._pasta_icones, self._cache_icones)

    def icone_svg_reserva(self, app_id: str) -> str:
        app = self._apps.get(app_id)
        nome = app["nome"] if app else app_id
        return _icone_reserva(app_id, nome)

    # ------------------------------------------------------------------
    # Identificação de janela
    # ------------------------------------------------------------------

    def _atualizar_janelas_cache(self):
        try:
            janelas = self._janelas_cb()
        except Exception:
            janelas = []
        mapa: dict[str, str] = {}
        for j in janelas:
            app_id = self.app_da_janela(j)
            if app_id:
                mapa[j.get("id", "")] = app_id
        self._janelas_cache = (time.monotonic(), mapa)

    def app_da_janela(self, janela: dict) -> str | None:
        res_class = (janela.get("res_class") or "").lower()
        res_name = janela.get("res_name") or ""
        pid = janela.get("pid")
        cache = self._janelas_cache[1].get(janela.get("id", ""))
        if cache:
            return cache

        # 1. Tor Browser
        if "tor browser" in res_class or "torbrowser" in res_class:
            # Só o que é de fato Tor Browser (revisão: antes qualquer nome com "tor" servia,
            # e a janela do Tor podia virar "Editor de texto" ou "Monitor do sistema").
            def _eh_tor(txt: str) -> bool:
                t = (txt or "").lower().replace("-", " ").replace("_", " ")
                return "tor browser" in t or "torbrowser" in t.replace(" ", "")
            candidatos = [
                app_id for app_id, app in self._apps.items()
                if _eh_tor(app_id) or _eh_tor(app.get("nome", "")) or _eh_tor(app.get("classe_janela") or "")
                or any(_eh_tor(c) for c in app.get("_classes", []))
            ]
            # o app instalado (baixado) vale mais que o embutido athena:tor
            for app_id in candidatos:
                if not app_id.startswith("athena:"):
                    return app_id
            return candidatos[0] if candidatos else "athena:tor"

        # 2. StartupWMClass ou classes de embutido
        for app_id, app in self._apps.items():
            for c in app.get("_classes", []):
                if c.lower() == res_class:
                    return app_id
            if app.get("classe_janela") and app["classe_janela"].lower() == res_class:
                return app_id

        # 3. res_class == ID sem .desktop ou última parte
        for app_id, app in self._apps.items():
            id_sem_ext = app_id.replace(".desktop", "")
            partes = id_sem_ext.split(".")
            ultima = partes[-1].lower() if partes else ""
            if res_class and (res_class == id_sem_ext.lower() or res_class == ultima):
                return app_id

        # 3b. Chrome PWA: classe "crx_<app-id>"
        if res_class and res_class.startswith("crx_"):
            pwa_id = res_class[4:].lower()
            for app_id, app in self._apps.items():
                id_norm = app_id.lower()
                if pwa_id in id_norm or (app.get("nome") and pwa_id in app["nome"].lower()):
                    return app_id

        # 4. res_name == basename do Exec
        exec_por_nome: dict[str, str] = {}
        for app_id, app in self._apps.items():
            argv = app.get("_argv") or []
            if argv:
                bn = os.path.basename(argv[0])
                exec_por_nome[bn] = app_id

        if res_name and res_name in exec_por_nome:
            # Verifica se não há outro app com o mesmo executavel
            contagem = sum(1 for app in self._apps.values() if app.get("_argv") and os.path.basename(app["_argv"][0]) == res_name)
            if contagem <= 1:
                return exec_por_nome[res_name]

        # 5. PID-based
        if pid:
            resultado = self._identificar_por_pid(pid)
            if resultado:
                return resultado

        # Casos especiais
        # Chrome PWA
        if res_class and res_class.startswith("crx_"):
            chrome_id = res_class[4:]
            for app_id, app in self._apps.items():
                if app.get("classe_janela") and app["classe_janela"].lower() == res_class:
                    return app_id
                argv = app.get("_argv") or []
                if any(f"--app-id={chrome_id}" in (a or "") for a in argv):
                    return app_id

        # Electron/genérico: case-insensitive sem -, _, espaço
        normalizado = re.sub(r"[-_ ]", "", res_class).lower()
        for app_id, app in self._apps.items():
            for c in app.get("_classes", []):
                cn = re.sub(r"[-_ ]", "", c).lower()
                if cn and cn == normalizado:
                    return app_id
            if app.get("classe_janela"):
                cn = re.sub(r"[-_ ]", "", app["classe_janela"]).lower()
                if cn and cn == normalizado:
                    return app_id

        # Wine .exe
        if res_class and res_class.endswith(".exe"):
            for app_id, app in self._apps.items():
                argv = app.get("_argv") or []
                if argv and argv[0].lower().endswith(res_class.lower()):
                    return app_id

        # Steam
        if res_class and res_class.startswith("steam_app_"):
            app_num = res_class[len("steam_app_"):]
            for app_id, app in self._apps.items():
                argv = app.get("_argv") or []
                if any(f"steam://rungameid/{app_num}" in (a or "") for a in argv):
                    return app_id

        return None

    def _identificar_por_pid(self, pid: int) -> str | None:
        """Tenta identificar app pelo /proc/<pid>."""
        try:
            environ_path = f"/proc/{pid}/environ"
            if os.path.isfile(environ_path):
                with open(environ_path, "rb") as f:
                    dados = f.read(65536)
                variaveis = dados.split(b"\x00")
                for v in variaveis:
                    if v.startswith(b"GIO_LAUNCHED_DESKTOP_FILE="):
                        desktop_file = v.decode("utf-8", errors="replace").split("=", 1)[1]
                        nome = os.path.basename(desktop_file)
                        for app_id in self._apps:
                            if app_id == _parse_id_arquivo(nome):
                                return app_id
                    if v.startswith(b"ATHENA_APP_ID="):
                        return v.decode("utf-8", errors="replace").split("=", 1)[1]
        except (OSError, PermissionError):
            pass

        # Flatpak via cgroup
        try:
            cgroup_path = f"/proc/{pid}/cgroup"
            if os.path.isfile(cgroup_path):
                texto = Path(cgroup_path).read_text(encoding="utf-8", errors="replace")
                for linha in texto.splitlines():
                    if "app-flatpak-" in linha:
                        # extrai o id
                        # ex.: ".../app-flatpak-com.discordapp.Discord-12345.scope" (o id tem pontos)
                        m = re.search(r"app-flatpak-(.+?)-\d+\.scope", linha)
                        if m:
                            flatpak_id = m.group(1)
                            for app_id, app in self._apps.items():
                                if app.get("_flatpak_id") == flatpak_id:
                                    return app_id
        except (OSError, PermissionError):
            pass

        return None

    def janelas_mudaram(self):
        self._atualizar_janelas_cache()
        for app_id in self._apps:
            self._apps[app_id]["abertas"] = sum(
                1 for v in self._janelas_cache[1].values() if v == app_id
            )
        self._notificar({"tipo": "apps", "versao": self.versao})

    # ------------------------------------------------------------------
    # Abrir (instância única)
    # ------------------------------------------------------------------

    def abrir(
        self,
        app_id: str,
        nova_janela: bool = False,
        arquivos: list[str] | None = None,
        acao: str | None = None,
        abrir_embutido: Callable[[str], dict] | None = None,
    ) -> dict:
        app = self._apps.get(app_id)
        if not app:
            # Verifica embutidos
            for emb in self._embutidos:
                if emb["id"] == app_id:
                    app = {
                        "id": app_id,
                        "nome": emb["nome"],
                        "argv": emb.get("argv"),
                        "icone_chave": emb.get("icone_chave"),
                    }
                    break
            else:
                return {"ok": False, "erro": "App não encontrado"}

        argv = app.get("_argv") or []
        exec_raw = app.get("exec_raw")

        # Proteção contra clique duplo
        with self._aberturas_em_andamento_lock:
            ts = self._aberturas_em_andamento.get(app_id, 0)
            agora = time.monotonic()
            if not nova_janela and acao is None and not arquivos:
                # 1º: já existe janela do app? Traz a mais à frente (preferindo uma não minimizada).
                # (revisão: antes o "aguardando" vinha primeiro e um clique logo depois da janela
                #  aparecer não fazia nada)
                self._atualizar_janelas_cache()
                minhas = [j for j in (self._janelas_cb() or [])
                          if self._janelas_cache[1].get(j.get("id")) == app_id]
                if minhas:
                    alvo = max(minhas, key=lambda j: (not j.get("minimizada", False), j.get("empilhamento", 0)))
                    self._aberturas_em_andamento.pop(app_id, None)
                    self._ativar_janela_cb(alvo["id"])
                    return {"ok": True, "feito": "focou", "id": alvo["id"]}
                # 2º: abriu há pouco e a janela ainda não apareceu: não abre de novo (clique duplo).
                if ts > 0 and (agora - ts) < 8.0:
                    return {"ok": True, "feito": "aguardando"}

        # Embutido da Athena sem argv: quem abre é a própria Athena (abrir_embutido). Conta como "abriu":
        # marca a abertura em andamento (proteção contra clique duplo) e avisa "abrindo" como os outros.
        # (revisão: antes abria o app, mas respondia "não foi possível" e sem a marca o 2º clique abria outro)
        if app_id.startswith("athena:") and not app.get("_argv") and abrir_embutido and not acao:
            try:
                r = abrir_embutido(app_id) or {}
            except Exception as e:  # noqa: BLE001
                logger.exception("abrir_embutido falhou para %s", app_id)
                return {"ok": False, "erro": "Não foi possível abrir o app"}
            if not r.get("ok"):
                return {"ok": False, "erro": r.get("erro") or "Não foi possível abrir o app"}
            with self._aberturas_em_andamento_lock:
                self._aberturas_em_andamento[app_id] = time.monotonic()
            self._registrar_abertura(app_id)
            self._notificar({"tipo": "abrindo", "app_id": app_id, "ate": time.time() + 8})
            threading.Timer(8.0, self._verificar_abertura, args=(app_id,)).start()
            return {"ok": True, "feito": "abriu", **({"instalando": True} if r.get("instalando") else {})}

        # Determina o comando
        comando = self._montar_comando(app, nova_janela, arquivos, acao, exec_raw, abrir_embutido)
        if comando is None:
            return {"ok": False, "erro": "Não foi possível abrir o app"}

        # Executa
        env = os.environ.copy()
        env["ATHENA_APP_ID"] = app_id
        desktop_file = app.get("_path", "")
        if desktop_file:
            env["GIO_LAUNCHED_DESKTOP_FILE"] = desktop_file
        env.pop("DESKTOP_STARTUP_ID", None)

        try:
            if self._executar:
                pid = self._executar(comando, {"env": env, "cwd": app.get("_path_dir") or os.path.expanduser("~")})
            else:
                import subprocess
                proc = subprocess.Popen(
                    comando,
                    env=env,
                    cwd=app.get("_path_dir") or os.path.expanduser("~"),
                    stdin=subprocess.DEVNULL,
                    stdout=subprocess.DEVNULL,
                    stderr=subprocess.DEVNULL,
                    start_new_session=True,
                    close_fds=True,
                )
                pid = proc.pid
        except Exception as e:
            return {"ok": False, "erro": f"Erro ao abrir: {e}"}

        with self._aberturas_em_andamento_lock:
            self._aberturas_em_andamento[app_id] = time.monotonic()

        self._registrar_abertura(app_id)
        self._notificar({"tipo": "abrindo", "app_id": app_id, "ate": time.time() + 8})

        # Agenda verificação
        threading.Timer(8.0, self._verificar_abertura, args=(app_id,)).start()

        return {"ok": True, "feito": "abriu", "pid": pid}

    def _montar_comando(self, app, nova_janela, arquivos, acao, exec_raw, abrir_embutido):
        """Monta a lista de argumentos para executar."""
        # Embutido sem argv
        if app.get("id", "").startswith("athena:") and not app.get("_argv"):
            if abrir_embutido:
                resultado = abrir_embutido(app["id"])
                return resultado.get("argv")

        # Ação explícita
        if acao:
            for a in app.get("acoes", []):
                if a["id"] == acao:
                    return _tratar_exec(a.get("_exec") or a.get("nome"), app, arquivos)

        # Nova janela
        if nova_janela:
            acao_nw = self._achar_acao_nova_janela(app)
            if acao_nw:
                return _tratar_exec(acao_nw, app, arquivos)
            # Navegadores comuns ganham --new-window
            argv = app.get("_argv") or []
            if argv and any(b in os.path.basename(argv[0]).lower() for b in ("firefox", "chrome", "chromium", "tor browser")):
                return argv + ["--new-window"] + (arquivos or [])

        # Exec normal
        if exec_raw:
            return _tratar_exec(exec_raw, app, arquivos)
        if app.get("_argv"):
            cmd = list(app["_argv"])
            if app.get("terminal"):
                cmd = self._terminal_cmd() + cmd
            return cmd

        return None

    def _achar_acao_nova_janela(self, app: dict) -> str | None:
        for a in app.get("acoes", []):
            nome = a.get("nome", "").lower()
            if "nova janela" in nome or "new window" in nome:
                return a.get("_exec", "")
        return None

    def _terminal_cmd(self) -> list[str]:
        for cmd in ("lxterminal", "xterm", "x-terminal-emulator"):
            caminho = shutil.which(cmd)
            if caminho:
                return [caminho, "-e"]
        return ["xterm", "-e"]

    def _registrar_abertura(self, app_id: str):
        agora = time.time()
        self._aberturas_recentes.append({"app_id": app_id, "quando": agora, "data": datetime.now(timezone.utc).isoformat()})
        self._aberturas_recentes = self._aberturas_recentes[-12:]
        self._frequencia[app_id] = self._frequencia.get(app_id, 0) + self._pontuacao_frequencia(agora)
        self._salvar_estado()

    def _verificar_abertura(self, app_id: str):
        with self._aberturas_em_andamento_lock:
            if app_id not in self._aberturas_em_andamento:
                return
            ts = self._aberturas_em_andamento[app_id]
            if time.monotonic() - ts >= 8.0:
                del self._aberturas_em_andamento[app_id]
                self._notificar({"tipo": "falhou", "app_id": app_id})

    def _pontuacao_frequencia(self, ts: float) -> float:
        idade = time.time() - ts
        if idade < 4 * 86400:
            return 100
        if idade < 14 * 86400:
            return 70
        if idade < 31 * 86400:
            return 50
        if idade < 90 * 86400:
            return 30
        return 10

    def recomendados(self, limite: int = 6) -> list[str]:
        fixados = set(self._fixados_barra + self._fixados_menu)
        pontuados = []
        for app_id, pts in self._frequencia.items():
            app = self._apps.get(app_id)
            if app and app_id not in fixados:
                pontuados.append((pts, app_id))
        pontuados.sort(key=lambda x: -x[0])
        resultado = [aid for _, aid in pontuados[:limite]]
        # Completa com novos
        if len(resultado) < limite:
            for app_id, app in self._apps.items():
                if app_id not in fixados and app_id not in resultado and app.get("novo"):
                    resultado.append(app_id)
                    if len(resultado) >= limite:
                        break
        return resultado[:limite]

    # ------------------------------------------------------------------
    # Arquivos recentes (xbel)
    # ------------------------------------------------------------------

    def arquivos_recentes(self, app_id: str, limite: int = 8) -> list[dict]:
        itens = self._ler_xbel()
        resultado = []
        app = self._apps.get(app_id)
        if not app:
            return []
        exec_nome = os.path.basename((app.get("_argv") or [""])[0]).lower()
        app_nome = app.get("nome", "").lower()

        for item in itens:
            apps_assoc = item.get("apps", [])
            match = False
            for assoc in apps_assoc:
                ex = os.path.basename(assoc.get("exec", "")).lower()
                nm = assoc.get("nome", "").lower()
                if ex == exec_nome or (ex and exec_nome and ex in exec_nome):
                    match = True
                    break
                if nm and app_nome and (nm in app_nome or app_nome in nm):
                    match = True
                    break
            if not match:
                continue
            caminho = item.get("caminho", "")
            if not caminho or not os.path.isfile(caminho):
                continue
            if not caminho.startswith(os.path.expanduser("~")):
                continue
            resultado.append({
                "caminho": caminho,
                "nome": os.path.basename(caminho),
                "tipo_mime": item.get("mime", "application/octet-stream"),
                "quando": item.get("modified", ""),
                "existe": True,
            })
            if len(resultado) >= limite:
                break
        return resultado

    def _ler_xbel(self) -> list[dict]:
        agora = time.time()
        ts_cache, itens = self._recentes_xbel_cache
        caminho = self._recentes_xbel_path
        try:
            mtime = os.path.getmtime(caminho) if os.path.isfile(caminho) else 0
        except OSError:
            mtime = 0
        if ts_cache > 0 and mtime <= ts_cache:
            return itens
        # Relê
        itens = _ler_xbel(caminho)
        self._recentes_xbel_cache = (mtime, itens)
        return itens

    # ------------------------------------------------------------------
    # Fixados
    # ------------------------------------------------------------------

    def fixar(self, lista: str, app_id: str, posicao: int | None = None):
        if lista == "barra":
            alvo = self._fixados_barra
        elif lista == "menu":
            alvo = self._fixados_menu
        else:
            return
        if app_id not in alvo:
            if posicao is not None:
                alvo.insert(posicao, app_id)
            else:
                alvo.append(app_id)
            self._salvar_estado()
            self._notificar({"tipo": "fixados", "lista": lista})

    def desafixar(self, lista: str, app_id: str):
        if lista == "barra":
            alvo = self._fixados_barra
        elif lista == "menu":
            alvo = self._fixados_menu
        else:
            return
        if app_id in alvo:
            alvo.remove(app_id)
            self._salvar_estado()
            self._notificar({"tipo": "fixados", "lista": lista})

    def ordenar(self, lista: str, ids: list[str]):
        if lista == "barra":
            alvo = self._fixados_barra
        elif lista == "menu":
            alvo = self._fixados_menu
        else:
            return
        if set(ids) != set(alvo):
            raise ValueError("IDs não correspondem à lista atual")
        self._fixados_barra = list(ids) if lista == "barra" else self._fixados_barra
        self._fixados_menu = list(ids) if lista == "menu" else self._fixados_menu
        if lista == "barra":
            self._fixados_barra = ids
        else:
            self._fixados_menu = ids
        self._salvar_estado()
        self._notificar({"tipo": "fixados", "lista": lista})

    # ------------------------------------------------------------------
    # Busca
    # ------------------------------------------------------------------

    def buscar(self, texto: str, limite: int = 12) -> list[dict]:
        if not texto:
            return []
        texto_norm = _normalizar(texto.lower())
        resultados = []
        for app_id, app in self._apps.items():
            nome = app.get("nome", "")
            nome_norm = _normalizar(nome.lower())
            nome_generico = app.get("nome_generico", "")
            palavras = " ".join(app.get("palavras", []))
            descricao = app.get("descricao", "")
            exec_nome = ""
            argv = app.get("_argv") or []
            if argv:
                exec_nome = os.path.basename(argv[0])

            score = 0
            # Exato
            if nome_norm == texto_norm:
                score = 1000
            # Começo do nome genérico
            elif nome_generico and _normalizar(nome_generico.lower()).startswith(texto_norm):
                score = 450
            # Começo do nome
            elif nome_norm.startswith(texto_norm):
                score = 500
            # Começo de palavra
            elif any(p.startswith(texto_norm) for p in re.split(r"\s+", nome_norm)):
                score = 300
            # Substring no nome
            elif texto_norm in nome_norm:
                score = 200
            # Substring no nome genérico
            elif nome_generico and texto_norm in _normalizar(nome_generico.lower()):
                score = 150
            # Substring nas palavras-chave
            elif texto_norm in _normalizar(palavras.lower()):
                score = 120
            # Subsequência
            elif _eh_subsequencia(texto_norm, nome_norm):
                score = 100

            if score > 0:
                score += min(50, int(math.log(self._frequencia.get(app_id, 1) + 1) * 10))
                resultados.append((score, len(nome), app))

        resultados.sort(key=lambda x: (-x[0], x[1]))
        return [r[2] for r in resultados[:limite]]

    # ------------------------------------------------------------------
    # Assinaturas
    # ------------------------------------------------------------------

    def assinar(self) -> "queue.Queue":
        return self._assinaturas.assinar()

    def cancelar(self, q: "queue.Queue"):
        self._assinaturas.cancelar(q)

    # ------------------------------------------------------------------
    # Inicialização / parada
    # ------------------------------------------------------------------

    def iniciar(self):
        self._vigia.iniciar()
        self._vigia_icones.iniciar()
        self._vigia_recentes.iniciar()

    def parar(self):
        self._vigia.parar()
        self._vigia_icones.parar()
        self._vigia_recentes.parar()

    # ------------------------------------------------------------------
    # Simulado
    # ------------------------------------------------------------------

    def _simular_apps(self):
        apps_sim = [
            {
                "id": "firefox-esr.desktop",
                "nome": "Firefox ESR",
                "nome_generico": "Navegador web",
                "descricao": "Navegador web livre",
                "icone_url": None,
                "icone_chave": "firefox",
                "categorias": ["Network", "WebBrowser"],
                "palavras": ["internet", "web", "navegador"],
                "classe_janela": "firefox-esr",
                "origem": "sistema",
                "acoes": [],
                "terminal": False,
                "novo": False,
                "removivel": False,
                "instalado_em": None,
                "abertas": 0,
                "exec_raw": "firefox-esr %u",
                "_argv": ["firefox-esr"],
                "_classes": ["firefox-esr", "firefox"],
                "_path": None,
                "_path_dir": os.path.expanduser("~"),
                "_mime_types": ["text/html", "application/xhtml+xml"],
                "_flatpak_id": None,
            },
            {
                "id": "discord.desktop",
                "nome": "Discord",
                "nome_generico": "Mensageiro",
                "descricao": "Chat de voz e texto",
                "icone_url": None,
                "icone_chave": "discord",
                "categorias": ["Network", "InstantMessaging"],
                "palavras": ["chat", "voz", "mensagem"],
                "classe_janela": "Discord",
                "origem": "flatpak",
                "acoes": [],
                "terminal": False,
                "novo": False,
                "removivel": True,
                "instalado_em": None,
                "abertas": 0,
                "exec_raw": "flatpak run com.discordapp.Discord",
                "_argv": ["flatpak", "run", "com.discordapp.Discord"],
                "_classes": ["Discord"],
                "_path": None,
                "_path_dir": os.path.expanduser("~"),
                "_mime_types": [],
                "_flatpak_id": "com.discordapp.Discord",
            },
            {
                "id": "athena-torbrowser.desktop",
                "nome": "Tor Browser",
                "nome_generico": "Navegador anônimo",
                "descricao": "Navegador com Tor",
                "icone_url": None,
                "icone_chave": "torbrowser",
                "categorias": ["Network", "WebBrowser", "Security"],
                "palavras": ["tor", "anônimo", "privacidade"],
                "classe_janela": "Tor Browser",
                "origem": "baixado",
                "acoes": [],
                "terminal": False,
                "novo": False,
                "removivel": True,
                "instalado_em": None,
                "abertas": 0,
                "exec_raw": "/home/user/Aplicativos/tor-browser/Browser/start-tor-browser --detach %u",
                "_argv": ["/home/user/Aplicativos/tor-browser/Browser/start-tor-browser"],
                "_classes": ["Tor Browser"],
                "_path": None,
                "_path_dir": os.path.expanduser("~"),
                "_mime_types": [],
                "_flatpak_id": None,
            },
            {
                "id": "gimp.desktop",
                "nome": "GIMP",
                "nome_generico": "Editor de imagens",
                "descricao": "Editor de imagens livre",
                "icone_url": None,
                "icone_chave": "gimp",
                "categorias": ["Graphics", "RasterGraphics"],
                "palavras": ["imagem", "editar", "foto"],
                "classe_janela": "gimp",
                "origem": "sistema",
                "acoes": [],
                "terminal": False,
                "novo": False,
                "removivel": False,
                "instalado_em": None,
                "abertas": 0,
                "exec_raw": "gimp %U",
                "_argv": ["gimp"],
                "_classes": ["gimp"],
                "_path": None,
                "_path_dir": os.path.expanduser("~"),
                "_mime_types": ["image/png", "image/jpeg"],
                "_flatpak_id": None,
            },
        ]
        with self._apps_lock:
            for app in apps_sim:
                self._apps[app["id"]] = app

    def simular_instalar(self, nome: str):
        """Para testes: simula a instalação de um app."""
        app_id = _slug(nome) + ".desktop"
        app = {
            "id": app_id,
            "nome": nome,
            "nome_generico": "",
            "descricao": "App instalado",
            "icone_url": None,
            "icone_chave": None,
            "categorias": [],
            "palavras": [],
            "classe_janela": None,
            "origem": "baixado",
            "acoes": [],
            "terminal": False,
            "novo": True,
            "removivel": True,
            "instalado_em": time.time(),
            "abertas": 0,
            "exec_raw": nome,
            "_argv": [nome],
            "_classes": [_slug(nome)],
            "_path": None,
            "_path_dir": os.path.expanduser("~"),
            "_mime_types": [],
            "_flatpak_id": None,
        }
        with self._apps_lock:
            self._apps[app_id] = app
        self._notificar({"tipo": "apps", "versao": self.versao})


# ---------------------------------------------------------------------------
# Funções auxiliares
# ---------------------------------------------------------------------------


def _parse_exec(exec_raw: str) -> list[str]:
    """Parseia o campo Exec do .desktop."""
    if not exec_raw:
        return []
    tokens = []
    atual = []
    aspas = False
    i = 0
    while i < len(exec_raw):
        c = exec_raw[i]
        if c == '"':
            aspas = not aspas
            i += 1
        elif c == " " and not aspas:
            if atual:
                tokens.append("".join(atual))
                atual = []
            i += 1
        elif c == "\\" and i + 1 < len(exec_raw) and not aspas:
            atual.append(exec_raw[i + 1])
            i += 2
        elif c == "\\" and not aspas:
            # Barra isolada no fim ou antes de caractere não-escapável: descarta
            i += 1
        else:
            atual.append(c)
            i += 1
    if atual:
        tokens.append("".join(atual))
    return tokens


def _tratar_exec(exec_raw: str, app: dict, arquivos: list[str] | None) -> list[str] | None:
    """Trata o Exec do .desktop, substituindo códigos."""
    if not exec_raw:
        return None
    tokens = _parse_exec(exec_raw)
    # Remove códigos obsoletos
    tokens = [t for t in tokens if t not in _CODS_OBSOLETOS]
    # Substitui códigos
    resultado = []
    arquivos = arquivos or []
    for t in tokens:
        if t in ("%f", "%u"):
            resultado.append(arquivos[0] if arquivos else "")
        elif t in ("%F", "%U"):
            resultado.extend(arquivos)
        elif t == "%i":
            icone = app.get("icone_chave") or ""
            if icone:
                resultado.extend(["--icon", icone])
        elif t == "%c":
            resultado.append(app.get("nome", ""))
        elif t == "%k":
            resultado.append(app.get("_path", ""))
        elif t == "%%":
            resultado.append("%")
        elif t.startswith("%"):
            pass  # ignora códigos desconhecidos
        else:
            resultado.append(t)
    return resultado


def _extrair_palavras(nome: str, generico: str, descricao: str) -> list[str]:
    """Extrai palavras para busca."""
    texto = f"{nome} {generico} {descricao}"
    palavras = set()
    for w in re.findall(r"[a-zA-ZÀ-ÿ0-9]+", texto.lower()):
        if len(w) > 2:
            palavras.add(w)
    return list(palavras)


def _eh_subsequencia(query: str, texto: str) -> bool:
    """Verifica se query é subsequência de texto."""
    it = iter(texto)
    return all(c in it for c in query)


import math
import shutil
import queue
