"""
Athena System: o que muda quando a Athena É o sistema (pendrive com Linux, tela cheia, sem Windows por baixo).

Ligado por ATHENA_SISTEMA=1 no .env (o instalador do Athena System põe sozinho). Fora dele nada daqui age.
- abrir sites: vão para o navegador do sistema (Firefox), numa janela de verdade, e não numa janela solta do
  navegador em tela cheia que mostra a Athena;
- energia: desligar, reiniciar, agendar ("desliga daqui a 30 minutos") e cancelar o agendado;
- ocioso: há quantos segundos ninguém mexe no teclado/mouse (para a Athena tagarela saber que o Senhor voltou).

ATHENA_SISTEMA_SIMULA=1 (só para testes): nada é executado de verdade; os comandos ficam anotados em HISTORICO.
"""
from __future__ import annotations

import os
import shutil
import subprocess
import time
from urllib.parse import urlsplit

HISTORICO: list[list[str]] = []          # comandos que teriam rodado (modo simulado)
_AGENDA: dict = {}                       # {"acao": "desligar"|"reiniciar", "quando": timestamp}
ACOES = ("desligar", "reiniciar", "cancelar")


def ativo() -> bool:
    return os.environ.get("ATHENA_SISTEMA", "").strip() == "1"


def _simula() -> bool:
    return os.environ.get("ATHENA_SISTEMA_SIMULA", "").strip() == "1"


def navegador() -> str | None:
    """O navegador do Senhor no sistema: ATHENA_NAVEGADOR no .env, senão o Firefox que estiver instalado."""
    pedido = os.environ.get("ATHENA_NAVEGADOR", "").strip()
    for c in ([pedido] if pedido else []) + ["firefox-esr", "firefox"]:
        if c and (os.path.isabs(c) and os.path.exists(c) or shutil.which(c)):
            return c
    return pedido or None


def _roda(cmd: list[str], esperar: bool = True) -> tuple[bool, str]:
    if _simula():
        HISTORICO.append(cmd)
        return True, ""
    try:
        if not esperar:   # programa com janela: fica rodando sozinho, sem prender a Athena
            subprocess.Popen(cmd, stdin=subprocess.DEVNULL, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL,
                             start_new_session=True)
            return True, ""
        r = subprocess.run(cmd, capture_output=True, text=True, timeout=20)
        return r.returncode == 0, (r.stderr or r.stdout or "").strip()[:300]
    except FileNotFoundError:
        return False, f"o comando {cmd[0]} não existe neste sistema"
    except Exception as e:      # noqa: BLE001 — o motivo vai para o Senhor
        return False, f"{type(e).__name__}: {e}"[:300]


# ---------------------------------------------------------------- sites
def abrir_url(url: str) -> dict:
    url = (url or "").strip()
    p = urlsplit(url)
    if p.scheme not in ("http", "https") or not p.netloc:
        return {"ok": False, "erro": "só abro endereços http(s)"}
    if (p.hostname or "").lower().endswith(".onion"):
        return {"ok": False, "erro": "endereço .onion abre pelo Modo Tor da Athena ou pelo Tor Browser"}
    nav = navegador()
    if not nav:
        return {"ok": False, "erro": "não achei o Firefox neste sistema"}
    ok, msg = _roda([nav, "--new-tab", url], esperar=False)
    return {"ok": ok, "navegador": os.path.basename(nav)} if ok else {"ok": False, "erro": msg}


# ---------------------------------------------------------------- energia
def energia(acao: str, minutos: int = 0) -> dict:
    """desligar/reiniciar agora (minutos=0) ou daqui a N minutos; cancelar desfaz o agendado."""
    acao = (acao or "").strip().lower()
    if acao not in ACOES:
        return {"ok": False, "erro": "ação desconhecida"}
    if acao == "cancelar":
        if not _AGENDA:
            return {"ok": True, "nada": True}
        ok, msg = _roda(["shutdown", "-c"])
        if ok:
            _AGENDA.clear()
        return {"ok": ok, "erro": msg} if not ok else {"ok": True}
    try:
        minutos = max(0, min(int(minutos or 0), 24 * 60))
    except (TypeError, ValueError):
        minutos = 0
    flag = "-h" if acao == "desligar" else "-r"
    if minutos == 0:
        cmd = ["systemctl", "poweroff" if acao == "desligar" else "reboot"]
    else:
        cmd = ["shutdown", flag, f"+{minutos}", "Athena: " + ("desligando" if acao == "desligar" else "reiniciando")]
    ok, msg = _roda(cmd)
    if not ok:
        return {"ok": False, "erro": msg or "o sistema não deixou"}
    if minutos:
        _AGENDA.update(acao=acao, quando=time.time() + minutos * 60)
    return {"ok": True, "acao": acao, "minutos": minutos, "quando": _AGENDA.get("quando") if minutos else None}


def agendado() -> dict | None:
    if _AGENDA and _AGENDA["quando"] < time.time():
        _AGENDA.clear()
    return dict(_AGENDA) if _AGENDA else None


# ---------------------------------------------------------------- ocioso
def ocioso() -> float | None:
    """Segundos sem teclado/mouse na tela do sistema (xprintidle). None se não der para saber."""
    if not os.environ.get("DISPLAY") or not shutil.which("xprintidle"):
        return None
    try:
        r = subprocess.run(["xprintidle"], capture_output=True, text=True, timeout=3)
        return int(r.stdout.strip()) / 1000.0 if r.returncode == 0 else None
    except Exception:
        return None


def _wifi() -> str | None:
    """Nome da rede Wi-Fi conectada (NetworkManager; senão iwgetid)."""
    try:
        if shutil.which("nmcli"):
            r = subprocess.run(["nmcli", "-t", "-f", "ACTIVE,SSID", "dev", "wifi"], capture_output=True, text=True, timeout=4)
            for linha in r.stdout.splitlines():
                if linha.startswith(("yes:", "sim:")):
                    return linha.split(":", 1)[1].replace("\\:", ":") or None
        if shutil.which("iwgetid"):
            r = subprocess.run(["iwgetid", "-r"], capture_output=True, text=True, timeout=3)
            return r.stdout.strip() or None
    except Exception:
        pass
    return None


def painel() -> dict:
    """O que o descanso de tela mostra no canto: espaço no pendrive, bateria e Wi-Fi."""
    out: dict = {}
    try:
        d = shutil.disk_usage("/")
        out["disco"] = round(100 * d.used / d.total)
    except Exception:
        pass
    try:
        import psutil
        b = psutil.sensors_battery()
        if b is not None:
            out["bateria"] = round(b.percent)
            out["tomada"] = bool(b.power_plugged)
    except Exception:
        pass
    w = _wifi()
    if w:
        out["wifi"] = w
    return out


# ------------------------------------------------------------ Athena OS ao vivo (rodando do pendrive, sem instalar)
def ao_vivo() -> bool:
    """True quando o Athena OS está rodando do pendrive no modo Experimentar (live)."""
    if os.environ.get("ATHENA_AO_VIVO_SIMULA") == "1":
        return True
    return ativo() and os.path.isdir("/run/live/medium")


def persistente() -> bool:
    """No pendrive com "Guardar tudo no pendrive" ligado: o que muda fica gravado (persistência do Debian live)."""
    if os.environ.get("ATHENA_PERSISTENTE_SIMULA") == "1":
        return True
    try:
        return any(os.path.ismount(os.path.join("/run/live/persistence", d)) for d in os.listdir("/run/live/persistence"))
    except OSError:
        return False


def guarda() -> bool:
    """O que se faz aqui fica depois de desligar? (instalado no SSD, ou pendrive com persistência)"""
    return not ao_vivo() or persistente()


def importar_windows() -> dict:
    """Procura a pasta da Athena no Windows deste PC e traz a memória (dados/) e o .env. Só lê o Windows."""
    if not ao_vivo():
        return {"ok": False, "erro": "só funciona no Athena System rodando do pendrive"}
    exe = shutil.which("athena-importar")
    if not exe:
        return {"ok": False, "erro": "athena-importar não encontrado"}
    try:
        r = subprocess.run(["sudo", "-n", exe, os.path.expanduser("~")], capture_output=True, text=True, timeout=600)
    except Exception as e:  # noqa: BLE001
        return {"ok": False, "erro": str(e)}
    linhas = [x for x in (r.stdout or "").strip().splitlines() if x.strip()]
    msg = linhas[-1] if linhas else (r.stderr or "").strip()[-300:]
    return {"ok": r.returncode == 0, "mensagem" if r.returncode == 0 else "erro": msg}


def abrir_wifi() -> dict:
    """Abre a janela de Wi-Fi (nmtui num terminal) por cima da Athena."""
    if not ativo():
        return {"ok": False, "erro": "fora do Athena System"}
    term = shutil.which("lxterminal") or shutil.which("x-terminal-emulator")
    if not term or not shutil.which("nmtui"):
        return {"ok": False, "erro": "programa de Wi-Fi não encontrado"}
    ok, err = _roda([term, "--title=Wi-Fi", "--geometry=90x28", "-e", "nmtui-connect"] if term.endswith("lxterminal")
                    else [term, "-e", "nmtui-connect"], esperar=False)
    return {"ok": ok, **({} if ok else {"erro": err})}


def abrir_instalador() -> dict:
    if not ao_vivo():
        return {"ok": False, "erro": "só funciona no Athena System rodando do pendrive"}
    exe = shutil.which("athena-instalar")
    if not exe:
        return {"ok": False, "erro": "instalador não encontrado"}
    ok, err = _roda([exe], esperar=False)
    return {"ok": ok, **({} if ok else {"erro": err})}


def estado() -> dict:
    nav = navegador() if ativo() else None
    return {"ativo": ativo(), "navegador": os.path.basename(nav) if nav else None, "agendado": agendado(),
            "painel": painel() if ativo() else {}, "ao_vivo": ao_vivo()}
