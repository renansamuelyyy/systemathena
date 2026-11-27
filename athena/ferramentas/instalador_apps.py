"""
ferramentas/instalador_apps.py
Instala e remove apps baixados: AppImage, compactados (tar.*, zip),
.deb e .flatpakref.
"""

from __future__ import annotations

import io
import json
import logging
import os
import re
import shutil
import subprocess
import tarfile
import threading
import time
import zipfile
from collections import deque
from datetime import datetime, timezone
from pathlib import Path
from typing import Any, Callable, Optional

logger = logging.getLogger("athena.apps")

_PASTA_APPS = os.path.expanduser("~/Aplicativos")
_MAX_TAMANHO = 4 * 1024**3  # 4 GiB
_MAX_EXTRAIDO = 8 * 1024**3
_MAX_ARQUIVOS = 200_000


def _slug(texto: str) -> str:
    """Nome seguro para pasta/arquivo: minúsculas, sem acento, só [a-z0-9-] (revisão: a função era usada e não existia)."""
    import unicodedata
    t = unicodedata.normalize("NFKD", str(texto or "")).encode("ascii", "ignore").decode().lower()
    t = re.sub(r"[^a-z0-9]+", "-", t).strip("-")
    return (t or "app")[:60]


def _detectar_tipo_magic(caminho: str) -> str | None:
    """Detecta tipo pela assinatura do arquivo."""
    try:
        with open(caminho, "rb") as f:
            magic = f.read(512)
    except OSError:
        return None

    # Assinaturas reais (revisão: as anteriores comparavam pedaços de tamanhos diferentes e nunca casavam).
    if magic[:4] == b"\x7fELF" and magic[8:11] == b"AI\x02":       # AppImage tipo 2 (ELF com "AI\x02" no byte 8)
        return "appimage"
    if magic[:21] == b"!<arch>\ndebian-binary":
        return "deb"
    if magic[:4] == b"PK\x03\x04":
        return "zip"
    if magic[:2] == b"\x1f\x8b":                                    # gzip
        return "tar.gz"
    if magic[:3] == b"BZh":                                          # bzip2
        return "tar.bz2"
    if magic[:4] == b"\x28\xb5\x2f\xfd":                             # zstd
        return "tar.zst"
    if magic[:6] == b"\xfd7zXZ\x00":                                 # xz
        return "tar.xz"
    if len(magic) >= 262 and magic[257:262] == b"ustar":             # tar sem compressão
        return "tar"
    # flatpakref: texto INI
    try:
        with open(caminho, "r", encoding="utf-8", errors="replace") as f:
            inicio = f.read(256)
        if "[Flatpak Ref]" in inicio:
            return "flatpakref"
    except Exception:
        pass
    return None


def _detectar_extensao(caminho: str) -> str | None:
    nome = os.path.basename(caminho).lower()
    if nome.endswith(".appimage"):
        return "appimage"
    if nome.endswith(".deb"):
        return "deb"
    if nome.endswith(".flatpakref"):
        return "flatpakref"
    if nome.endswith(".zip"):
        return "zip"
    for ext in (".tar.xz", ".tar.gz", ".tgz", ".tar.bz2", ".tar.zst", ".tar"):
        if nome.endswith(ext):
            return {".tgz": "tar.gz"}.get(ext, ext[1:])     # mesmo nome de tipo da assinatura (sem o ponto)
    return None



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

class InstaladorApps:
    """Instala e remove apps baixados."""

    def __init__(
        self,
        catalogo,
        executar: Callable[[list[str], dict], int] | None = None,
        pasta_apps: str = _PASTA_APPS,
        sudo_ajudante: str = "/usr/local/bin/athena-instalar-pacote",
    ):
        self._catalogo = catalogo
        self._executar = executar or _executar_padrao
        self._pasta_apps = pasta_apps
        self._sudo = sudo_ajudante
        self._jobs: dict[str, dict] = {}
        self._jobs_lock = threading.Lock()
        self._jobs_ativos: dict[str, str] = {}  # caminho -> job_id
        self._jobs_ativos_lock = threading.Lock()
        os.makedirs(self._pasta_apps, exist_ok=True)

    def detectar(self, caminho: str) -> dict[str, Any]:
        caminho = os.path.realpath(caminho)
        pasta_usuario = os.path.realpath(os.path.expanduser("~"))
        if not caminho.startswith(pasta_usuario + os.sep) and caminho != pasta_usuario:
            return {"tipo": None, "nome_sugerido": None, "tamanho": 0, "erro": "Arquivo fora da pasta pessoal"}

        if not os.path.isfile(caminho):
            return {"tipo": None, "nome_sugerido": None, "tamanho": 0, "erro": "Arquivo não encontrado"}

        tamanho = os.path.getsize(caminho)
        if tamanho > _MAX_TAMANHO:
            return {"tipo": None, "nome_sugerido": None, "tamanho": tamanho, "erro": "Arquivo acima de 4 GiB"}

        tipo = _detectar_tipo_magic(caminho) or _detectar_extensao(caminho)
        nome = os.path.basename(caminho)
        nome_sugerido = nome
        if tipo and tipo != "appimage":
            # Remove extensão
            for ext in (".tar.xz", ".tar.gz", ".tar.bz2", ".tar.zst", ".tar", ".zip", ".deb", ".flatpakref"):
                if nome.lower().endswith(ext):
                    nome_sugerido = nome[: -len(ext)]
                    break

        return {"tipo": tipo, "nome_sugerido": nome_sugerido, "tamanho": tamanho}

    # arquivos que já viraram app: não voltam para a lista de "baixados para instalar" (o arquivo continua em Downloads)
    @property
    def _ARQ_INSTALADOS(self) -> str:   # calculado na hora (o HOME dos testes muda depois do import)
        return os.path.expanduser("~/.local/share/athena/instalados-de-arquivo.json")

    def _ler_instalados(self) -> dict:
        try:
            with open(self._ARQ_INSTALADOS, encoding="utf-8") as fh:
                d = json.load(fh)
            return d if isinstance(d, dict) else {}
        except (OSError, ValueError):
            return {}

    @staticmethod
    def _marca_arquivo(caminho: str) -> list | None:
        try:
            st = os.stat(caminho)
            return [st.st_size, int(st.st_mtime)]
        except OSError:
            return None

    def _lembrar_instalado(self, caminho: str) -> None:
        marca = self._marca_arquivo(caminho)
        if marca is None:
            return
        d = self._ler_instalados()
        d[os.path.realpath(caminho)] = marca
        if len(d) > 300:                       # só os mais recentes importam
            d = dict(list(d.items())[-300:])
        try:
            os.makedirs(os.path.dirname(self._ARQ_INSTALADOS), exist_ok=True)
            tmp = self._ARQ_INSTALADOS + ".tmp"
            with open(tmp, "w", encoding="utf-8") as fh:
                json.dump(d, fh)
            os.replace(tmp, self._ARQ_INSTALADOS)
        except OSError:
            logger.warning("não consegui guardar a lista de arquivos instalados")

    def arquivos_instalaveis(self) -> list[dict]:
        pastas = [
            os.path.expanduser("~/Downloads"),
            os.path.expanduser("~/Transferências"),
            os.path.expanduser("~/Área de Trabalho"),
            os.path.expanduser("~/Desktop"),
        ]
        resultados = []
        ja = self._ler_instalados()
        for pasta in pastas:
            if not os.path.isdir(pasta):
                continue
            try:
                arquivos = os.listdir(pasta)
            except OSError:
                continue
            for arq in arquivos:
                caminho = os.path.join(pasta, arq)
                if not os.path.isfile(caminho):
                    continue
                if ja.get(os.path.realpath(caminho)) == self._marca_arquivo(caminho):
                    continue          # este mesmo arquivo já foi instalado
                info = self.detectar(caminho)
                if info.get("tipo"):
                    info["caminho"] = caminho
                    resultados.append(info)
        # Ordena do mais recente para o mais antigo
        resultados.sort(key=lambda x: os.path.getmtime(x["caminho"]), reverse=True)
        return resultados

    def instalar(self, caminho: str) -> str:
        """Inicia instalação e devolve o job_id."""
        info = self.detectar(caminho)
        if not info.get("tipo"):
            raise ValueError(info.get("erro", "Arquivo não reconhecido"))

        with self._jobs_ativos_lock:
            if caminho in self._jobs_ativos:
                return self._jobs_ativos[caminho]

        job_id = datetime.now(timezone.utc).strftime("%Y%m%d%H%M%S") + "-" + str(id(caminho))[-6:]
        job = {
            "id": job_id,
            "estado": "rodando",
            "progresso": 0,
            "texto": "Iniciando...",
            "app_id": None,
            "tipo": info["tipo"],
            "caminho": caminho,
            "inicio": time.time(),
            "fim": None,
        }

        with self._jobs_lock:
            self._jobs[job_id] = job
        with self._jobs_ativos_lock:
            self._jobs_ativos[caminho] = job_id

        thread = threading.Thread(target=self._executar_instalacao, args=(job_id, caminho, info), daemon=True)
        thread.start()
        return job_id

    def job(self, job_id: str) -> dict | None:
        with self._jobs_lock:
            job = self._jobs.get(job_id)
            return dict(job) if job else None

    def remover(self, app_id: str) -> dict:
        app = self._catalogo.apps.get(app_id)
        if not app:
            return {"ok": False, "erro": "App não encontrado"}
        origem = app.get("origem", "")
        if origem not in ("appimage", "baixado", "flatpak"):
            return {"ok": False, "erro": "App não pode ser removido"}

        try:
            if origem == "appimage":
                self._remover_appimage(app)
            elif origem == "baixado":
                self._remover_baixado(app)
            elif origem == "flatpak":
                self._remover_flatpak(app)
            return {"ok": True}
        except Exception as e:
            logger.exception("Erro ao remover %s", app_id)
            return {"ok": False, "erro": str(e)}

    def _remover_appimage(self, app: dict):
        """Apaga o AppImage (só se estiver em ~/Aplicativos), o .desktop e o ícone copiado."""
        apps_real = os.path.realpath(self._pasta_apps)
        arquivo = app.get("_x_athena_arquivo")
        if arquivo:
            real = os.path.realpath(arquivo)
            if real.startswith(apps_real + os.sep) and os.path.isfile(real):
                os.remove(real)
        desktop = app.get("_path")
        if desktop and os.path.isfile(desktop):
            os.remove(desktop)
        icone = app.get("_icone_nome") or ""
        if icone.startswith("appimage-") and "/" not in icone:
            for sub in ("256x256/apps", "scalable/apps"):
                for ext in (".png", ".svg"):
                    p = os.path.join(os.path.expanduser("~/.local/share/icons/hicolor"), sub, icone + ext)
                    if os.path.isfile(p):
                        os.remove(p)

    def _remover_baixado(self, app: dict):
        desktop = app.get("_path")
        if desktop and os.path.isfile(desktop):
            os.remove(desktop)
        # Remove pasta indicada em X-Athena-Pasta
        x_pasta = app.get("_x_athena_pasta")
        if x_pasta:
            x_pasta_real = os.path.realpath(x_pasta)
            apps_real = os.path.realpath(self._pasta_apps)
            if x_pasta_real.startswith(apps_real + os.sep):
                shutil.rmtree(x_pasta_real, ignore_errors=True)

    def _remover_flatpak(self, app: dict):
        fp_id = app.get("_flatpak_id")
        if fp_id and self._executar:
            self._executar(["flatpak", "uninstall", "--user", "-y", fp_id], {})

    def _buscar_desktop_por_exec(self, exec_nome: str) -> str | None:
        pasta = os.path.join(os.path.expanduser("~"), ".local", "share", "applications")
        if not os.path.isdir(pasta):
            return None
        for arq in os.listdir(pasta):
            if arq.endswith(".desktop") and exec_nome in arq.lower():
                return os.path.join(pasta, arq)
        return None

    def _atualizar_job(self, job_id: str, **kwargs):
        with self._jobs_lock:
            job = self._jobs.get(job_id)
            if job:
                job.update(kwargs)

    def _publicar(self, evento: dict):
        try:
            self._catalogo._assinaturas.publicar({"tipo": "instalacao", **evento})
        except Exception:
            pass

    def _executar_instalacao(self, job_id: str, caminho: str, info: dict):
        tipo = info["tipo"]
        try:
            if tipo == "appimage":
                self._instalar_appimage(job_id, caminho)
            elif tipo in ("tar.xz", "tar.gz", "tar.bz2", "tar.zst", "tar", "zip"):
                self._instalar_compactado(job_id, caminho, tipo)
            elif tipo == "deb":
                self._instalar_deb(job_id, caminho)
            elif tipo == "flatpakref":
                self._instalar_flatpakref(job_id, caminho)
            else:
                self._atualizar_job(job_id, estado="erro", texto=f"Tipo não suportado: {tipo}")
        except Exception as e:
            logger.exception("Erro instalando %s", caminho)
            amigavel = str(e) if isinstance(e, ValueError) else "Não consegui instalar este arquivo"
            self._atualizar_job(job_id, estado="erro", texto=amigavel)
        finally:
            self._atualizar_job(job_id, fim=time.time())
            if (self.job(job_id) or {}).get("estado") == "ok":
                self._lembrar_instalado(caminho)
            with self._jobs_ativos_lock:
                self._jobs_ativos.pop(caminho, None)

    # ------------------------------------------------------------------
    # AppImage
    # ------------------------------------------------------------------

    def _instalar_appimage(self, job_id: str, caminho: str):
        info = self.detectar(caminho)
        nome = _slug(info["nome_sugerido"] or os.path.basename(caminho))
        nome = re.sub(r"[^a-z0-9_-]", "-", nome.lower()).strip("-") or "app"
        nome_arquivo = f"{nome}.AppImage"
        destino = os.path.join(self._pasta_apps, nome_arquivo)

        self._atualizar_job(job_id, progresso=10, texto="Copiando AppImage...")
        shutil.copy2(caminho, destino)
        os.chmod(destino, 0o755)

        self._atualizar_job(job_id, progresso=30, texto="Extraindo metadados...")
        desktop_path, icone_path = self._extrair_appimage_meta(destino)

        if not desktop_path:
            self._atualizar_job(job_id, estado="erro", texto="Não foi possível extrair o .desktop do AppImage")
            os.remove(destino)
            return

        # Escreve .desktop
        self._atualizar_job(job_id, progresso=60, texto="Criando entrada no menu...")
        desktop_conteudo = self._criar_desktop_appimage(desktop_path, destino, nome)
        desktop_dest = os.path.join(os.path.expanduser("~/.local/share/applications"), f"appimage-{nome}.desktop")
        with open(desktop_dest, "w", encoding="utf-8") as f:
            f.write(desktop_conteudo)

        # Ícone
        if icone_path and os.path.isfile(icone_path):
            pasta_icone = os.path.join(os.path.expanduser("~/.local/share/icons/hicolor"), "256x256", "apps")
            os.makedirs(pasta_icone, exist_ok=True)
            ext = os.path.splitext(icone_path)[1].lower()
            icone_dest = os.path.join(pasta_icone, f"appimage-{nome}{ext}")
            shutil.copy2(icone_path, icone_dest)

        app_id = f"appimage-{nome}.desktop"
        self._atualizar_job(job_id, estado="ok", progresso=100, texto="AppImage instalado", app_id=app_id)
        self._publicar({"job": job_id, "app_id": app_id})

    def _extrair_appimage_meta(self, caminho: str) -> tuple[str | None, str | None]:
        """Extrai .desktop e ícone de um AppImage."""
        tmp = os.path.join(self._pasta_apps, f".tmp-extract-{os.getpid()}")
        os.makedirs(tmp, exist_ok=True)
        desktop = None
        icone = None
        try:
            # Tenta unsquashfs
            if shutil.which("unsquashfs"):
                # Lê offset do squashfs no ELF
                try:
                    with open(caminho, "rb") as f:
                        header = f.read(4096)
                    # Procura pela tabela de seções ELF
                    if len(header) >= 52:
                        e_shoff = struct.unpack_from("<Q", header, 40)[0]
                        e_shentsize = struct.unpack_from("<H", header, 54)[0]
                        e_shnum = struct.unpack_from("<H", header, 60)[0]
                        offset = e_shoff + e_shentsize * e_shnum
                        self._executar_cmd(["unsquashfs", "-o", str(offset), "-f", "-d", tmp, caminho], {})
                except Exception:
                    pass
            # Reserva: --appimage-extract
            if not desktop:
                env = os.environ.copy()
                env["HOME"] = tmp
                try:
                    self._executar_cmd([caminho, "--appimage-extract", "*.desktop"], {"env": env, "timeout": 60})
                except Exception:
                    pass
                try:
                    self._executar_cmd([caminho, "--appimage-extract", ".DirIcon"], {"env": env, "timeout": 60})
                except Exception:
                    pass

            squash_dir = os.path.join(tmp, "squashfs-root")
            if os.path.isdir(squash_dir):
                for raiz, dirs, files in os.walk(squash_dir):
                    for fn in files:
                        if fn.endswith(".desktop") and not desktop:
                            desktop = os.path.join(raiz, fn)
                        if fn in (".DirIcon",) and not icone:
                            icone = os.path.join(raiz, fn)
                        if fn.lower().endswith((".png", ".svg", ".xpm")) and not icone:
                            icone = os.path.join(raiz, fn)

            # Procura em tmp também
            if not desktop:
                for raiz, dirs, files in os.walk(tmp):
                    for fn in files:
                        if fn.endswith(".desktop"):
                            desktop = os.path.join(raiz, fn)
                            break
        finally:
            shutil.rmtree(tmp, ignore_errors=True)

        return desktop, icone

    def _criar_desktop_appimage(self, desktop_src: str, appimage_path: str, nome: str) -> str:
        try:
            with open(desktop_src, "r", encoding="utf-8", errors="replace") as f:
                original = f.read()
        except Exception:
            original = ""
        linhas = original.splitlines()
        saida = []
        for linha in linhas:
            if linha.startswith("Exec="):
                saida.append(f"Exec={appimage_path}")
            elif linha.startswith("Icon="):
                saida.append(f"Icon=appimage-{nome}")
            elif linha.startswith("Name="):
                saida.append(linha)
            elif linha.startswith("["):
                saida.append(linha)
            elif linha.startswith("#") or not linha.strip():
                saida.append(linha)
            else:
                saida.append(linha)
        # As marcas vão DENTRO do grupo [Desktop Entry] (revisão: antes ficavam acima dele e eram ignoradas).
        pos = next((i + 1 for i, l in enumerate(saida) if l.strip() == "[Desktop Entry]"), None)
        if pos is None:
            saida.insert(0, "[Desktop Entry]")
            pos = 1
        saida[pos:pos] = ["X-Athena-Origem=appimage", f"X-Athena-Arquivo={appimage_path}"]
        return "\n".join(saida) + "\n"

    # ------------------------------------------------------------------
    # Compactados (tar.*, zip)
    # ------------------------------------------------------------------

    def _instalar_compactado(self, job_id: str, caminho: str, tipo: str):
        info = self.detectar(caminho)
        nome = _slug(info["nome_sugerido"] or os.path.basename(caminho))
        nome = re.sub(r"[^a-z0-9_-]", "-", nome.lower()).strip("-") or "app"
        pasta_dest = os.path.join(self._pasta_apps, nome)

        self._atualizar_job(job_id, progresso=10, texto="Extraindo arquivos...")

        if tipo == "zip":
            self._extrair_zip_seguro(caminho, pasta_dest)
        else:
            self._extrair_tar_seguro(caminho, pasta_dest, tipo)

        self._atualizar_job(job_id, progresso=50, texto="Identificando app...")

        # 1. Tor Browser
        torbrowser = self._detectar_torbrowser(pasta_dest)
        if torbrowser:
            self._instalar_torbrowser(job_id, torbrowser, pasta_dest)
            return

        # 2. .desktop dentro do pacote
        desktop_encontrado = self._buscar_desktop_no_pacote(pasta_dest)
        if desktop_encontrado:
            self._instalar_de_compactado(job_id, pasta_dest, desktop_encontrado, nome)
            return

        # 3. Executável ELF ou script
        executavel = self._buscar_executavel(pasta_dest, nome)
        if executavel:
            self._instalar_executavel(job_id, pasta_dest, executavel, nome)
            return

        # 4. Falhou
        shutil.rmtree(pasta_dest, ignore_errors=True)
        self._atualizar_job(job_id, estado="erro", texto="Não encontrei o programa dentro do arquivo")

    def _extrair_tar_seguro(self, caminho: str, destino: str, tipo: str):
        os.makedirs(destino, exist_ok=True)
        temporario = None
        if tipo == "tar.zst":
            # O tarfile do Python 3.13 não abre zstd: descompacta com o zstd do sistema para um .tar temporário.
            if not shutil.which("zstd"):
                raise ValueError("Para abrir .tar.zst é preciso o programa zstd")
            temporario = os.path.join(destino, ".athena-tmp.tar")
            subprocess.run(["zstd", "-d", "-q", "-f", "-o", temporario, caminho], check=True, timeout=600)
            caminho, tipo = temporario, "tar"
        modo = "r:" if tipo == "tar" else "r:" + tipo.replace("tar.", "")
        try:
            with tarfile.open(caminho, modo) as tf:
                # Limites antes de extrair (valem também no caminho com filter="data").
                membros = tf.getmembers()
                if len(membros) > _MAX_ARQUIVOS:
                    raise ValueError("Muitos arquivos no pacote")
                if sum(m.size for m in membros if m.isfile()) > _MAX_EXTRAIDO:
                    raise ValueError("Pacote grande demais depois de extraído")
                if hasattr(tarfile, "data_filter"):
                    # Python 3.12+: bloqueia caminhos absolutos, "..", links para fora, dispositivos e setuid.
                    tf.extractall(destino, members=membros, filter="data")
                else:
                    self._extrair_tar_manual(tf, destino)
        finally:
            if temporario and os.path.exists(temporario):
                os.remove(temporario)

    def _extrair_tar_manual(self, tf: tarfile.TarFile, destino: str):
        destino_real = os.path.realpath(destino)
        contagem = 0
        tamanho_total = 0
        for membro in tf:
            contagem += 1
            if contagem > _MAX_ARQUIVOS:
                raise ValueError("Muitos arquivos no pacote")
            tamanho_total += getattr(membro, "size", 0)
            if tamanho_total > _MAX_EXTRAIDO:
                raise ValueError("Pacote muito grande")
            # Caminho seguro
            nome_membro = membro.name
            if nome_membro.startswith("/") or ".." in nome_membro.split("/"):
                continue
            caminho_final = os.path.realpath(os.path.join(destino, nome_membro))
            if not caminho_final.startswith(destino_real + os.sep) and caminho_final != destino_real:
                continue
            # Sem links para fora
            if membro.issym() or membro.islnk():
                alvo = membro.linkname
                if alvo.startswith("/") or ".." in alvo.split("/"):
                    continue
                alvo_real = os.path.realpath(os.path.join(destino, alvo))
                if not alvo_real.startswith(destino_real + os.sep):
                    continue
            tf.extract(membro, destino, set_attrs=False)
            # Remove setuid/setgid
            if membro.isfile() and os.path.isfile(caminho_final):
                st = os.stat(caminho_final)
                os.chmod(caminho_final, st.st_mode & ~(0o7000))

    def _extrair_zip_seguro(self, caminho: str, destino: str):
        os.makedirs(destino, exist_ok=True)
        destino_real = os.path.realpath(destino)
        contagem = 0
        with zipfile.ZipFile(caminho, "r") as zf:
            for info in zf.infolist():
                contagem += 1
                if contagem > _MAX_ARQUIVOS:
                    raise ValueError("Muitos arquivos")
                nome = info.filename
                if nome.startswith("/") or ".." in nome.split("/"):
                    continue
                caminho_final = os.path.realpath(os.path.join(destino, nome))
                if not caminho_final.startswith(destino_real + os.sep):
                    continue
                zf.extract(info, destino)
                if os.path.isfile(caminho_final):
                    st = os.stat(caminho_final)
                    os.chmod(caminho_final, st.st_mode & ~(0o7000))

    def _detectar_torbrowser(self, pasta: str) -> dict | None:
        for raiz, dirs, files in os.walk(pasta):
            for fn in files:
                if fn == "start-tor-browser":
                    browser_dir = raiz
                    # Acha o ícone
                    icone = None
                    for r2, d2, f2 in os.walk(os.path.join(raiz, "..")):
                        for f in f2:
                            if f.startswith("default") and f.lower().endswith(".png"):
                                candidato = os.path.join(r2, f)
                                if not icone or os.path.getsize(candidato) > os.path.getsize(icone):
                                    icone = candidato
                    return {"pasta": os.path.dirname(browser_dir), "icone": icone}
        return None

    def _instalar_torbrowser(self, job_id: str, tb: dict, pasta_origem: str):
        pasta_browser = tb["pasta"]
        nome = _slug("tor-browser")
        desktop_path = os.path.join(pasta_browser, "Browser", "start-tor-browser")

        self._atualizar_job(job_id, progresso=70, texto="Configurando Tor Browser...")
        desktop_dest = os.path.join(os.path.expanduser("~/.local/share/applications"), "athena-torbrowser.desktop")
        icone = tb.get("icone", "")
        desktop_conteudo = f"""[Desktop Entry]
Name=Tor Browser
Exec="{desktop_path}" --detach %u
Icon={icone}
Terminal=false
Type=Application
StartupWMClass=Tor Browser
Categories=Network;WebBrowser;Security;
X-Athena-Origem=baixado
X-Athena-Pasta={pasta_origem}
"""
        with open(desktop_dest, "w", encoding="utf-8") as f:
            f.write(desktop_conteudo)
        self._atualizar_job(job_id, estado="ok", progresso=100, texto="Tor Browser instalado", app_id="athena-torbrowser.desktop")
        self._publicar({"job": job_id, "app_id": "athena-torbrowser.desktop"})

    def _buscar_desktop_no_pacote(self, pasta: str) -> str | None:
        for raiz, dirs, files in os.walk(pasta):
            for fn in files:
                if fn.endswith(".desktop"):
                    return os.path.join(raiz, fn)
        return None

    def _instalar_de_compactado(self, job_id: str, pasta: str, desktop_src: str, nome: str):
        self._atualizar_job(job_id, progresso=70, texto="Instalando entrada...")
        desktop_dest = os.path.join(os.path.expanduser("~/.local/share/applications"), f"baixado-{nome}.desktop")
        try:
            with open(desktop_src, "r", encoding="utf-8", errors="replace") as f:
                conteudo = f.read()
        except Exception:
            conteudo = ""
        # Reescreve caminhos relativos do Exec e Icon
        linhas = []
        for linha in conteudo.splitlines():
            if linha.startswith("Exec=") or linha.startswith("Icon="):
                chave, _, valor = linha.partition("=")
                if not valor.startswith("/"):
                    valor = os.path.join(pasta, valor.lstrip("./"))
                linhas.append(f"{chave}={valor}")
            else:
                linhas.append(linha)
        linhas.insert(0, f"X-Athena-Origem=baixado")
        linhas.insert(1, f"X-Athena-Pasta={pasta}")
        with open(desktop_dest, "w", encoding="utf-8") as f:
            f.write("\n".join(linhas) + "\n")
        app_id = f"baixado-{nome}.desktop"
        self._atualizar_job(job_id, estado="ok", progresso=100, texto="App instalado", app_id=app_id)
        self._publicar({"job": job_id, "app_id": app_id})

    def _buscar_executavel(self, pasta: str, nome: str) -> str | None:
        candidatos = []
        for raiz, dirs, files in os.walk(pasta):
            for fn in files:
                if fn.lower().startswith(nome.lower().replace("-", "")) or fn.lower() == nome.lower():
                    caminho = os.path.join(raiz, fn)
                    if os.path.isfile(caminho) and os.access(caminho, os.X_OK):
                        candidatos.append(caminho)
        if candidatos:
            # Pega o maior
            candidatos.sort(key=lambda p: os.path.getsize(p), reverse=True)
            return candidatos[0]
        return None

    def _instalar_executavel(self, job_id: str, pasta: str, exe: str, nome: str):
        self._atualizar_job(job_id, progresso=70, texto="Instalando executável...")
        # Acha ícone
        icone = None
        for raiz, dirs, files in os.walk(pasta):
            for fn in files:
                if fn.lower().endswith((".png", ".svg", ".xpm")):
                    candidato = os.path.join(raiz, fn)
                    if not icone or os.path.getsize(candidato) > os.path.getsize(icone):
                        icone = candidato

        app_id = f"baixado-{_slug(nome)}.desktop"
        desktop_dest = os.path.join(os.path.expanduser("~/.local/share/applications"), app_id)
        desktop = f"""[Desktop Entry]
Name={nome}
Exec="{exe}" %f
Icon={icone or ""}
Terminal=false
Type=Application
X-Athena-Origem=baixado
X-Athena-Pasta={pasta}
"""
        with open(desktop_dest, "w", encoding="utf-8") as f:
            f.write(desktop)
        if icone:
            pasta_icone = os.path.join(os.path.expanduser("~/.local/share/icons/hicolor"), "256x256", "apps")
            os.makedirs(pasta_icone, exist_ok=True)
            ext = os.path.splitext(icone)[1].lower()
            shutil.copy2(icone, os.path.join(pasta_icone, f"baixado-{_slug(nome)}{ext}"))
        self._atualizar_job(job_id, estado="ok", progresso=100, texto="App instalado", app_id=app_id)
        self._publicar({"job": job_id, "app_id": app_id})

    # ------------------------------------------------------------------
    # .deb
    # ------------------------------------------------------------------

    def _instalar_deb(self, job_id: str, caminho: str):
        self._atualizar_job(job_id, progresso=5, texto="Instalando pacote .deb...")
        cmd = ["sudo", "-n", self._sudo, "deb", caminho]
        linhas = self._executar(cmd, {}, stream=True)
        guardadas = []
        for linha in linhas:
            guardadas.append(linha)
            m = re.match(r"PASSO\s+(\d+)\s*(.*)", linha)
            if m:
                self._atualizar_job(job_id, progresso=min(95, int(m.group(1))), texto=(m.group(2) or "").strip()[:200])
        falha = _falhou(linhas) or _falhou(guardadas)
        if falha:
            self._atualizar_job(job_id, estado="erro", texto=falha[:200])
            return
        self._atualizar_job(job_id, estado="ok", progresso=100, texto="Pacote .deb instalado")
        self._publicar({"job": job_id})

    # ------------------------------------------------------------------
    # .flatpakref
    # ------------------------------------------------------------------

    def _instalar_flatpakref(self, job_id: str, caminho: str):
        self._atualizar_job(job_id, progresso=5, texto="Instalando via Flatpak...")
        if not shutil.which("flatpak"):
            self._atualizar_job(job_id, estado="erro", texto="O Flatpak não está instalado")
            return
        cmd = ["flatpak", "install", "--user", "--noninteractive", "-y", "--from", caminho]
        proc = self._executar(cmd, {}, stream=True)
        guardadas = []
        for linha in proc:
            guardadas.append(linha)
            self._atualizar_job(job_id, texto=linha.strip()[:200])
        falha = _falhou(proc) or _falhou(guardadas)
        if falha:
            self._atualizar_job(job_id, estado="erro", texto=falha[:200])
            return
        self._atualizar_job(job_id, estado="ok", progresso=100, texto="Flatpak instalado")
        self._publicar({"job": job_id})

    def _executar_cmd(self, cmd: list[str], env: dict):
        if self._executar:
            return self._executar(cmd, env)
        subprocess.run(cmd, env={**os.environ, **env}, check=True, capture_output=True, timeout=120)


import struct
