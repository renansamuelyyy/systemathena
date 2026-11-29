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


_PADRAO = {"primeira_vez_ok": False, "passo": "idioma", "teclado": "br", "pedir_senha": True, "bloquear_descanso": True,
           "janelas": "flutuantes", "efeitos": True, "tamanho": "normal"}
MOUSE_TAM = ("pequena", "normal", "grande")      # tamanho da setinha (athena-mouse)
MOUSE_COR = ("padrao", "branca", "preta", "sistema")   # aparência: Adwaita, DMZ-White, DMZ-Black, cor de destaque
TAMANHOS = ("menor", "normal", "maior")   # tamanho da interface (o zoom em telas maiores que 1366×768; athena-escala)
JANELAS = ("flutuantes", "cheias")   # apps em janelas soltas por cima da Athena, ou cada app ocupando a tela toda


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
            elif n == "janelas" and v in JANELAS:
                d[n] = v
            elif n == "tamanho" and v in TAMANHOS:
                d[n] = v
            elif n == "efeitos":
                d[n] = bool(v)
            elif n == "mouse_vel" and isinstance(v, int) and -10 <= v <= 10:
                d[n] = v
            elif n == "mouse_tam" and v in MOUSE_TAM:
                d[n] = v
            elif n == "mouse_cor" and v in MOUSE_COR:
                d[n] = v
            elif n == "cor_destaque" and isinstance(v, str) and re.fullmatch(r"#[0-9a-fA-F]{6}", v):
                d[n] = v.lower()
            elif n == "mouse_hex" and isinstance(v, str) and re.fullmatch(r"#[0-9a-fA-F]{6}", v):
                d[n] = v.lower()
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
    camada(True)
    return {"ok": True}


def destravar(senha: str) -> dict:
    agora = time.time()
    if _FALHAS["ate"] > agora:
        return {"ok": False, "espera": int(_FALHAS["ate"] - agora) + 1, "erro": "muitas tentativas"}
    if not tem_senha() or _confere(str(senha or "")):
        _FALHAS.update(n=0, ate=0.0)
        _BLOQ["on"] = False
        camada(False)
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
    return {"ativo": sistema.ativo(), "ao_vivo": sistema.ao_vivo(), "persistente": sistema.persistente(), "primeira_vez": not o["primeira_vez_ok"],
            "passo": o["passo"], "teclado": o.get("teclado", "br"), "senha": tem_senha(), "bloqueado": bloqueado(),
            "pedir_senha": o["pedir_senha"], "bloquear_descanso": o["bloquear_descanso"], "barra": o.get("barra", "embaixo"),
            "janelas": o.get("janelas", "flutuantes"), "efeitos": bool(o.get("efeitos", True)), "efeitos_estado": efeitos_estado(),
            "tamanho": o.get("tamanho", "normal"), "escala": escala(),
            "mouse": {"vel": int(o.get("mouse_vel", 0)), "tam": o.get("mouse_tam", "normal"), "cor": o.get("mouse_cor", "padrao")},
            "tem_chave": any(os.environ.get(v) for v in CHAVES.values())}


def painel() -> dict:
    return {"wifi": wifi_atual(), "bateria": bateria(), **volume(), **brilho()}


# ============================================================ fase 3: apps abertos, dock, barra
# A Athena é a "área de trabalho": uma janela do tamanho da tela na camada de baixo. Os apps (Firefox, terminal…)
# abrem por cima dela, entre a barra de cima e o dock (margens do Openbox). Quando o Senhor mexe na Athena
# (grade, painel, bloqueio, descanso), ela vem para a frente; ao voltar para um app, ela volta para trás.
APPS = {   # o que a grade pode abrir (só isto: nada vindo da página vira comando). Ordem = a do desenho.
    "navegador": {"nome": "Navegador", "cmd": None},
    # arquivos e fotos: as ferramentas do próprio Linux (Thunar); se não estiverem instaladas, o app de arquivos da Athena
    "arquivos": {"nome": "Arquivos", "cmd": ["thunar"], "reserva": "athena:/os/arquivos"},
    "terminal": {"nome": "Terminal", "cmd": ["lxterminal"]},
    "codigo": {"nome": "Código", "cmd": ["code"]},
    "fotos": {"nome": "Fotos", "cmd": ["thunar", "~/Imagens"], "reserva": "athena:/os/arquivos?lugar=imagens"},
    "notas": {"nome": "Bloco de notas", "cmd": ["mousepad"]},
    "som": {"nome": "Som", "cmd": ["pavucontrol"]},
    "tor": {"nome": "Tor Browser", "cmd": ["torbrowser-launcher"]},
    "wifi": {"nome": "Wi-Fi completo", "cmd": ["lxterminal", "--title=Wi-Fi", "--geometry=90x28", "-e", "nmtui-connect"]},
}
NOMES_CLASSE = [  # classe da janela → nome e ícone na barra (as ferramentas do Linux primeiro: o título pode ter qualquer nome de pasta)
    (r"^thunar|^pcmanfm", "Arquivos", "arquivos"), (r"^ristretto", "Imagens", "fotos"), (r"^mpv", "Vídeo", "musica"),
    (r"^gdebi", "Instalar programa", "instalar"), (r"^xarchiver", "Compactados", "arquivos"),
    (r"screenshooter", "Print da tela", "fotos"),
    # o Tor Browser é um Firefox por dentro (classe "Navigator.Tor Browser"): precisa vir antes do Firefox
    (r"tor browser|torbrowser", "Tor Browser", "tor"), (r"firefox|navigator", "Firefox", "navegador"),
    (r"athenaarquivos", "Arquivos", "arquivos"), (r"\bcode\b|visual studio code", "Código", "codigo"),
    (r"lxterminal", "Terminal", "terminal"),
    (r"mousepad", "Bloco de notas", "notas"), (r"pavucontrol", "Som", "som"),
    (r"calamares", "Instalador", "instalar"), (r"chrom", "Navegador", "navegador"),
]
POSICOES = {"embaixo": (52, 100), "em-cima": (52, 0)}      # margens (topo, base) em pixels; embaixo: dock (22 + 70) e 8 px de folga
_SIM_JANELAS = [
    {"id": "0x03200007", "classe": "Navigator.firefox-esr", "titulo": "Esquadro · Sites e Sistemas — Mozilla Firefox", "visivel": True},
    {"id": "0x03a00004", "classe": "Thunar.Thunar", "titulo": "Downloads - Thunar", "visivel": True},
]
_SIM_ESTADO = {"ativa": "0x03200007", "frente": False}


def _x(cmd: list[str], tempo: int = 4) -> tuple[int, str]:
    try:
        r = subprocess.run(cmd, capture_output=True, text=True, timeout=tempo)
        return r.returncode, r.stdout or ""
    except Exception as e:  # noqa: BLE001
        return 1, str(e)


def _ident(classe: str, titulo: str) -> tuple[str, str]:
    base = (classe + " " + titulo).lower()
    for padrao, nome, icone in NOMES_CLASSE:
        if re.search(padrao, base):
            return nome, icone
    return (titulo.split(" — ")[0].split(" - ")[0][:30] or "App"), "app"


# ---------------------------------------------------------------- motor do ambiente (janelas do X11 em tempo real)
# Escuta o servidor gráfico direto (ferramentas/ambiente.py), em vez de perguntar ao wmctrl/xdotool a cada instante.
# A lista vem de _NET_CLIENT_LIST: minimizado nunca some da barra. O caminho antigo (wmctrl) fica só de reserva.
_MOTOR: dict = {"m": None}
_MOTOR_LOCK = threading.Lock()
_CHROME_FECHANDO: set[str] = set()


def _motor_ignorar(j: dict) -> bool:
    """Blindagem: janela comum do Chrome (Ctrl+N, nova aba solta…) não é app; some da barra e é fechada.
    Só janelas normais chegam aqui (diálogos e transientes o motor já descarta), então o "escolher arquivo"
    da Athena continua funcionando."""
    cl = str(j.get("classe") or "").lower()
    if not (cl.endswith(".google-chrome") or cl.endswith(".chromium") or cl.endswith(".chromium-browser")):
        return False
    wid = j.get("id")
    if wid and wid not in _CHROME_FECHANDO:
        _CHROME_FECHANDO.add(wid)
        # fora do lock do motor (este callback roda dentro dele): fecha numa thread
        threading.Thread(target=lambda: (time.sleep(0.05), motor().acao_janela("fechar", wid)), daemon=True).start()
    return True


def motor():
    """O motor das janelas (um só por processo; liga na primeira chamada)."""
    with _MOTOR_LOCK:
        if _MOTOR["m"] is None:
            import ambiente
            m = ambiente.Ambiente(identificar=_ident, ignorar=_motor_ignorar)
            m.iniciar()
            _MOTOR["m"] = m
        return _MOTOR["m"]


def _janelas_motor() -> dict | None:
    """As janelas pelo motor, no formato que a barra já usa. None = motor fora (usa a reserva)."""
    try:
        m = motor()
    except Exception:  # noqa: BLE001
        return None
    if not m.disponivel:
        return None
    est = m.estado()
    lista = []
    for j in est["janelas"]:
        lista.append({"id": j["id"], "classe": j["classe"], "titulo": j["titulo"], "visivel": not j["minimizada"],
                      "ativa": j["ativa"], "cobre": j["cobre"], "nome": j["nome"], "icone": j["icone"],
                      "app_id": j["app_id"], "minimizada": j["minimizada"], "icone_url": j["icone_url"],
                      "urgente": j["urgente"]})
    return {"ok": True, "janelas": lista, "frente": _CAMADA["frente"]}


def janelas() -> dict:
    """Os apps abertos (sem a própria Athena)."""
    if not sistema._simula():
        pelo_motor = _janelas_motor()
        if pelo_motor is not None:
            return pelo_motor
    if sistema._simula():
        cheia = opcoes().get("janelas", "flutuantes") == "cheias"
        lista = [dict(j, ativa=j["id"] == _SIM_ESTADO["ativa"], cobre=cheia) for j in _SIM_JANELAS]
    else:
        if not shutil.which("wmctrl"):
            return {"ok": False, "janelas": [], "frente": _CAMADA["frente"]}
        c, s = _x(["wmctrl", "-lGx"])
        vis: set[int] = set()
        if shutil.which("xdotool"):
            _, v = _x(["xdotool", "search", "--onlyvisible", "--name", "."])
            vis = {int(x) for x in v.split() if x.isdigit()}
            _, a = _x(["xdotool", "getactivewindow"])
            ativa = int(a.strip()) if a.strip().isdigit() else -1
        else:
            ativa = -1
        lista = []
        tela = 0
        for ln in s.splitlines():
            p = ln.split(None, 8)    # id, mesa, x, y, largura, altura, classe, máquina, título
            if len(p) < 7 or p[1] == "-1":
                continue
            wid, classe = p[0], p[6]
            titulo = p[8] if len(p) > 8 else ""
            try:
                area = max(0, int(p[4])) * max(0, int(p[5]))
            except ValueError:
                area = 0
            if "athenasystem" in classe.lower():
                tela = max(tela, area)               # a Athena ocupa a tela toda: é a régua para "esta janela cobre a Athena"
                continue
            if _chrome_solto(wid, classe):          # janela comum do Chrome (Ctrl+N, Ctrl+T…): não é da Athena, fecha
                continue
            n = int(wid, 16)
            lista.append({"id": wid, "classe": classe, "titulo": titulo, "visivel": (n in vis) if vis else True, "ativa": n == ativa, "_area": area})
        tela = tela or _area_tela()
        for j in lista:
            # cobre: maximizada ou quase (≥ 72% da tela). Aí a Athena atrás não aparece e pode descansar (não desenha a esfera)
            j["cobre"] = bool(tela) and j["visivel"] and j.pop("_area") >= 0.72 * tela
    for j in lista:
        j["nome"], j["icone"] = _ident(j["classe"], j["titulo"])
    return {"ok": True, "janelas": lista, "frente": _CAMADA["frente"] if not sistema._simula() else _SIM_ESTADO["frente"]}


def _area_tela() -> int:
    _, s = _x(["xdpyinfo"]) if shutil.which("xdpyinfo") else (1, "")
    m = re.search(r"dimensions:\s+(\d+)x(\d+)", s)
    return int(m.group(1)) * int(m.group(2)) if m else 0


def _chrome_solto(wid: str, classe: str) -> bool:
    """Blindagem: o Chrome só desenha a Athena. Uma janela comum dele (nova janela, nova aba, histórico…) fecha sozinha.
    Diálogos que a Athena usa (escolher arquivo para anexar) são do tipo diálogo e ficam."""
    cl = classe.lower()
    if not (cl.endswith(".google-chrome") or cl.endswith(".chromium") or cl.endswith(".chromium-browser")):
        return False
    if not shutil.which("xprop"):
        return False
    c, tipo = _x(["xprop", "-id", wid, "_NET_WM_WINDOW_TYPE", "WM_TRANSIENT_FOR"])
    if c != 0 or "_NET_WM_WINDOW_TYPE_NORMAL" not in tipo or "window id #" in tipo:
        return False
    _x(["wmctrl", "-ic", wid])
    return True


def _id_ok(wid: str) -> bool:
    return bool(re.fullmatch(r"0x[0-9a-fA-F]{1,10}", str(wid or "")))


def janela(acao: str, wid: str) -> dict:
    if not _id_ok(wid):
        return {"ok": False, "erro": "janela inválida"}
    if acao not in ("ativar", "minimizar", "fechar"):
        return {"ok": False, "erro": "ação inválida"}
    if sistema._simula():
        if acao == "fechar":
            _SIM_JANELAS[:] = [j for j in _SIM_JANELAS if j["id"] != wid]
        for j in _SIM_JANELAS:
            if j["id"] == wid:
                j["visivel"] = acao != "minimizar"
        _SIM_ESTADO["ativa"] = wid if acao == "ativar" else ""
        if acao == "ativar":
            _SIM_ESTADO["frente"] = False
        return {"ok": True}
    m = None if sistema._simula() else _MOTOR["m"]
    if m is not None and m.disponivel:
        if acao == "ativar":
            camada(False)
        return {"ok": bool(m.acao_janela(acao, wid).get("ok"))}
    if acao == "ativar":
        camada(False)
        c, _ = _x(["wmctrl", "-ia", wid])
    elif acao == "minimizar":
        c, _ = _x(["xdotool", "windowminimize", str(int(wid, 16))])
    else:
        c, _ = _x(["wmctrl", "-ic", wid])
    return {"ok": c == 0}


_CAMADA = {"frente": False}


# ---------------------------------------------------------------- painel da Athena (área de trabalho nova)
# Com o athena-shell, a janela da Athena deixa de ser a tela inteira: vira o "painel" (compacto, por cima dos apps,
# perto da esfera da barra), cresce para "grande" quando uma ferramenta ou as Configurações abrem, e se esconde fora
# da tela (fora da tela, não minimizada: assim a voz e o "Athena" de acordar continuam ouvindo).
_PAINEL = {"estado": "tela"}


def _athena_invisivel(sim: bool) -> None:
    """Escondida, a janela da Athena fica fora da tela; mas o Openbox não deixa uma janela sair inteira (sobra uma
    pontinha num canto — o "bloco escuro" no canto de cima). Por isso ela também fica transparente (o picom respeita a
    opacidade da janela); visível, a opacidade volta ao normal."""
    if not shutil.which("xdotool") or not shutil.which("xprop"):
        return
    _c, saida = _x(["xdotool", "search", "--class", "AthenaSystem"])
    for wid in (saida or "").split():
        if not wid.isdigit():
            continue
        if sim:
            _x(["xprop", "-id", wid, "-f", "_NET_WM_WINDOW_OPACITY", "32c", "-set", "_NET_WM_WINDOW_OPACITY", "0"])
        else:
            _x(["xprop", "-id", wid, "-remove", "_NET_WM_WINDOW_OPACITY"])


def painel_janela(estado: str, x: int = 0, y: int = 0, largura: int = 0, altura: int = 0) -> dict:
    if estado not in ("tela", "escondido", "compacto", "grande", "cheia"):
        return {"ok": False, "erro": "estado inválido"}
    x, y, largura, altura = (int(v) for v in (x, y, largura, altura))
    if estado != "tela" and (largura < 200 or altura < 200 or largura > 10000 or altura > 10000):
        return {"ok": False, "erro": "tamanho inválido"}
    _PAINEL["estado"] = estado
    if sistema._simula() or not shutil.which("wmctrl"):
        return {"ok": True, "estado": estado}
    j = ["wmctrl", "-x", "-r", "AthenaSystem"]
    if estado != "escondido":
        _athena_invisivel(False)
    if estado == "tela":                                   # volta a ser a tela inteira, atrás dos apps (modo clássico)
        _x(j + ["-b", "remove,above"]); _x(j + ["-b", "add,below"])
        if largura and altura:
            _x(j + ["-e", f"0,0,0,{largura},{altura}"])
    elif estado == "cheia":                                # primeira vez: a tela inteira, por cima de tudo (a barra some)
        _x(j + ["-b", "remove,below"]); _x(j + ["-b", "add,above"])
        _x(j + ["-e", f"0,0,0,{largura},{altura}"])
        _x(["wmctrl", "-x", "-a", "AthenaSystem"])
    elif estado == "escondido":
        _x(j + ["-b", "remove,above"])
        # o Openbox não deixa uma janela sair inteira da tela: sempre sobra 10% dela num canto. Por isso, escondida, ela
        # também fica pequena (sobra só um pontinho, transparente) — ao voltar, o painel manda o tamanho certo de novo
        _x(j + ["-e", "0,-30000,-30000,160,120"])
        _athena_invisivel(True)
        return {"ok": True, "estado": estado}
    else:
        _x(j + ["-b", "remove,below"])
        _x(j + ["-b", ("add,above" if estado == "compacto" else "remove,above")])
        _x(j + ["-e", f"0,{x},{y},{largura},{altura}"])
        _x(["wmctrl", "-x", "-a", "AthenaSystem"])
    return {"ok": True, "estado": estado}


def painel_ao_ligar_shell(largura: int = 1920, altura: int = 1080) -> dict:
    """A área de trabalho nova acabou de ligar e a janela da Athena ainda é a tela inteira (a página nem carregou: é a
    tela de "Acordando…"): ela sai da frente. Quando a página carregar, ela mesma decide (painel, ou a tela inteira por
    cima na primeira vez). Antes, a tela de carregamento ficava por cima da área de trabalho nova."""
    if _PAINEL["estado"] != "tela":
        return {"ok": True, "estado": _PAINEL["estado"]}
    return painel_janela("escondido", 0, 0, max(200, int(largura)), max(200, int(altura)))


def camada(frente: bool) -> dict:
    """frente=True: a Athena fica por cima dos apps (grade, painel, bloqueio, descanso). False: volta para trás."""
    frente = bool(frente)
    if _PAINEL["estado"] != "tela":                        # no modo painel quem cuida da janela é o painel_janela
        return {"ok": True, "frente": frente, "painel": _PAINEL["estado"]}
    if sistema._simula():
        _SIM_ESTADO["frente"] = frente
        return {"ok": True, "frente": frente}
    _CAMADA["frente"] = frente
    if shutil.which("wmctrl"):
        if frente:
            _x(["wmctrl", "-x", "-r", "AthenaSystem", "-b", "remove,below"])
            _x(["wmctrl", "-x", "-r", "AthenaSystem", "-b", "add,above"])
            _x(["wmctrl", "-x", "-a", "AthenaSystem"])
        else:
            _x(["wmctrl", "-x", "-r", "AthenaSystem", "-b", "remove,above"])
            _x(["wmctrl", "-x", "-r", "AthenaSystem", "-b", "add,below"])
    return {"ok": True, "frente": frente}


# ---------------------------------------------------------------- catálogo de apps (peça 02)
# Índice de apps (.desktop, Flatpak, AppImage, baixados), app ÚNICO (clicar num app aberto traz a janela dele),
# fixados, busca, loja e "Abrir com". Os apps da própria Athena (APPS) entram como "embutidos": quem os abre
# continua sendo abrir_app_legado (camada, reserva, VS Code sob demanda); o catálogo decide focar ou abrir.
_CATALOGO: dict = {"c": None, "inst": None, "loja": None, "padrao": None}
_CLASSES_EMBUTIDOS = {"navegador": ["firefox-esr", "firefox"], "arquivos": ["thunar"], "terminal": ["lxterminal"],
                      "codigo": ["code"], "notas": ["mousepad"], "som": ["pavucontrol"], "tor": ["tor browser"]}
# "fotos" e "wifi" abrem programas que já têm outro dono (Thunar, terminal): sem classe, nunca "focam" o app errado


def _janelas_para_catalogo() -> list[dict]:
    m = _MOTOR["m"]
    if m is None or not m.disponivel:
        return []
    out = []
    for j in m.janelas():
        res_name, _, res_class = j["classe"].partition(".")
        out.append({**j, "res_name": res_name, "res_class": res_class or res_name})
    return out


def catalogo():
    """O catálogo (um por processo). None fora do sistema."""
    if _CATALOGO["c"] is None:
        with _MOTOR_LOCK:
            if _CATALOGO["c"] is None:
                import catalogo as _cat
                import instalador_apps as _inst
                import loja as _loja
                import apps_padrao as _padrao
                emb = [{"id": "athena:" + k, "nome": a["nome"], "icone_chave": k, "argv": None,
                        "classes": _CLASSES_EMBUTIDOS.get(k, [])} for k, a in APPS.items()]
                # as mesmas ferramentas internas de antes, mas SEM esconder o Tor Browser (nem o baixado, que o
                # instalador grava como athena-torbrowser.desktop)
                ocultar = re.compile(_FORA_GRADE.pattern.replace("torbrowser|tor-browser|", "").replace("^(athena|", "^(athena(?!-torbrowser)|"), re.I)
                c = _cat.Catalogo(embutidos=emb, janelas=_janelas_para_catalogo,
                                  ativar_janela=lambda wid: bool(janela("ativar", wid).get("ok")),
                                  ocultar=ocultar)
                c.iniciar()
                _CATALOGO["inst"] = _inst.InstaladorApps(c)
                _CATALOGO["loja"] = _loja.Loja(c)
                _CATALOGO["padrao"] = _padrao.AppsPadrao(c)
                _CATALOGO["c"] = c
                m = _MOTOR["m"]
                if m is not None:      # a cada mudança de janela o catálogo reavalia "abrindo/pronto"
                    def _ponte():
                        fila = m.assinar()
                        while True:
                            try:
                                fila.get()
                                c.janelas_mudaram()
                            except Exception:  # noqa: BLE001
                                time.sleep(1)
                    threading.Thread(target=_ponte, daemon=True, name="athena-catalogo-janelas").start()
    return _CATALOGO["c"]


def _cat_ok():
    if sistema._simula():
        return None
    try:
        return catalogo()
    except Exception as e:  # noqa: BLE001
        print("[athena] catálogo de apps indisponível:", e, flush=True)
        return None


def abrir_app(chave: str) -> dict:
    """Abre um app da grade/dock: pelo catálogo (app único) quando possível; senão, do jeito antigo."""
    c = _cat_ok()
    if c is None or chave == "instalar":
        return abrir_app_legado(chave)
    if str(chave or "").startswith("x:"):
        r = c.abrir(str(chave)[2:])
    else:
        alvo = "athena:" + str(chave or "")
        if chave == "tor":   # Tor Browser baixado pelo Senhor vale mais que o torbrowser-launcher
            baixado = next((a for a, v in c.apps.items() if v.get("origem") == "baixado" and "tor" in a), None)
            alvo = baixado or alvo
        r = c.abrir(alvo, abrir_embutido=lambda aid: abrir_app_legado(aid.split(":", 1)[1]))
    if r.get("ok") and r.get("feito") in ("abriu", "aguardando", "focou"):
        camada(False)
    return {**r, "nome": next((a.get("nome") for k, a in c.apps.items() if k in (str(chave)[2:], "athena:" + str(chave))), r.get("nome", ""))}


def abrir_app_legado(chave: str) -> dict:
    if str(chave or "").startswith("x:"):
        return abrir_extra(str(chave))
    app = APPS.get(str(chave or ""))
    if not app and chave == "instalar" and sistema.ao_vivo():
        return sistema.abrir_instalador()
    if not app:
        return {"ok": False, "erro": "app desconhecido"}
    cmd = app["cmd"] or ([sistema.navegador()] if sistema.navegador() else None)
    if isinstance(cmd, list) and app.get("reserva") and not shutil.which(cmd[0]) and not sistema._simula():
        cmd = app["reserva"]   # a ferramenta do Linux não está instalada: usa a da Athena
    if isinstance(cmd, list):
        cmd = [os.path.expanduser(c) if c.startswith("~") else c for c in cmd]
        if len(cmd) > 1 and cmd[1].startswith(os.path.expanduser("~") + os.sep) and not sistema._simula():
            os.makedirs(cmd[1], exist_ok=True)   # ex.: ~/Imagens ainda não existe
    if isinstance(cmd, str) and cmd.startswith("athena:"):
        cmd = app_athena(cmd[7:], "AthenaArquivos")
    if chave == "codigo" and not shutil.which("code") and shutil.which("athena-instalar-code") and not sistema._simula():
        # o VS Code não vem no .iso (para caber no download): instala na primeira vez e já abre
        camada(False)
        subprocess.Popen(["sh", "-c", "sudo -n /usr/local/bin/athena-instalar-code && exec code"], stdin=subprocess.DEVNULL,
                         stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, start_new_session=True)
        return {"ok": True, "nome": app["nome"], "instalando": True}
    if not cmd or not cmd[0] or not shutil.which(cmd[0]):
        return {"ok": False, "erro": app["nome"] + " não está instalado"}
    camada(False)
    if sistema._simula():
        return {"ok": True}
    try:
        subprocess.Popen(cmd, stdin=subprocess.DEVNULL, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, start_new_session=True)
        return {"ok": True, "nome": app["nome"]}
    except Exception as e:  # noqa: BLE001
        return {"ok": False, "erro": str(e)[:200]}


def apps_instalados() -> list[dict]:
    out = []
    for k, a in APPS.items():
        cmd = a["cmd"] or [sistema.navegador() or ""]
        if isinstance(cmd, list) and a.get("reserva") and not shutil.which(cmd[0]):
            cmd = a["reserva"]
        if isinstance(cmd, str):
            cmd = [_chrome() or ""]
        if k == "codigo" and shutil.which("athena-instalar-code"):
            cmd = ["athena-instalar-code"]
        if sistema._simula() or (cmd[0] and shutil.which(cmd[0])):
            out.append({"id": k, "nome": a["nome"]})
    if sistema.ao_vivo():
        out.append({"id": "instalar", "nome": "Instalar o Athena System"})
    return out


# ---------------------------------------------------------------- programas que o Senhor instalou (.deb, Flatpak, Snap…)
# Eles entram na grade ("Tudo") sozinhos, com o ícone do próprio programa. Os que já são da Athena (navegador, arquivos,
# notas…) e as ferramentas internas do Linux ficam de fora para não repetir.
_PASTAS_DESKTOP = ["/usr/share/applications", "/usr/local/share/applications", "/var/lib/flatpak/exports/share/applications",
                   "/var/lib/snapd/desktop/applications", "~/.local/share/applications", "~/.local/share/flatpak/exports/share/applications"]
_FORA_GRADE = re.compile(
    r"^(athena|thunar|org\.xfce\.|xfce4-|firefox|mousepad|ristretto|mpv|lxterminal|code|xarchiver|gdebi|openbox|obconf|lxpolkit|"
    r"lxde-|lxsession|lightdm|debian-|display-im6|yad|zenity|vim|nvim|htop|python|org\.gnome\.(?!(Boxes|Calendar|Weather|Maps|Chess|Mines|Sudoku))|"
    r"gcr-|nm-|org\.freedesktop\.|mimeinfo|xdg-|libreoffice-(startcenter|xsltfilter)|torbrowser|tor-browser|chromium|google-chrome|"
    r"mupdf|transmission-gtk|arandr|unclutter|picom|compton|xterm|uxterm|info\.desktop|software-properties|synaptic|"
    r"x11-|qv4l2|qvidcap|lstopo|bvnc|bssh|avahi|blueman|pavucontrol)", re.I)
_EXTRAS = {"t": 0.0, "lista": [], "mapa": {}}


def _pastas_desktop() -> list[str]:
    casa = _casa()
    return [p.replace("~", casa, 1) if p.startswith("~") else p for p in _PASTAS_DESKTOP]


def _le_desktop(caminho: str) -> dict | None:
    try:
        with open(caminho, encoding="utf-8", errors="replace") as f:
            txt = f.read(64000)
    except OSError:
        return None
    d, dentro = {}, False
    for ln in txt.splitlines():
        ln = ln.strip()
        if ln.startswith("["):
            if dentro:
                break
            dentro = ln == "[Desktop Entry]"
            continue
        if dentro and "=" in ln and not ln.startswith("#"):
            k, v = ln.split("=", 1)
            d.setdefault(k.strip(), v.strip())
    return d or None


def apps_extras(forcar: bool = False) -> list[dict]:
    """Programas instalados que têm atalho (.desktop): nome em português quando houver, ícone, se é novo (3 dias)."""
    c = _cat_ok()
    if c is not None:
        lista = [{"id": "x:" + k, "nome": (v.get("nome") or k)[:40], "icone": True, "novo": bool(v.get("novo"))}
                 for k, v in c.apps.items() if not k.startswith("athena:")]
        lista.sort(key=lambda a: (not a["novo"], a["nome"].lower()))
        return lista
    if sistema._simula():
        return [{"id": "x:opera.desktop", "nome": "Opera", "icone": True, "novo": True},
                {"id": "x:discord.desktop", "nome": "Discord", "icone": True, "novo": False}]
    agora = time.time()
    if not forcar and agora - _EXTRAS["t"] < 20:
        return _EXTRAS["lista"]
    vistos, lista, mapa = set(), [], {}
    for pasta in reversed(_pastas_desktop()):          # a do usuário vale mais que a do sistema (mesmo nome)
        try:
            nomes = sorted(os.listdir(pasta))
        except OSError:
            continue
        for arq in nomes:
            if not arq.endswith(".desktop") or _FORA_GRADE.match(arq):
                continue
            c = os.path.join(pasta, arq)
            d = _le_desktop(c)
            if not d or d.get("Type", "Application") != "Application" or not d.get("Exec"):
                continue
            if d.get("NoDisplay", "").lower() == "true" or d.get("Hidden", "").lower() == "true" or d.get("Terminal", "").lower() == "true":
                continue
            if d.get("OnlyShowIn"):
                continue                                   # ferramentas só de outro ambiente (GNOME, KDE, XFCE…)
            cat = d.get("Categories", "")
            if re.search(r"(^|;)(Settings|DesktopSettings|HardwareSettings|PackageManager|Monitor|TerminalEmulator)(;|$)", cat) and not re.search(r"(^|;)(Game|Network|AudioVideo|Office|Graphics)(;|$)", cat):
                continue
            te = d.get("TryExec")
            if te and not (os.path.isabs(te) and os.path.exists(te)) and not shutil.which(te):
                continue
            nome = d.get("Name[pt_BR]") or d.get("Name[pt]") or d.get("Name") or arq[:-8]
            chave = nome.strip().lower()
            if chave in vistos:
                continue
            vistos.add(chave)
            try:
                novo = agora - os.path.getmtime(c) < 3 * 86400
            except OSError:
                novo = False
            aid = "x:" + arq
            mapa[aid] = {"arq": c, "icone": d.get("Icon", ""), "classe": d.get("StartupWMClass", "")}
            lista.append({"id": aid, "nome": nome[:40], "icone": bool(d.get("Icon")), "novo": novo})
    lista.sort(key=lambda a: (not a["novo"], a["nome"].lower()))
    _EXTRAS.update(t=agora, lista=lista, mapa=mapa)
    return lista


_TEMAS_ICONE = ["Papirus-Dark", "Papirus", "hicolor", "Adwaita", "AdwaitaLegacy"]
_TAM_ICONE = ["scalable", "128x128", "96x96", "64x64", "256x256", "512x512", "48x48"]


def icone_extra(aid: str) -> str | None:
    """Caminho do ícone do programa (só de pastas de ícones conhecidas; nunca um caminho qualquer vindo de fora)."""
    c = _cat_ok()
    if c is not None and str(aid).startswith("x:"):
        r = c.icone_arquivo(str(aid)[2:])
        return r[0] if r else None
    apps_extras()
    info = _EXTRAS["mapa"].get(aid)
    if not info or not info["icone"]:
        return None
    ic = info["icone"]
    if os.path.isabs(ic):
        real = os.path.realpath(ic)
        ok = real.lower().endswith((".png", ".svg", ".jpg")) and os.path.isfile(real) and real.startswith(("/usr/", "/opt/", "/var/lib/flatpak/", "/snap/", _casa() + "/.local/"))
        return real if ok else None
    if "/" in ic or ".." in ic:
        return None
    raizes = ["/usr/share/icons", os.path.join(_casa(), ".local/share/icons"), "/var/lib/flatpak/exports/share/icons",
              os.path.join(_casa(), ".local/share/flatpak/exports/share/icons")]
    for raiz in raizes:
        for tema in _TEMAS_ICONE:
            for tam in _TAM_ICONE:
                for ext in (".svg", ".png"):
                    c = os.path.join(raiz, tema, tam, "apps", ic + ext)
                    if os.path.isfile(c):
                        return c
    for ext in (".svg", ".png"):
        c = os.path.join("/usr/share/pixmaps", ic + ext)
        if os.path.isfile(c):
            return c
    return None


def abrir_extra(aid: str) -> dict:
    if sistema._simula():
        return {"ok": True, "nome": aid[2:].replace(".desktop", "")}
    apps_extras()
    info = _EXTRAS["mapa"].get(aid)
    if not info:
        apps_extras(True)
        info = _EXTRAS["mapa"].get(aid)
    if not info:
        return {"ok": False, "erro": "programa não encontrado"}
    cmd = ["gio", "launch", info["arq"]] if shutil.which("gio") else ["gtk-launch", os.path.basename(info["arq"])[:-8]]
    try:
        subprocess.Popen(cmd, stdin=subprocess.DEVNULL, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, start_new_session=True, cwd=_casa())
        return {"ok": True, "nome": next((a["nome"] for a in _EXTRAS["lista"] if a["id"] == aid), "app")}
    except Exception as e:  # noqa: BLE001
        return {"ok": False, "erro": str(e)[:200]}


def posicao_barra(p: str | None = None) -> dict:
    """embaixo (dock embaixo) ou em-cima (tudo na barra de cima). Ajusta as margens do Openbox para os apps."""
    if p is None:
        return {"posicao": opcoes().get("barra", "embaixo")}
    if p not in POSICOES:
        return {"ok": False, "erro": "posição inválida"}
    with _TRAVA:
        d = opcoes()
        d["barra"] = p
        _grava("estado.json", d)
    aplicar_margens(p)
    return {"ok": True, "posicao": p}


def posicao_temporaria(p: str) -> dict:
    """Com o dock embaixo e um app cobrindo a tela, o dock vai para a barra de cima e o app ganha o espaço de baixo
    (margens do Openbox como em "em cima"); quando o app sai da tela cheia, volta. Nada é salvo."""
    if p not in POSICOES:
        return {"ok": False, "erro": "posição inválida"}
    aplicar_margens(p)
    return {"ok": True, "posicao": p, "temporaria": True}


_BLOCO_JANELAS = {
    # soltas: centralizadas, do tamanho que o app gosta (o navegador num tamanho bom), nada forçado em tela cheia
    "flutuantes": ('<application type="normal" class="*"><maximized>false</maximized><position force="no"><x>center</x><y>center</y></position></application>'
                   '<application type="normal" class="Thunar"><size><width>70%</width><height>70%</height></size></application>'
                   '<application class="firefox*"><size><width>82%</width><height>78%</height></size></application>'
                   '<application class="Tor Browser"><size><width>82%</width><height>78%</height></size></application>'),
    # tela cheia: cada app ocupa o espaço entre a barra de cima e o dock
    "cheias": '<application type="normal" class="*"><maximized>true</maximized></application>',
}
# Super + setas: metade esquerda, metade direita, tela cheia, voltar / minimizar
_TECLAS_JANELA = {
    "W-Left": '<action name="Unmaximize"/><action name="MoveResizeTo"><x>0</x><y>0</y><width>50%</width><height>100%</height></action>',
    "W-Right": '<action name="Unmaximize"/><action name="MoveResizeTo"><x>-0</x><y>0</y><width>50%</width><height>100%</height></action>',
    "W-Up": '<action name="Maximize"/>',
    "W-Down": '<action name="If"><maximized>yes</maximized><then><action name="Unmaximize"/></then><else><action name="Iconify"/></else></action>',
}


# atalhos do shell novo (só com o athena-shell rodando; no clássico ficam os de sempre do Openbox)
_TECLAS_SHELL = {
    "W-space": "athena-tecla menu", "W-a": "athena-tecla central", "W-j": "athena-tecla athena", "W-z": "athena-tecla encaixe",
    "W-Tab": "athena-tecla visao", "W-c": "athena-tecla calendario",
    "A-Tab": "athena-tecla alternador", "A-S-Tab": "athena-tecla alternador-voltar",
}


def _shell_novo() -> bool:
    try:
        import shell_rotas
        return shell_rotas.host_ativo()
    except Exception:  # noqa: BLE001
        return False


def _rc_shell(s: str, ligado: bool) -> str:
    s = re.sub(r"\s*<!--athena-shell-->.*?<!--/athena-shell-->", "", s, flags=re.S)
    if not ligado:
        return s
    for k in _TECLAS_SHELL:
        s = re.sub(r'\s*<keybind key="' + re.escape(k) + r'">.*?</keybind>', "", s, flags=re.S)
    novos = "".join(f'<keybind key="{k}"><action name="Execute"><command>{c}</command></action></keybind>' for k, c in _TECLAS_SHELL.items())
    return s.replace("</keyboard>", f"    <!--athena-shell-->{novos}<!--/athena-shell-->\n  </keyboard>", 1)


def aplicar_margens(p: str | None = None) -> None:
    aplicar_openbox(p)


def aplicar_openbox(p: str | None = None) -> None:
    """Monta o ~/.config/openbox/rc.xml a partir do do sistema (assim as atualizações valem também para quem já usava)
    com o que o Senhor escolheu: posição da barra (margens), janelas soltas ou em tela cheia, moldura com ou sem efeitos."""
    o = opcoes()
    p = p or o.get("barra", "embaixo")
    topo, base = POSICOES.get(p, POSICOES["embaixo"])
    if sistema._simula() or not shutil.which("openbox"):
        return
    novo = _shell_novo()
    if novo:                           # área de trabalho nova: as barras do athena-shell reservam o espaço (struts)
        topo, base = 0, 0
    e = escala()                       # com zoom, a barra de cima e o dock da Athena são maiores em pixels de verdade
    topo, base = round(topo * e), round(base * e)
    origem = "/etc/xdg/openbox/rc.xml"
    if not os.path.exists(origem):
        origem = os.path.expanduser("~/.config/openbox/rc.xml")
    try:
        with open(origem, encoding="utf-8") as f:
            s = f.read()
        bloco = f"<margins><top>{topo}</top><bottom>{base}</bottom><left>0</left><right>0</right></margins>"
        s = re.sub(r"<margins>.*?</margins>", bloco, s, count=1, flags=re.S) if "<margins>" in s else s.replace("</openbox_config>", f"  {bloco}\n</openbox_config>", 1)
        s = _rc_janelas(s, o)
        s = _rc_shell(s, novo)
        # botões como os do macOS: minimizar, maximizar e fechar (redondos; o tema vem do _tema_janela)
        s = re.sub(r"(<titleLayout>)[^<]*(</titleLayout>)", r"\g<1>NLIMC\g<2>", s, count=1, flags=re.S)
        _tema_janela(o.get("cor_destaque") or "#4fd8ff")
        destino = os.path.expanduser("~/.config/openbox/rc.xml")
        os.makedirs(os.path.dirname(destino), exist_ok=True)
        with open(destino + ".tmp", "w", encoding="utf-8") as f:
            f.write(s)
        os.replace(destino + ".tmp", destino)
        _x(["openbox", "--reconfigure"])
    except Exception:
        pass


def _xbm(nome: str, n: int = 14) -> str:
    """Bolinha cheia n×n (máscara do Openbox para os botões da janela). O Openbox só aceita máscara de 1 bit (sem
    suavização); o pixel entra quando o círculo cobre pelo menos metade dele (8×8 amostras): o mais redondo possível."""
    c, r, by, S = n / 2, n / 2 - 0.25, [], 8
    for y in range(n):
        for x0 in range(0, n, 8):
            b = 0
            for i in range(8):
                x = x0 + i
                if x < n:
                    cob = sum(1 for sy in range(S) for sx in range(S)
                              if (x + (sx + .5) / S - c) ** 2 + (y + (sy + .5) / S - c) ** 2 <= r * r)
                    if cob * 2 >= S * S:
                        b |= 1 << i
            by.append(f"0x{b:02x}")
    return f"#define {nome}_width {n}\n#define {nome}_height {n}\nstatic unsigned char {nome}_bits[] = {{ {', '.join(by)} }};\n"


def _tema_janela(cor: str) -> None:
    """Tema da moldura com botões redondos estilo macOS: fechar sempre vermelho; minimizar e maximizar na cor de
    destaque da Athena (muda junto com a cor e os modos). Fica em ~/.local/share/themes/Athena (vale por cima do sistema)."""
    try:
        base = open("/usr/share/themes/Athena/openbox-3/themerc", encoding="utf-8").read()
    except OSError:
        return
    if not re.fullmatch(r"#[0-9a-fA-F]{6}", cor or ""):
        cor = "#4fd8ff"
    fundo = {"active": "#070c11", "inactive": "#060a0e"}
    def mistura(h: str, alvo: str, k: float) -> str:
        a = [int(h[i:i + 2], 16) for i in (1, 3, 5)]
        b = [int(alvo[i:i + 2], 16) for i in (1, 3, 5)]
        return "#" + "".join(f"{round(x + (y - x) * k):02x}" for x, y in zip(a, b))
    linhas = [l for l in base.splitlines() if not re.match(r"window\.(active|inactive)\.button", l)]
    for est in ("active", "inactive"):
        bg = fundo[est]
        for b, c in (("", cor), ("close.", "#ff5f57")):
            normal = c if (est == "active" or b == "close.") else mistura(c, bg, 0.45)   # fechar: vermelho sempre
            for st, img in (("unpressed", normal), ("hover", mistura(c, "#ffffff", 0.3)), ("pressed", mistura(c, "#000000", 0.25)),
                            ("disabled", mistura(c, bg, 0.7)), ("toggled.unpressed", normal), ("toggled.hover", mistura(c, "#ffffff", 0.3))):
                linhas += [f"window.{est}.button.{b}{st}.bg: parentrelative", f"window.{est}.button.{b}{st}.image.color: {img}"]
    pasta = os.path.expanduser("~/.local/share/themes/Athena/openbox-3")
    e = escala()
    n = max(14, round(14 * e))          # bolinha de 14 px (escolha do Senhor; cresce com o zoom)
    # o botão do Openbox tem a altura da barra de título (letra + 2 × padding.height): a barra cresce para caber a bolinha
    letra = round(12 * 96 * e / 72 * 1.2)
    pad = max(7, -(-(n + 4 - letra) // 2))
    linhas = [f"padding.height: {pad}" if l.startswith("padding.height:") else l for l in linhas]
    try:
        os.makedirs(pasta, exist_ok=True)
        for nome in ("close", "iconify", "max", "max_toggled", "close_hover", "iconify_hover", "max_hover", "max_toggled_hover",
                     "close_pressed", "iconify_pressed", "max_pressed", "max_toggled_pressed"):
            with open(os.path.join(pasta, nome + ".xbm"), "w", encoding="utf-8") as f:
                f.write(_xbm(nome, n))
        with open(os.path.join(pasta, "themerc.tmp"), "w", encoding="utf-8") as f:
            f.write("\n".join(linhas) + "\n")
        os.replace(os.path.join(pasta, "themerc.tmp"), os.path.join(pasta, "themerc"))
    except OSError:
        pass


def mudar_cor(hex_: str) -> dict:
    """A cor de destaque da Athena (Aparência ou troca de modo): os botões da janela acompanham."""
    if not (isinstance(hex_, str) and re.fullmatch(r"#[0-9a-fA-F]{6}", hex_)):
        return {"ok": False, "erro": "cor inválida"}
    if opcoes().get("cor_destaque") == hex_.lower():
        return {"ok": True}
    mudar(cor_destaque=hex_)
    threading.Thread(target=aplicar_openbox, daemon=True).start()
    return {"ok": True}


def _rc_janelas(s: str, o: dict) -> str:
    modo = o.get("janelas", "flutuantes") if o.get("janelas") in JANELAS else "flutuantes"
    regras = f"<!--athena-janelas-->{_BLOCO_JANELAS[modo]}<!--/athena-janelas-->"
    if "<!--athena-janelas-->" in s:
        s = re.sub(r"<!--athena-janelas-->.*?<!--/athena-janelas-->", lambda _m: regras, s, count=1, flags=re.S)
    elif "<applications>" in s:
        s = s.replace("<applications>", "<applications>\n    " + regras, 1)   # as regras da Athena vêm depois e valem por cima
    else:
        s = s.replace("</openbox_config>", f"  <applications>{regras}</applications>\n</openbox_config>", 1)
    # sistemas montados antes: o navegador era forçado em tela cheia
    s = re.sub(r'\s*<application class="(?:firefox\*|Tor Browser)"><maximized>true</maximized></application>', "", s)
    # a Athena e o Wi-Fi nunca maximizam (a Athena é a tela toda, sem margens)
    for cls in ('class="AthenaSystem"', 'title="Wi-Fi"'):
        s = re.sub(r'(<application ' + re.escape(cls) + r'>)(?![^<]*<maximized>)((?:(?!</application>).)*?)(</application>)',
                   lambda m: m.group(1) + m.group(2) + ("" if "<maximized>" in m.group(2) else "<maximized>false</maximized>") + m.group(3), s, count=1, flags=re.S)
    # moldura: com os efeitos ligados, sem borda (cantos redondos + brilho do compositor)
    tema = "Athena-Efeitos" if (o.get("efeitos", True) and efeitos_estado().startswith("ligado")
                                 and os.path.isdir("/usr/share/themes/Athena-Efeitos")) else "Athena"
    s = re.sub(r"(<theme>\s*<name>)[^<]*(</name>)", lambda m: m.group(1) + tema + m.group(2), s, count=1, flags=re.S)
    # Super + setas
    for k, acao in _TECLAS_JANELA.items():
        s = re.sub(r'\s*<keybind key="' + re.escape(k) + r'">.*?</keybind>', "", s, flags=re.S)
    teclas = "".join(f'\n    <keybind key="{k}">{a}</keybind>' for k, a in _TECLAS_JANELA.items())
    return s.replace("</keyboard>", "    <!-- Athena: janelas -->" + teclas + "\n  </keyboard>", 1)


def escala() -> float:
    """O zoom da tela da Athena (1 = 1366×768; 1.41 numa tela 1920×1080). Calculado pelo athena-escala."""
    if sistema._simula():
        return 1.0
    try:
        with open(os.path.expanduser("~/.cache/athena-escala"), encoding="utf-8") as f:
            return max(0.5, min(4.0, float(f.read().strip())))
    except (OSError, ValueError):
        return 1.0


def mudar_tamanho(t: str) -> dict:
    """Configurações → Aparência → Tamanho da interface. A tela da Athena reabre no tamanho novo (uns 3 segundos)."""
    if t not in TAMANHOS:
        return {"ok": False, "erro": "opção inválida"}
    mudar(tamanho=t)
    if sistema._simula() or not shutil.which("athena-escala"):
        return {"ok": True, "tamanho": t, "escala": escala(), "reabre": False}
    _, f = _x(["athena-escala"])
    _, dpi = _x(["athena-escala", "dpi"])
    try:
        e = float(f.strip())
        with open(os.path.expanduser("~/.cache/athena-escala"), "w", encoding="utf-8") as fh:
            fh.write(str(e))
    except (ValueError, OSError):
        e = escala()
    if dpi.strip().isdigit() and shutil.which("xrdb"):
        try:
            subprocess.run(["xrdb", "-merge"], input=f"Xft.dpi: {dpi.strip()}\nXcursor.size: {round(24 * e)}\n",
                           text=True, timeout=5, check=False)
        except Exception:
            pass
    aplicar_openbox()
    if shutil.which("athena-mouse"):   # o tamanho escolhido da setinha acompanha o zoom novo
        _x(["athena-mouse"])

    def reabre():   # o athena-tela reabre o Chrome sozinho (com a tela de carregamento) já no zoom novo
        perfil = os.path.join(os.path.expanduser("~"), ".config", "athena-tela")
        _x(["pkill", "-f", "--", f"--user-data-dir={perfil}"])
    threading.Timer(1.2, reabre).start()
    return {"ok": True, "tamanho": t, "escala": e, "reabre": True}


def mudar_mouse(m: dict) -> dict:
    """Configurações → Geral → Mouse e touchpad: velocidade (-10 a 10), tamanho e aparência da setinha.
    A velocidade vale na hora; tamanho e aparência também, mas a tela da Athena reabre (o Chrome só lê a setinha ao abrir)."""
    k = {}
    try:
        if "vel" in m:
            k["mouse_vel"] = max(-10, min(10, int(m["vel"])))
    except (TypeError, ValueError):
        return {"ok": False, "erro": "velocidade inválida"}
    if "tam" in m:
        if m["tam"] not in MOUSE_TAM:
            return {"ok": False, "erro": "tamanho inválido"}
        k["mouse_tam"] = m["tam"]
    if "cor" in m:
        if m["cor"] not in MOUSE_COR:
            return {"ok": False, "erro": "aparência inválida"}
        k["mouse_cor"] = m["cor"]
    if "hex" in m:   # a cor de destaque da Athena (para a setinha na cor do sistema)
        if not (isinstance(m["hex"], str) and re.fullmatch(r"#[0-9a-fA-F]{6}", m["hex"])):
            return {"ok": False, "erro": "cor inválida"}
        k["mouse_hex"] = m["hex"]
    if not k:
        return {"ok": False, "erro": "nada para mudar"}
    d = mudar(**k)
    novo = {"vel": int(d.get("mouse_vel", 0)), "tam": d.get("mouse_tam", "normal"), "cor": d.get("mouse_cor", "padrao")}
    if sistema._simula() or not shutil.which("athena-mouse"):
        return {"ok": True, "mouse": novo, "reabre": False}
    _x(["athena-mouse"])
    # o Chrome só relê a setinha do sistema ao abrir; na cor do sistema a Athena desenha a dela (CSS) e não precisa
    reabre = ("mouse_tam" in k or "mouse_cor" in k) and novo["cor"] != "sistema"
    if reabre:
        perfil = os.path.join(os.path.expanduser("~"), ".config", "athena-tela")
        threading.Timer(1.2, lambda: _x(["pkill", "-f", "--", f"--user-data-dir={perfil}"])).start()
    return {"ok": True, "mouse": novo, "reabre": reabre}


def efeitos_estado() -> str:
    """ligado glx / ligado xrender / desligado / falhou / sem-picom / sem-placa (o que o athena-efeitos conseguiu)."""
    if sistema._simula():
        return "ligado glx" if opcoes().get("efeitos", True) else "desligado"
    try:
        with open(os.path.expanduser("~/.cache/athena-efeitos"), encoding="utf-8") as f:
            return f.read().strip()[:40] or "desconhecido"
    except OSError:
        return "desconhecido"


def mudar_janelas(janelas: str | None = None, efeitos: bool | None = None) -> dict:
    """Configurações → Aparência: janelas soltas/tela cheia e efeitos. Vale na hora (inclusive para os apps já abertos)."""
    k = {}
    if janelas is not None:
        if janelas not in JANELAS:
            return {"ok": False, "erro": "opção inválida"}
        k["janelas"] = janelas
    if efeitos is not None:
        k["efeitos"] = bool(efeitos)
    d = mudar(**k)
    if sistema._simula():
        return {"ok": True, "janelas": d.get("janelas"), "efeitos": d.get("efeitos"), "efeitos_estado": efeitos_estado()}
    if efeitos is not None and shutil.which("athena-efeitos"):
        _x(["athena-efeitos", "liga" if efeitos else "desliga"], tempo=15)
    aplicar_openbox()
    if janelas is not None:
        _janelas_abertas(janelas)
    return {"ok": True, "janelas": d.get("janelas"), "efeitos": d.get("efeitos"), "efeitos_estado": efeitos_estado()}


def _janelas_abertas(modo: str) -> None:
    """Os apps já abertos também mudam: soltos voltam ao tamanho deles; em tela cheia maximizam (só janelas normais, nunca diálogos)."""
    if not shutil.which("wmctrl"):
        return
    for j in janelas().get("janelas", []):
        if modo == "cheias":
            if shutil.which("xprop"):
                _, t = _x(["xprop", "-id", j["id"], "_NET_WM_WINDOW_TYPE"])
                if "_NET_WM_WINDOW_TYPE_NORMAL" not in t and "not found" not in t:
                    continue
            _x(["wmctrl", "-i", "-r", j["id"], "-b", "add,maximized_vert,maximized_horz"])
        else:
            _x(["wmctrl", "-i", "-r", j["id"], "-b", "remove,maximized_vert,maximized_horz"])


def ocioso_seg() -> float | None:
    if sistema._simula():
        return None
    return sistema.ocioso()


# ============================================================ app "Arquivos" da Athena (janela própria)
LUGARES = [   # barra lateral: (id, nome, caminho relativo à pasta pessoal; "" = a própria pasta)
    ("inicio", "Início", ""), ("documentos", "Documentos", "Documentos"), ("downloads", "Downloads", "Downloads"),
    ("athena", "Feitos pela Athena", None), ("musicas", "Música", "Música"), ("imagens", "Imagens", "Imagens"),
    ("videos", "Vídeos", "Vídeos"), ("projetos", "Projetos", "Projetos"),
]


def _casa() -> str:
    return os.path.realpath(os.environ.get("ATHENA_OS_CASA") or os.path.expanduser("~"))


def _dentro(rel: str) -> str | None:
    """Caminho absoluto dentro da pasta pessoal (nada fora dela)."""
    casa = _casa()
    p = os.path.realpath(os.path.join(casa, str(rel or "").lstrip("/\\")))
    return p if p == casa or p.startswith(casa + os.sep) else None


def pasta(rel: str = "") -> dict:
    p = _dentro(rel)
    if not p or not os.path.isdir(p):
        return {"ok": False, "erro": "pasta não encontrada"}
    itens = []
    try:
        nomes = os.listdir(p)
    except OSError as e:
        return {"ok": False, "erro": str(e)[:200]}
    for n in nomes:
        if n.startswith("."):
            continue
        a = os.path.join(p, n)
        try:
            st = os.stat(a)
        except OSError:
            continue
        d = os.path.isdir(a)
        ext = "" if d else (os.path.splitext(n)[1][1:].lower()[:6])
        itens.append({"nome": n, "pasta": d, "ext": ext, "tamanho": 0 if d else st.st_size, "quando": int(st.st_mtime),
                      "rel": os.path.relpath(a, _casa())})
    itens.sort(key=lambda x: (not x["pasta"], x["nome"].lower()))
    rel_atual = os.path.relpath(p, _casa())
    return {"ok": True, "rel": "" if rel_atual == "." else rel_atual, "itens": itens[:2000],
            "raiz": "pendrive" if sistema.ao_vivo() else "este PC",
            "lugares": [{"id": i, "nome": n, "rel": r} for i, n, r in LUGARES if r is None or r == "" or os.path.isdir(os.path.join(_casa(), r))]}


def abrir_arquivo(rel: str) -> dict:
    p = _dentro(rel)
    if not p or not os.path.exists(p):
        return {"ok": False, "erro": "arquivo não encontrado"}
    if sistema._simula():
        return {"ok": True}
    if not shutil.which("xdg-open"):
        return {"ok": False, "erro": "sem programa para abrir"}
    subprocess.Popen(["xdg-open", p], stdin=subprocess.DEVNULL, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, start_new_session=True)
    return {"ok": True}


def _chrome() -> str | None:
    return shutil.which("google-chrome-stable") or shutil.which("chromium")


def app_athena(pagina: str, classe: str, tamanho: str = "1100,700") -> list[str] | None:
    """Uma janela de app feita pela Athena (Chrome em modo app, perfil separado para a janela ter nome próprio)."""
    nav = _chrome()
    if not nav:
        return None
    porta = os.environ.get("PORT", "8080")
    perfil = os.path.expanduser("~/.config/athena-apps")
    return [nav, f"--app=http://127.0.0.1:{porta}{pagina}", f"--class={classe}", f"--user-data-dir={perfil}",
            f"--window-size={tamanho}", "--no-first-run", "--no-default-browser-check", "--password-store=basic"]
