"""
Athena OS (fase 2): o que um sistema operacional precisa e a Athena ainda não tinha.

- primeira vez: o passo a passo de boas-vindas (Wi-Fi → memória e chaves → senha → pronto);
- tela de bloqueio: senha do Athena OS (guardada só como hash scrypt, nunca a senha);
- painel rápido: Wi-Fi (lista e conectar), volume, brilho e bateria.

Onde fica: ~/.config/athena-os/ (FORA de dados/: trazer a memória do Windows troca a pasta dados/ inteira,
e isso não pode apagar a senha nem o ponto em que a primeira vez parou).
A senha do Wi-Fi vai para o NetworkManager pela entrada padrão do nmcli (nunca na linha de comando,
nunca no log, nunca para a IA).

ATHENA_SISTEMA_SIMULA=1 (testes): nada roda de verdade; Wi-Fi, volume e brilho são de mentira.
"""
from __future__ import annotations

import hashlib
import hmac
import json
import os
import re
import secrets
import shutil
import subprocess
import threading
import time

import sistema

_TRAVA = threading.Lock()
_FALHAS = {"n": 0, "ate": 0.0}            # senha errada: depois de 5 erros, espera 30 s
_SIM = {"vol": 70, "mudo": False, "brilho": 85, "wifi": "Casa 5G",
        "salvas": {"Casa 5G"}, "redes": [("Casa 5G", 92, "WPA2"), ("Casa 2.4G", 80, "WPA2"),
                                          ("Celular do Renan", 55, "WPA2"), ("Rede_Visitantes", 30, "")]}
PASSOS = ("idioma", "wifi", "memoria", "senha", "voz")
TECLADOS = {"br": ["br"], "us-intl": ["us", "-variant", "intl"]}
CHAVES = {"groq": "GROQ_API_KEY", "gemini": "GEMINI_API_KEY", "openrouter": "OPENROUTER_API_KEY"}


# ------------------------------------------------------------ guardar
def _pasta() -> str:
    p = os.environ.get("ATHENA_OS_DIR") or os.path.join(os.path.expanduser("~"), ".config", "athena-os")
    os.makedirs(p, mode=0o700, exist_ok=True)
    return p


def _arq(nome: str) -> str:
    return os.path.join(_pasta(), nome)


def _le(nome: str, padrao: dict) -> dict:
    try:
        with open(_arq(nome), encoding="utf-8") as f:
            d = json.load(f)
        return {**padrao, **d} if isinstance(d, dict) else dict(padrao)
    except Exception:
        return dict(padrao)


def _grava(nome: str, d: dict) -> None:
    tmp = _arq(nome) + ".tmp"
    with open(tmp, "w", encoding="utf-8") as f:
        json.dump(d, f, ensure_ascii=False, indent=1)
    os.chmod(tmp, 0o600)
    os.replace(tmp, _arq(nome))


_PADRAO = {"primeira_vez_ok": False, "passo": "idioma", "teclado": "br", "pedir_senha": True, "bloquear_descanso": True}


def opcoes() -> dict:
    return _le("estado.json", _PADRAO)


def mudar(**k) -> dict:
    with _TRAVA:
        d = opcoes()
        for n, v in k.items():
            if n in ("pedir_senha", "bloquear_descanso", "primeira_vez_ok"):
                d[n] = bool(v)
            elif n == "passo" and v in PASSOS:
                d[n] = v
            elif n == "teclado" and v in TECLADOS:
                d[n] = v
        _grava("estado.json", d)
        return d


# ------------------------------------------------------------ senha e bloqueio
def _hash(senha: str, sal: bytes) -> str:
    return hashlib.scrypt(senha.encode("utf-8"), salt=sal, n=2 ** 14, r=8, p=1, dklen=32).hex()


def tem_senha() -> bool:
    return bool(_le("acesso.json", {}).get("hash"))


def _confere(senha: str) -> bool:
    a = _le("acesso.json", {})
    if not a.get("hash") or not a.get("sal"):
        return False
    return hmac.compare_digest(_hash(senha, bytes.fromhex(a["sal"])), a["hash"])


def definir_senha(nova: str, atual: str = "") -> dict:
    nova = str(nova or "")
    if tem_senha() and not _confere(str(atual or "")):
        return {"ok": False, "erro": "a senha atual não confere"}
    if nova == "":
        with _TRAVA:
            try:
                os.remove(_arq("acesso.json"))
            except FileNotFoundError:
                pass
        return {"ok": True, "senha": False}
    if len(nova) < 4:
        return {"ok": False, "erro": "a senha precisa de pelo menos 4 caracteres"}
    sal = secrets.token_bytes(16)
    with _TRAVA:
        _grava("acesso.json", {"sal": sal.hex(), "hash": _hash(nova, sal), "quando": int(time.time())})
    return {"ok": True, "senha": True}


_BLOQ = {"on": None}


def bloqueado() -> bool:
    if _BLOQ["on"] is None:          # ao ligar: bloqueia se o Senhor pediu senha ao ligar
        o = opcoes()
        _BLOQ["on"] = bool(sistema.ativo() and o.get("primeira_vez_ok") and o.get("pedir_senha") and tem_senha())
    return bool(_BLOQ["on"])


def bloquear() -> dict:
    if not tem_senha():
        return {"ok": False, "erro": "sem senha: crie uma senha primeiro"}
    _BLOQ["on"] = True
    return {"ok": True}


def destravar(senha: str) -> dict:
    agora = time.time()
    if _FALHAS["ate"] > agora:
        return {"ok": False, "espera": int(_FALHAS["ate"] - agora) + 1, "erro": "muitas tentativas"}
    if not tem_senha() or _confere(str(senha or "")):
        _FALHAS.update(n=0, ate=0.0)
        _BLOQ["on"] = False
        return {"ok": True}
    _FALHAS["n"] += 1
    if _FALHAS["n"] >= 5:
        _FALHAS.update(n=0, ate=agora + 30)
        return {"ok": False, "espera": 30, "erro": "muitas tentativas"}
    time.sleep(0.4)
    return {"ok": False, "erro": "senha errada"}


# ------------------------------------------------------------ Wi-Fi
def _nmcli(args: list[str], entrada: str | None = None, tempo: int = 20) -> tuple[int, str]:
    if not shutil.which("nmcli"):
        return 127, "o NetworkManager não está neste sistema"
    try:
        r = subprocess.run(["nmcli", *args], input=entrada, capture_output=True, text=True, timeout=tempo)
        return r.returncode, (r.stdout or "") + ("\n" + r.stderr if r.stderr else "")
    except subprocess.TimeoutExpired:
        return 124, "demorou demais"
    except Exception as e:  # noqa: BLE001
        return 1, str(e)


def _campos(linha: str) -> list[str]:
    """nmcli -t separa por ':' e escapa ':' dentro do nome como '\\:'."""
    return [x.replace("\\:", ":").replace("\\\\", "\\") for x in re.split(r"(?<!\\):", linha)]


def wifi_lista(rescan: bool = False) -> dict:
    if sistema._simula():
        return {"ok": True, "ligado": True, "redes": [
            {"ssid": s, "sinal": g, "segura": bool(sec), "conectada": s == _SIM["wifi"], "salva": s in _SIM["salvas"]}
            for s, g, sec in _SIM["redes"]]}
    c, saida = _nmcli(["-t", "-f", "WIFI", "radio"])
    ligado = "enabled" in saida
    salvas = set()
    c2, s2 = _nmcli(["-t", "-f", "NAME,TYPE", "connection", "show"])
    for ln in s2.splitlines():
        f = _campos(ln)
        if len(f) >= 2 and f[1].endswith("wireless"):
            salvas.add(f[0])
    c, saida = _nmcli(["-t", "-f", "IN-USE,SSID,SIGNAL,SECURITY", "device", "wifi", "list", "--rescan",
                       "yes" if rescan else "auto"], tempo=25)
    if c != 0:
        return {"ok": False, "ligado": ligado, "redes": [], "erro": saida.strip()[:200]}
    redes: dict[str, dict] = {}
    for ln in saida.splitlines():
        f = _campos(ln)
        if len(f) < 4 or not f[1].strip():
            continue
        s, sinal = f[1], int(f[2] or 0) if (f[2] or "0").isdigit() else 0
        r = redes.get(s)
        if not r or sinal > r["sinal"] or f[0] == "*":
            redes[s] = {"ssid": s, "sinal": sinal, "segura": f[3] not in ("", "--"),
                        "conectada": f[0] == "*" or bool(r and r["conectada"]), "salva": s in salvas}
    lista = sorted(redes.values(), key=lambda r: (not r["conectada"], -r["sinal"]))
    return {"ok": True, "ligado": ligado, "redes": lista[:30]}


def wifi_conectar(ssid: str, senha: str = "") -> dict:
    ssid = str(ssid or "").strip()
    if not ssid or len(ssid) > 64:
        return {"ok": False, "erro": "nome de rede inválido"}
    if sistema._simula():
        rede = next((r for r in _SIM["redes"] if r[0] == ssid), None)
        if not rede:
            return {"ok": False, "erro": "rede não encontrada"}
        if rede[2] and ssid not in _SIM["salvas"] and len(senha) < 8:
            return {"ok": False, "erro": "senha errada", "pede_senha": True}
        _SIM["wifi"] = ssid
        _SIM["salvas"].add(ssid)
        return {"ok": True, "ssid": ssid}
    if not senha:
        c, s = _nmcli(["-t", "-f", "NAME", "connection", "show"])
        if ssid in [_campos(x)[0] for x in s.splitlines()]:
            c, s = _nmcli(["--wait", "25", "connection", "up", "id", ssid], tempo=35)
            if c == 0:
                return {"ok": True, "ssid": ssid}
    # a senha entra pela entrada padrão (--ask): não aparece na lista de processos
    c, s = _nmcli(["--ask", "--wait", "25", "device", "wifi", "connect", ssid],
                  entrada=(senha + "\n") if senha else "\n", tempo=40)
    if c == 0:
        return {"ok": True, "ssid": ssid}
    baixo = s.lower()
    if "secrets were required" in baixo or "password" in baixo or "802-1x" in baixo or "psk" in baixo:
        # tentativa errada não deixa conexão quebrada guardada
        _nmcli(["connection", "delete", "id", ssid])
        return {"ok": False, "erro": "senha errada", "pede_senha": True}
    if "no network with ssid" in baixo:
        return {"ok": False, "erro": "a rede sumiu (longe demais?)"}
    return {"ok": False, "erro": "não consegui conectar"}


def wifi_ligar(on: bool) -> dict:
    if sistema._simula():
        return {"ok": True}
    c, s = _nmcli(["radio", "wifi", "on" if on else "off"])
    return {"ok": c == 0}


# ------------------------------------------------------------ som e brilho
def _roda(cmd: list[str]) -> tuple[int, str]:
    try:
        r = subprocess.run(cmd, capture_output=True, text=True, timeout=5)
        return r.returncode, r.stdout or ""
    except Exception as e:  # noqa: BLE001
        return 1, str(e)


def volume() -> dict:
    if sistema._simula():
        return {"volume": _SIM["vol"], "mudo": _SIM["mudo"]}
    if shutil.which("wpctl"):
        c, s = _roda(["wpctl", "get-volume", "@DEFAULT_AUDIO_SINK@"])
        m = re.search(r"([\d.]+)", s)
        if c == 0 and m:
            return {"volume": round(float(m.group(1)) * 100), "mudo": "MUTED" in s}
    return {"volume": None, "mudo": False}


def mudar_volume(v=None, mudo=None) -> dict:
    if sistema._simula():
        if v is not None:
            _SIM["vol"] = max(0, min(100, int(v)))
        if mudo is not None:
            _SIM["mudo"] = bool(mudo)
        return {"ok": True, **volume()}
    if not shutil.which("wpctl"):
        return {"ok": False, "erro": "sem controle de som"}
    if v is not None:
        _roda(["wpctl", "set-volume", "-l", "1.0", "@DEFAULT_AUDIO_SINK@", f"{max(0, min(100, int(v))) / 100:.2f}"])
    if mudo is not None:
        _roda(["wpctl", "set-mute", "@DEFAULT_AUDIO_SINK@", "1" if mudo else "0"])
    return {"ok": True, **volume()}


def brilho() -> dict:
    if sistema._simula():
        return {"brilho": _SIM["brilho"]}
    if shutil.which("brightnessctl"):
        c, s = _roda(["brightnessctl", "-m", "-c", "backlight"])
        m = re.search(r",(\d+)%,", s)
        if c == 0 and m:
            return {"brilho": int(m.group(1))}
    return {"brilho": None}           # monitor de PC de mesa: sem controle por aqui


def mudar_brilho(v) -> dict:
    v = max(5, min(100, int(v)))      # nunca 0: a tela apagaria
    if sistema._simula():
        _SIM["brilho"] = v
        return {"ok": True, **brilho()}
    if not shutil.which("brightnessctl"):
        return {"ok": False, "erro": "sem controle de brilho"}
    c, _ = _roda(["brightnessctl", "-c", "backlight", "set", f"{v}%"])
    return {"ok": c == 0, **brilho()}


def bateria() -> dict | None:
    if sistema._simula():
        return {"pct": 87, "tomada": False, "resta_min": 240}
    try:
        import psutil
        b = psutil.sensors_battery()
    except Exception:
        b = None
    if b is None:
        return None
    resta = None if b.power_plugged or b.secsleft in (None, -1, -2) or b.secsleft < 0 else int(b.secsleft // 60)
    return {"pct": round(b.percent), "tomada": bool(b.power_plugged), "resta_min": resta}


def wifi_atual() -> dict | None:
    if sistema._simula():
        r = next((x for x in _SIM["redes"] if x[0] == _SIM["wifi"]), None)
        return {"ssid": r[0], "sinal": r[1]} if r else None
    c, s = _nmcli(["-t", "-f", "IN-USE,SSID,SIGNAL", "device", "wifi", "list", "--rescan", "no"], tempo=6)
    for ln in s.splitlines():
        f = _campos(ln)
        if len(f) >= 3 and f[0] == "*":
            return {"ssid": f[1], "sinal": int(f[2]) if f[2].isdigit() else 0}
    c, s = _nmcli(["-t", "-f", "TYPE,STATE", "device"], tempo=6)
    if re.search(r"^ethernet:connected", s, re.M):
        return {"ssid": "Cabo de rede", "sinal": 100, "cabo": True}
    return None


# ------------------------------------------------------------ teclado
def mudar_teclado(t: str) -> dict:
    if t not in TECLADOS:
        return {"ok": False, "erro": "teclado desconhecido"}
    mudar(teclado=t)
    if not sistema._simula() and shutil.which("setxkbmap"):
        _roda(["setxkbmap", *TECLADOS[t]])
    return {"ok": True, "teclado": t}


# ------------------------------------------------------------ chave colada na primeira vez
def salvar_chave(provedor: str, chave: str, raiz: str) -> dict:
    """Grava uma chave no .env da Athena (só o necessário; a chave não volta para a tela nem vai para o log)."""
    var = CHAVES.get(str(provedor or "").lower())
    chave = str(chave or "").strip()
    if not var:
        return {"ok": False, "erro": "provedor desconhecido"}
    if not re.fullmatch(r"[A-Za-z0-9_\-.:]{16,300}", chave):
        return {"ok": False, "erro": "isso não parece uma chave"}
    env = os.path.join(raiz, ".env")
    linhas = []
    if os.path.exists(env):
        with open(env, encoding="utf-8") as f:
            linhas = [x for x in f.read().splitlines() if not re.match(rf"^\s*{var}\s*=", x)]
    linhas.append(f"{var}={chave}")
    tmp = env + ".tmp"
    with open(tmp, "w", encoding="utf-8") as f:
        f.write("\n".join(linhas) + "\n")
    os.chmod(tmp, 0o600)
    os.replace(tmp, env)
    os.environ[var] = chave
    return {"ok": True, "final": chave[-4:]}


# ------------------------------------------------------------ tudo de uma vez
def estado() -> dict:
    o = opcoes()
    return {"ativo": sistema.ativo(), "ao_vivo": sistema.ao_vivo(), "primeira_vez": not o["primeira_vez_ok"],
            "passo": o["passo"], "teclado": o.get("teclado", "br"), "senha": tem_senha(), "bloqueado": bloqueado(),
            "pedir_senha": o["pedir_senha"], "bloquear_descanso": o["bloquear_descanso"],
            "tem_chave": any(os.environ.get(v) for v in CHAVES.values())}


def painel() -> dict:
    return {"wifi": wifi_atual(), "bateria": bateria(), **volume(), **brilho()}
