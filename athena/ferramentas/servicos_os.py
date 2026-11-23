"""
Athena System (fase 6): o que ainda faltava de sistema operacional.

- notificações dos apps (Discord, Telegram, Firefox…): o dunst desenha com a cara da Athena; aqui ficam o
  histórico, o "não perturbe" e o limpar. O texto das notificações nunca vai para a IA nem para o registro;
- Bluetooth (bluetoothctl): ligar, procurar, parear (mostra o código quando o aparelho pede), conectar, esquecer;
- correções de segurança do Debian (unattended-upgrades): estado, ligar/desligar e "instalar agora";
- desinstalar os programas que o Senhor instalou (os do sistema e a Athena ficam protegidos: a lista do que veio
  no .iso fica em /usr/share/athena-os/pacotes-base.list e o athena-desinstalar recusa qualquer um deles);
- energia: suspender e o que fazer ao fechar a tampa do notebook;
- gerenciador de tarefas: o que gasta processador e memória, e "forçar fechar".

ATHENA_SISTEMA_SIMULA=1 (testes): nada roda de verdade; tudo é de mentira, mas se comporta igual.
"""
from __future__ import annotations

import json
import os
import re
import select
import shutil
import signal
import subprocess
import threading
import time

import athena_os
import sistema

BASE_LISTA = "/usr/share/athena-os/pacotes-base.list"


def _sim() -> bool:
    return sistema._simula()


def _roda(cmd: list[str], tempo: float = 8, entrada: str | None = None) -> tuple[int, str]:
    try:
        r = subprocess.run(cmd, capture_output=True, text=True, timeout=tempo, input=entrada)
        return r.returncode, (r.stdout or "") + (("\n" + r.stderr) if r.stderr else "")
    except subprocess.TimeoutExpired:
        return 124, "demorou demais"
    except Exception as e:  # noqa: BLE001
        return 1, str(e)


_ANSI = re.compile(r"\x1b\[[0-9;?]*[A-Za-z]|\x01|\x02|\r")


# ============================================================ 1. notificações dos apps
_SIM_NOTI = {"pausado": False, "lista": [
    {"id": 3, "app": "Discord", "titulo": "Morlsara", "texto": "bora jogar hoje?", "t": time.time() - 240, "urgencia": "normal"},
    {"id": 2, "app": "Firefox", "titulo": "Download concluído", "texto": "relatorio.pdf", "t": time.time() - 1500, "urgencia": "normal"},
    {"id": 1, "app": "Telegram", "titulo": "Grupo da família", "texto": "Foto", "t": time.time() - 7200, "urgencia": "baixa"},
]}


def _dunstctl(*args: str, tempo: float = 4) -> tuple[int, str]:
    if not shutil.which("dunstctl"):
        return 127, ""
    return _roda(["dunstctl", *args], tempo)


def notificacoes() -> dict:
    """Histórico das notificações dos apps (as 30 últimas) e se o "não perturbe" está ligado."""
    if _sim():
        return {"ok": True, "tem": True, "pausado": _SIM_NOTI["pausado"], "lista": _SIM_NOTI["lista"]}
    if not shutil.which("dunstctl"):
        return {"ok": True, "tem": False, "pausado": False, "lista": []}
    c, s = _dunstctl("is-paused")
    pausado = s.strip().startswith("true")
    c, s = _dunstctl("history")
    lista = []
    try:
        dados = json.loads(s.split("\n\n")[0] if s else "{}").get("data") or [[]]
        agora_mono, agora = time.monotonic(), time.time()
        for n in dados[0][:30]:
            def v(k, n=n):
                return (n.get(k) or {}).get("data")
            ts = v("timestamp")
            quando = agora - (agora_mono - ts / 1e6) if isinstance(ts, (int, float)) else agora
            urg = str(v("urgency") or "NORMAL").lower()
            lista.append({"id": int(v("id") or 0), "app": str(v("appname") or "")[:40], "titulo": str(v("summary") or "")[:120],
                          "texto": re.sub(r"<[^>]+>", "", str(v("body") or ""))[:240], "t": round(quando),
                          "urgencia": {"low": "baixa", "critical": "alta"}.get(urg, "normal")})
    except Exception:  # noqa: BLE001
        pass
    return {"ok": True, "tem": True, "pausado": pausado, "lista": lista}


def nao_perturbe(on: bool) -> dict:
    if _sim():
        _SIM_NOTI["pausado"] = bool(on)
        return {"ok": True, "pausado": bool(on)}
    c, _ = _dunstctl("set-paused", "true" if on else "false")
    return {"ok": c == 0, "pausado": bool(on)} if c == 0 else {"ok": False, "erro": "as notificações não estão ligadas"}


def limpar_notificacoes() -> dict:
    if _sim():
        _SIM_NOTI["lista"] = []
        return {"ok": True}
    _dunstctl("close-all")
    c, _ = _dunstctl("history-clear")
    return {"ok": c == 0}


# ============================================================ 2. Bluetooth
_SIM_BT = {"ligado": True, "aparelhos": {
    "AC:12:2F:00:11:22": {"nome": "Fone JBL Tune 520", "tipo": "fone", "pareado": True, "conectado": True, "bateria": 80},
    "F4:73:35:AA:BB:CC": {"nome": "Mouse Logitech M350", "tipo": "mouse", "pareado": True, "conectado": False, "bateria": None},
    "58:2B:0A:10:20:30": {"nome": "Caixa de som JBL Go 3", "tipo": "caixa", "pareado": False, "conectado": False, "bateria": None},
    "40:4E:36:77:88:99": {"nome": "Galaxy A54", "tipo": "celular", "pareado": False, "conectado": False, "bateria": None},
    "E8:9E:B4:12:34:56": {"nome": "Teclado K380", "tipo": "teclado", "pareado": False, "conectado": False, "bateria": None},
}}
_MAC = re.compile(r"^[0-9A-F]{2}(:[0-9A-F]{2}){5}$")
_TIPOS = [("audio-headset", "fone"), ("audio-headphones", "fone"), ("audio-card", "caixa"), ("input-mouse", "mouse"),
          ("input-keyboard", "teclado"), ("input-gaming", "controle"), ("input-tablet", "mesa"), ("phone", "celular"),
          ("computer", "computador"), ("video-display", "tela"), ("printer", "impressora")]
_PAR = {"mac": "", "fase": "", "codigo": "", "erro": "", "nome": "", "t": 0.0}   # pareamento em andamento (um por vez)
_BT_TRAVA = threading.Lock()
_BUSCA = {"ate": 0.0}


def _btctl(*args: str, tempo: float = 8) -> tuple[int, str]:
    if not shutil.which("bluetoothctl"):
        return 127, ""
    c, s = _roda(["bluetoothctl", *args], tempo)
    return c, _ANSI.sub("", s)


def _bt_info(mac: str) -> dict:
    c, s = _btctl("info", mac, tempo=5)
    d = {"mac": mac, "nome": "", "tipo": "outro", "pareado": False, "conectado": False, "bateria": None, "confiavel": False}
    for ln in s.splitlines():
        ln = ln.strip()
        if ln.startswith("Name:") or (ln.startswith("Alias:") and not d["nome"]):
            d["nome"] = ln.split(":", 1)[1].strip()[:60]
        elif ln.startswith("Icon:"):
            ic = ln.split(":", 1)[1].strip()
            d["tipo"] = next((t for k, t in _TIPOS if ic.startswith(k)), "outro")
        elif ln.startswith("Paired:"):
            d["pareado"] = ln.endswith("yes")
        elif ln.startswith("Connected:"):
            d["conectado"] = ln.endswith("yes")
        elif ln.startswith("Trusted:"):
            d["confiavel"] = ln.endswith("yes")
        elif ln.startswith("Battery Percentage:"):
            m = re.search(r"\((\d+)\)", ln)
            d["bateria"] = int(m.group(1)) if m else None
    return d


def bluetooth() -> dict:
    """Estado do Bluetooth: tem adaptador? ligado? aparelhos pareados e os que estão por perto."""
    if _sim():
        lst = [{"mac": m, **a} for m, a in _SIM_BT["aparelhos"].items() if a["pareado"] or _BUSCA["ate"] > time.time() - 60]
        return {"ok": True, "tem": True, "ligado": _SIM_BT["ligado"], "procurando": _BUSCA["ate"] > time.time(),
                "aparelhos": sorted(lst, key=lambda a: (not a["conectado"], not a["pareado"], a["nome"].lower())), "par": dict(_PAR)}
    if not shutil.which("bluetoothctl"):
        return {"ok": True, "tem": False, "ligado": False, "aparelhos": [], "par": dict(_PAR)}
    try:                       # sem adaptador nenhum: responde na hora (o bluetoothctl esperaria o serviço à toa)
        if not os.listdir("/sys/class/bluetooth"):
            return {"ok": True, "tem": False, "ligado": False, "aparelhos": [], "par": dict(_PAR)}
    except OSError:
        return {"ok": True, "tem": False, "ligado": False, "aparelhos": [], "par": dict(_PAR)}
    c, s = _btctl("show", tempo=4)
    if c != 0 or "No default controller" in s or "Controller" not in s:
        return {"ok": True, "tem": False, "ligado": False, "aparelhos": [], "par": dict(_PAR)}
    ligado = bool(re.search(r"Powered:\s*yes", s))
    c, s = _btctl("devices", tempo=5)
    macs = re.findall(r"Device ([0-9A-F:]{17})", s)
    lst = []
    for mac in macs[:40]:
        d = _bt_info(mac)
        if not d["nome"] or re.fullmatch(r"[0-9A-F-]{17}", d["nome"].replace(":", "-")):
            if not d["pareado"]:
                continue        # aparelho sem nome por perto (sensor, relógio de alguém): só polui a lista
            d["nome"] = d["nome"] or mac
        lst.append(d)
    lst.sort(key=lambda a: (not a["conectado"], not a["pareado"], a["nome"].lower()))
    return {"ok": True, "tem": True, "ligado": ligado, "procurando": _BUSCA["ate"] > time.time(), "aparelhos": lst, "par": dict(_PAR)}


def bt_ligar(on: bool) -> dict:
    if _sim():
        _SIM_BT["ligado"] = bool(on)
        return {"ok": True}
    if on and shutil.which("rfkill"):
        _roda(["rfkill", "unblock", "bluetooth"], 4)
    c, s = _btctl("power", "on" if on else "off", tempo=6)
    if c != 0 or "Failed" in s:
        return {"ok": False, "erro": "o Bluetooth não ligou (" + ("bloqueado pela tecla do notebook" if "Blocked" in s else "o aparelho não respondeu") + ")"}
    return {"ok": True}


def bt_procurar() -> dict:
    """Procura aparelhos por perto durante 12 s (em segundo plano: a lista vai enchendo)."""
    _BUSCA["ate"] = time.time() + 12
    if _sim():
        return {"ok": True}
    if not shutil.which("bluetoothctl"):
        return {"ok": False, "erro": "sem Bluetooth neste PC"}
    def busca():
        _btctl("--timeout", "12", "scan", "on", tempo=16)
    threading.Thread(target=busca, daemon=True).start()
    return {"ok": True}


def _par_le(p: subprocess.Popen, ate: float, padroes: list[str]) -> tuple[str, str]:
    """Lê a saída do bluetoothctl (sem esperar fim de linha: as perguntas dele não têm \\n) até um dos padrões."""
    buf = ""
    while time.time() < ate:
        r, _, _ = select.select([p.stdout], [], [], 0.25)
        if not r:
            if p.poll() is not None:
                break
            continue
        pedaco = os.read(p.stdout.fileno(), 4096).decode("utf-8", "replace")
        if not pedaco:
            break
        buf = (buf + _ANSI.sub("", pedaco))[-6000:]
        for pd in padroes:
            m = re.search(pd, buf)
            if m:
                return pd, m.group(0)
    return "", buf


def _par_trabalho(mac: str) -> None:
    def diz(**k):
        _PAR.update(**k)
    if _sim():
        a = _SIM_BT["aparelhos"].get(mac, {})
        if a.get("tipo") == "teclado":
            diz(fase="codigo", codigo="482913")
            time.sleep(4)
        else:
            time.sleep(1.6)
        a.update(pareado=True, conectado=True)
        diz(fase="ok", codigo="")
        return
    try:
        p = subprocess.Popen(["bluetoothctl"], stdin=subprocess.PIPE, stdout=subprocess.PIPE, stderr=subprocess.STDOUT)
    except Exception as e:  # noqa: BLE001
        diz(fase="erro", erro=str(e)[:120])
        return
    def manda(t: str):
        try:
            p.stdin.write((t + "\n").encode())
            p.stdin.flush()
        except Exception:  # noqa: BLE001
            pass
    try:
        manda("agent KeyboardDisplay")
        manda("default-agent")
        manda(f"pair {mac}")
        ate = time.time() + 60
        PADS = [r"Pairing successful", r"Failed to pair[^\n]*", r"AlreadyExists", r"Confirm passkey (\d{6})", r"Passkey: (\d{6})",
                r"Enter PIN code:", r"Enter passkey[^\n]*:", r"Authorize service[^\n]*", r"Request authorization", r"not available"]
        while time.time() < ate:
            pd, txt = _par_le(p, ate, PADS)
            if not pd:
                diz(fase="erro", erro="o aparelho não respondeu (ele está no modo de parear?)")
                return
            if pd.startswith("Pairing successful") or pd == r"AlreadyExists":
                break
            if pd.startswith("Failed") or pd == r"not available":
                motivo = "o aparelho recusou" if "Authentication" in txt else "o aparelho sumiu (longe demais?)" if "not available" in txt else "não deu certo"
                diz(fase="erro", erro=motivo)
                return
            if pd.startswith("Confirm passkey"):
                diz(fase="confirma", codigo=re.search(r"(\d{6})", txt).group(1))
                manda("yes")
            elif pd.startswith("Passkey"):
                diz(fase="codigo", codigo=re.search(r"(\d{6})", txt).group(1))     # teclado: digitar o código nele e Enter
            elif pd.startswith("Enter PIN"):
                manda("0000")
            elif pd.startswith("Enter passkey"):
                manda("000000")
            else:
                manda("yes")
        diz(fase="conectando", codigo="")
        manda(f"trust {mac}")
        manda(f"connect {mac}")
        pd, txt = _par_le(p, time.time() + 20, [r"Connection successful", r"Failed to connect[^\n]*"])
        diz(fase="ok" if pd.startswith("Connection") else "pareado")
    finally:
        manda("quit")
        try:
            p.wait(timeout=3)
        except Exception:  # noqa: BLE001
            p.kill()


def bt_acao(acao: str, mac: str) -> dict:
    mac = str(mac or "").upper().strip()
    if not _MAC.match(mac):
        return {"ok": False, "erro": "aparelho inválido"}
    if acao == "parear":
        with _BT_TRAVA:
            if _PAR["fase"] in ("pareando", "codigo", "confirma", "conectando") and time.time() - _PAR["t"] < 70:
                return {"ok": False, "erro": "espere o outro aparelho terminar de parear"}
            _PAR.update(mac=mac, fase="pareando", codigo="", erro="", t=time.time())
        threading.Thread(target=_par_trabalho, args=(mac,), daemon=True).start()
        return {"ok": True}
    if _sim():
        a = _SIM_BT["aparelhos"].get(mac)
        if not a:
            return {"ok": False, "erro": "aparelho não encontrado"}
        if acao == "conectar":
            time.sleep(0.8)
            a["conectado"] = True
        elif acao == "desconectar":
            a["conectado"] = False
        elif acao == "esquecer":
            a.update(pareado=False, conectado=False)
        return {"ok": True}
    cmds = {"conectar": ["connect", mac], "desconectar": ["disconnect", mac], "esquecer": ["remove", mac]}
    if acao not in cmds:
        return {"ok": False, "erro": "ação desconhecida"}
    c, s = _btctl(*cmds[acao], tempo=20)
    if c != 0 or "Failed" in s or "not available" in s:
        return {"ok": False, "erro": {"conectar": "não conectou (o aparelho está ligado e perto?)",
                                      "desconectar": "não desconectou", "esquecer": "não consegui esquecer"}[acao]}
    return {"ok": True}


# ============================================================ 3. correções de segurança do Debian
_SEG = {"rodando": False, "progresso": 0, "texto": "", "erro": "", "fim": 0.0, "cache_t": 0.0, "cache": None}
_SIM_SEG = {"auto": True, "ultima": time.time() - 9 * 3600, "pendentes": ["libssl3t64", "firefox-esr", "google-chrome-stable"], "reiniciar": False}


def _pendentes() -> list[str]:
    """Correções de segurança que ainda não entraram (simulação do apt: não precisa de senha nem muda nada)."""
    c, s = _roda(["apt-get", "-s", "-o", "Debug::NoLocking=1", "upgrade"], 30)
    out = []
    for ln in s.splitlines():
        if ln.startswith("Inst ") and re.search(r"Debian-Security|-security|Google", ln):
            out.append(ln.split()[1])
    return out


def seguranca() -> dict:
    if _sim():
        d = _SIM_SEG
        return {"ok": True, "tem": True, "ao_vivo": False, "auto": d["auto"], "ultima": d["ultima"], "pendentes": d["pendentes"],
                "reiniciar": d["reiniciar"], **{k: _SEG[k] for k in ("rodando", "progresso", "texto", "erro")}}
    tem = bool(shutil.which("unattended-upgrade"))
    auto = False
    c, s = _roda(["apt-config", "dump"], 8)
    m = re.search(r'^APT::Periodic::Unattended-Upgrade "(\d+)";', s, re.M)
    auto = bool(m and m.group(1) != "0")
    ultima = 0.0
    for f in ("/var/lib/athena-os/seguranca.json", "/var/lib/apt/periodic/unattended-upgrades-stamp"):
        try:
            if f.endswith(".json"):
                with open(f, encoding="utf-8") as fh:
                    ultima = max(ultima, float(json.load(fh).get("ultima") or 0))
            else:
                ultima = max(ultima, os.path.getmtime(f))
        except (OSError, ValueError):
            pass
    if tem and not _SEG.get("contando") and (time.time() - _SEG["cache_t"] > 600 or _SEG["cache"] is None):
        def conta():            # a simulação do apt leva uns segundos: em segundo plano, a tela não espera
            try:
                _SEG.update(cache=_pendentes(), cache_t=time.time())
            finally:
                _SEG["contando"] = False
        _SEG["contando"] = True
        threading.Thread(target=conta, daemon=True).start()
    return {"ok": True, "tem": tem, "ao_vivo": not sistema.guarda(), "auto": auto, "ultima": ultima, "pendentes": _SEG["cache"] if tem else [],
            "reiniciar": os.path.exists("/run/reboot-required") or os.path.exists("/var/run/reboot-required"),
            **{k: _SEG[k] for k in ("rodando", "progresso", "texto", "erro")}}


def _seg_trabalho() -> None:
    _SEG.update(rodando=True, progresso=2, texto="Começando…", erro="")
    try:
        if _sim():
            for pct, t in ((10, "Procurando correções"), (45, "Baixando 3 correções"), (80, "Instalando: firefox-esr"), (100, "Pronto")):
                time.sleep(0.7)
                _SEG.update(progresso=pct, texto=t)
            _SIM_SEG.update(ultima=time.time(), pendentes=[], reiniciar=True)
            return
        p = subprocess.Popen(["sudo", "-n", "/usr/local/bin/athena-seguranca", "agora"], stdout=subprocess.PIPE,
                             stderr=subprocess.STDOUT, text=True)
        for ln in p.stdout:
            m = re.match(r"PASSO (\d+) (.*)", ln.strip())
            if m:
                _SEG.update(progresso=int(m.group(1)), texto=m.group(2)[:120])
            elif ln.startswith("ERRO "):
                _SEG["erro"] = ln[5:].strip()[:200]
        if p.wait() != 0 and not _SEG["erro"]:
            _SEG["erro"] = "não consegui instalar as correções"
    except Exception as e:  # noqa: BLE001
        _SEG["erro"] = str(e)[:160]
    finally:
        _SEG.update(rodando=False, fim=time.time(), cache=None)


def seguranca_acao(acao: str, on: bool | None = None) -> dict:
    if acao == "agora":
        if not sistema.guarda() and not _sim():
            return {"ok": False, "erro": "no pendrive sem persistência não adianta: tudo some ao desligar (ligue \"Guardar tudo no pendrive\")"}
        if _SEG["rodando"]:
            return {"ok": True}
        threading.Thread(target=_seg_trabalho, daemon=True).start()
        return {"ok": True}
    if acao == "auto":
        if _sim():
            _SIM_SEG["auto"] = bool(on)
            return {"ok": True}
        c, s = _roda(["sudo", "-n", "/usr/local/bin/athena-seguranca", "auto", "on" if on else "off"], 20)
        return {"ok": c == 0} if c == 0 else {"ok": False, "erro": "o sistema não deixou mudar"}
    return {"ok": False, "erro": "ação desconhecida"}


# ============================================================ 4. desinstalar programas
_DES = {"rodando": False, "progresso": 0, "texto": "", "erro": "", "nome": "", "feito": ""}
_SIM_PROG = [
    {"id": "deb:opera-stable", "nome": "Opera", "app": "x:opera.desktop", "tipo": "deb", "mb": 312, "pode": True},
    {"id": "deb:discord", "nome": "Discord", "app": "x:discord.desktop", "tipo": "deb", "mb": 268, "pode": True},
    {"id": "kit:libreoffice", "nome": "LibreOffice", "app": "", "tipo": "deb", "mb": 410, "pode": True, "detalhe": "documentos do Office"},
]
_KITS = {"libreoffice": ("LibreOffice", "documentos do Office (o Senhor pode instalar de novo abrindo um documento)"),
         "code": ("VS Code", "editor de código (instala de novo pelo botão Código)"),
         "transmission-gtk": ("Transmission", "torrent (instala de novo abrindo um .torrent)")}


def _base() -> set[str]:
    try:
        with open(BASE_LISTA, encoding="utf-8") as f:
            return {x.strip().split(":")[0] for x in f if x.strip()}
    except OSError:
        return set()


def _dono(caminhos: list[str]) -> dict[str, str]:
    """Qual pacote .deb instalou cada atalho (dpkg -S)."""
    if not caminhos:
        return {}
    c, s = _roda(["dpkg", "-S", *caminhos], 15)
    out = {}
    for ln in s.splitlines():
        m = re.match(r"^([^:\s,]+)(?::\w+)?(?:, [^:]+)*: (/.+)$", ln.strip())
        if m:
            out[m.group(2)] = m.group(1)
    return out


def _tamanho_mb(pacotes: list[str]) -> int:
    c, s = _roda(["dpkg-query", "-W", "-f", "${Installed-Size}\n", *pacotes], 8)
    return round(sum(int(x) for x in s.split() if x.isdigit()) / 1024)


def programas() -> dict:
    """Os programas que o Senhor instalou (e que dá para tirar). Os do sistema não aparecem aqui."""
    if _sim():
        return {"ok": True, "lista": _SIM_PROG, **{k: _DES[k] for k in ("rodando", "progresso", "texto", "erro", "nome", "feito")}}
    base = _base()
    extras = athena_os.apps_extras(True)
    mapa = athena_os._EXTRAS["mapa"]
    caminhos = [mapa[a["id"]]["arq"] for a in extras if a["id"] in mapa]
    donos = _dono([c for c in caminhos if not c.startswith(os.path.expanduser("~"))])
    vistos, lista = set(), []
    casa = os.path.expanduser("~")
    for a in extras:
        info = mapa.get(a["id"]) or {}
        arq = info.get("arq", "")
        if "/flatpak/" in arq:
            appid = os.path.basename(arq)[:-8]
            chave = "flatpak:" + appid
            if chave not in vistos:
                vistos.add(chave)
                lista.append({"id": chave, "nome": a["nome"], "app": a["id"], "tipo": "flatpak", "mb": None, "pode": True})
            continue
        if arq.startswith(casa):
            chave = "local:" + os.path.basename(arq)
            if chave not in vistos:
                vistos.add(chave)
                lista.append({"id": chave, "nome": a["nome"], "app": a["id"], "tipo": "local", "mb": None, "pode": True,
                              "detalhe": "atalho criado no seu usuário (AppImage ou site)"})
            continue
        pac = donos.get(arq)
        if not pac or pac in base:
            continue
        if pac.startswith("libreoffice"):
            pac = "libreoffice"
        chave = ("kit:" if pac in _KITS else "deb:") + pac
        if chave in vistos:
            continue
        vistos.add(chave)
        lista.append({"id": chave, "nome": _KITS[pac][0] if pac in _KITS else a["nome"], "app": a["id"], "tipo": "deb",
                      "mb": None, "pode": True, **({"detalhe": _KITS[pac][1]} if pac in _KITS else {})})
    for k in ("code", "transmission-gtk"):            # kits que não aparecem na grade (são botões da Athena)
        if "kit:" + k not in vistos and shutil.which(k) and k not in base:
            lista.append({"id": "kit:" + k, "nome": _KITS[k][0], "app": "", "tipo": "deb", "mb": None, "pode": True, "detalhe": _KITS[k][1]})
    for p in lista:
        if p["tipo"] == "deb":
            p["mb"] = _tamanho_mb(_pacotes_do(p["id"], base))
    lista.sort(key=lambda p: p["nome"].lower())
    return {"ok": True, "lista": lista, **{k: _DES[k] for k in ("rodando", "progresso", "texto", "erro", "nome", "feito")}}


def _pacotes_do(pid: str, base: set[str]) -> list[str]:
    tipo, nome = pid.split(":", 1)
    if nome == "libreoffice":
        c, s = _roda(["dpkg-query", "-W", "-f", "${Package} ${db:Status-Abbrev}\n", "libreoffice*"], 8)
        return [ln.split()[0] for ln in s.splitlines() if len(ln.split()) > 1 and ln.split()[1].startswith("ii") and ln.split()[0] not in base]
    return [nome]


def _des_trabalho(p: dict) -> None:
    _DES.update(rodando=True, progresso=5, texto="Começando…", erro="", nome=p["nome"], feito="")
    try:
        if _sim():
            for pct, t in ((25, "Conferindo o que sai"), (70, "Removendo " + p["nome"]), (100, "Pronto")):
                time.sleep(0.6)
                _DES.update(progresso=pct, texto=t)
            _SIM_PROG[:] = [x for x in _SIM_PROG if x["id"] != p["id"]]
            _DES["feito"] = p["nome"]
            return
        if p["tipo"] == "deb":
            pacs = _pacotes_do(p["id"], _base())
            if not pacs:
                _DES["erro"] = "não achei o programa"
                return
            proc = subprocess.Popen(["sudo", "-n", "/usr/local/bin/athena-desinstalar", *pacs], stdout=subprocess.PIPE,
                                    stderr=subprocess.STDOUT, text=True)
            for ln in proc.stdout:
                m = re.match(r"PASSO (\d+) (.*)", ln.strip())
                if m:
                    _DES.update(progresso=int(m.group(1)), texto=m.group(2)[:120])
                elif ln.startswith("ERRO "):
                    _DES["erro"] = ln[5:].strip()[:200]
            if proc.wait() != 0 and not _DES["erro"]:
                _DES["erro"] = "não consegui desinstalar"
        elif p["tipo"] == "flatpak":
            appid = p["id"].split(":", 1)[1]
            _DES.update(progresso=40, texto="Removendo " + p["nome"])
            c, s = _roda(["flatpak", "uninstall", "-y", "--noninteractive", appid], 300)
            if c != 0:
                _DES["erro"] = "o Flatpak não deixou desinstalar"
        else:   # atalho no usuário: tira o atalho e manda o AppImage (se for um) para a Lixeira
            info = athena_os._EXTRAS["mapa"].get(p.get("app") or "") or {}
            arq = info.get("arq", "")
            casa = os.path.expanduser("~")
            if not arq.startswith(os.path.join(casa, ".local", "share", "applications")):
                _DES["erro"] = "atalho fora do lugar esperado"
                return
            d = athena_os._le_desktop(arq) or {}
            m = re.search(r"(/\S+\.AppImage)", d.get("Exec", ""), re.I)
            if m and os.path.realpath(m.group(1)).startswith(casa + "/") and os.path.isfile(m.group(1)):
                _roda(["gio", "trash", m.group(1)], 10)
            os.remove(arq)
        if not _DES["erro"]:
            _DES.update(progresso=100, texto="Pronto", feito=p["nome"])
            athena_os.apps_extras(True)
    except Exception as e:  # noqa: BLE001
        _DES["erro"] = str(e)[:160]
    finally:
        _DES["rodando"] = False


def desinstalar(pid: str) -> dict:
    if _DES["rodando"]:
        return {"ok": False, "erro": "espere o outro programa terminar de sair"}
    lista = programas()["lista"]
    p = next((x for x in lista if x["id"] == pid), None)
    if not p or not p.get("pode"):
        return {"ok": False, "erro": "esse programa não pode ser desinstalado por aqui"}
    threading.Thread(target=_des_trabalho, args=(p,), daemon=True).start()
    return {"ok": True, "nome": p["nome"]}


# ============================================================ 5. energia: suspender e a tampa do notebook
TAMPA = {"suspender": "suspend", "bloquear": "lock", "nada": "ignore"}
TAMPA_ARQ = "/etc/systemd/logind.conf.d/50-athena-tampa.conf"
_SIM_TAMPA = {"v": "suspender"}


def tampa() -> str:
    if _sim():
        return _SIM_TAMPA["v"]
    try:
        with open(TAMPA_ARQ, encoding="utf-8") as f:
            m = re.search(r"^HandleLidSwitch=(\w+)", f.read(), re.M)
        inv = {v: k for k, v in TAMPA.items()}
        return inv.get(m.group(1), "suspender") if m else "suspender"
    except OSError:
        return "suspender"


def mudar_tampa(v: str) -> dict:
    if v not in TAMPA:
        return {"ok": False, "erro": "opção inválida"}
    if _sim():
        _SIM_TAMPA["v"] = v
        return {"ok": True, "tampa": v}
    c, s = _roda(["sudo", "-n", "/usr/local/bin/athena-energia", "tampa", v], 15)
    return {"ok": True, "tampa": v} if c == 0 else {"ok": False, "erro": "o sistema não deixou mudar"}


def energia() -> dict:
    tem_tampa = _sim() or any(os.path.exists(p) for p in ("/proc/acpi/button/lid", "/sys/class/power_supply/BAT0", "/sys/class/power_supply/BAT1"))
    return {"ok": True, "tampa": tampa(), "notebook": bool(tem_tampa), "pode_suspender": _sim() or bool(shutil.which("systemctl"))}


def suspender() -> dict:
    """Bloqueia (se há senha) e suspende. Ao voltar, a tela de bloqueio já está lá."""
    if athena_os.tem_senha():
        athena_os.bloquear()
    if _sim():
        return {"ok": True, "simulado": True}
    def vai():
        time.sleep(1.6)          # tempo de a tela de bloqueio aparecer antes de apagar
        _roda(["systemctl", "suspend"], 15)
    threading.Thread(target=vai, daemon=True).start()
    return {"ok": True}


# ============================================================ 6. gerenciador de tarefas
_TAR = {"procs": {}, "t": 0.0, "grupos": {}}
_TAR_TRAVA = threading.Lock()
# o que é do sistema ou da própria Athena: aparece, mas não dá para "forçar fechar" (a tela iria junto)
_SISTEMA_NOMES = re.compile(r"^(Xorg|Xwayland|openbox|picom|pipewire|pipewire-pulse|wireplumber|dbus-daemon|dbus-broker|systemd|"
                            r"\(sd-pam\)|lightdm|lxpolkit|xss-lock|unclutter|dunst|gvfsd.*|gvfs-.*|at-spi.*|xdg-.*|tumblerd|"
                            r"athena-.*|bash|sh|dash|sleep|xprintidle|wmctrl|xdotool|tor|obexd|bluetoothd|polkit.*|ssh-agent|gpg-agent)$")
NOMES_EXE = {"firefox-esr": "Firefox", "firefox": "Firefox", "thunar": "Arquivos", "mousepad": "Notas", "lxterminal": "Terminal",
             "code": "VS Code", "mpv": "Vídeo (mpv)", "ristretto": "Fotos", "transmission-gtk": "Transmission", "soffice.bin": "LibreOffice",
             "opera": "Opera", "Discord": "Discord", "discord": "Discord", "steam": "Steam", "telegram-desktop": "Telegram",
             "spotify": "Spotify", "obs": "OBS Studio", "gimp": "GIMP", "vlc": "VLC", "torbrowser": "Navegador Tor", "chrome": "Google Chrome",
             "xarchiver": "Compactador", "gdebi-gtk": "Instalador de programas", "calamares": "Instalador do sistema", "yad": "Janela de aviso"}


def _chave_proc(p, info) -> tuple[str, str, bool]:
    """(chave do grupo, nome amigável, é da Athena/sistema)"""
    nome = info.get("name") or "?"
    cmd = info.get("cmdline") or []
    exe = ""
    try:
        exe = os.path.realpath(p.exe())
    except Exception:  # noqa: BLE001
        exe = cmd[0] if cmd else ""
    base = os.path.basename(exe) or nome
    if p.pid == os.getpid() or any("web_ui.py" in c for c in cmd[:3]):
        return "athena-servidor", "Athena (cérebro)", True
    if base in ("chrome", "google-chrome", "chromium") or "/opt/google/chrome/" in exe:
        perfil = next((c.split("=", 1)[1] for c in cmd if c.startswith("--user-data-dir=")), "")
        if not perfil:          # os processos filhos do Chrome não repetem o perfil: sobe pelo pai até achar
            try:
                q = p
                for _ in range(5):
                    q = q.parent()
                    if not q:
                        break
                    perfil = next((c.split("=", 1)[1] for c in q.cmdline() if c.startswith("--user-data-dir=")), "")
                    if perfil:
                        break
            except Exception:  # noqa: BLE001
                pass
        cfg = os.path.join(os.path.expanduser("~"), ".config")
        if perfil and os.path.realpath(perfil) == os.path.join(cfg, "athena-apps"):
            return "athena-apps", "Janelas da Athena (Arquivos…)", False
        if perfil and os.path.realpath(perfil).startswith(os.path.join(cfg, "athena")):
            return "athena-tela", "Athena (tela)", True
        return "exe:chrome", "Google Chrome", False
    if base in ("python3", "python") and len(cmd) > 1:
        script = os.path.basename(cmd[1])
        return "py:" + script, script, bool(_SISTEMA_NOMES.match(script))
    if _SISTEMA_NOMES.match(nome) or _SISTEMA_NOMES.match(base):
        return "sistema", "Sistema", True
    amigo = NOMES_EXE.get(base) or NOMES_EXE.get(nome) or (base[:1].upper() + base[1:] if base else nome)
    return "exe:" + (exe or nome), amigo, False


def _janelas_por_pid() -> dict[int, str]:
    if _sim() or not shutil.which("wmctrl"):
        return {}
    c, s = _roda(["wmctrl", "-lpx"], 4)
    out = {}
    for ln in s.splitlines():
        partes = ln.split(None, 5)
        if len(partes) >= 4 and partes[2].isdigit():
            out[int(partes[2])] = partes[3]
    return out


def tarefas() -> dict:
    import psutil
    if _sim():
        import random
        r = random.Random(int(time.time() / 1.5))
        base = [("exe:firefox", "Firefox", 9.5, 812, 23, False, True), ("exe:discord", "Discord", 2.1, 402, 6, False, True),
                ("exe:opera", "Opera", 0.4, 356, 9, False, True), ("exe:thunar", "Arquivos", 0.0, 64, 1, False, True),
                ("exe:steamwebhelper", "Steam", 31.0, 655, 12, False, False),
                ("athena-tela", "Athena (tela)", 6.2, 540, 7, True, True), ("athena-servidor", "Athena (cérebro)", 1.1, 230, 1, True, False),
                ("sistema", "Sistema", 0.8, 190, 31, True, False)]
        grupos = [{"id": k, "nome": n, "cpu": round(max(0.0, c + r.uniform(-c * .3, c * .3)), 1), "mb": m + r.randint(-6, 6), "processos": np_,
                   "sistema": s_, "janela": j} for k, n, c, m, np_, s_, j in base]
        _TAR["grupos"] = {g["id"]: [] for g in grupos}
        return {"ok": True, "cpu": round(sum(g["cpu"] for g in grupos), 1), "ram_usada": 3.6, "ram_total": 7.7, "nucleos": 4,
                "ligado_h": 5.2, "grupos": sorted(grupos, key=lambda g: (g["sistema"], -g["cpu"], -g["mb"]))}
    with _TAR_TRAVA:
        uid = os.getuid()
        n = psutil.cpu_count() or 1
        vivos = {}
        primeira = not _TAR["procs"]
        for p in psutil.process_iter(["pid", "name", "uids", "cmdline"]):
            try:
                if p.info["uids"] and p.info["uids"].real != uid:
                    continue
                antigo = _TAR["procs"].get(p.pid)
                if antigo and antigo.create_time() == p.create_time():
                    p = antigo
                vivos[p.pid] = p
            except Exception:  # noqa: BLE001
                continue
        if primeira:
            for p in vivos.values():
                try:
                    p.cpu_percent(None)
                except Exception:  # noqa: BLE001
                    pass
            time.sleep(0.5)
        _TAR["procs"] = vivos
        jan = _janelas_por_pid()
        grupos: dict[str, dict] = {}
        pids: dict[str, list[int]] = {}
        for p in vivos.values():
            try:
                with p.oneshot():
                    info = {"name": p.name(), "cmdline": p.cmdline()}
                    cpu = p.cpu_percent(None) / n
                    try:
                        mem = p.memory_full_info().pss
                    except Exception:  # noqa: BLE001
                        mem = p.memory_info().rss
                chave, nome, sis = _chave_proc(p, info)
            except Exception:  # noqa: BLE001
                continue
            g = grupos.setdefault(chave, {"id": chave, "nome": nome, "cpu": 0.0, "mb": 0.0, "processos": 0, "sistema": sis, "janela": False})
            g["cpu"] += cpu
            g["mb"] += mem / 1048576
            g["processos"] += 1
            if p.pid in jan:
                g["janela"] = True
            pids.setdefault(chave, []).append(p.pid)
        # o que é pequeno e sem janela vai para "Sistema" (lista limpa: só o que importa)
        sis = grupos.setdefault("sistema", {"id": "sistema", "nome": "Sistema", "cpu": 0.0, "mb": 0.0, "processos": 0, "sistema": True, "janela": False})
        for k in list(grupos):
            g = grupos[k]
            if k != "sistema" and not g["janela"] and not g["sistema"] and g["mb"] < 60 and g["cpu"] < 2:
                sis["cpu"] += g["cpu"]
                sis["mb"] += g["mb"]
                sis["processos"] += g["processos"]
                del grupos[k]
            elif g["sistema"] and k not in ("athena-tela", "athena-servidor", "sistema"):
                sis["cpu"] += g["cpu"]
                sis["mb"] += g["mb"]
                sis["processos"] += g["processos"]
                del grupos[k]
        _TAR["grupos"] = {k: pids.get(k, []) for k in grupos}
        lista = [{**g, "cpu": round(g["cpu"], 1), "mb": round(g["mb"])} for g in grupos.values()]
        lista.sort(key=lambda g: (g["sistema"], -g["cpu"], -g["mb"]))
        vm = psutil.virtual_memory()
        return {"ok": True, "cpu": round(psutil.cpu_percent(None), 1), "ram_usada": round((vm.total - vm.available) / 1073741824, 1),
                "ram_total": round(vm.total / 1073741824, 1), "nucleos": n, "ligado_h": round((time.time() - psutil.boot_time()) / 3600, 1),
                "grupos": lista}


def forcar_fechar(gid: str) -> dict:
    """Fecha à força todos os processos do app (só os do Senhor; nunca a Athena nem o sistema)."""
    gid = str(gid or "")
    if gid in ("athena-tela", "athena-servidor", "sistema") or gid.startswith("py:"):
        return {"ok": False, "erro": "esse é do sistema: não dá para fechar por aqui"}
    if _sim():
        return {"ok": True}
    import psutil
    pids = _TAR["grupos"].get(gid) or []
    if not pids:
        return {"ok": False, "erro": "o programa já fechou"}
    uid = os.getuid()
    alvos = []
    for pid in pids:
        try:
            p = _TAR["procs"].get(pid) or psutil.Process(pid)
            if p.uids().real != uid or pid in (os.getpid(), os.getppid(), 1):
                continue
            chave, _, sis = _chave_proc(p, {"name": p.name(), "cmdline": p.cmdline()})
            if sis or chave != gid:
                continue
            p.send_signal(signal.SIGTERM)
            alvos.append(p)
        except Exception:  # noqa: BLE001
            continue
    if not alvos:
        return {"ok": False, "erro": "o programa já fechou"}
    _, vivos = psutil.wait_procs(alvos, timeout=2.0)
    for p in vivos:
        try:
            p.kill()
        except Exception:  # noqa: BLE001
            pass
    return {"ok": True, "fechados": len(alvos)}


# ============================================================ pedidos que chegam por tecla (Ctrl+Shift+Esc…)
_PEDIDOS: list[tuple[float, str]] = []
PEDIDOS_OK = ("tarefas", "bluetooth", "notificacoes")


def pedir(k: str) -> dict:
    if k not in PEDIDOS_OK:
        return {"ok": False, "erro": "pedido desconhecido"}
    _PEDIDOS.append((time.time(), k))
    del _PEDIDOS[:-5]
    return {"ok": True}


def pedidos() -> list[str]:
    agora = time.time()
    out = [k for t, k in _PEDIDOS if agora - t < 10]
    _PEDIDOS.clear()
    return out
