"""
ferramentas/loja.py
Loja de apps: Flathub + Debian, busca, detalhes, instalação, remoção,
atualização, cache, fila de tarefas e progresso.
"""

from __future__ import annotations

import fnmatch
import json
import logging
import os
import re
import shutil
import subprocess
import threading
import time
from collections import deque
from datetime import datetime, timezone
from pathlib import Path
from typing import Any, Callable, Optional

logger = logging.getLogger("athena.apps")

_CACHE_DIR = os.path.expanduser("~/.cache/athena-loja")
_CACHE_LIMITE = 300 * 1024**2  # 300 MB
_CACHE_BUSCA_SEG = 600  # 10 min
_CACHE_DETALHES_SEG = 86400  # 24 h
_CACHE_VITRINE_SEG = 21600  # 6 h


def _ler_xbel(caminho: str) -> list[dict]:
    """Lê arquivo XBEL de recentes."""
    if not os.path.isfile(caminho):
        return []
    try:
        import xml.etree.ElementTree as ET
        itens = []
        ns = {"bookmark": "http://www.freedesktop.org/standards/xbel/1.0"}
        contexto = ET.iterparse(caminho, events=("end",))
        for evento, elem in contexto:
            if elem.tag == "bookmark:bookmark" or elem.tag.endswith("}bookmark") or elem.tag == "bookmark":
                href = elem.get("href", "")
                modified = elem.get("modified", "")
                apps_info = []
                for child in elem:
                    if "application" in child.tag.lower():
                        exec_val = child.get("exec", "")
                        nome_val = child.get("name", "")
                        apps_info.append({"exec": exec_val, "nome": nome_val})
                if href.startswith("file://"):
                    caminho_arq = href[7:]
                    itens.append({
                        "caminho": caminho_arq,
                        "modified": modified,
                        "apps": apps_info,
                        "mime": elem.get("mime_type", "application/octet-stream"),
                    })
                elem.clear()
        return itens[:2000]
    except Exception:
        return []


# ---------------------------------------------------------------------------
# Helpers HTTP e HTML
# ---------------------------------------------------------------------------


def _http_get_padrao(url: str, timeout: int = 30) -> bytes:
    import urllib.request
    req = urllib.request.Request(url, headers={"User-Agent": "AthenaSystem/1.0"})
    with urllib.request.urlopen(req, timeout=timeout) as r:
        return r.read()


def _html_para_texto(html: str) -> str:
    """Converte HTML básico para texto com parágrafos."""
    import re
    texto = html
    texto = re.sub(r"<br\s*/?>", "\n", texto, flags=re.IGNORECASE)
    texto = re.sub(r"</p>", "\n\n", texto, flags=re.IGNORECASE)
    texto = re.sub(r"</li>", "\n", texto, flags=re.IGNORECASE)
    texto = re.sub(r"<li>", "• ", texto, flags=re.IGNORECASE)
    texto = re.sub(r"</[a-zA-Z][^>]*>", " ", texto)
    texto = re.sub(r"<[^>]+>", "", texto)
    texto = texto.replace("&lt;", "<").replace("&gt;", ">").replace("&amp;", "&")
    texto = re.sub(r"&[a-zA-Z]+;", " ", texto)
    texto = re.sub(r"\n{3,}", "\n\n", texto)
    return texto.strip()


# ---------------------------------------------------------------------------
# Cache
# ---------------------------------------------------------------------------


class _CacheLoja:
    def __init__(self, pasta: str = _CACHE_DIR):
        self._pasta = pasta
        self._meta = os.path.join(pasta, "meta.json")
        self._imagens = os.path.join(pasta, "imagens")
        os.makedirs(self._imagens, exist_ok=True)
        self._dados: dict[str, Any] = {}
        self._carregar()

    def _carregar(self):
        try:
            if os.path.isfile(self._meta):
                with open(self._meta, "r", encoding="utf-8") as f:
                    self._dados = json.load(f)
        except Exception:
            self._dados = {}

    def _salvar(self):
        try:
            with open(self._meta + ".tmp", "w", encoding="utf-8") as f:
                json.dump(self._dados, f, ensure_ascii=False)
                f.flush()
                os.fsync(f.fileno())
            os.replace(self._meta + ".tmp", self._meta)
        except Exception:
            pass

    def obter(self, chave: str, ttl: int) -> Any | None:
        entrada = self._dados.get(chave)
        if not entrada:
            return None
        if time.time() - entrada.get("ts", 0) > ttl:
            del self._dados[chave]
            self._salvar()
            return None
        return entrada.get("dados")

    def guardar(self, chave: str, dados: Any):
        self._dados[chave] = {"ts": time.time(), "dados": dados}
        self._salvar()
        self._limpar_imagens()

    def caminho_imagem(self, hash_img: str) -> str | None:
        caminho = os.path.join(self._imagens, hash_img)
        if os.path.isfile(caminho):
            return caminho
        return None

    def guardar_imagem(self, hash_img: str, dados: bytes):
        caminho = os.path.join(self._imagens, hash_img)
        tmp = caminho + ".tmp"
        try:
            with open(tmp, "wb") as f:
                f.write(dados)
                f.flush()
                os.fsync(f.fileno())
            os.replace(tmp, caminho)
            self._limpar_imagens()
        except Exception:
            pass

    def _limpar_imagens(self):
        try:
            total = 0
            arquivos = []
            for fn in os.listdir(self._imagens):
                fp = os.path.join(self._imagens, fn)
                if os.path.isfile(fp):
                    sz = os.path.getsize(fp)
                    total += sz
                    arquivos.append((os.path.getmtime(fp), fp, sz))
            if total > _CACHE_LIMITE:
                arquivos.sort()
                excesso = total - _CACHE_LIMITE
                for _, fp, sz in arquivos:
                    if excesso <= 0:
                        break
                    try:
                        os.remove(fp)
                        excesso -= sz
                    except OSError:
                        pass
        except Exception:
            pass


# ---------------------------------------------------------------------------
# Loja
# ---------------------------------------------------------------------------



class _Processo:
    """Processo real com saída linha a linha (stdout + stderr juntos). Depois de percorrido, ``returncode`` e
    ``erro`` (última linha "ERRO ...") dizem se deu certo. (revisão: sem executor injetado nada rodava, e o
    resultado era sempre "Concluído")"""

    def __init__(self, cmd: list[str], env: dict | None = None):
        self.p = subprocess.Popen(cmd, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True, errors="replace",
                                  env={**os.environ, **(env or {}), "LC_ALL": "C"}, start_new_session=True)
        self.returncode: int | None = None
        self.erro = ""

    def __iter__(self):
        for ln in self.p.stdout:
            if ln.startswith("ERRO "):
                self.erro = ln[5:].strip()
            yield ln
        self.returncode = self.p.wait()

    def cancelar(self) -> None:
        import signal
        try:
            os.killpg(self.p.pid, signal.SIGTERM)
            self.p.wait(5)
        except Exception:  # noqa: BLE001
            try:
                os.killpg(self.p.pid, signal.SIGKILL)
            except Exception:  # noqa: BLE001
                pass


def _executar_padrao(cmd: list[str], opcoes: dict, stream: bool = False):
    if stream:
        return _Processo(cmd, (opcoes or {}).get("env"))
    r = subprocess.run(cmd, env={**os.environ, **((opcoes or {}).get("env") or {})}, capture_output=True, text=True, timeout=600)
    return r.returncode


def _falhou(saida) -> str | None:
    """Texto do erro se o processo (real ou de teste) falhou; None se deu certo."""
    if getattr(saida, "erro", ""):
        return saida.erro
    codigo = getattr(saida, "returncode", 0)
    if codigo not in (0, None):
        return f"o comando terminou com erro ({codigo})"
    if isinstance(saida, list):
        for ln in saida:
            if str(ln).startswith("ERRO "):
                return str(ln)[5:].strip()
    return None

class Loja:
    """Loja de apps Flathub + Debian."""

    def __init__(
        self,
        catalogo,
        executar: Callable[[list[str], dict], Any] | None = None,
        http_get: Callable[[str, int], bytes] | None = None,
        pasta_cache: str = _CACHE_DIR,
        sudo_ajudante: str = "/usr/local/bin/athena-instalar-pacote",
    ):
        self._catalogo = catalogo
        self._executar = executar or _executar_padrao
        self._http_get = http_get or _http_get_padrao
        self._sudo = sudo_ajudante
        self._cache = _CacheLoja(pasta_cache)
        self._tarefas: dict[str, dict] = {}
        self._tarefas_lock = threading.Lock()
        self._fila: deque = deque()
        self._fila_lock = threading.Lock()
        self._rodando_flatpak = 0
        self._fila_event = threading.Event()
        self._thread_fila: threading.Thread | None = None
        self._canceladas: set = set()

        # Inicia thread da fila
        self._thread_fila = threading.Thread(target=self._loop_fila, daemon=True)
        self._thread_fila.start()

    # ------------------------------------------------------------------
    # Flathub
    # ------------------------------------------------------------------

    def _verificar_flatpak(self) -> dict:
        if not shutil.which("flatpak"):
            return {"ok": False, "erro": "O Flatpak não está instalado", "instalar_flatpak": True}
        return {"ok": True}

    def buscar_flathub(self, texto: str) -> list[dict]:
        check = self._verificar_flatpak()
        if not check["ok"]:
            return [check]
        cache = self._cache.obter(f"flathub_search:{texto}", _CACHE_BUSCA_SEG)
        if cache is not None:
            return cache
        try:
            dados = self._http_get(
                "https://flathub.org/api/v2/search",
                timeout=15,
            )
            payload = json.loads(dados)
            resultados = []
            for app in payload.get("hits", []):
                aid = app.get("app_id", "")
                nome = app.get("name", aid)
                resultados.append({
                    "fonte": "flathub",
                    "id": aid,
                    "nome": nome,
                    "resumo": app.get("summary", ""),
                    "icone_url": app.get("icon_url", ""),
                    "desenvolvedor": app.get("developer_name", ""),
                    "verificado": app.get("verified", False),
                    "instalado": self._app_instalado_flathub(aid),
                    "atualizacao": None,
                })
            self._cache.guardar(f"flathub_search:{texto}", resultados)
            return resultados
        except Exception as e:
            logger.debug("Erro busca Flathub: %s", e)
            return []

    def detalhes_flathub(self, app_id: str) -> dict | None:
        cache = self._cache.obter(f"flathub_det:{app_id}", _CACHE_DETALHES_SEG)
        if cache is not None:
            return cache
        try:
            dados = self._http_get(
                f"https://flathub.org/api/v2/appstream/{app_id}",
                timeout=15,
            )
            payload = json.loads(dados)
            descricao = _html_para_texto(payload.get("description", ""))
            screenshots = []
            for s in payload.get("screenshots", [])[:8]:
                img_url = s.get("img", {}).get("url", "")
                if img_url:
                    screenshots.append(img_url)
            resultado = {
                "fonte": "flathub",
                "id": app_id,
                "nome": payload.get("name", app_id),
                "resumo": payload.get("summary", ""),
                "descricao": descricao,
                "icone_url": payload.get("icon", ""),
                "desenvolvedor": payload.get("developer_name", ""),
                "verificado": payload.get("verified", False),
                "instalado": self._app_instalado_flathub(app_id),
                "licenca": payload.get("project_license", ""),
                "site": payload.get("url", ""),
                "tamanho_download": payload.get("size", {}).get("download", 0),
                "versao": payload.get("version", ""),
                "data": payload.get("release_date", ""),
                "screenshots": screenshots,
            }
            self._cache.guardar(f"flathub_det:{app_id}", resultado)
            return resultado
        except Exception as e:
            logger.debug("Erro detalhes Flathub %s: %s", app_id, e)
            return None

    def vitrine_flathub(self) -> dict:
        cache = self._cache.obter("flathub_vitrine", _CACHE_VITRINE_SEG)
        if cache is not None:
            return cache
        try:
            pop = self._http_get("https://flathub.org/api/v2/collection/popular", timeout=15)
            recentes = self._http_get("https://flathub.org/api/v2/collection/recently-updated", timeout=15)
            pop_data = json.loads(pop)
            rec_data = json.loads(recentes)
            resultado = {
                "popular": self._normalizar_lista_flathub(pop_data.get("hits", [])[:24]),
                "recentes": self._normalizar_lista_flathub(rec_data.get("hits", [])[:24]),
            }
            self._cache.guardar("flathub_vitrine", resultado)
            return resultado
        except Exception as e:
            logger.debug("Erro vitrine Flathub: %s", e)
            return {"popular": [], "recentes": []}

    def _normalizar_lista_flathub(self, hits: list[dict]) -> list[dict]:
        return [
            {
                "fonte": "flathub",
                "id": a.get("app_id", ""),
                "nome": a.get("name", ""),
                "resumo": a.get("summary", ""),
                "icone_url": a.get("icon_url", ""),
                "desenvolvedor": a.get("developer_name", ""),
                "verificado": a.get("verified", False),
                "instalado": self._app_instalado_flathub(a.get("app_id", "")),
                "atualizacao": None,
            }
            for a in hits
        ]

    def _app_instalado_flathub(self, app_id: str) -> bool:
        if not shutil.which("flatpak"):
            return False
        try:
            r = subprocess.run(
                ["flatpak", "list", "--user", "--app", "--columns=application"],
                capture_output=True, text=True, timeout=10,
            )
            return app_id in r.stdout.splitlines()
        except Exception:
            return False

    def instalar_flathub(self, app_id: str) -> dict:
        check = self._verificar_flatpak()
        if not check["ok"]:
            return check
        tarefa = self._criar_tarefa("instalar", "flathub", app_id)
        self._enfileirar(tarefa)
        return {"ok": True, "tarefa": tarefa["id"]}

    def remover_flathub(self, app_id: str) -> dict:
        check = self._verificar_flatpak()
        if not check["ok"]:
            return check
        tarefa = self._criar_tarefa("remover", "flathub", app_id)
        self._enfileirar(tarefa)
        return {"ok": True, "tarefa": tarefa["id"]}

    def atualizar_flathub(self, app_id: str | None = None) -> dict:
        check = self._verificar_flatpak()
        if not check["ok"]:
            return check
        alvo = app_id or "todos"
        tarefa = self._criar_tarefa("atualizar", "flathub", alvo)
        self._enfileirar(tarefa)
        return {"ok": True, "tarefa": tarefa["id"]}

    def atualizacoes_flathub(self) -> list[dict]:
        if not shutil.which("flatpak"):
            return []
        try:
            r = subprocess.run(
                ["flatpak", "remote-ls", "--user", "--updates", "--columns=application,version"],
                capture_output=True, text=True, timeout=15,
            )
            resultado = []
            for linha in r.stdout.strip().splitlines():
                parts = linha.strip().split()
                if len(parts) >= 2:
                    resultado.append({"id": parts[0], "versao": parts[1]})
            return resultado
        except Exception:
            return []

    def preparar_flatpak(self) -> dict:
        """Instala flatpak via apt e adiciona remoto."""
        # Instala flatpak do Debian
        try:
            resultado = self._executar_apt("apt-instalar", "flatpak")
            if resultado.get("estado") == "erro":
                return resultado
        except Exception as e:
            return {"ok": False, "erro": str(e)}
        # Adiciona remoto
        try:
            subprocess.run(
                ["flatpak", "remote-add", "--user", "--if-not-exists",
                 "flathub", "https://dl.flathub.org/repo/flathub.flatpakrepo"],
                check=True, capture_output=True, timeout=30,
            )
        except Exception as e:
            return {"ok": False, "erro": f"Erro ao adicionar remoto: {e}"}
        return {"ok": True}

    # ------------------------------------------------------------------
    # Debian
    # ------------------------------------------------------------------

    def buscar_debian(self, texto: str, mostrar_terminal: bool = False) -> list[dict]:
        termos = texto.strip().split()
        if not termos:
            return []
        termo = " ".join(termos)
        resultados = []

        # Tenta apt-cache search
        if shutil.which("apt-cache"):
            try:
                # Busca por nome primeiro
                r1 = subprocess.run(
                    ["apt-cache", "search", "--names-only", termo],
                    capture_output=True, text=True, timeout=15,
                )
                linhas = r1.stdout.strip().splitlines()
                if len(linhas) < 5:
                    # Busca ampla
                    r2 = subprocess.run(
                        ["apt-cache", "search", termo],
                        capture_output=True, text=True, timeout=15,
                    )
                    linhas = r2.stdout.strip().splitlines()
                for linha in linhas[:40]:
                    parts = linha.split(" - ", 1)
                    if len(parts) == 2:
                        pkg, resumo = parts
                        if self._tem_desktop(pkg) or mostrar_terminal:
                            resultados.append({
                                "fonte": "debian",
                                "id": pkg.strip(),
                                "nome": pkg.strip(),
                                "resumo": resumo.strip(),
                                "versao": self._apt_policy(pkg.strip()).get("versao", ""),
                                "tamanho": 0,
                                "instalado": self._apt_policy(pkg.strip()).get("instalado", False),
                            })
            except Exception as e:
                logger.debug("Erro busca Debian: %s", e)
        return resultados[:40]

    def _tem_desktop(self, pacote: str) -> bool:
        """Verifica se pacote tem .desktop."""
        if shutil.which("apt-file"):
            try:
                r = subprocess.run(
                    ["apt-file", "search", "-l", f"/usr/share/applications/{pacote}.desktop"],
                    capture_output=True, text=True, timeout=10,
                )
                if r.stdout.strip():
                    return True
            except Exception:
                pass
        # Verifica por seção
        try:
            r = subprocess.run(
                ["apt-cache", "show", pacote],
                capture_output=True, text=True, timeout=10,
            )
            secao = ""
            for linha in r.stdout.splitlines():
                if linha.startswith("Section:"):
                    secao = linha.split(":", 1)[1].strip().lower()
            secoes_ui = ["x11", "gnome", "kde", "graphics", "games", "sound", "video", "web", "net", "editors", "education"]
            return any(secao.startswith(s) for s in secoes_ui)
        except Exception:
            return False

    def _apt_policy(self, pacote: str) -> dict:
        try:
            r = subprocess.run(
                ["apt-cache", "policy", pacote],
                capture_output=True, text=True, timeout=10,
            )
            instalado = "installed" in r.stdout
            versao = ""
            for linha in r.stdout.splitlines():
                linha = linha.strip()
                if linha and not linha.startswith(pacote) and ":" in linha:
                    parts = linha.split(":")
                    if len(parts) >= 2:
                        versao = parts[1].strip()
                        if versao and "(installed)" not in linha:
                            continue
            return {"versao": versao, "instalado": instalado}
        except Exception:
            return {"versao": "", "instalado": False}

    def detalhes_debian(self, pacote: str) -> dict | None:
        try:
            r = subprocess.run(
                ["apt-cache", "show", pacote],
                capture_output=True, text=True, timeout=10,
            )
            policy = self._apt_policy(pacote)
            desc = ""
            desc_long = ""
            for linha in r.stdout.splitlines():
                if linha.startswith("Description:"):
                    desc = linha.split(":", 1)[1].strip()
                if linha.startswith(" ") and desc:
                    desc_long += linha.strip() + " "
            return {
                "fonte": "debian",
                "id": pacote,
                "nome": pacote,
                "resumo": desc,
                "descricao": desc_long.strip(),
                "versao": policy.get("versao", ""),
                "tamanho": 0,
                "instalado": policy.get("instalado", False),
            }
        except Exception:
            return None

    def instalar_debian(self, pacote: str) -> dict:
        tarefa = self._criar_tarefa("instalar", "debian", pacote)
        self._enfileirar(tarefa)
        return {"ok": True, "tarefa": tarefa["id"]}

    def remover_debian(self, pacote: str) -> dict:
        # Verifica pacotes protegidos
        protegidos = self._ler_protegidos()
        for prot in protegidos:
            if fnmatch.fnmatch(pacote, prot):
                return {"ok": False, "erro": f"Pacote protegido: {pacote}"}
        # Simula remoção
        try:
            r = subprocess.run(
                ["apt-get", "-s", "remove", pacote],
                capture_output=True, text=True, timeout=15,
            )
            saida = r.stdout + r.stderr
            for prot in protegidos:
                if prot in saida and "remover" in saida.lower():
                    return {"ok": False, "erro": f"Remoção afetaria pacote protegido: {prot}"}
        except Exception:
            pass
        tarefa = self._criar_tarefa("remover", "debian", pacote)
        self._enfileirar(tarefa)
        return {"ok": True, "tarefa": tarefa["id"]}

    def _ler_protegidos(self) -> list[str]:
        caminho = "/usr/share/athena-os/pacotes-protegidos.list"
        if not os.path.isfile(caminho):
            return []
        try:
            with open(caminho, "r") as f:
                return [l.strip() for l in f if l.strip() and not l.startswith("#")]
        except Exception:
            return []

    def _executar_apt(self, subcomando: str, pacote: str) -> dict:
        cmd = ["sudo", "-n", self._sudo, subcomando, pacote]
        saida = []
        try:
            proc = self._executar(cmd, {}, stream=True)
            for linha in proc:
                saida.append(linha)
        except Exception as e:  # noqa: BLE001
            return {"estado": "erro", "texto": str(e)}
        falha = _falhou(proc) or _falhou(saida)
        if falha:
            return {"estado": "erro", "texto": falha}
        return {"estado": "ok", "texto": "\n".join(saida)}

    # ------------------------------------------------------------------
    # Tarefas
    # ------------------------------------------------------------------

    def _criar_tarefa(self, tipo: str, fonte: str, app: str) -> dict:
        tid = datetime.now(timezone.utc).strftime("%Y%m%d%H%M%S") + "-" + str(id(app))[-6:]
        return {
            "id": tid,
            "tipo": tipo,
            "fonte": fonte,
            "app": app,
            "estado": "fila",
            "progresso": 0,
            "texto": "Na fila...",
            "inicio": time.time(),
            "fim": None,
        }

    def _enfileirar(self, tarefa: dict):
        with self._tarefas_lock:
            self._tarefas[tarefa["id"]] = tarefa
        if tarefa["fonte"] == "debian":
            # apt: uma por vez
            with self._fila_lock:
                self._fila.append(tarefa)
        else:
            # flatpak: até 2 em paralelo
            with self._fila_lock:
                self._fila.append(tarefa)
        self._fila_event.set()
        self._publicar_loja(tarefa)

    def _loop_fila(self):
        while True:
            self._fila_event.wait(timeout=0.5)
            self._fila_event.clear()
            with self._fila_lock:
                fila = list(self._fila)
            for tarefa in fila:
                if tarefa["id"] in self._canceladas:
                    continue
                if tarefa["fonte"] == "debian":
                    if self._rodando_flatpak > 0:
                        continue
                    self._executar_tarefa(tarefa)
                else:
                    if self._rodando_flatpak >= 2:
                        continue
                    self._executar_tarefa(tarefa)

    def _executar_tarefa(self, tarefa: dict):
        tid = tarefa["id"]
        with self._tarefas_lock:
            self._tarefas[tid]["estado"] = "rodando"

        if tarefa["id"] in self._canceladas:
            self._finalizar_tarefa(tid, "cancelada")
            return

        try:
            if tarefa["fonte"] == "flathub":
                self._executar_flathub(tarefa)
            elif tarefa["fonte"] == "debian":
                self._executar_debian(tarefa)
        except Exception as e:
            logger.exception("Erro tarefa %s", tid)
            self._finalizar_tarefa(tid, "erro", str(e))

    def _executar_flathub(self, tarefa: dict):
        tid = tarefa["id"]
        app_id = tarefa["app"]
        tipo = tarefa["tipo"]
        self._rodando_flatpak += 1
        try:
            if tipo == "instalar":
                cmd = ["flatpak", "install", "--user", "--noninteractive", "-y", "flathub", app_id]
            elif tipo == "remover":
                cmd = ["flatpak", "uninstall", "--user", "-y", app_id]
            elif tipo == "atualizar":
                if app_id == "todos":
                    cmd = ["flatpak", "update", "--user", "-y"]
                else:
                    cmd = ["flatpak", "update", "--user", "-y", app_id]
            else:
                cmd = []

            if cmd:
                self._atualizar_tarefa(tid, progresso=10, texto=f"Executando flatpak {' '.join(cmd[2:])}")
                if tipo == "instalar":
                    # o remoto do Flathub precisa existir na instalação do usuário
                    self._executar(["flatpak", "remote-add", "--user", "--if-not-exists", "flathub",
                                    "https://dl.flathub.org/repo/flathub.flatpakrepo"], {})
                linhas = self._executar(cmd, {}, stream=True)
                guardadas = []
                for linha in linhas:
                    guardadas.append(linha)
                    pct = _extrair_porcentagem(linha)
                    if pct:
                        self._atualizar_tarefa(tid, progresso=pct, texto=linha.strip()[:200])
                falha = _falhou(linhas) or _falhou(guardadas)
                if falha:
                    self._finalizar_tarefa(tid, "erro", falha[:200])
                else:
                    self._finalizar_tarefa(tid, "ok", "Concluído")
            else:
                self._finalizar_tarefa(tid, "erro", "Tipo de tarefa desconhecido")
        finally:
            self._rodando_flatpak = max(0, self._rodando_flatpak - 1)

    def _executar_debian(self, tarefa: dict):
        tid = tarefa["id"]
        pacote = tarefa["app"]
        tipo = tarefa["tipo"]
        try:
            if tipo == "instalar":
                subcmd = "apt-instalar"
            elif tipo == "remover":
                subcmd = "apt-remover"
            else:
                self._finalizar_tarefa(tid, "erro", "Tipo desconhecido")
                return
            cmd = ["sudo", "-n", self._sudo, subcmd, pacote]
            self._atualizar_tarefa(tid, progresso=5, texto="Executando...")
            linhas = self._executar(cmd, {}, stream=True)
            guardadas = []
            for linha in linhas:
                guardadas.append(linha)
                m = re.match(r"PASSO\s+(\d+)\s*(.*)", linha)
                if m:
                    pct = min(95, int(m.group(1)))
                    self._atualizar_tarefa(tid, progresso=pct, texto=(m.group(2) or linha).strip()[:200])
            falha = _falhou(linhas) or _falhou(guardadas)
            if falha:
                self._finalizar_tarefa(tid, "erro", falha[:200])
            else:
                self._finalizar_tarefa(tid, "ok", "Concluído")
        except Exception as e:
            self._finalizar_tarefa(tid, "erro", str(e))

    def _atualizar_tarefa(self, tid: str, **kwargs):
        with self._tarefas_lock:
            if tid in self._tarefas:
                self._tarefas[tid].update(kwargs)
        self._publicar_loja({"tarefa": self._tarefas.get(tid)})

    def _finalizar_tarefa(self, tid: str, estado: str, texto: str = ""):
        with self._tarefas_lock:
            if tid in self._tarefas:
                self._tarefas[tid].update({"estado": estado, "texto": texto, "fim": time.time()})
        self._publicar_loja({"tarefa": self._tarefas.get(tid)})

    def cancelar(self, tarefa_id: str) -> dict:
        with self._tarefas_lock:
            tarefa = self._tarefas.get(tarefa_id)
        if not tarefa:
            return {"ok": False, "erro": "Tarefa não encontrada"}
        if tarefa["estado"] == "rodando" and tarefa["fonte"] == "debian":
            return {"ok": False, "erro": "Tarefas do apt não podem ser canceladas"}
        self._canceladas.add(tarefa_id)
        with self._tarefas_lock:
            self._tarefas[tarefa_id]["estado"] = "cancelada"
        self._publicar_loja({"tarefa": self._tarefas.get(tarefa_id)})
        return {"ok": True}

    def tarefas(self, limite_minutos: int = 10) -> list[dict]:
        agora = time.time()
        resultado = []
        with self._tarefas_lock:
            for t in self._tarefas.values():
                if t["fim"] and agora - t["fim"] > limite_minutos * 60:
                    continue
                resultado.append(dict(t))
        return resultado

    def _publicar_loja(self, evento: dict):
        try:
            self._catalogo._assinaturas.publicar({"tipo": "loja", **evento})
        except Exception:
            pass

    def imagem_caminho(self, hash_img: str) -> str | None:
        return self._cache.caminho_imagem(hash_img)

    def imagem_guardar(self, hash_img: str, dados: bytes):
        self._cache.guardar_imagem(hash_img, dados)


def _extrair_porcentagem(texto: str) -> int | None:
    m = re.search(r"(\d+)%", texto)
    if m:
        return int(m.group(1))
    return None
