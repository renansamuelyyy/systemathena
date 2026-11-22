"""
Modo Tor: a Athena pesquisa e lê sites .onion SEM o Tor Browser.

Como funciona
- Na primeira vez que o Senhor liga, ela baixa o "Tor Expert Bundle" oficial (torproject.org, só o tor.exe e
  os dados dele, uns 20 MB) para dados/tor/, confere o SHA-256 e liga o Tor escondido, numa porta local.
- Cada página é pedida por essa porta (SOCKS5, feito aqui mesmo: sem biblioteca extra). O site vê a rede Tor,
  não o IP do Senhor.
- É SÓ TEXTO: nada de JavaScript, nada de downloads automáticos. Imagens ficam TRANCADAS: a Athena só baixa
  uma imagem quando o Senhor clica nela, direto para a memória (nada vai para o disco nem para a galeria).

Para não dizer "não consegui" à toa
- espera o Tor terminar de conectar (mostra a %);
- tempo de espera de site lento (até 90 s por página);
- se um caminho falha, tenta por OUTRO caminho da rede (até 3 vezes) — cada tentativa usa um circuito novo;
- quando falha de verdade, diz o motivo exato que o Tor devolveu (endereço não existe, site fora do ar,
  site exige chave…).

Travas
- dados/tor/bloqueados.txt: a lista pública do Ahmia com os endereços de abuso infantil já identificados
  (só as impressões digitais MD5). Esses endereços nunca são abertos. É a única trava que vem pronta.
- dados/tor/filtros.py: os filtros DO SENHOR (texto, links e imagens). O arquivo nasce vazio (deixa tudo passar).

Desligado por padrão. TOR_SOCKS=127.0.0.1:9150 usa um Tor que já esteja aberto (ex.: o Tor Browser);
TOR_EXE=caminho usa um tor.exe que o Senhor já tenha.
"""
from __future__ import annotations

import atexit
import gzip
import hashlib
import html
import http.client
import importlib.util
import io
import json
import os
import re
import socket
import ssl
import subprocess
import sys
import tarfile
import threading
import time
import uuid
import zlib
from html.parser import HTMLParser
from urllib.parse import parse_qsl, quote, urlencode, urljoin, urlsplit, urlunsplit

import requests

import caminhos

AHMIA_ONION = "juhanurmihxlp77nkq76byazcldy2hlmovfu2epvl5ankdibsot4csyd.onion"
AHMIA_LISTA = ["https://ahmia.fi/blacklist/banned/", f"http://{AHMIA_ONION}/blacklist/banned/"]
PAGINAS_DOWNLOAD = ["https://www.torproject.org/download/tor/", "https://tor.eff.org/download/tor/"]
VERSAO_RESERVA = "15.0"          # fica para sempre em archive.torproject.org
UA = "Mozilla/5.0 (Windows NT 10.0; rv:128.0) Gecko/20100101 Firefox/128.0"      # o mesmo do Tor Browser
ESPERA_PAGINA = 90               # segundos por tentativa
TENTATIVAS = 3
MAX_TEXTO = 2_500_000            # bytes de uma página
MAX_IMAGEM = 15_000_000
LISTA_VALE = 7 * 86400
DOWNLOAD_MAX = int(os.environ.get("TOR_DOWNLOAD_MAX_MB", "2048")) * 1_000_000
# arquivos (não páginas): o leitor oferece baixar, com confirmação
ARQ_EXT = re.compile(r"\.(?:pdf|epub|mobi|azw3|djvu|cbz|cbr|zip|rar|7z|tar|gz|tgz|bz2|xz|iso|img|doc|docx|odt|rtf|xls|xlsx|ods|csv|ppt|pptx|odp|"
                     r"mp3|flac|wav|ogg|m4a|aac|mp4|mkv|avi|mov|webm|wmv|m4v|exe|msi|bat|cmd|ps1|vbs|js|scr|com|jar|apk|dll|deb|rpm|dmg|"
                     r"pkg|torrent|bin|dat|db|sqlite|sql|json|xml|asc|gpg|pgp|sig|key|pem)$", re.I)
PERIGOSOS = {"exe", "msi", "bat", "cmd", "ps1", "vbs", "js", "scr", "com", "jar", "apk", "dll", "lnk", "reg", "hta", "pif", "cpl", "msc",
             "wsf", "deb", "rpm", "dmg", "pkg", "sh", "appimage", "iso", "img"}
ONION_RE = re.compile(r"^(?:[a-z0-9-]+\.)*([a-z2-7]{56})\.onion$")
ONION_URL_RE = re.compile(r"(?:https?://)?(?:[a-z0-9-]+\.)*[a-z2-7]{16,56}\.onion(?::\d+)?(?:/[^\s<>\"')\]]*)?", re.I)


class TorErro(Exception):
    """Falha com o motivo em português. `tentar` diz se vale tentar de novo por outro caminho."""

    def __init__(self, msg: str, tentar: bool = False, codigo: str = ""):
        super().__init__(msg)
        self.tentar, self.codigo = tentar, codigo


# ---------------------------------------------------------------- pastas e configuração
def _dir(*p: str) -> str:
    d = caminhos.dados("tor", *p)
    os.makedirs(os.path.dirname(d) if os.path.splitext(d)[1] else d, exist_ok=True)
    return d


def _cfg_arq() -> str:
    return _dir("config.json")


def _cfg() -> dict:
    try:
        with open(_cfg_arq(), encoding="utf-8") as f:
            d = json.load(f)
    except (OSError, ValueError):
        d = {}
    d.setdefault("ligado", False)
    d.setdefault("aviso_visto", False)
    d.setdefault("favoritos", {})
    return d


def _salva(d: dict) -> None:
    tmp = _cfg_arq() + ".tmp"
    with open(tmp, "w", encoding="utf-8") as f:
        json.dump(d, f, ensure_ascii=False, indent=1)
    os.replace(tmp, _cfg_arq())


# ---------------------------------------------------------------- estado
_E = {"fase": "desligado", "progresso": 0, "detalhe": "", "erro": "", "socks": None, "versao": "", "externo": False}
_proc: subprocess.Popen | None = None
_trava = threading.Lock()
_log: list[str] = []
_ouvintes: list = []


def _muda(**k) -> None:
    _E.update(k)


def estado() -> dict:
    c = _cfg()
    return {"ligado": c["ligado"], "aviso_visto": c["aviso_visto"], "fase": _E["fase"], "progresso": _E["progresso"],
            "detalhe": _E["detalhe"], "erro": _E["erro"], "versao": _E["versao"], "externo": _E["externo"],
            "instalado": bool(_exe()), "pronto": _E["fase"] == "pronto",
            "lista": {"n": len(_lista["hashes"]), "idade": (time.time() - _lista["t"]) if _lista["t"] else None},
            "favoritos": [{"nome": n, "link": v.get("link", ""), "busca": bool(v.get("busca"))} for n, v in sorted(c["favoritos"].items())],
            "filtros": os.path.exists(_dir("filtros.py")), "sessoes": sessoes(),
            "baixando": sum(d["fase"] == "baixando" for d in _dls.values())}


def pronto() -> bool:
    return _E["fase"] == "pronto"


def ligado() -> bool:
    return _cfg()["ligado"]


# ---------------------------------------------------------------- instalar o Tor (uma vez)
def _plataforma() -> str:
    import platform
    m = platform.machine().lower()
    if sys.platform.startswith("win"):
        return "windows-x86_64" if "64" in m or m in ("amd64", "x86_64") else "windows-i686"
    if sys.platform == "darwin":
        return "macos-aarch64" if "arm" in m or "aarch" in m else "macos-x86_64"
    return "linux-aarch64" if "aarch" in m or "arm64" in m else "linux-x86_64" if "64" in m else "linux-i686"


def _exe() -> str | None:
    p = os.environ.get("TOR_EXE", "").strip()
    if p and os.path.exists(p):
        return p
    base = _dir("bin")
    for cand in (os.path.join(base, "tor", "tor.exe"), os.path.join(base, "tor", "tor")):
        if os.path.exists(cand):
            return cand
    return None


def _acha_pacote() -> tuple[str, str]:
    """(endereço do pacote, versão) do Tor Expert Bundle estável mais novo, lido da página oficial."""
    plat = _plataforma()
    rx = re.compile(r'href="(https://(?:archive|dist|www)\.torproject\.org/[^"]*?tor-expert-bundle-' + re.escape(plat) + r'-(\d+(?:\.\d+)+)\.tar\.gz)"')
    for pag in PAGINAS_DOWNLOAD:
        try:
            r = requests.get(pag, timeout=20, headers={"User-Agent": UA})
            achados = rx.findall(r.text) if r.ok else []
            if achados:
                achados.sort(key=lambda a: [int(x) for x in a[1].split(".")], reverse=True)
                return achados[0]
        except requests.RequestException:
            continue
    v = VERSAO_RESERVA
    return f"https://archive.torproject.org/tor-package-archive/torbrowser/{v}/tor-expert-bundle-{plat}-{v}.tar.gz", v


def _instalar() -> str:
    url, versao = _acha_pacote()
    nome = url.rsplit("/", 1)[-1]
    _muda(fase="baixando", progresso=0, detalhe=f"baixando o Tor {versao} do site oficial")
    r = requests.get(url, stream=True, timeout=(20, 120), headers={"User-Agent": UA})
    if not r.ok:
        raise TorErro(f"não consegui baixar o Tor (HTTP {r.status_code} em {urlsplit(url).netloc})")
    total = int(r.headers.get("Content-Length") or 0)
    buf, h = io.BytesIO(), hashlib.sha256()
    for parte in r.iter_content(65536):
        buf.write(parte)
        h.update(parte)
        if buf.tell() > 200_000_000:
            raise TorErro("o pacote do Tor veio grande demais: download cancelado")
        if total:
            _muda(progresso=min(99, int(buf.tell() * 100 / total)), detalhe=f"baixando o Tor {versao}: {buf.tell() // 1_000_000} de {total // 1_000_000} MB")
    # confere a impressão digital publicada na mesma pasta
    conferido = False
    try:
        s = requests.get(url.rsplit("/", 1)[0] + "/sha256sums-signed-build.txt", timeout=20, headers={"User-Agent": UA})
        if s.ok:
            for linha in s.text.splitlines():
                p = linha.split()
                if len(p) >= 2 and p[-1].lstrip("*") == nome:
                    if p[0].lower() != h.hexdigest():
                        raise TorErro("o arquivo do Tor não bate com a impressão digital oficial (SHA-256): não instalei")
                    conferido = True
    except requests.RequestException:
        pass
    _nota("Tor " + versao + (": SHA-256 conferido com o site oficial" if conferido else ": baixado por HTTPS do site oficial (lista de SHA-256 indisponível)"))
    _muda(detalhe="instalando o Tor", progresso=100)
    dest = _dir("bin")
    buf.seek(0)
    with tarfile.open(fileobj=buf, mode="r:gz") as tar:
        raiz = os.path.realpath(dest)
        for m in tar.getmembers():
            alvo = os.path.realpath(os.path.join(dest, m.name))
            if not (alvo == raiz or alvo.startswith(raiz + os.sep)) or m.issym() or m.islnk():
                continue        # nada fora da pasta, nada de atalhos
            tar.extract(m, dest)
    exe = _exe()
    if not exe:
        raise TorErro("o pacote do Tor veio sem o programa (tor.exe)")
    if os.name != "nt":
        os.chmod(exe, 0o755)
    with open(_dir("versao.txt"), "w") as f:
        f.write(versao)
    return versao


# ---------------------------------------------------------------- ligar / desligar
def _nota(msg: str) -> None:
    _log.append(time.strftime("%H:%M:%S ") + msg)
    del _log[:-80]
    for f in list(_ouvintes):
        try:
            f(msg)
        except Exception:
            pass


def notas(desde: int = 0) -> tuple[list[str], int]:
    return _log[-40:], len(_log)


def _porta_livre() -> int:
    s = socket.socket()
    s.bind(("127.0.0.1", 0))
    p = s.getsockname()[1]
    s.close()
    return p


def _fecha_processo() -> None:
    global _proc
    p, _proc = _proc, None
    if p and p.poll() is None:
        try:
            p.terminate()
            p.wait(5)
        except Exception:
            try:
                p.kill()
            except Exception:
                pass


atexit.register(_fecha_processo)
_BOOT = re.compile(r"Bootstrapped (\d+)%(?: \(([^)]*)\))?: (.*)")
_FASES = {"conn": "conectando à rede", "handshake": "apertando as mãos com a rede", "onehop_create": "abrindo o primeiro circuito",
          "requesting_status": "pedindo a lista de computadores da rede", "loading_status": "lendo a lista da rede",
          "loading_keys": "lendo as chaves", "requesting_descriptors": "pedindo os dados dos computadores",
          "loading_descriptors": "lendo os dados dos computadores", "enough_dirinfo": "informação suficiente",
          "ap_conn": "abrindo os circuitos", "ap_handshake": "fechando os circuitos", "circuit_create": "montando o caminho", "done": "pronto"}


def _sobe() -> None:
    """Instala (se preciso), liga o processo e acompanha a conexão. Roda em segundo plano."""
    global _proc
    try:
        ext = os.environ.get("TOR_SOCKS", "").strip()
        if ext:
            h, _, p = ext.rpartition(":")
            _muda(fase="iniciando", progresso=50, detalhe=f"usando o Tor que já está aberto em {ext}", externo=True, socks=(h or "127.0.0.1", int(p)))
            s = socket.create_connection(_E["socks"], timeout=8)
            s.close()
            _muda(versao="externo")
        else:
            exe = _exe()
            if not exe:
                _muda(versao=_instalar())
                exe = _exe()
            else:
                try:
                    _muda(versao=open(_dir("versao.txt")).read().strip())
                except OSError:
                    pass
            porta = _porta_livre()
            pasta = os.path.dirname(exe)
            args = [exe, "--SocksPort", f"127.0.0.1:{porta} IsolateSOCKSAuth ExtendedErrors", "--DataDirectory", _dir("estado"),
                    "--ClientOnly", "1", "--Log", "notice stdout", "--__OwningControllerProcess", str(os.getpid())]
            geo = os.path.join(os.path.dirname(pasta), "data")
            if os.path.exists(os.path.join(geo, "geoip")):
                args += ["--GeoIPFile", os.path.join(geo, "geoip"), "--GeoIPv6File", os.path.join(geo, "geoip6")]
            env = dict(os.environ)
            if os.name != "nt":
                env["LD_LIBRARY_PATH"] = pasta + os.pathsep + env.get("LD_LIBRARY_PATH", "")
            _muda(fase="iniciando", progresso=0, detalhe="ligando o Tor", externo=False, socks=("127.0.0.1", porta))
            flags = 0x08000000 if os.name == "nt" else 0        # sem janela preta no Windows
            _proc = subprocess.Popen(args, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, cwd=pasta, env=env,
                                     creationflags=flags, text=True, encoding="utf-8", errors="replace")
            meu = _proc
            ultimas: list[str] = []
            for linha in meu.stdout:
                linha = linha.strip()
                if not linha:
                    continue
                ultimas.append(linha)
                del ultimas[:-12]
                m = _BOOT.search(linha)
                if m:
                    pct = int(m.group(1))
                    _muda(progresso=pct, detalhe=_FASES.get(m.group(2) or "", m.group(3)))
                    if pct >= 100:
                        break
                elif "[err]" in linha or "[warn] Could not bind" in linha:
                    _nota("tor: " + linha[-160:])
            if meu.poll() is not None or _E["progresso"] < 100:
                if _proc is not meu:
                    return                       # foi desligado no meio
                raise TorErro("o Tor fechou antes de conectar: " + " | ".join(x[-110:] for x in ultimas[-3:]))
            threading.Thread(target=_esvazia, args=(meu,), daemon=True).start()
        _muda(fase="lista", progresso=100, detalhe="conectado · conferindo a lista de bloqueio do Ahmia")
        _nota("Tor conectado à rede")
        _atualiza_lista()
        _muda(fase="pronto", detalhe="conectado à rede Tor", erro="")
    except Exception as e:
        _fecha_processo()
        msg = str(e) if isinstance(e, TorErro) else f"{type(e).__name__}: {e}"
        if isinstance(e, requests.RequestException):
            msg = "sem internet para baixar o Tor (" + type(e).__name__ + ")"
        _muda(fase="erro", erro=msg[:300], detalhe="")
        _nota("Tor: " + msg[:200])


def _esvazia(p: subprocess.Popen) -> None:
    """Continua lendo a saída do Tor (senão ela enche e ele trava) e percebe se ele morrer."""
    try:
        for linha in p.stdout:
            if "[err]" in linha:
                _nota("tor: " + linha.strip()[-160:])
    except Exception:
        pass
    if _proc is p and _E["fase"] in ("pronto", "lista"):
        _muda(fase="erro", erro="o Tor fechou sozinho; desligue e ligue o Modo Tor de novo")


def ligar() -> dict:
    with _trava:
        c = _cfg()
        c["ligado"] = True
        _salva(c)
        if _E["fase"] in ("desligado", "erro"):
            _muda(fase="iniciando", progresso=0, detalhe="preparando", erro="")
            threading.Thread(target=_sobe, daemon=True).start()
    return estado()


def desligar() -> dict:
    with _trava:
        c = _cfg()
        c["ligado"] = False
        _salva(c)
        _fecha_processo()
        _imgs.clear()
        _forms.clear()
        esquecer()
        for d in _dls.values():
            if d["fase"] == "baixando":
                d["cancelar"] = True
            elif d["fase"] == "confirmar":
                d["fase"] = "cancelado"
        _muda(fase="desligado", progresso=0, detalhe="", erro="", socks=None)
    return estado()


def aviso_visto() -> None:
    c = _cfg()
    c["aviso_visto"] = True
    _salva(c)


def iniciar() -> None:
    """Chamado quando a Athena abre: se o Modo Tor ficou ligado, conecta de novo."""
    _carrega_lista()
    if _cfg()["ligado"]:
        ligar()


def esperar(limite: float = 150, avisar=None) -> None:
    """Espera o Tor ficar pronto (ele pode estar baixando ou conectando). Erro claro se não ficar."""
    if not ligado():
        raise TorErro("o Modo Tor está desligado. O Senhor liga em Configurações → Modo Tor (ou dizendo \"liga o modo Tor\").", codigo="desligado")
    if _E["fase"] in ("desligado", "erro"):
        ligar()
    t0, ult = time.time(), None
    while not pronto():
        if _E["fase"] == "erro":
            raise TorErro("o Tor não conectou: " + (_E["erro"] or "motivo desconhecido"), codigo="tor")
        if time.time() - t0 > limite:
            raise TorErro(f"o Tor ainda está conectando ({_E['progresso']}%: {_E['detalhe']}). Tente de novo em instantes.", codigo="tor")
        agora = (_E["fase"], _E["progresso"] // 10)
        if avisar and agora != ult:
            ult = agora
            avisar({"type": "info", "msg": ("Tor: baixando " if _E["fase"] == "baixando" else "Tor: conectando ") + f"{_E['progresso']}% · {_E['detalhe']}"})
        time.sleep(0.4)


# ---------------------------------------------------------------- lista de bloqueio (Ahmia)
_lista = {"hashes": set(), "t": 0.0}


def _lista_arq() -> str:
    return _dir("bloqueados.txt")


def _carrega_lista() -> None:
    try:
        with open(_lista_arq(), encoding="utf-8") as f:
            _lista["hashes"] = set(re.findall(r"\b[0-9a-f]{32}\b", f.read()))
        _lista["t"] = os.path.getmtime(_lista_arq())
    except OSError:
        pass


def _atualiza_lista(forcar: bool = False) -> bool:
    """Baixa a lista do Ahmia (pelo Tor; em último caso, direto). Vale por 7 dias."""
    if not forcar and _lista["hashes"] and time.time() - _lista["t"] < LISTA_VALE:
        return True
    texto = ""
    for url in AHMIA_LISTA:
        try:
            r = _pede(url, iso="lista" + uuid.uuid4().hex[:6], limite=60, max_bytes=30_000_000, sem_lista=True)
            if r["status"] == 200 and len(re.findall(r"\b[0-9a-f]{32}\b", r["corpo"][:4000].decode("ascii", "replace"))) >= 5:
                texto = r["corpo"].decode("ascii", "replace")
                break
        except Exception:
            continue
    if not texto:
        try:
            r = requests.get(AHMIA_LISTA[0], timeout=30, headers={"User-Agent": UA})
            if r.ok and len(re.findall(r"\b[0-9a-f]{32}\b", r.text[:4000])) >= 5:
                texto = r.text
        except requests.RequestException:
            pass
    hs = set(re.findall(r"\b[0-9a-f]{32}\b", texto))
    if len(hs) < 5:
        _nota("lista do Ahmia: não consegui atualizar agora" + (" (uso a que já tenho)" if _lista["hashes"] else ""))
        return bool(_lista["hashes"])
    with open(_lista_arq(), "w", encoding="utf-8") as f:
        f.write("# Lista pública do Ahmia (ahmia.fi/blacklist): MD5 dos endereços .onion de abuso infantil já identificados.\n"
                "# A Athena nunca abre esses endereços. Atualizada sozinha a cada 7 dias.\n" + "\n".join(sorted(hs)) + "\n")
    _lista.update(hashes=hs, t=time.time())
    _nota(f"lista do Ahmia atualizada: {len(hs)} endereços bloqueados")
    return True


_tentou_lista = [0.0]


def _tenta_lista() -> bool:
    if time.time() - _tentou_lista[0] < 60:
        return bool(_lista["hashes"])
    _tentou_lista[0] = time.time()
    return _atualiza_lista(True) and bool(_lista["hashes"])


def bloqueado(host: str) -> bool:
    """O endereço está na lista do Ahmia? (confere o domínio .onion e o endereço completo)"""
    h = (host or "").lower().strip(".")
    if not h.endswith(".onion"):
        return False
    partes = h.split(".")
    cands = {h, ".".join(partes[-2:])}
    return any(hashlib.md5(c.encode()).hexdigest() in _lista["hashes"] for c in cands)


# ---------------------------------------------------------------- filtros do Senhor (dados/tor/filtros.py)
_MODELO_FILTROS = '''"""
Os filtros DO SENHOR para o Modo Tor. A Athena chama estas funções antes de mostrar qualquer coisa.
O arquivo fica em dados/tor/ e nunca é trocado pelas atualizações. Mudou o arquivo, vale na hora (sem reiniciar).

Do jeito que está, tudo passa. Exemplos de uso estão nos comentários.
"""


def link(url):
    """Antes de abrir um endereço. Devolva False para NÃO abrir."""
    # if "palavra" in url: return False
    return True


def texto(url, titulo, texto):
    """Antes de mostrar/mandar para a IA o texto de uma página.
    Devolva o texto (pode cortar ou trocar trechos) ou None para bloquear a página inteira."""
    # if "palavra proibida" in texto.lower(): return None
    return texto


def imagem(url, pagina, dados, mime):
    """Depois que o Senhor clica para abrir uma imagem e antes de ela aparecer.
    `dados` são os bytes da imagem (na memória). Devolva False para NÃO mostrar."""
    return True


def arquivo(url, nome):
    """Quando o Senhor confirma um download. Devolva False para NÃO baixar."""
    return True
'''
_filtros = {"mod": None, "mtime": 0.0}


def _mod_filtros():
    arq = _dir("filtros.py")
    if not os.path.exists(arq):
        with open(arq, "w", encoding="utf-8") as f:
            f.write(_MODELO_FILTROS)
    mt = os.path.getmtime(arq)
    if _filtros["mod"] is None or mt != _filtros["mtime"]:
        spec = importlib.util.spec_from_file_location("athena_tor_filtros", arq)
        mod = importlib.util.module_from_spec(spec)
        spec.loader.exec_module(mod)
        _filtros.update(mod=mod, mtime=mt)
    return _filtros["mod"]


def _filtro(nome: str, *args, padrao=True):
    """Roda um filtro do Senhor. Se o arquivo dele der erro, bloqueia (e diz o erro) em vez de deixar passar sem filtro."""
    try:
        fn = getattr(_mod_filtros(), nome, None)
        return padrao if fn is None else fn(*args)
    except Exception as e:
        raise TorErro(f"o seu arquivo de filtros (dados/tor/filtros.py) deu erro em {nome}(): {type(e).__name__}: {e}", codigo="filtro")


# ---------------------------------------------------------------- sessão (cookies), só na memória
_cookies: dict[str, dict[str, str]] = {}      # site → {nome: valor}
_sessao: dict[str, str] = {}                  # site → identificação do caminho (o mesmo caminho enquanto houver sessão)
_ck_trava = threading.Lock()


def _guarda_cookies(host: str, cabecalhos: list[str]) -> None:
    if not cabecalhos:
        return
    with _ck_trava:
        jar = _cookies.setdefault(host, {})
        for c in cabecalhos:
            par = c.split(";", 1)[0]
            if "=" not in par:
                continue
            nome, valor = par.split("=", 1)
            nome, valor = nome.strip(), valor.strip()
            if not nome:
                continue
            resto = c.lower()
            if "max-age=0" in resto or re.search(r"expires=[^;]*19[0-9]{2}", resto) or valor in ("", "deleted"):
                jar.pop(nome, None)
            else:
                jar[nome] = valor
        if not jar:
            _cookies.pop(host, None)


def _cookie_cab(host: str) -> str:
    with _ck_trava:
        jar = _cookies.get(host) or {}
        return "; ".join(f"{k}={v}" for k, v in jar.items())


def sessoes() -> list[str]:
    return sorted(_cookies)


def esquecer(host: str = "") -> None:
    """Esquece o login/cookies de um site (ou de todos)."""
    with _ck_trava:
        if host:
            _cookies.pop(host, None)
            _sessao.pop(host, None)
        else:
            _cookies.clear()
            _sessao.clear()


# ---------------------------------------------------------------- conexão pela rede Tor (SOCKS5)
_SOCKS = {
    0x01: ("o circuito falhou no meio do caminho", True), 0x02: ("o Tor não permite essa conexão", False),
    0x03: ("a rede de destino está inalcançável", True), 0x04: ("o site não respondeu (fora do ar ou endereço que não existe mais)", True),
    0x05: ("o site recusou a conexão (o servidor está desligado ou a porta está fechada)", True),
    0x06: ("o tempo acabou antes de o site responder", True), 0x07: ("comando não aceito pelo Tor", False), 0x08: ("tipo de endereço não aceito", False),
    0xF0: ("esse endereço .onion não foi encontrado na rede: o site saiu do ar ou o link está errado/velho", True),
    0xF1: ("o registro desse .onion na rede está corrompido (problema do site)", False),
    0xF2: ("o site existe, mas não atendeu a apresentação (está sobrecarregado ou fora do ar)", True),
    0xF3: ("o site existe, mas o encontro com ele falhou (rede instável)", True),
    0xF4: ("site privado: ele exige uma chave de acesso que o Senhor não configurou", False),
    0xF5: ("site privado: a chave de acesso configurada está errada", False),
    0xF6: ("endereço .onion inválido (provável erro de digitação)", False),
    0xF7: ("o site existe, mas demorou demais para atender (sobrecarregado)", True),
}


def _le(s: socket.socket, n: int) -> bytes:
    b = b""
    while len(b) < n:
        p = s.recv(n - len(b))
        if not p:
            raise TorErro("o Tor fechou a conexão no meio", True)
        b += p
    return b


def _tunel(host: str, porta: int, iso: str, limite: float) -> socket.socket:
    """Abre um caminho até host:porta pela rede Tor. `iso` diferente = circuito diferente."""
    if not _E["socks"]:
        raise TorErro("o Tor não está ligado", codigo="tor")
    try:
        s = socket.create_connection(_E["socks"], timeout=10)
    except OSError as e:
        raise TorErro(f"não consegui falar com o Tor local ({e}); desligue e ligue o Modo Tor", codigo="tor")
    try:
        s.settimeout(limite)
        s.sendall(b"\x05\x02\x00\x02")
        _, metodo = _le(s, 2)
        if metodo == 2:
            u = iso.encode()[:200] or b"athena"
            s.sendall(b"\x01" + bytes([len(u)]) + u + b"\x01x")
            if _le(s, 2)[1] != 0:
                raise TorErro("o Tor recusou a identificação do circuito", True)
        elif metodo != 0:
            raise TorErro("o Tor local não aceitou a conexão", codigo="tor")
        h = host.encode("idna")
        s.sendall(b"\x05\x01\x00\x03" + bytes([len(h)]) + h + porta.to_bytes(2, "big"))
        _, rep, _, atyp = _le(s, 4)
        if rep != 0:
            msg, tentar = _SOCKS.get(rep, (f"o Tor devolveu o erro {rep:#x}", True))
            raise TorErro(msg, tentar, codigo=f"{rep:#04x}")
        _le(s, {1: 4, 4: 16}.get(atyp) or _le(s, 1)[0])
        _le(s, 2)
        return s
    except socket.timeout:
        s.close()
        raise TorErro(f"passou de {int(limite)} s sem o site responder", True, codigo="tempo")
    except TorErro:
        s.close()
        raise
    except OSError as e:
        s.close()
        raise TorErro(f"a conexão caiu ({type(e).__name__})", True)


def normaliza(url: str) -> str:
    """Aceita 'xxx.onion', 'xxx.onion/pagina', 'http://…' e devolve o endereço completo. Erro claro se for inválido."""
    u = (url or "").strip().strip("<>\"'`.,;)")
    if not u:
        raise TorErro("faltou o endereço", codigo="endereco")
    if not re.match(r"^[a-z][a-z0-9+.-]*://", u, re.I):
        u = "http://" + u
    p = urlsplit(u)
    host = (p.hostname or "").lower()
    if p.scheme not in ("http", "https") or not host:
        raise TorErro(f"\"{url}\" não é um endereço de site", codigo="endereco")
    if host.endswith(".onion"):
        rot = host.split(".")[-2]
        if len(rot) == 16 and re.fullmatch(r"[a-z2-7]{16}", rot):
            raise TorErro("esse é um endereço .onion antigo (16 letras). Esse tipo foi desligado da rede Tor em 2021: o site, "
                          "se ainda existe, tem um endereço novo de 56 letras.", codigo="v2")
        if not ONION_RE.match(host):
            raise TorErro(f"endereço .onion incompleto ou com erro de digitação: a parte antes de \".onion\" tem {len(rot)} "
                          "caracteres e os endereços de hoje têm exatamente 56 (letras a-z e números 2-7).", codigo="endereco")
    return urlunsplit((p.scheme, p.netloc.lower(), p.path or "/", p.query, ""))


class _Conn(http.client.HTTPConnection):
    def __init__(self, host, port, sock):
        super().__init__(host, port)
        self.sock = sock

    def connect(self):
        pass


def _eh_arquivo(tipo: str, disp: str, url: str) -> bool:
    """A resposta é um arquivo para baixar (não uma página nem uma imagem)?"""
    t = (tipo or "").split(";")[0].strip()
    if "attachment" in (disp or "").lower():
        return True
    if t.startswith(("text/", "image/")) or t in ("application/xhtml+xml", "application/xml", "application/json", ""):
        return False
    return t.startswith(("application/", "audio/", "video/", "font/", "model/"))


def _nome_disp(disp: str) -> str:
    m = re.search(r"filename\*\s*=\s*[^']*''([^;]+)", disp or "", re.I) or re.search(r'filename\s*=\s*"?([^";]+)', disp or "", re.I)
    if not m:
        return ""
    from urllib.parse import unquote
    return unquote(m.group(1).strip())


def _pede(url: str, iso: str, limite: float = ESPERA_PAGINA, max_bytes: int = MAX_TEXTO, referer: str = "",
          dados: bytes | None = None, sem_lista: bool = False, tipo_dados: str = "", parar_se_arquivo: bool = False,
          destino=None) -> dict:
    """Um pedido HTTP pela rede Tor (uma tentativa, sem seguir redirecionamento)."""
    p = urlsplit(url)
    host, https = p.hostname, p.scheme == "https"
    porta = p.port or (443 if https else 80)
    if not sem_lista and (host or "").endswith(".onion"):
        if not _lista["hashes"] and not _tenta_lista():
            raise TorErro("ainda não consegui baixar a lista de bloqueio do Ahmia (o site dele pode estar fora do ar agora). "
                          "Sem ela eu não abro endereços .onion; continuo tentando sozinha a cada minuto.", codigo="lista")
        if bloqueado(host):
            raise TorErro("endereço bloqueado (lista do Ahmia)", codigo="bloqueado")
    fim = time.time() + limite
    s = _tunel(host, porta, iso, limite)
    try:
        if https:
            ctx = ssl.create_default_context()
            if host.endswith(".onion"):        # .onion já é autenticado pelo próprio endereço; os certificados deles são caseiros
                ctx.check_hostname, ctx.verify_mode = False, ssl.CERT_NONE
            s = ctx.wrap_socket(s, server_hostname=host)
        s.settimeout(min(45, max(5, fim - time.time())))
        c = _Conn(host, porta, s)
        cab = {"Host": p.netloc, "User-Agent": UA, "Accept": "text/html,application/xhtml+xml,application/xml;q=0.9,image/avif,image/webp,*/*;q=0.8",
               "Accept-Language": "en-US,en;q=0.5", "Accept-Encoding": "gzip, deflate", "Connection": "close"}
        if referer:
            cab["Referer"] = referer
        ck = _cookie_cab(host)
        if ck:
            cab["Cookie"] = ck
        if dados is not None:
            cab["Content-Type"] = tipo_dados or "application/x-www-form-urlencoded"
            if referer:
                o = urlsplit(referer)
                cab["Origin"] = f"{o.scheme}://{o.netloc}"
        if destino is not None:
            cab["Accept-Encoding"] = "identity"
        c.request("POST" if dados is not None else "GET", (p.path or "/") + ("?" + p.query if p.query else ""), body=dados, headers=cab)
        r = c.getresponse()
        _guarda_cookies(host, r.msg.get_all("Set-Cookie") or [])
        tipo_r, disp = (r.getheader("Content-Type") or "").lower(), r.getheader("Content-Disposition") or ""
        base = {"status": r.status, "tipo": tipo_r, "local": r.getheader("Location") or "", "url": url,
                "tamanho": int(r.getheader("Content-Length") or 0) if (r.getheader("Content-Length") or "").isdigit() else 0,
                "nome": _nome_disp(disp)}
        if r.status not in (301, 302, 303, 307, 308) and r.status < 400:
            if parar_se_arquivo and _eh_arquivo(tipo_r, disp, url):
                return {**base, "corpo": b"", "arquivo": True}       # era para ler e veio um arquivo: não baixa sem o Senhor confirmar
            if destino is not None:
                return {**base, "corpo": b"", "baixado": destino(r)}  # download: quem grava é o chamador, em pedaços
        corpo = b""
        while True:
            if time.time() > fim:
                if corpo:
                    break                       # site lento: fica com o que já chegou
                raise TorErro(f"passou de {int(limite)} s e o site não terminou de mandar a página", True, codigo="tempo")
            parte = r.read(32768)
            if not parte:
                break
            corpo += parte
            if len(corpo) > max_bytes:
                corpo = corpo[:max_bytes]
                break
        enc = (r.getheader("Content-Encoding") or "").lower()
        try:
            if "gzip" in enc:
                corpo = gzip.GzipFile(fileobj=io.BytesIO(corpo)).read()
            elif "deflate" in enc:
                corpo = zlib.decompressobj(-zlib.MAX_WBITS).decompress(corpo) if not corpo.startswith(b"\x78") else zlib.decompress(corpo)
        except (OSError, zlib.error, EOFError):
            pass                                # veio cortado: usa o que deu
        return {**base, "corpo": corpo}
    except socket.timeout:
        raise TorErro("o site abriu a conexão, mas parou de responder no meio", True, codigo="tempo")
    except ssl.SSLError as e:
        raise TorErro(f"o site não conseguiu fazer a conexão segura (HTTPS): {getattr(e, 'reason', e)}", False)
    except (http.client.HTTPException, ConnectionError, OSError) as e:
        raise TorErro(f"o site derrubou a conexão ({type(e).__name__})", True)
    finally:
        try:
            s.close()
        except Exception:
            pass


def buscar(url: str, avisar=None, max_bytes: int = MAX_TEXTO, referer: str = "", dados: bytes | None = None,
           limite: float = ESPERA_PAGINA, tipo_dados: str = "", parar_se_arquivo: bool = False, destino=None) -> dict:
    """Abre um endereço pela rede Tor, com paciência: segue redirecionamentos e, se um caminho falhar,
    tenta por outro (circuito novo) até 3 vezes. Devolve {status, tipo, corpo, url, tentativas}."""
    url = normaliza(url)
    diz = avisar or (lambda e: None)
    host = urlsplit(url).hostname
    if not _filtro("link", url):
        raise TorErro("o seu filtro (dados/tor/filtros.py) não deixou abrir esse endereço", codigo="filtro")
    ultimo: TorErro | None = None
    for n in range(1, TENTATIVAS + 1):
        # com sessão aberta no site, a 1ª tentativa vai pelo MESMO caminho (alguns anti-DDoS amarram o captcha ao caminho)
        iso = _sessao.get(host) if (n == 1 and host in _sessao) else f"a{uuid.uuid4().hex[:10]}"
        try:
            atual, corpo_post, tp = url, dados, tipo_dados
            for _ in range(6):
                r = _pede(atual, iso, limite, max_bytes, referer, corpo_post, tipo_dados=tp, parar_se_arquivo=parar_se_arquivo, destino=destino)
                if _cookies.get(urlsplit(atual).hostname or ""):
                    _sessao[urlsplit(atual).hostname] = iso
                if r["status"] in (301, 302, 303, 307, 308) and r["local"]:
                    prox = urljoin(atual, r["local"])
                    if urlsplit(prox).scheme not in ("http", "https"):
                        break
                    if not _filtro("link", prox):
                        raise TorErro("o seu filtro não deixou seguir o redirecionamento para " + urlsplit(prox).netloc, codigo="filtro")
                    if r["status"] not in (307, 308):
                        corpo_post, tp = None, ""
                    referer, atual = atual, prox
                    continue
                break
            r["tentativas"] = n
            if r["status"] in (502, 503, 504) and n < TENTATIVAS and not r["corpo"].strip():
                raise TorErro(f"o site respondeu com erro {r['status']} (sobrecarregado)", True, codigo=str(r["status"]))
            return r
        except TorErro as e:
            ultimo = e
            if not e.tentar or n == TENTATIVAS:
                break
            # "não encontrado" duas vezes seguidas por caminhos diferentes: o site não existe mesmo
            if e.codigo == "0xf0" and n >= 2:
                break
            diz({"type": "warn", "msg": f"Tor: {host[:22]}… — {e} · tentando por outro caminho ({n + 1}/{TENTATIVAS})"})
            time.sleep(0.6)
    assert ultimo is not None
    ultimo.tentativas = n
    raise ultimo


# ---------------------------------------------------------------- ler a página (HTML → texto, links, imagens, formulários)
_PULA = {"script", "style", "noscript", "template", "svg", "iframe", "object", "embed", "canvas", "audio", "video"}
_BLOCO = {"p", "div", "br", "li", "tr", "h1", "h2", "h3", "h4", "h5", "h6", "section", "article", "header", "footer", "ul", "ol",
          "table", "blockquote", "pre", "dd", "dt", "figcaption", "form", "hr", "td", "th", "nav", "main", "aside"}
IMG_EXT = re.compile(r"\.(?:jpe?g|png|gif|webp|bmp|avif)(?:[?#].*)?$", re.I)
_ICONE = re.compile(r"(?:^|[/_.-])(?:logo|icon|favicon|sprite|spacer|pixel|blank|banner|button|btn|captcha|avatar|badge|arrow|bullet)s?(?:[/_.-]|\d|$)", re.I)


class _Leitor(HTMLParser):
    def __init__(self, base: str):
        super().__init__(convert_charrefs=True)
        self.base, self.titulo = base, ""
        self.txt: list[str] = []
        self.n = 0                       # tamanho do texto até aqui
        self.links: list[dict] = []
        self.imgs: list[dict] = []
        self.forms: list[dict] = []
        self.refresh = ""
        self.espera = 0                  # segundos do <meta refresh> (fila de anti-DDoS)
        self._pula = 0
        self._sel: dict | None = None    # <select> aberto
        self._opt: dict | None = None
        self._ta: dict | None = None     # <textarea> aberto
        self._lab: dict | None = None    # <label> aberto
        self._btn: dict | None = None    # <button> aberto
        self.rotulos: dict[str, str] = {}
        self._a: dict | None = None
        self._form: dict | None = None
        self._em_titulo = False
        self._head = False

    def _poe(self, s: str) -> None:
        self.txt.append(s)
        self.n += len(s)

    def handle_starttag(self, tag, attrs):
        a = dict(attrs)
        if tag in _PULA:
            self._pula += 1
            return
        if tag == "head":
            self._head = True
        elif tag == "title":
            self._em_titulo = True
        elif tag == "base" and a.get("href"):
            self.base = urljoin(self.base, a["href"])
        elif tag == "meta" and (a.get("http-equiv") or "").lower() == "refresh":
            cont = a.get("content") or ""
            m = re.search(r"url\s*=\s*['\"]?([^'\";]+)", cont, re.I)
            d = re.match(r"\s*(\d+)", cont)
            self.espera = int(d.group(1)) if d else 0
            self.refresh = urljoin(self.base, m.group(1).strip()) if m else self.base
        if self._pula:
            return
        if tag in _BLOCO:
            self._poe("\n")
        if tag == "a" and a.get("href"):
            href = a["href"].strip()
            if not href.lower().startswith(("javascript:", "mailto:", "#", "data:", "tel:")):
                self._a = {"url": urljoin(self.base, href), "t": "", "pos": self.n, "fim": self.n, "title": a.get("title") or ""}
        elif tag == "img":
            src = (a.get("src") or a.get("data-src") or a.get("data-original") or "").strip()
            if self._form is not None and src:          # imagem DENTRO de formulário: candidata a captcha
                self._form["imgs"].append({"src": src if src.lower().startswith("data:") else urljoin(self.base, src),
                                           "alt": a.get("alt") or "", "pos": len(self._form["campos"])})
            elif src and not src.lower().startswith("data:"):
                def num(v):
                    m = re.match(r"\d+", str(v or ""))
                    return int(m.group()) if m else 0
                self.imgs.append({"url": urljoin(self.base, src), "alt": " ".join((a.get("alt") or a.get("title") or "").split())[:160],
                                  "w": num(a.get("width")), "h": num(a.get("height")), "pos": self.n,
                                  "link": self._a["url"] if self._a else ""})
                if a.get("alt") and self._a is not None and not self._a["t"]:
                    self._a["t"] = a["alt"].strip()
        elif tag == "form":
            self._form = {"action": urljoin(self.base, a.get("action") or ""), "method": (a.get("method") or "get").lower(),
                          "enctype": (a.get("enctype") or "").lower(), "campos": [], "imgs": [], "txt": "", "fid": a.get("id") or ""}
        elif tag == "label":
            self._lab = {"for": a.get("for") or "", "t": "", "de": len(self._form["campos"]) if self._form is not None else -1}
        elif self._form is not None and tag == "input":
            tipo = (a.get("type") or "text").lower()
            self._form["campos"].append({"name": a.get("name") or "", "type": tipo, "value": a.get("value") or ("on" if tipo in ("checkbox", "radio") else ""),
                                         "ph": a.get("placeholder") or "", "id": a.get("id") or "", "checked": "checked" in a,
                                         "req": "required" in a, "max": a.get("maxlength") or "", "antes": self._form["txt"][-60:],
                                         "lab": self._lab["t"] if self._lab else "", "auto": a.get("autocomplete") or ""})
        elif self._form is not None and tag == "textarea":
            self._ta = {"name": a.get("name") or "", "type": "textarea", "value": "", "ph": a.get("placeholder") or "", "id": a.get("id") or "",
                        "req": "required" in a, "antes": self._form["txt"][-60:], "lab": self._lab["t"] if self._lab else ""}
        elif self._form is not None and tag == "select":
            self._sel = {"name": a.get("name") or "", "type": "select", "opcoes": [], "id": a.get("id") or "", "req": "required" in a,
                         "antes": self._form["txt"][-60:], "lab": self._lab["t"] if self._lab else ""}
        elif self._sel is not None and tag == "option":
            self._opt = {"v": a.get("value"), "t": "", "sel": "selected" in a}
        elif self._form is not None and tag == "button":
            self._btn = {"name": a.get("name") or "", "type": (a.get("type") or "submit").lower(), "value": a.get("value") or "", "texto": "", "id": a.get("id") or ""}

    def handle_endtag(self, tag):
        if tag in _PULA:
            self._pula = max(0, self._pula - 1)
            return
        if tag == "head":
            self._head = False
        elif tag == "title":
            self._em_titulo = False
        elif tag == "a" and self._a is not None:
            self._a["t"] = " ".join(self._a["t"].split())[:200]
            self._a["fim"] = self.n
            self.links.append(self._a)
            self._a = None
        elif tag == "form" and self._form is not None:
            self.forms.append(self._form)
            self._form = None
        elif tag == "label" and self._lab is not None:
            if self._lab["for"]:
                self.rotulos[self._lab["for"]] = " ".join(self._lab["t"].split())[:80]
            elif self._form is not None and self._lab["de"] >= 0:    # <label><input> texto</label>: o texto é o rótulo do campo de dentro
                for c in self._form["campos"][self._lab["de"]:]:
                    if not c.get("lab"):
                        c["lab"] = " ".join(self._lab["t"].split())[:80]
            self._lab = None
        elif tag == "option" and self._opt is not None and self._sel is not None:
            t = " ".join(self._opt["t"].split())[:80]
            self._sel["opcoes"].append({"v": self._opt["v"] if self._opt["v"] is not None else t, "t": t, "sel": self._opt["sel"]})
            self._opt = None
        elif tag == "select" and self._sel is not None:
            if self._form is not None:
                self._form["campos"].append(self._sel)
            self._sel = None
        elif tag == "textarea" and self._ta is not None:
            if self._form is not None:
                self._form["campos"].append(self._ta)
            self._ta = None
        elif tag == "button" and self._btn is not None:
            if self._form is not None and self._btn["type"] == "submit":
                self._btn["texto"] = " ".join(self._btn["texto"].split())[:40]
                self._form["campos"].append(self._btn)
            self._btn = None
        if tag in _BLOCO and not self._pula:
            self._poe("\n")

    def handle_data(self, d):
        if self._em_titulo:
            self.titulo += d
            return
        if self._pula or self._head:
            return
        if self._opt is not None:
            self._opt["t"] += d
            return
        if self._sel is not None:
            return
        if self._ta is not None:
            self._ta["value"] += d
            return
        if self._btn is not None:
            self._btn["texto"] += d
        if self._lab is not None:
            self._lab["t"] += d
        if self._form is not None:
            self._form["txt"] = (self._form["txt"] + d)[-400:]
        if self._a is not None:
            self._a["t"] += d
        if self._form is not None and (self._lab is not None or self._btn is not None):
            return                      # rótulos e botões de formulário aparecem no próprio formulário do leitor, não no texto
        self._poe(d)


def _decodifica(corpo: bytes, tipo: str) -> str:
    m = re.search(r"charset=([\w-]+)", tipo or "")
    cs = m.group(1) if m else None
    if not cs:
        m = re.search(rb"<meta[^>]+charset=[\"']?([\w-]+)", corpo[:3000], re.I)
        cs = m.group(1).decode("ascii", "replace") if m else "utf-8"
    try:
        txt = corpo.decode(cs, "replace")
    except LookupError:
        txt = corpo.decode("utf-8", "replace")
    if "\ufffd" in txt[:20000]:      # o cabeçalho mentiu sobre a codificação (comum): tenta a que a própria página declara, depois latin-1
        m = re.search(rb"<meta[^>]+charset=[\"']?([\w-]+)", corpo[:3000], re.I)
        for alt in ([m.group(1).decode("ascii", "replace")] if m else []) + ["utf-8", "cp1252"]:
            try:
                t2 = corpo.decode(alt, "replace")
            except LookupError:
                continue
            if "\ufffd" not in t2[:20000]:
                return t2
    return txt


def _limpa(texto: str) -> str:
    linhas = [" ".join(l.split()) for l in texto.replace("\r", "\n").split("\n")]
    out, vazio = [], False
    for l in linhas:
        if l:
            out.append(l)
            vazio = False
        elif not vazio and out:
            out.append("")
            vazio = True
    return "\n".join(out).strip()


def _url_dentro(url: str) -> str:
    """Links de buscador que passam por um redirecionador (…?redirect_url=http://xxx.onion): devolve o destino."""
    for _, v in parse_qsl(urlsplit(url).query):
        if re.match(r"^https?://", v) and ".onion" in v:
            return v
    return url


def ler(r: dict) -> dict:
    """Transforma a resposta do site em {titulo, texto, links, imgs, forms, tipo}."""
    tipo = r["tipo"]
    corpo = r["corpo"]
    if tipo.startswith("image/") or corpo[:4] in (b"\x89PNG", b"\xff\xd8\xff\xe0", b"\xff\xd8\xff\xe1", b"GIF8", b"RIFF"):
        return {"titulo": r["url"].rsplit("/", 1)[-1], "texto": "", "links": [], "imgs": [{"url": r["url"], "alt": "", "w": 0, "h": 0, "pos": 0, "link": ""}],
                "forms": [], "tipo": "imagem", "refresh": "", "espera": 0}
    s = _decodifica(corpo, tipo)
    if "html" not in tipo and "<html" not in s[:2000].lower() and "<body" not in s[:4000].lower() and "<a " not in s[:8000].lower():
        return {"titulo": r["url"].rsplit("/", 1)[-1], "texto": _limpa(s), "links": [], "imgs": [], "forms": [], "tipo": "texto", "refresh": "", "espera": 0}
    L = _Leitor(r["url"])
    try:
        L.feed(s)
        L.close()
    except Exception:
        pass
    bruto = "".join(L.txt)
    links, vistos = [], set()
    for a in L.links:
        u = _url_dentro(a["url"]).split("#")[0]
        if urlsplit(u).scheme not in ("http", "https"):
            continue
        a = {**a, "url": u}
        links.append(a)
    imgs, visto_i = [], set()
    for i in L.imgs:
        if i["url"] in visto_i or urlsplit(i["url"]).scheme not in ("http", "https"):
            continue
        visto_i.add(i["url"])
        imgs.append(i)
    for a in links:                                  # links que apontam direto para um arquivo de imagem
        if IMG_EXT.search(urlsplit(a["url"]).path) and a["url"] not in visto_i:
            visto_i.add(a["url"])
            imgs.append({"url": a["url"], "alt": a["t"], "w": 0, "h": 0, "pos": a["pos"], "link": ""})
    for f in L.forms:                                # rótulos <label for="…"> nos campos
        for c in f["campos"]:
            if not c.get("lab") and c.get("id") and c["id"] in L.rotulos:
                c["lab"] = L.rotulos[c["id"]]
    return {"titulo": " ".join(html.unescape(L.titulo).split())[:200], "texto": _limpa(bruto), "bruto": bruto, "links": links,
            "imgs": imgs, "forms": L.forms, "tipo": "pagina", "refresh": L.refresh, "espera": L.espera}


def imagens_boas(imgs: list[dict]) -> list[dict]:
    """Tira ícones, logos e pixels de rastreio: ficam as imagens de conteúdo."""
    out = []
    for i in imgs:
        caminho = urlsplit(i["url"]).path
        if (i["w"] and i["w"] < 64) or (i["h"] and i["h"] < 64):
            continue
        if caminho.lower().endswith((".svg", ".ico")) or _ICONE.search(caminho.rsplit("/", 1)[-1]):
            continue
        out.append(i)
    return out


# ---------------------------------------------------------------- abrir uma página (o que a Athena usa)
_BARREIRA = re.compile(r"captcha|ddos|anti-?bot|you are in (?:the )?(?:queue|line)|queue position|your position|please wait|"
                       r"checking your (?:browser|connection)|verif(?:y|ying) (?:that )?you(?:'re| are) (?:a )?human|are you (?:a )?(?:human|robot)|"
                       r"prove you(?:'re| are) human|access (?:queue|denied)|endgame|solve (?:the|this)|enter the (?:code|characters)", re.I)
_CAPTCHA_CAMPO = re.compile(r"captcha|code|answer|solve|verif|challenge|human|security|cap\b|txt_?cap", re.I)
_TIPOS_TEXTO = ("text", "password", "email", "number", "search", "tel", "url", "textarea", "date", "")


def _campos_vis(f: dict) -> list[dict]:
    return [c for c in f["campos"] if c.get("name") and c["type"] not in ("hidden", "submit", "button", "image", "reset", "file")]


def _tipo_form(f: dict) -> str:
    vis = _campos_vis(f)
    senhas = sum(c["type"] == "password" for c in vis)
    if f["imgs"] or any(_CAPTCHA_CAMPO.search(" ".join((c.get("name", ""), c.get("id", ""), c.get("ph", ""), c.get("lab", "")))) for c in vis
                        if c["type"] in _TIPOS_TEXTO and c["type"] != "password"):
        return "captcha" if not senhas else "login"
    if senhas >= 2:
        return "cadastro"
    if senhas == 1:
        return "login"
    textos = [c for c in vis if c["type"] in _TIPOS_TEXTO]
    if len(textos) == 1 and f["method"] == "get" and _CAMPO_BUSCA.match(textos[0]["name"]):
        return "busca"
    return "formulario"


_forms: "dict[str, dict]" = {}


def _rotulo(c: dict) -> str:
    for t in (c.get("lab"), c.get("ph")):
        t = " ".join((t or "").split()).strip(" :*")
        if t:
            return t[:60]
    antes = " ".join((c.get("antes") or "").split()).strip(" :*")
    if antes and len(antes) <= 40:
        return antes
    n = c.get("name") or "campo"
    return re.sub(r"[_\-\[\]]+", " ", n).strip().capitalize()[:40]


def registra_forms(pagina_url: str, forms: list[dict]) -> list[dict]:
    """Guarda os formulários da página (com os campos escondidos) e devolve a versão para a tela, sem nada escondido."""
    out = []
    for f in forms[:6]:
        tipo = _tipo_form(f)
        vis = _campos_vis(f)
        if not vis and not f["imgs"]:
            continue
        fid = uuid.uuid4().hex[:12]
        _forms[fid] = {**f, "url": pagina_url, "tipo": tipo}
        while len(_forms) > 60:
            _forms.pop(next(iter(_forms)))
        campos, radios = [], set()
        for c in vis:
            if c["type"] == "radio":
                if c["name"] in radios:
                    continue
                radios.add(c["name"])
                ops = [{"v": x["value"], "t": _rotulo(x) if (x.get("lab") or x.get("antes")) else x["value"], "sel": x.get("checked")}
                       for x in vis if x["type"] == "radio" and x["name"] == c["name"]]
                campos.append({"n": c["name"], "tipo": "radio", "rotulo": re.sub(r"[_\-]+", " ", c["name"]).capitalize(), "opcoes": ops, "req": c.get("req")})
                continue
            item = {"n": c["name"], "tipo": c["type"] or "text", "rotulo": _rotulo(c), "req": bool(c.get("req")), "max": c.get("max") or ""}
            if c["type"] == "select":
                item["opcoes"] = c.get("opcoes") or []
            elif c["type"] == "checkbox":
                item["v"], item["checked"] = c.get("value") or "on", bool(c.get("checked"))
            elif c["type"] != "password":
                item["valor"] = (c.get("value") or "")[:2000]
            if tipo == "captcha" and _CAPTCHA_CAMPO.search(" ".join((c.get("name", ""), c.get("id", ""), c.get("ph", ""), c.get("lab", "")))):
                item["captcha"] = True
            campos.append(item)
        botoes = [{"k": f"{n}", "texto": (b.get("texto") or b.get("value") or "Enviar")[:30]}
                  for n, b in enumerate(f["campos"]) if b["type"] in ("submit", "image")]
        caps = []
        for im in f["imgs"][:3]:
            caps.append(registra_captcha(im["src"], pagina_url, im.get("alt") or ""))
        titulo = {"login": "Entrar no site", "cadastro": "Criar conta", "captcha": "Verificação (captcha)", "busca": "Pesquisar neste site"}.get(tipo, "Formulário")
        out.append({"id": fid, "tipo": tipo, "titulo": titulo, "campos": campos, "botoes": botoes, "captcha": caps,
                    "metodo": f["method"].upper(), "destino": urlsplit(f["action"] or pagina_url).netloc})
    return out


def _barreira(p: dict, forms: list[dict], texto: str) -> dict | None:
    if any(f["tipo"] == "captcha" for f in forms):
        return {"tipo": "captcha", "msg": "Este site pede uma verificação anti-robô (captcha) antes de mostrar o conteúdo."}
    if p.get("refresh") and _BARREIRA.search(texto[:3000]):
        return {"tipo": "fila", "msg": "Este site colocou a visita numa fila de espera (proteção anti-DDoS)."}
    if len(texto) < 2500 and _BARREIRA.search(texto):
        return {"tipo": "verificacao", "msg": "Este site mostrou uma página de proteção anti-robô em vez do conteúdo."}
    return None


def _processa(r: dict, avisar=None, hops: int = 0) -> dict:
    """Resposta do site → o que a Athena mostra: texto, links, imagens trancadas, formulários, barreira, arquivo."""
    diz = avisar or (lambda e: None)
    host = urlsplit(r["url"]).hostname or ""
    if r.get("arquivo"):
        dl = preparar_download(r["url"], r.get("referer") or "", r.get("nome") or "", r.get("tamanho") or 0)
        return {"url": r["url"], "titulo": dl["nome"], "texto": "", "links": [], "imgs": [], "n_imgs": 0, "status": r["status"],
                "tentativas": r.get("tentativas", 1), "tipo": "arquivo", "vazia": False, "forms": [], "barreira": None,
                "download": dl, "sessao": host in _cookies, "host": host}
    p = ler(r)
    # fila de espera do anti-DDoS: "aguarde N segundos" → espera e segue sozinha (até 4 vezes, no máximo 25 s cada)
    while p["tipo"] == "pagina" and p["refresh"] and hops < 4 and p.get("espera", 0) <= 25 and \
            (len(p["texto"]) < 600 or _BARREIRA.search(p["texto"][:3000])) and not any(_tipo_form(f) == "captcha" for f in p["forms"]):
        hops += 1
        if p.get("espera"):
            diz({"type": "info", "msg": f"Tor: o site pediu para esperar {p['espera']} s (fila de proteção); aguardando…"})
            time.sleep(p["espera"])
        try:
            r2 = buscar(p["refresh"], avisar, referer=r["url"], parar_se_arquivo=True)
        except TorErro:
            break
        if r2.get("arquivo"):
            return _processa(r2, avisar, hops)
        r, p = r2, ler(r2)
    texto = esconde(p["texto"])
    if texto:
        t2 = _filtro("texto", r["url"], p["titulo"], texto, padrao=texto)
        if t2 is None:
            raise TorErro("o seu filtro (dados/tor/filtros.py) bloqueou esta página", codigo="filtro")
        texto = str(t2)
    links, vistos = [], set()
    for a in p["links"]:
        h = urlsplit(a["url"]).hostname or ""
        if a["url"] in vistos or bloqueado(h):
            continue
        vistos.add(a["url"])
        l = {"t": esconde(a["t"] or a["title"] or h), "url": a["url"]}
        if ARQ_EXT.search(urlsplit(a["url"]).path):
            l["arquivo"] = True
        links.append(l)
    imgs = [i for i in imagens_boas(p["imgs"]) if not bloqueado(urlsplit(i["url"]).hostname or "")]
    forms = registra_forms(r["url"], p["forms"])
    return {"url": r["url"], "titulo": p["titulo"] or host, "texto": texto, "links": links,
            "imgs": registra_imagens(r["url"], p["titulo"], imgs), "n_imgs": len(imgs), "status": r["status"],
            "tentativas": r.get("tentativas", 1), "tipo": p["tipo"], "vazia": not texto.strip() and not imgs and not forms,
            "forms": forms, "barreira": _barreira(p, forms, texto), "sessao": host in _cookies, "host": host}


def abrir(url: str, avisar=None) -> dict:
    """Abre e lê uma página. Devolve {url, titulo, texto, links, imgs, forms, barreira, download?, status, tentativas}."""
    esperar(avisar=avisar)
    r = buscar(url, avisar, parar_se_arquivo=True)
    return _processa(r, avisar)


def _multipart(pares: list[tuple[str, str]]) -> tuple[bytes, str]:
    b = "----AthenaForm" + uuid.uuid4().hex[:16]
    out = io.BytesIO()
    for n, v in pares:
        out.write(f"--{b}\r\nContent-Disposition: form-data; name=\"{n}\"\r\n\r\n".encode())
        out.write(str(v).encode("utf-8") + b"\r\n")
    out.write(f"--{b}--\r\n".encode())
    return out.getvalue(), f"multipart/form-data; boundary={b}"


def enviar_form(fid: str, pares: list, botao: str = "", avisar=None) -> dict:
    """O Senhor preencheu um formulário no leitor: monta o envio como um navegador faria (com os campos escondidos)
    e manda pelo Tor, na mesma sessão. O que ele digitou não vai para a IA, nem para o registro."""
    f = _forms.get(fid)
    if not f:
        raise TorErro("esse formulário expirou (a página mudou ou o Modo Tor reiniciou): abra a página de novo", codigo="sumiu")
    esperar(avisar=avisar)
    dados: dict[str, list[str]] = {}
    for n, v in pares or []:
        dados.setdefault(str(n), []).append(str(v))
    saida: list[tuple[str, str]] = []
    radio_feito, botao_usado = set(), False
    for k, c in enumerate(f["campos"]):
        n, t = c.get("name") or "", c["type"]
        if not n:
            continue
        if t in ("submit", "image"):
            if not botao_usado and (botao == str(k) or (not botao and not any(str(x) == botao for x in range(len(f["campos"]))))):
                if t == "image":
                    saida += [(n + ".x", "1"), (n + ".y", "1")]
                else:
                    saida.append((n, c.get("value") or ""))
                botao_usado = True
            continue
        if t in ("button", "reset", "file"):
            continue
        if t == "hidden":
            saida.append((n, c.get("value") or ""))
        elif t == "checkbox":
            if (c.get("value") or "on") in dados.get(n, []):
                saida.append((n, c.get("value") or "on"))
        elif t == "radio":
            if n not in radio_feito and c.get("value") in dados.get(n, []):
                saida.append((n, c["value"]))
                radio_feito.add(n)
        elif t == "select":
            v = (dados.get(n) or [None])[0]
            if v is None:
                sel = next((o for o in c.get("opcoes") or [] if o["sel"]), (c.get("opcoes") or [None])[0])
                v = sel["v"] if sel else ""
            saida.append((n, v))
        else:
            vs = dados.get(n) or []
            saida.append((n, vs.pop(0) if vs else (c.get("value") or "")))
    acao = f["action"] or f["url"]
    if f["method"] == "get":
        p = urlsplit(acao)
        url, corpo, tipo = urlunsplit((p.scheme, p.netloc, p.path or "/", urlencode(saida), "")), None, ""
    elif "multipart" in f.get("enctype", ""):
        corpo, tipo = _multipart(saida)
        url = acao
    else:
        url, corpo, tipo = acao, urlencode(saida).encode("utf-8"), "application/x-www-form-urlencoded"
    host = urlsplit(url).hostname or ""
    diz = avisar or (lambda e: None)
    diz({"type": "info", "msg": f"Tor: enviando o formulário ({f['tipo']}) para {host[:22]}…"})
    r = buscar(url, avisar, referer=f["url"], dados=corpo, tipo_dados=tipo, parar_se_arquivo=True)
    r["referer"] = f["url"]
    res = _processa(r, avisar)
    res["enviado"] = f["tipo"]
    return res


# ---------------------------------------------------------------- downloads (só com a confirmação do Senhor)
_dls: "dict[str, dict]" = {}
_RESERVADOS = {"con", "prn", "aux", "nul"} | {f"com{i}" for i in range(1, 10)} | {f"lpt{i}" for i in range(1, 10)}


def _nome_seguro(nome: str) -> str:
    from urllib.parse import unquote
    n = unquote(os.path.basename((nome or "").replace("\\", "/")))
    n = re.sub(r'[<>:"/\\|?*\x00-\x1f]+', "_", n).strip(" .")[:120] or "arquivo"
    raiz, ext = os.path.splitext(n)
    if raiz.lower() in _RESERVADOS:
        n = "_" + n
    return n


def pasta_downloads() -> str:
    # no Athena System os downloads do Tor ficam onde o Senhor procura: Downloads/Tor (antes: escondidos nos dados da Athena)
    if os.environ.get("ATHENA_SISTEMA") == "1":
        d = os.path.join(os.environ.get("ATHENA_OS_CASA") or os.path.expanduser("~"), "Downloads", "Tor")
        os.makedirs(d, exist_ok=True)
        return d
    d = _dir("downloads")
    os.makedirs(d, exist_ok=True)
    return d


def _dl_pub(d: dict) -> dict:
    return {k: d.get(k) for k in ("id", "nome", "host", "url", "fase", "bytes", "total", "erro", "perigoso", "ext", "caminho", "velocidade")}


def preparar_download(url: str, pagina: str = "", nome: str = "", tamanho: int = 0) -> dict:
    """Registra o arquivo e espera o Senhor confirmar. Nada é baixado aqui."""
    url = normaliza(url)
    host = urlsplit(url).hostname or ""
    if bloqueado(host):
        raise TorErro("endereço bloqueado (lista do Ahmia)", codigo="bloqueado")
    for d in _dls.values():                         # o mesmo arquivo já pedido e ainda não resolvido: reaproveita
        if d["url"] == url and d["fase"] in ("confirmar", "baixando"):
            return _dl_pub(d)
    nome = _nome_seguro(nome or urlsplit(url).path.rsplit("/", 1)[-1] or host[:12])
    ext = nome.rsplit(".", 1)[-1].lower() if "." in nome else ""
    did = uuid.uuid4().hex[:12]
    _dls[did] = {"id": did, "url": url, "pagina": pagina, "nome": nome, "host": host, "fase": "confirmar", "bytes": 0, "total": tamanho or 0,
                 "erro": "", "perigoso": ext in PERIGOSOS, "ext": ext, "caminho": "", "cancelar": False, "velocidade": 0}
    while len(_dls) > 50:
        velho = next((k for k, v in _dls.items() if v["fase"] not in ("baixando",)), None)
        if not velho:
            break
        _dls.pop(velho)
    return _dl_pub(_dls[did])


def confirmar_download(did: str) -> dict:
    d = _dls.get(did)
    if not d:
        raise TorErro("esse download não existe mais", codigo="sumiu")
    if d["fase"] != "confirmar":
        return _dl_pub(d)
    if not _filtro("arquivo", d["url"], d["nome"]):
        d.update(fase="falhou", erro="o seu filtro (dados/tor/filtros.py) não deixou baixar este arquivo")
        return _dl_pub(d)
    d["fase"] = "baixando"
    threading.Thread(target=_baixa, args=(d,), daemon=True).start()
    return _dl_pub(d)


def _baixa(d: dict) -> None:
    pasta = pasta_downloads()
    parte = os.path.join(pasta, f".{d['id']}.part")
    try:
        esperar(limite=120)
        t0 = time.time()

        def destino(resp):
            tipo = (resp.getheader("Content-Type") or "").lower()
            if "text/html" in tipo and d["ext"] not in ("html", "htm"):
                raise TorErro("o site devolveu uma PÁGINA em vez do arquivo (pode pedir login ou captcha antes): abra o link no leitor", codigo="pagina")
            n = _nome_disp(resp.getheader("Content-Disposition") or "")
            if n:
                d["nome"] = _nome_seguro(n)
                d["ext"] = d["nome"].rsplit(".", 1)[-1].lower() if "." in d["nome"] else d["ext"]
                d["perigoso"] = d["perigoso"] or d["ext"] in PERIGOSOS
            tl = resp.getheader("Content-Length") or ""
            d["total"] = int(tl) if tl.isdigit() else d["total"]
            if d["total"] > DOWNLOAD_MAX:
                raise TorErro(f"o arquivo tem {d['total'] // 1_000_000} MB, acima do limite de {DOWNLOAD_MAX // 1_000_000} MB (TOR_DOWNLOAD_MAX_MB no .env)", codigo="grande")
            d["bytes"] = 0
            ult = (time.time(), 0)
            with open(parte, "wb") as fh:
                while True:
                    if d["cancelar"]:
                        raise TorErro("cancelado", codigo="cancelado")
                    b = resp.read(65536)
                    if not b:
                        break
                    fh.write(b)
                    d["bytes"] += len(b)
                    if d["bytes"] > DOWNLOAD_MAX:
                        raise TorErro(f"passou do limite de {DOWNLOAD_MAX // 1_000_000} MB", codigo="grande")
                    agora = time.time()
                    if agora - ult[0] >= 1:
                        d["velocidade"] = int((d["bytes"] - ult[1]) / (agora - ult[0]))
                        ult = (agora, d["bytes"])
            if d["total"] and d["bytes"] < d["total"]:
                raise TorErro(f"a conexão caiu no meio ({d['bytes'] // 1024} de {d['total'] // 1024} KB)", True)
            return d["bytes"]

        r = buscar(d["url"], referer=d["pagina"], destino=destino, limite=180)
        if r["status"] >= 400:
            raise TorErro(f"o site respondeu {r['status']} (arquivo apagado, protegido ou exige login)", codigo=str(r["status"]))
        final = os.path.join(pasta, d["nome"])
        raiz, ext = os.path.splitext(final)
        k = 1
        while os.path.exists(final):
            final = f"{raiz} ({k}){ext}"
            k += 1
        os.replace(parte, final)
        d.update(fase="pronto", caminho=final, nome=os.path.basename(final), velocidade=int(d["bytes"] / max(0.1, time.time() - t0)))
        _nota(f"download pronto: {d['nome']} ({d['bytes'] // 1024} KB)")
    except Exception as e:
        msg = str(e) if isinstance(e, TorErro) else f"{type(e).__name__}: {e}"
        d.update(fase="cancelado" if d["cancelar"] else "falhou", erro="" if d["cancelar"] else msg[:240])
    finally:
        try:
            if os.path.exists(parte):
                os.remove(parte)
        except OSError:
            pass


def downloads() -> list[dict]:
    return [_dl_pub(d) for d in reversed(list(_dls.values()))]


def estado_download(did: str) -> dict | None:
    d = _dls.get(did)
    return _dl_pub(d) if d else None


def cancelar_download(did: str) -> bool:
    d = _dls.get(did)
    if not d:
        return False
    if d["fase"] == "confirmar":
        d["fase"] = "cancelado"
        return True
    d["cancelar"] = True
    return d["fase"] == "baixando"


def abrir_pasta() -> bool:
    """Abre a pasta de downloads no Explorador (no PC do Senhor)."""
    d = pasta_downloads()
    try:
        if os.name == "nt":
            os.startfile(d)                       # noqa: só a pasta; a Athena nunca abre os arquivos baixados
        elif sys.platform == "darwin":
            subprocess.Popen(["open", d])
        else:
            subprocess.Popen(["xdg-open", d], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
        return True
    except Exception:
        return False


# ---------------------------------------------------------------- buscadores (qualquer um: ela descobre o formulário)
_CAMPO_BUSCA = re.compile(r"^(?:q|query|search|s|keyword|keywords|term|terms|text|p|k|w|qs|sq)$", re.I)


def _modelo_busca(pagina: dict) -> str | None:
    """Acha o formulário de busca da página e devolve o endereço-modelo, com {q} no lugar dos termos."""
    melhor = None
    for f in pagina["forms"]:
        textos = [c for c in f["campos"] if c["type"] in ("text", "search", "textarea", "") and c["name"]]
        if not textos or f["method"] != "get":
            continue
        campo = next((c for c in textos if _CAMPO_BUSCA.match(c["name"])), textos[0])
        nota = (2 if _CAMPO_BUSCA.match(campo["name"]) else 0) + (1 if "search" in (f["action"] + campo["ph"]).lower() else 0) - len(textos) * 0.1
        extras = [(c["name"], c["value"]) for c in f["campos"] if c["name"] and c is not campo and c["type"] in ("hidden", "submit") and (c["type"] == "hidden" or c["value"])]
        p = urlsplit(f["action"])
        qs = urlencode(parse_qsl(p.query) + [(n, v) for n, v in extras if n != campo["name"]])
        modelo = urlunsplit((p.scheme, p.netloc, p.path or "/", (qs + "&" if qs else "") + quote(campo["name"]) + "={q}", ""))
        if not melhor or nota > melhor[0]:
            melhor = (nota, modelo)
    return melhor[1] if melhor else None


def resultados(pagina: dict, motor: str) -> list[dict]:
    """Os resultados de uma página de busca: todo link para OUTRO site, com o título e o texto que vem junto.
    Não depende do desenho do buscador (se ele mudar a aparência, continua funcionando)."""
    host_motor = (urlsplit(motor).hostname or "").lower()
    bruto = pagina.get("bruto") or ""
    cands = []
    for a in pagina["links"]:
        h = (urlsplit(a["url"]).hostname or "").lower()
        if not h or h == host_motor or bloqueado(h):
            continue
        if host_motor.endswith(".onion") and not h.endswith(".onion"):
            continue                                  # num buscador .onion, link para a web normal é propaganda/rodapé
        cands.append(a)
    out, vistos = [], {}
    todos = pagina["links"]
    for a in cands:
        chave = a["url"].rstrip("/")
        # o trecho vai até o PRÓXIMO link para outro endereço (seja resultado, anúncio ou endereço bloqueado):
        # assim o texto de um resultado barrado nunca "vaza" para o resultado de cima
        prox = next((b["pos"] for b in todos if b["pos"] >= a["fim"] and b["url"].rstrip("/") != chave), None)
        fim = prox if prox is not None else min(len(bruto), a["fim"] + 600)
        trecho = esconde(" ".join(bruto[a["fim"]:fim].split())[:260])
        titulo = a["t"] or a["title"]
        if chave in vistos:                           # o mesmo resultado aparece 2 vezes (título e endereço): junta
            r = vistos[chave]
            if titulo and (not r["titulo"] or ".onion" in r["titulo"]) and ".onion" not in titulo:
                r["titulo"] = titulo
            if len(trecho) > len(r["trecho"]):
                r["trecho"] = trecho
            continue
        r = {"titulo": esconde(titulo), "url": a["url"], "trecho": trecho}
        vistos[chave] = r
        out.append(r)
    for r in out:
        if not r["titulo"] or r["titulo"].startswith("http"):
            r["titulo"] = (r["trecho"][:70] or urlsplit(r["url"]).hostname[:20] + "…")
    return out


_ONION_SOLTO = re.compile(r"(?:[a-z0-9-]+\.)*[a-z2-7]{56}\.onion", re.I)


def esconde(texto: str) -> str:
    """Tira do texto qualquer endereço que esteja na lista de bloqueio (mesmo escrito por extenso, sem ser link)."""
    if not texto or ".onion" not in texto:
        return texto
    return _ONION_SOLTO.sub(lambda m: "[endereço bloqueado]" if bloqueado(m.group(0)) else m.group(0), texto)


def favorito(nome: str) -> dict | None:
    c = _cfg()["favoritos"]
    n = _chave(nome)
    if n in c:
        return {"nome": n, **c[n]}
    for k, v in c.items():
        if n and (n in k or k in n):
            return {"nome": k, **v}
    if n in ("ahmia", "padrao", ""):
        return {"nome": "ahmia", "link": f"http://{AHMIA_ONION}/", "busca": f"http://{AHMIA_ONION}/search/?q={{q}}"}
    return None


def _chave(nome: str) -> str:
    import unicodedata
    n = "".join(ch for ch in unicodedata.normalize("NFD", (nome or "").lower()) if unicodedata.category(ch) != "Mn")
    return re.sub(r"[^a-z0-9]+", " ", n).strip()


def salvar_favorito(nome: str, link: str) -> dict:
    n = _chave(nome)
    if not n:
        raise TorErro("faltou o nome do favorito", codigo="endereco")
    url = link.strip()
    busca = None
    if "{q}" in url or "%s" in url:
        busca = url.replace("%s", "{q}")
        url = normaliza(busca.split("?")[0])
    else:
        url = normaliza(url)
    c = _cfg()
    c["favoritos"][n] = {"link": url, **({"busca": busca} if busca else {})}
    _salva(c)
    return {"nome": n, "link": url}


def apagar_favorito(nome: str) -> bool:
    c = _cfg()
    ok = c["favoritos"].pop(_chave(nome), None) is not None
    _salva(c)
    return ok


def pesquisar(onde: str, termos: str, avisar=None) -> dict:
    """Pesquisa `termos` num buscador .onion. `onde` = endereço, nome de um favorito, ou vazio (Ahmia).
    Devolve {motor, url, resultados: [{titulo, url, trecho}], texto, links, imgs}."""
    esperar(avisar=avisar)
    diz = avisar or (lambda e: None)
    termos = " ".join((termos or "").split())
    if not termos:
        raise TorErro("faltou dizer o que pesquisar", codigo="endereco")
    onde = (onde or "").strip()
    fav, modelo, casa = None, None, None
    if onde and (".onion" in onde.lower() or "://" in onde):
        if "{q}" in onde or "%s" in onde:
            modelo = onde.replace("%s", "{q}")
            casa = normaliza(modelo.split("?")[0])
        else:
            casa = normaliza(onde)
            # o Senhor já mandou o endereço da busca pronto? (…/search?q=algo)
            fav = next((v for v in _cfg()["favoritos"].values() if urlsplit(v.get("link", "")).hostname == urlsplit(casa).hostname), None)
            modelo = (fav or {}).get("busca")
    else:
        fav = favorito(onde)
        if not fav:
            raise TorErro(f"não tenho o endereço do buscador \"{onde}\". O Senhor pode mandar o link dele junto com o pedido, "
                          f"ou dizer \"salva <link> como {onde}\" (fica guardado para as próximas vezes).", codigo="favorito")
        casa, modelo = fav["link"], fav.get("busca")
    nome = (fav or {}).get("nome") or urlsplit(casa).hostname[:16] + "…"
    if not modelo:
        diz({"type": "info", "msg": f"Tor: abrindo {nome} para achar o campo de busca"})
        inicio = ler(buscar(casa, avisar))
        modelo = _modelo_busca(inicio)
        if not modelo:
            base = urlunsplit(urlsplit(casa)._replace(path="/", query=""))
            for tenta in (base + "search?q={q}", base + "?q={q}", base + "search/?q={q}"):
                try:
                    pag = ler(buscar(tenta.replace("{q}", quote(termos)), avisar, referer=casa))
                    if resultados(pag, casa):
                        modelo = tenta
                        break
                except TorErro:
                    continue
        if not modelo:
            raise TorErro(f"abri {nome}, mas não achei um campo de busca na página (o site pode ter mudado, ou esse endereço "
                          "não é a página inicial do buscador).", codigo="busca")
        # guarda o modelo: da próxima vez é uma viagem só
        c = _cfg()
        for k, v in c["favoritos"].items():
            if urlsplit(v.get("link", "")).hostname == urlsplit(casa).hostname:
                v["busca"] = modelo
                _salva(c)
    url = modelo.replace("{q}", quote(termos))
    diz({"type": "info", "msg": f"Tor: pesquisando \"{termos}\" em {nome}"})
    r = buscar(url, avisar, referer=casa)
    pag = ler(r)
    res = resultados(pag, r["url"])
    if res:
        filtrados = []
        for x in res:
            if _filtro("link", x["url"]):
                filtrados.append(x)
        res = filtrados
    texto = esconde(pag["texto"])
    if texto:
        t2 = _filtro("texto", r["url"], pag["titulo"], texto, padrao=texto)
        texto = "" if t2 is None else str(t2)
    return {"motor": nome, "url": r["url"], "termos": termos, "resultados": res[:40], "texto": texto,
            "tentativas": r.get("tentativas", 1), "status": r["status"], "titulo": pag["titulo"]}


# ---------------------------------------------------------------- imagens trancadas (só baixam com o clique do Senhor)
_imgs: dict[str, dict] = {}
MAX_REGISTRO = 300


def registra_captcha(src: str, pagina: str, alt: str = "") -> dict:
    iid = uuid.uuid4().hex[:14]
    if src.lower().startswith("data:"):
        import base64
        cab, _, b64 = src.partition(",")
        try:
            dados = base64.b64decode(b64) if ";base64" in cab.lower() else b64.encode()
        except Exception:
            dados = b""
        _imgs[iid] = {"dados": dados, "pagina": pagina, "captcha": True}
    else:
        _imgs[iid] = {"url": src, "pagina": pagina, "captcha": True}
    return {"id": iid, "alt": alt[:80]}


def registra_imagens(pagina: str, titulo: str, imgs: list[dict]) -> list[dict]:
    """Guarda SÓ o endereço de cada imagem (nenhum byte é baixado) e devolve os cartões trancados."""
    out = []
    for i in imgs[:60]:
        iid = uuid.uuid4().hex[:14]
        p = urlsplit(i["url"])
        _imgs[iid] = {"url": i["url"], "pagina": pagina}
        out.append({"id": iid, "host": p.hostname or "", "nome": (p.path.rsplit("/", 1)[-1] or "imagem")[:80], "alt": i.get("alt") or "",
                    "w": i.get("w") or 0, "h": i.get("h") or 0, "pagina": pagina, "titulo": titulo[:120]})
    while len(_imgs) > MAX_REGISTRO:
        _imgs.pop(next(iter(_imgs)))
    return out


_MAGIA = [(b"\x89PNG\r\n\x1a\n", "image/png"), (b"\xff\xd8\xff", "image/jpeg"), (b"GIF87a", "image/gif"), (b"GIF89a", "image/gif"), (b"BM", "image/bmp")]


def _mime(d: bytes) -> str | None:
    for m, t in _MAGIA:
        if d.startswith(m):
            return t
    if d[:4] == b"RIFF" and d[8:12] == b"WEBP":
        return "image/webp"
    if d[4:12] in (b"ftypavif", b"ftypavis"):
        return "image/avif"
    return None


def baixar_imagem(iid: str) -> tuple[bytes, str]:
    """O Senhor clicou: baixa a imagem pelo Tor para a MEMÓRIA, passa pelo filtro dele e devolve. Nada vai para o disco."""
    reg = _imgs.get(iid)
    if not reg:
        raise TorErro("essa imagem não está mais na lista (o Modo Tor foi desligado ou a Athena reiniciou); abra a página de novo", codigo="sumiu")
    if reg.get("dados") is not None:                  # captcha que veio dentro da própria página
        mime = _mime(reg["dados"])
        if not mime:
            raise TorErro("a imagem do captcha veio num formato que eu não sei mostrar", codigo="tipo")
        return reg["dados"], mime
    esperar(limite=60)
    r = buscar(reg["url"], max_bytes=MAX_IMAGEM, referer=reg["pagina"], limite=120)
    if r["status"] >= 400:
        raise TorErro(f"o site respondeu {r['status']} para essa imagem (apagada ou protegida)", codigo=str(r["status"]))
    mime = _mime(r["corpo"])
    if not mime:
        raise TorErro("o que o site mandou não é uma imagem (pode ser uma página de erro ou de proteção)", codigo="tipo")
    if not _filtro("imagem", reg["url"], reg["pagina"], r["corpo"], mime):
        raise TorErro("o seu filtro (dados/tor/filtros.py) bloqueou esta imagem", codigo="filtro")
    return r["corpo"], mime
