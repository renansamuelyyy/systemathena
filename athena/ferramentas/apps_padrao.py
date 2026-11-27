"""
ferramentas/apps_padrao.py
Apps padrão, "Abrir com" e inicialização automática.
"""

from __future__ import annotations

import configparser
import logging
import os
import re
import shutil
import threading
from collections import defaultdict
from pathlib import Path
from typing import Any, Callable, Optional

logger = logging.getLogger("athena.apps")

_PASTA_CONFIG = os.path.join(os.path.expanduser("~"), ".config")
_PASTA_AUTOSTART = os.path.join(_PASTA_CONFIG, "autostart")
_PASTA_APPS = os.path.join(os.path.expanduser("~"), ".local", "share", "applications")
_MIMEAPPS = os.path.join(_PASTA_CONFIG, "mimeapps.list")


def _pastas_mimeapps() -> list[str]:
    """Pastas de mimeapps na ordem de precedência."""
    dirs = os.environ.get("XDG_CONFIG_DIRS", "/etc/xdg").split(":")
    pastas = [
        os.path.join(_PASTA_CONFIG),
        os.path.join(os.path.expanduser("~"), ".local", "share", "applications"),
    ]
    for d in dirs:
        pastas.append(os.path.join(d, "applications"))
    return pastas


class AppsPadrao:
    """Gerencia apps padrão por tipo MIME e funções."""

    def __init__(self, catalogo, executar: Callable[[list[str], dict], int] | None = None,
                 ocultar_re=None):
        self._catalogo = catalogo
        self._executar = executar
        self._ocultar_re = ocultar_re or _OCULTAR_AUTOSTART_RE
        os.makedirs(_PASTA_AUTOSTART, exist_ok=True)

    # ------------------------------------------------------------------
    # Tipo MIME
    # ------------------------------------------------------------------

    def tipo_de(self, caminho: str) -> str:
        """Detecta tipo MIME pelo conteúdo e extensão."""
        # Tenta mimetypes padrão
        import mimetypes
        mime, _ = mimetypes.guess_type(caminho, strict=False)
        if not mime:
            mime = "application/octet-stream"

        # Mapeamento de extensões extras
        ext_map = {
            ".mkv": "video/x-matroska",
            ".webm": "video/webm",
            ".flac": "audio/flac",
            ".opus": "audio/opus",
            ".md": "text/markdown",
            ".AppImage": "application/x-appimage",
            ".deb": "application/vnd.debian.binary-package",
            ".tar.xz": "application/x-xz-compressed-tar",
            ".tar.gz": "application/gzip",
            ".tar.bz2": "application/x-bzip2",
            ".tar.zst": "application/zstd",
            ".zip": "application/zip",
        }
        _, ext = os.path.splitext(caminho)
        if ext in ext_map:
            mime = ext_map[ext]

        # Assinatura de conteúdo para tipos comuns
        try:
            with open(caminho, "rb") as f:
                magic = f.read(16)
            if magic[:4] == b"%PDF":
                mime = "application/pdf"
            elif magic[:4] == b"\x89PNG":
                mime = "image/png"
            elif magic[:3] == b"\xff\xd8\xff":
                mime = "image/jpeg"
            elif magic[:6] == b"GIF87a" or magic[:6] == b"GIF89a":
                mime = "image/gif"
            elif magic[:4] == b"RIFF" and magic[8:12] == b"WEBP":
                mime = "image/webp"
            elif magic[:2] == b"PK":
                mime = "application/zip"
            elif magic[:4] == b"\x7fELF":
                mime = "application/x-executable"
            elif magic[4:12] == b"ftypisom" or magic[4:12] == b"ftypmp42":
                mime = "video/mp4"
            elif magic[:4] == b"\x1a\x45\xdf\xa3":  # Matroska
                mime = "video/x-matroska"
        except OSError:
            pass

        # Corrige text/plain para text/*
        if mime == "text/plain":
            return "text/plain"
        return mime

    # ------------------------------------------------------------------
    # Apps para tipo MIME
    # ------------------------------------------------------------------

    def apps_para(self, tipo: str) -> list[dict]:
        """Apps que abrem um tipo MIME, com padrão primeiro."""
        # Lê todos os mimeapps
        associacoes: dict[str, dict[str, list[str]]] = defaultdict(lambda: {"padrao": None, "added": [], "removed": []})

        for pasta in _pastas_mimeapps():
            arq = os.path.join(pasta, "mimeapps.list")
            if not os.path.isfile(arq):
                continue
            try:
                cp = configparser.ConfigParser(interpolation=None)
                cp.read(arq, encoding="utf-8")
                for sec in cp.sections():
                    if sec.lower() == "default applications":
                        for mime, apps_str in cp.items(sec):
                            apps = [a.strip() for a in apps_str.split(";") if a.strip()]
                            if associacoes[mime]["padrao"] is None:
                                associacoes[mime]["padrao"] = apps[0] if apps else None
                    elif sec.lower() == "added associations":
                        for mime, apps_str in cp.items(sec):
                            associacoes[mime]["added"].extend(
                                a.strip() for a in apps_str.split(";") if a.strip()
                            )
                    elif sec.lower() == "removed associations":
                        for mime, apps_str in cp.items(sec):
                            associacoes[mime]["removed"].extend(
                                a.strip() for a in apps_str.split(";") if a.strip()
                            )
            except Exception:
                continue

        # Coleta apps que declaram o tipo
        apps_de_tipo: dict[str, dict] = {}
        for app_id, app in self._catalogo.apps.items():
            if tipo in app.get("_mime_types", []):
                apps_de_tipo[app_id] = app
            # genéricos
            if tipo.startswith("image/") and "image/*" in app.get("_mime_types", []):
                apps_de_tipo[app_id] = app
            if tipo.startswith("text/") and "text/plain" in app.get("_mime_types", []):
                apps_de_tipo[app_id] = app

        # Ordena: padrão, added, declarados
        resultado: list[dict] = []
        vistos: set[str] = set()
        padrao = associacoes.get(tipo, {}).get("padrao")
        if padrao and padrao in apps_de_tipo:
            resultado.append(apps_de_tipo[padrao])
            vistos.add(padrao)
        for aid in associacoes.get(tipo, {}).get("added", []):
            if aid in apps_de_tipo and aid not in vistos:
                resultado.append(apps_de_tipo[aid])
                vistos.add(aid)
        for aid, app in apps_de_tipo.items():
            if aid not in vistos:
                resultado.append(app)
        return resultado

    def padrao(self, tipo: str) -> str | None:
        associacoes: dict[str, dict] = {}
        for pasta in _pastas_mimeapps():
            arq = os.path.join(pasta, "mimeapps.list")
            if not os.path.isfile(arq):
                continue
            try:
                cp = configparser.ConfigParser(interpolation=None)
                cp.read(arq, encoding="utf-8")
                sec = cp["Default Applications"]
                if tipo in sec:
                    return sec[tipo].split(";")[0].strip()
            except Exception:
                continue
        return None

    def definir_padrao(self, tipo: str, app_id: str):
        arq = _MIMEAPPS
        os.makedirs(os.path.dirname(arq), exist_ok=True)
        cp = configparser.ConfigParser(interpolation=None)
        if os.path.isfile(arq):
            cp.read(arq, encoding="utf-8")
        if "Default Applications" not in cp.sections():
            cp.add_section("Default Applications")
        cp.set("Default Applications", tipo, app_id)
        tmp = arq + ".tmp"
        with open(tmp, "w", encoding="utf-8") as f:
            cp.write(f)
            f.flush()
            os.fsync(f.fileno())
        os.replace(tmp, arq)

    # ------------------------------------------------------------------
    # Funções (navegador, e-mail, PDF, etc.)
    # ------------------------------------------------------------------

    def funcoes(self) -> list[dict]:
        """Lista de funções com seus tipos e padrões."""
        funcoes_def = [
            ("navegador", "Navegador", ["x-scheme-handler/http", "x-scheme-handler/https", "text/html"]),
            ("email", "E-mail", ["x-scheme-handler/mailto"]),
            ("pdf", "PDF", ["application/pdf"]),
            ("imagens", "Imagens", ["image/png", "image/jpeg", "image/gif", "image/webp"]),
            ("video", "Vídeo", ["video/mp4", "video/x-matroska", "video/webm"]),
            ("musica", "Música", ["audio/mpeg", "audio/flac", "audio/ogg"]),
            ("texto", "Texto", ["text/plain", "text/markdown"]),
            ("compactados", "Arquivos compactados", ["application/zip", "application/x-xz-compressed-tar"]),
        ]
        resultado = []
        for func_id, rotulo, tipos in funcoes_def:
            padrao = None
            for t in tipos:
                p = self.padrao(t)
                if p:
                    padrao = p
                    break
            opcoes = []
            vistos: set[str] = set()
            for t in tipos:
                for app in self.apps_para(t):
                    if app["id"] not in vistos:
                        opcoes.append(app)
                        vistos.add(app["id"])
            resultado.append({
                "funcao": func_id,
                "rotulo": rotulo,
                "tipos": tipos,
                "padrao": padrao,
                "opcoes": opcoes,
            })
        # Terminal
        terminal = shutil.which("x-terminal-emulator") or shutil.which("lxterminal") or shutil.which("xterm") or ""
        resultado.append({
            "funcao": "terminal",
            "rotulo": "Terminal",
            "tipos": ["x-terminal-emulator"],
            "padrao": terminal,
            "opcoes": [],
        })
        return resultado

    def definir_funcao(self, funcao: str, app_id: str):
        """Define app para uma função (todos os tipos da função)."""
        mapa = {
            "navegador": ["x-scheme-handler/http", "x-scheme-handler/https", "text/html"],
            "email": ["x-scheme-handler/mailto"],
            "pdf": ["application/pdf"],
            "imagens": ["image/png", "image/jpeg", "image/gif", "image/webp"],
            "video": ["video/mp4", "video/x-matroska", "video/webm"],
            "musica": ["audio/mpeg", "audio/flac", "audio/ogg"],
            "texto": ["text/plain", "text/markdown"],
            "compactados": ["application/zip", "application/x-xz-compressed-tar"],
        }
        tipos = mapa.get(funcao, [])
        for t in tipos:
            self.definir_padrao(t, app_id)
        if funcao == "terminal":
            # Salva preferência no apps.json
            caminho = os.path.join(self._catalogo._pasta_config, "apps.json")
            try:
                import json
                dados = {}
                if os.path.isfile(caminho):
                    with open(caminho) as f:
                        dados = json.load(f)
                dados["terminal_preferido"] = app_id
                tmp = caminho + ".tmp"
                with open(tmp, "w") as f:
                    json.dump(dados, f)
                    f.flush()
                    os.fsync(f.fileno())
                os.replace(tmp, caminho)
            except Exception:
                pass

    # ------------------------------------------------------------------
    # Abrir com
    # ------------------------------------------------------------------

    def abrir_com(self, caminho: str, app_id: str | None = None, abrir_embutido=None):
        if app_id:
            return self._catalogo.abrir(app_id, arquivos=[caminho], abrir_embutido=abrir_embutido)
        # Sem padrão
        tipo = self.tipo_de(caminho)
        opcoes = self.apps_para(tipo)
        if not opcoes:
            return {"ok": False, "escolher": True, "opcoes": [], "tipo": tipo}
        padrao = self.padrao(tipo)
        return {
            "ok": False,
            "escolher": True,
            "opcoes": [{"id": a["id"], "nome": a["nome"]} for a in opcoes],
            "tipo": tipo,
            "padrao": padrao,
        }

    # ------------------------------------------------------------------
    # Autostart
    # ------------------------------------------------------------------

    def ao_ligar(self) -> list[dict]:
        """Apps que abrem ao ligar."""
        resultado = []
        # Sistema
        if os.path.isdir("/etc/xdg/autostart"):
            for fn in os.listdir("/etc/xdg/autostart"):
                if not fn.endswith(".desktop"):
                    continue
                caminho = os.path.join("/etc/xdg/autostart", fn)
                app_id = fn.replace(".desktop", "")
                if self._ocultar_re and self._ocultar_re.match(app_id):
                    continue
                nome = _ler_desktop_nome(caminho)
                resultado.append({
                    "app_id": app_id,
                    "nome": nome or app_id,
                    "icone_url": None,
                    "ativo": True,
                    "de_sistema": True,
                })
        # Usuário
        if os.path.isdir(_PASTA_AUTOSTART):
            for fn in os.listdir(_PASTA_AUTOSTART):
                if not fn.endswith(".desktop"):
                    continue
                caminho = os.path.join(_PASTA_AUTOSTART, fn)
                app_id = fn.replace(".desktop", "")
                nome = _ler_desktop_nome(caminho)
                oculto = _ler_desktop_hidden(caminho)
                # Ignora cópias desativadas do sistema
                if oculto and self._sistema_tem(fn):
                    continue
                resultado.append({
                    "app_id": app_id,
                    "nome": nome or app_id,
                    "icone_url": None,
                    "ativo": not oculto,
                    "de_sistema": False,
                })
        return resultado

    def _sistema_tem(self, fn: str) -> bool:
        caminho = os.path.join("/etc/xdg/autostart", fn)
        return os.path.isfile(caminho)

    def definir_ao_ligar(self, app_id: str, ativo: bool):
        """Ativa/desativa autostart."""
        # app_id pode ser nome simples ou com .desktop
        if not app_id.endswith(".desktop"):
            app_id = app_id + ".desktop"
        caminho = os.path.join(_PASTA_AUTOSTART, app_id)
        if ativo:
            if os.path.isfile(caminho):
                os.remove(caminho)
        else:
            # Desativa: cria cópia com Hidden=true
            origem = None
            for pasta in ("/etc/xdg/autostart", _PASTA_APPS):
                p = os.path.join(pasta, app_id)
                if os.path.isfile(p):
                    origem = p
                    break
            if origem:
                try:
                    with open(origem, "r", encoding="utf-8", errors="replace") as f:
                        conteudo = f.read()
                except Exception:
                    conteudo = ""
                # Adiciona Hidden=true se não existir
                linhas = conteudo.splitlines()
                if not any(l.strip().lower() == "hidden=true" for l in linhas):
                    linhas.insert(1 if linhas and linhas[0].startswith("[") else 0, "Hidden=true")
                with open(caminho, "w", encoding="utf-8") as f:
                    f.write("\n".join(linhas) + "\n")


def _ler_desktop_nome(caminho: str) -> str:
    try:
        with open(caminho, "r", encoding="utf-8", errors="replace") as f:
            for linha in f:
                if linha.startswith("Name="):
                    return linha.split("=", 1)[1].strip()
    except Exception:
        pass
    return ""


def _ler_desktop_hidden(caminho: str) -> bool:
    try:
        with open(caminho, "r", encoding="utf-8", errors="replace") as f:
            for linha in f:
                if linha.strip().lower() == "hidden=true":
                    return True
    except Exception:
        pass
    return False


_OCULTAR_AUTOSTART_RE = re.compile(
    r"^(athena|picom|xfwm4|xfce4-|nm-applet|polkit|at-spi|xdg-user-dirs|"
    r"pulseaudio|pipewire|blueman|gnome-keyring|geoclue|print-applet|zeitgeist)"
)
