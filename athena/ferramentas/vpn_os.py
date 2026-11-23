"""
Athena System · VPN absoluta (Proton VPN grátis, WireGuard) — o lado da Athena.

Quem faz o trabalho de verdade é o /usr/local/bin/athena-vpn (root, pelo sudoers): a trava (nftables) que liga
antes da rede no boot, o WireGuard no NetworkManager e o DNS só pela VPN. Aqui ficam:
  - o estado para a tela (sem segredo nenhum: nunca a chave);
  - achar o arquivo .conf que o Senhor baixou (pasta Downloads) e entregá-lo ao athena-vpn pela entrada padrão
    (a chave privada não passa pela tela, pela conversa, pela IA nem pelo registro); depois o arquivo é apagado
    de Downloads (a VPN guarda a cópia dela, protegida);
  - "qual é o meu IP agora": só com a VPN conectada (a pergunta sai pelo túnel; sem VPN ela nem é feita).

ATHENA_SISTEMA_SIMULA=1: tudo de mentira (testes).
"""
from __future__ import annotations

import json
import os
import re
import subprocess
import threading
import time

import sistema

AJUDANTE = "/usr/local/bin/athena-vpn"
_CACHE = {"t": 0.0, "d": None}
_IP = {"t": 0.0, "d": None, "rodando": False}
_TRAVA = threading.Lock()
_SIM = {"configurada": False, "ligada": False, "desde": 0.0, "nome": "", "rede_local": False, "liberado_ate": 0.0, "caida": False}


def _sim() -> bool:
    return sistema._simula()


def _casa() -> str:
    return os.path.realpath(os.environ.get("ATHENA_OS_CASA") or os.path.expanduser("~"))


def _ajudante(*args: str, entrada: str | None = None, tempo: float = 60) -> tuple[int, str]:
    try:
        r = subprocess.run(["sudo", "-n", AJUDANTE, *args], input=entrada, capture_output=True, text=True, timeout=tempo)
        return r.returncode, (r.stdout or "").strip() or (r.stderr or "").strip()
    except subprocess.TimeoutExpired:
        return 124, "ERRO demorou demais"
    except Exception as e:  # noqa: BLE001
        return 1, "ERRO " + str(e)[:160]


def _msg(saida: str) -> str:
    ln = [x for x in saida.splitlines() if x.startswith(("ERRO ", "OK "))]
    return (ln[-1][5:] if ln and ln[-1].startswith("ERRO ") else ln[-1][3:] if ln else saida)[:240]


# ---------------------------------------------------------------- estado
def _estado_bruto() -> dict:
    if _sim():
        s = _SIM
        agora = time.time()
        conectada = s["ligada"] and not s["caida"] and agora - s["desde"] > 2.0 and s["liberado_ate"] < agora
        return {"configurada": s["configurada"], "ligada": s["ligada"], "rede_local": s["rede_local"], "nome": s["nome"],
                "servidor": "185.107.56.90" if s["configurada"] else "", "enderecos": ["10.2.0.2/32"] if s["configurada"] else [],
                "dns_vpn": ["10.2.0.1"], "trava": s["ligada"], "interface": conectada, "handshake_s": 12 if conectada else None,
                "rx": 48_211_000 if conectada else 0, "tx": 3_912_000 if conectada else 0, "bloqueados": 37 if s["ligada"] else 0,
                "liberado_s": max(0, int(s["liberado_ate"] - agora)), "dns": ["10.2.0.1"] if conectada else ["192.168.0.1"],
                "dns_ok": conectada, "conectada": conectada}
    if not os.path.exists(AJUDANTE):
        return {"configurada": False, "ligada": False, "sem_suporte": True}
    c, s = _ajudante("estado", tempo=10)
    try:
        return json.loads(s.splitlines()[-1])
    except (ValueError, IndexError):
        return {"configurada": False, "ligada": False, "erro": "não consegui ler o estado da VPN"}


def estado(forcar: bool = False) -> dict:
    with _TRAVA:
        if forcar or _CACHE["d"] is None or time.time() - _CACHE["t"] > 3:
            _CACHE.update(d=_estado_bruto(), t=time.time())
        d = dict(_CACHE["d"])
    d["ok"] = True
    d["ao_vivo"] = sistema.ao_vivo()
    d["guarda"] = sistema.guarda()
    d["arquivos"] = arquivos_achados() if not d.get("configurada") or forcar else []
    d["ip"] = _IP["d"] if d.get("conectada") else None
    if d.get("conectada") and time.time() - _IP["t"] > 120 and not _IP["rodando"]:
        threading.Thread(target=_pega_ip, daemon=True).start()
    if not d.get("conectada"):
        _IP.update(d=None, t=0.0)
    return d


def resumo() -> dict | None:
    """Para a barra de cima e o painel rápido (barato: usa o estado guardado de até 3 s)."""
    d = estado()
    if not d.get("configurada"):
        return None
    st = "protegido" if d.get("conectada") else "liberado" if d.get("liberado_s") else "conectando" if d.get("ligada") else "desligada"
    return {"estado": st, "nome": d.get("nome", ""), "ip": (d.get("ip") or {}).get("ip"), "pais": (d.get("ip") or {}).get("pais"),
            "liberado_s": d.get("liberado_s", 0)}


def _pega_ip() -> None:
    """IP e país que os sites veem agora. A pergunta sai pelo túnel (só é feita com a VPN conectada)."""
    _IP["rodando"] = True
    try:
        if _sim():
            _IP.update(d={"ip": "185.107.56.90", "pais": "Holanda", "cidade": "Amsterdã", "org": "Proton AG"}, t=time.time())
            return
        import requests
        r = requests.get("https://ipinfo.io/json", timeout=8, headers={"User-Agent": "Athena"})
        j = r.json()
        nomes = {"NL": "Holanda", "US": "Estados Unidos", "JP": "Japão", "BR": "Brasil", "DE": "Alemanha", "CH": "Suíça", "PL": "Polônia",
                 "RO": "Romênia", "NO": "Noruega", "SG": "Singapura", "CA": "Canadá", "MX": "México", "GB": "Reino Unido", "FR": "França",
                 "ES": "Espanha", "SE": "Suécia", "IT": "Itália", "PT": "Portugal", "AR": "Argentina", "CL": "Chile"}
        _IP.update(d={"ip": str(j.get("ip", ""))[:45], "pais": nomes.get(j.get("country"), str(j.get("country", ""))[:30]),
                      "cidade": str(j.get("city", ""))[:40], "org": re.sub(r"^AS\d+\s*", "", str(j.get("org", "")))[:60]}, t=time.time())
    except Exception:  # noqa: BLE001
        _IP["t"] = time.time() - 90           # tenta de novo daqui a 30 s
    finally:
        _IP["rodando"] = False


# ---------------------------------------------------------------- o arquivo .conf
def _parece_wireguard(caminho: str) -> bool:
    try:
        if os.path.getsize(caminho) > 8000:
            return False
        with open(caminho, encoding="utf-8", errors="replace") as f:
            t = f.read(8000)
        return "[Interface]" in t and "[Peer]" in t and "PrivateKey" in t
    except OSError:
        return False


def arquivos_achados() -> list[dict]:
    """Arquivos .conf do WireGuard na pasta Downloads (e na pessoal), os mais novos primeiro. Só nome e data."""
    if _sim():
        return [{"arquivo": "wg-NL-FREE-12.conf", "quando": int(time.time()) - 300}] if not _SIM["configurada"] else []
    achados = []
    for pasta in (os.path.join(_casa(), "Downloads"), _casa()):
        try:
            for n in os.listdir(pasta):
                c = os.path.join(pasta, n)
                if n.lower().endswith(".conf") and os.path.isfile(c) and _parece_wireguard(c):
                    achados.append({"arquivo": n, "pasta": "Downloads" if pasta.endswith("Downloads") else "", "quando": int(os.path.getmtime(c))})
        except OSError:
            continue
    achados.sort(key=lambda a: -a["quando"])
    return achados[:6]


def _nome_bonito(arquivo: str) -> str:
    base = re.sub(r"\.conf$", "", os.path.basename(arquivo), flags=re.I)
    m = re.search(r"([A-Z]{2})-FREE[-#]?(\d+)", base.upper())
    if m:
        return f"Proton {m.group(1)}-FREE #{m.group(2)}"
    return re.sub(r"[^\w .()-]", "", base)[:40] or "Servidor VPN"


def importar(arquivo: str = "", texto: str = "", nome: str = "") -> dict:
    """arquivo: um dos que arquivos_achados() mostrou (só o nome; nada de caminho vindo de fora).
    texto: o conteúdo escolhido pelo botão "Escolher arquivo" (vai direto ao athena-vpn, sem passar por mais nada)."""
    caminho = ""
    if arquivo:
        if "/" in arquivo or "\\" in arquivo or arquivo.startswith("."):
            return {"ok": False, "erro": "arquivo inválido"}
        for a in arquivos_achados():
            if a["arquivo"] == arquivo:
                caminho = os.path.join(_casa(), a.get("pasta", ""), arquivo)
                break
        if not caminho and not _sim():
            return {"ok": False, "erro": "não achei esse arquivo"}
        if not _sim():
            with open(caminho, encoding="utf-8", errors="replace") as f:
                texto = f.read(9000)
        nome = nome or _nome_bonito(arquivo)
    if not _sim() and not texto.strip():
        return {"ok": False, "erro": "o arquivo veio vazio"}
    if len(texto) > 9000:
        return {"ok": False, "erro": "arquivo grande demais para ser um .conf do WireGuard"}
    nome = re.sub(r"[^\w .()#-]", "", nome or "Servidor VPN")[:40]
    if _sim():
        _SIM.update(configurada=True, nome=nome or "Proton NL-FREE #12")
        _CACHE["d"] = None
        return {"ok": True, "nome": _SIM["nome"], "apagado": bool(arquivo)}
    c, s = _ajudante("importar", entrada=f"#NOME: {nome}\n{texto}", tempo=90)
    texto = ""                                         # a chave não fica nem na memória do servidor da Athena
    _CACHE["d"] = None
    if c != 0:
        return {"ok": False, "erro": _msg(s)}
    apagado = False
    if caminho:                                        # a VPN guardou a cópia dela (só o root lê): a de Downloads sai
        try:
            os.remove(caminho)
            apagado = True
        except OSError:
            pass
    return {"ok": True, "nome": _msg(s) or nome, "apagado": apagado}


def acao(a: str, on: bool | None = None) -> dict:
    cmds = {"ligar": ["ligar"], "desligar": ["desligar"], "remover": ["remover"], "liberar": ["liberar"], "voltar": ["voltar"],
            "rede_local": ["rede-local", "on" if on else "off"]}
    if a not in cmds:
        return {"ok": False, "erro": "ação desconhecida"}
    _CACHE["d"] = None
    if _sim():
        s = _SIM
        if a == "ligar":
            s.update(ligada=True, desde=time.time(), caida=False)
        elif a == "desligar":
            s.update(ligada=False, liberado_ate=0.0)
        elif a == "remover":
            s.update(configurada=False, ligada=False, nome="", liberado_ate=0.0)
        elif a == "liberar":
            s["liberado_ate"] = time.time() + 120
        elif a == "voltar":
            s.update(liberado_ate=0.0, desde=time.time())
        elif a == "rede_local":
            s["rede_local"] = bool(on)
        return {"ok": True}
    c, s = _ajudante(*cmds[a], tempo=90)
    return {"ok": True, "msg": _msg(s)} if c == 0 else {"ok": False, "erro": _msg(s)}
