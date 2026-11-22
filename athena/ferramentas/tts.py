"""
Voz da Athena.

Três jeitos de falar (o Senhor escolhe no Provador de vozes, em Configurações → Voz da Athena):

  edge:<voz>    vozes neurais do Microsoft Edge (biblioteca edge-tts): grátis, sem chave, precisam de internet.
  kokoro:<voz>  Kokoro, uma voz baixada que roda no próprio PC, sem internet (pip install kokoro-onnx + modelo
                de ~115 MB em dados/vozes/kokoro). A própria Athena instala, pelo botão no Provador.
  nav:<voz>     as vozes do Windows/navegador (faladas pelo próprio navegador; o servidor não participa).

A escolha fica em dados/voz.json: voz, tom (-5..+5), velocidade (%), filtro "IA" (0..100, aplicado no navegador)
e se ela fala as respostas do chat. Cada frase falada vira um arquivo em dados/tts_cache/ (rever não gera de novo).

Variáveis do .env (opcionais, só valem enquanto o Senhor não escolhe no Provador):
  TTS_VOICE   voz do Edge (pt-BR-FranciscaNeural, pt-BR-ThalitaMultilingualNeural, pt-BR-AntonioNeural...)
  TTS_RATE    velocidade, ex.: +8%  (padrão +6%)
  TTS_OFF     1 = sem voz neural (usa a do navegador)
"""
from __future__ import annotations

import asyncio
import gc
import hashlib
import importlib
import importlib.util
import json
import os
import re
import subprocess
import sys
import threading
import time
import wave

import caminhos

try:
    import edge_tts
except Exception:          # biblioteca não instalada: a interface usa a voz do navegador
    edge_tts = None

DIR = os.path.join(caminhos.DADOS, "tts_cache")
REACOES_DIR = os.path.join(DIR, "reacoes")      # as reações curtas e fixas ("Deixa eu ver, Senhor…"): ficam guardadas
VOZES_DIR = os.path.join(caminhos.DADOS, "vozes")
KOKORO_DIR = os.path.join(VOZES_DIR, "kokoro")
CFG_FILE = os.path.join(caminhos.DADOS, "voz.json")
MAX_FILES = 120
MAX_MB = 30                       # as reações fixas nunca passam disso

KOKORO_URL = (os.environ.get("KOKORO_URL", "").strip().rstrip("/") + "/") if os.environ.get("KOKORO_URL", "").strip() else \
    "https://github.com/thewh1teagle/kokoro-onnx/releases/download/model-files-v1.0/"
KOKORO_MODELO, KOKORO_ESTILOS = "kokoro-v1.0.int8.onnx", "voices-v1.0.bin"   # int8: a versão leve (~88 MB)
KOKORO_LANG = "pt-br"
KOKORO_OCIOSA = 10 * 60          # descarrega da memória depois de 10 min sem falar (o PC tem 4 GB)

_lock = threading.Lock()
_fails = {"n": 0, "until": 0.0}

# ------------------------------------------------------------------ vozes conhecidas
DESC = {
    "pt-BR-ThalitaMultilingualNeural": "jovem, leve e expressiva",
    "pt-BR-FranciscaNeural": "adulta, calma e firme",
    "pt-BR-AntonioNeural": "masculina, adulta",
}
JOVEM = {"pt-BR-ThalitaMultilingualNeural", "pf_dora"}
KOKORO_VOZES = [
    {"id": "kokoro:pf_dora", "nome": "Dora", "genero": "F", "desc": "jovem e natural"},
    {"id": "kokoro:pm_alex", "nome": "Alex", "genero": "M", "desc": "masculina"},
    {"id": "kokoro:pm_santa", "nome": "Santa", "genero": "M", "desc": "masculina, grave"},
]
_PERSON = {"friendly": "simpática", "positive": "animada", "warm": "acolhedora", "confident": "confiante",
           "cheerful": "alegre", "calm": "calma", "caring": "carinhosa", "pleasant": "agradável", "bright": "viva",
           "expressive": "expressiva", "sincere": "sincera", "gentle": "suave", "soft": "suave", "clear": "clara",
           "lively": "animada", "rational": "racional", "authority": "firme", "considerate": "atenciosa",
           "comfort": "tranquila", "cute": "fofa", "passion": "intensa", "upbeat": "animada", "casual": "descontraída"}
_EDGE_RESERVA = [
    {"ShortName": "pt-BR-ThalitaMultilingualNeural", "Gender": "Female", "Locale": "pt-BR"},
    {"ShortName": "pt-BR-FranciscaNeural", "Gender": "Female", "Locale": "pt-BR"},
    {"ShortName": "pt-BR-AntonioNeural", "Gender": "Male", "Locale": "pt-BR"},
]


# ------------------------------------------------------------------ configuração
def _env_vel() -> int:
    m = re.match(r"^\s*([+-]?\d+)\s*%\s*$", os.environ.get("TTS_RATE", ""))
    return 100 + int(m.group(1)) if m else 106


def _padrao() -> dict:
    v = os.environ.get("TTS_VOICE", "").strip() or "pt-BR-FranciscaNeural"
    return {"voz": "edge:" + v, "tom": 0, "velocidade": _env_vel(), "filtro": 0, "falar_respostas": False}


def config() -> dict:
    c = _padrao()
    try:
        with open(CFG_FILE, encoding="utf-8") as f:
            c.update({k: v for k, v in json.load(f).items() if k in c})
    except (OSError, ValueError):
        pass
    return _valida(c)


def _valida(c: dict) -> dict:
    p = _padrao()
    voz = str(c.get("voz") or p["voz"])[:120]
    if not re.match(r"^(edge|kokoro|nav):.+", voz):
        voz = p["voz"]
    def num(k, lo, hi):
        try:
            return max(lo, min(hi, int(round(float(c.get(k, p[k]))))))
        except (TypeError, ValueError):
            return p[k]
    return {"voz": voz, "tom": num("tom", -5, 5), "velocidade": num("velocidade", 70, 140),
            "filtro": num("filtro", 0, 100), "falar_respostas": bool(c.get("falar_respostas"))}


def salvar(novo: dict) -> dict:
    c = config()
    c.update({k: v for k, v in (novo or {}).items() if k in c})
    c = _valida(c)
    os.makedirs(caminhos.DADOS, exist_ok=True)
    tmp = CFG_FILE + ".tmp"
    with open(tmp, "w", encoding="utf-8") as f:
        json.dump(c, f, ensure_ascii=False, indent=1)
    os.replace(tmp, CFG_FILE)
    return c


def voice() -> str:
    """Nome da voz escolhida (para mostrar)."""
    return config()["voz"].split(":", 1)[1]


def motor(voz: str | None = None) -> str:
    return (voz or config()["voz"]).split(":", 1)[0]


def enabled(voz: str | None = None) -> bool:
    """O servidor consegue falar com esta voz? (nav: quem fala é o navegador)"""
    if os.environ.get("TTS_OFF", "").strip().lower() in ("1", "true", "sim"):
        return False
    m = motor(voz)
    if m == "edge":
        return edge_tts is not None
    if m == "kokoro":
        return kokoro_pronta() or edge_tts is not None      # se a Kokoro falhar, a reserva é o Edge
    return False


# ------------------------------------------------------------------ texto
def clean(text: str, limite: int = 600) -> str:
    """Tira o que não deve ser lido em voz alta (código, links, emojis, marcações, símbolos soltos)."""
    t = text or ""
    t = re.sub(r"```.*?```", " ", t, flags=re.S)                       # blocos de código não se leem
    t = re.sub(r"\[([^\]]+)\]\((?:https?://)?[^)]+\)", r"\1", t)       # [texto](link) → texto
    t = re.sub(r"https?://\S+|www\.\S+", " ", t)
    t = re.sub(r"^\s*#+\s*", "", t, flags=re.M)
    t = re.sub(r"^\s*[-*•]\s+", "", t, flags=re.M)
    t = re.sub(r"[*_`#>|~]", " ", t)
    t = re.sub(r"[\U0001F000-\U0001FAFF☀-➿️]", " ", t)
    t = t.replace("≈", "cerca de ").replace("km²", " quilômetros quadrados").replace("%", " por cento")
    t = re.sub(r"\s+", " ", t).strip()
    return t[:limite]


# ------------------------------------------------------------------ arquivos de voz
# Cada fala vira um arquivo em dados/tts_cache/ só pelo tempo de tocar: a página avisa quando a frase terminou
# (/api/tts/fim) e o arquivo é apagado 2 segundos depois. O que a página não avisar (narração interrompida, aba fechada)
# é apagado pela faxina (5 min) e o que sobrar de uma vez anterior some quando a Athena abre.
# Só as reações fixas (reacoes/) ficam guardadas: são poucas, pequenas e deixam a resposta instantânea.
APAGA_DEPOIS = 2.0
SOBRA_MAX = 5 * 60
_apagar: dict[str, float] = {}           # arquivo → quando apagar
_servido: dict[str, float] = {}          # arquivo → última vez que foi entregue (entregue de novo = não apaga ainda)
_al = threading.Lock()


def _path(text: str, voz: str, tom: int, vel: int, fixa: bool = False) -> str:
    ext = ".wav" if motor(voz) == "kokoro" else ".mp3"
    key = f"{voz}|{tom}|{vel}|{text}"
    return os.path.join(REACOES_DIR if fixa else DIR, hashlib.sha1(key.encode("utf-8")).hexdigest()[:20] + ext)


def _nome_ok(nome: str) -> str | None:
    nome = os.path.basename(str(nome or ""))
    return nome if re.fullmatch(r"[0-9a-f]{20}\.(?:mp3|wav)", nome) else None


def entregue(path: str) -> None:
    with _al:
        _servido[os.path.basename(path)] = time.time()
        _apagar.pop(os.path.basename(path), None)


def terminou_de_falar(nomes: list[str], depois: float = APAGA_DEPOIS) -> int:
    """A página terminou de tocar estas frases: apaga cada arquivo `depois` segundos (nunca as reações fixas)."""
    n = 0
    quando = time.time() + max(0.0, depois)
    with _al:
        for nome in nomes or []:
            nome = _nome_ok(nome)
            if nome and os.path.exists(os.path.join(DIR, nome)):
                _apagar[nome] = quando
                n += 1
    _faxineira()
    return n


def _remove(nome: str) -> bool:
    try:
        os.remove(os.path.join(DIR, nome))
        return True
    except FileNotFoundError:
        return True
    except OSError:                     # Windows: ainda aberto por alguém; tenta de novo na próxima volta
        return False


def faxina(tudo: bool = False) -> int:
    """Apaga o que já pode ir: os marcados há 2 s e as sobras (tudo=True: tudo menos as reações, ao abrir a Athena)."""
    agora, n = time.time(), 0
    try:
        nomes = [f for f in os.listdir(DIR) if f.endswith((".mp3", ".wav", ".part"))]
    except OSError:
        return 0
    with _al:
        for f in nomes:
            if f.endswith(".part"):
                velho = agora - os.path.getmtime(os.path.join(DIR, f)) > 120 if os.path.exists(os.path.join(DIR, f)) else False
                if (tudo or velho) and _remove(f):
                    n += 1
                continue
            marcado = _apagar.get(f)
            try:
                idade = agora - max(os.path.getmtime(os.path.join(DIR, f)), _servido.get(f, 0))
            except OSError:
                continue
            if tudo or (marcado and marcado <= agora) or idade > SOBRA_MAX:
                if _remove(f):
                    _apagar.pop(f, None)
                    _servido.pop(f, None)
                    n += 1
    return n


_fax = {"th": None}


def _faxineira() -> None:
    """Uma linha de fundo que acorda a cada meio segundo enquanto houver arquivo marcado (e a cada minuto para as sobras)."""
    if _fax["th"] and _fax["th"].is_alive():
        return

    def roda():
        ocioso = 0.0
        while True:
            time.sleep(0.5)
            faxina()
            with _al:
                pendente = bool(_apagar)
            ocioso = 0.0 if pendente else ocioso + 0.5
            if ocioso > 60:
                faxina()
                ocioso = 0.0

    _fax["th"] = threading.Thread(target=roda, daemon=True, name="faxina-voz")
    _fax["th"].start()


def iniciar() -> None:
    """Ao abrir a Athena: apaga as falas que sobraram da vez anterior e liga a faxina."""
    os.makedirs(DIR, exist_ok=True)
    n = faxina(tudo=True)
    if n:
        print(f"[Athena] voz: {n} arquivo(s) de fala que sobraram foram apagados")
    _faxineira()


def _prune():
    try:
        fs = sorted((os.path.join(REACOES_DIR, f) for f in os.listdir(REACOES_DIR) if f.endswith((".mp3", ".wav"))), key=os.path.getmtime)
        total = sum(os.path.getsize(f) for f in fs)
        while fs and (len(fs) > MAX_FILES or total > MAX_MB * 1024 * 1024):
            f = fs.pop(0)
            total -= os.path.getsize(f)
            os.remove(f)
    except OSError:
        pass


# ------------------------------------------------------------------ Edge
async def _edge_save(text: str, path: str, nome: str, tom: int, vel: int):
    com = edge_tts.Communicate(text, nome, rate=f"{vel - 100:+d}%", pitch=f"{tom * 8:+d}Hz")
    await com.save(path)


def _edge(text: str, path: str, nome: str, tom: int, vel: int):
    if edge_tts is None:
        raise RuntimeError("edge-tts não instalado (pip install edge-tts)")
    if time.time() < _fails["until"]:
        raise RuntimeError("voz online indisponível agora (tentando de novo em instantes)")
    try:
        asyncio.run(asyncio.wait_for(_edge_save(text, path, nome, tom, vel), timeout=20))
        if not os.path.exists(path) or os.path.getsize(path) < 500:
            raise RuntimeError("a voz voltou vazia")
        _fails["n"] = 0
    except Exception:
        _fails["n"] += 1
        if _fails["n"] >= 3:          # três falhas seguidas: descansa 2 minutos (a interface usa a voz do navegador)
            _fails["until"] = time.time() + 120
            _fails["n"] = 0
        raise


# ------------------------------------------------------------------ Kokoro (no PC, sem internet)
_k = {"obj": None, "usado": 0.0}
_klock = threading.Lock()


def kokoro_pacote() -> bool:
    try:
        return importlib.util.find_spec("kokoro_onnx") is not None
    except (ImportError, ValueError):
        return False


def kokoro_modelo() -> bool:
    return all(os.path.exists(os.path.join(KOKORO_DIR, n)) for n in (KOKORO_MODELO, KOKORO_ESTILOS))


def kokoro_pronta() -> bool:
    return kokoro_pacote() and kokoro_modelo()


def _kokoro_obj():
    if _k["obj"] is None:
        from kokoro_onnx import Kokoro
        modelo, estilos = os.path.join(KOKORO_DIR, KOKORO_MODELO), os.path.join(KOKORO_DIR, KOKORO_ESTILOS)
        obj = None
        try:   # deixa um núcleo do processador livre para a tela (a esfera não engasga enquanto ela gera a voz)
            import onnxruntime as ort
            so = ort.SessionOptions()
            so.intra_op_num_threads = max(1, (os.cpu_count() or 2) - 1)
            so.inter_op_num_threads = 1
            if hasattr(Kokoro, "from_session"):
                obj = Kokoro.from_session(ort.InferenceSession(modelo, sess_options=so, providers=["CPUExecutionProvider"]), estilos)
        except Exception:
            obj = None
        _k["obj"] = obj or Kokoro(modelo, estilos)
        threading.Thread(target=_kokoro_vigia, daemon=True).start()
    _k["usado"] = time.time()
    return _k["obj"]


def _kokoro_vigia():
    """Tira a Kokoro da memória quando ela fica muito tempo sem falar."""
    while True:
        time.sleep(60)
        with _klock:
            if _k["obj"] is None:
                return
            if time.time() - _k["usado"] > KOKORO_OCIOSA:
                _k["obj"] = None
                gc.collect()
                return


def _kokoro(text: str, path: str, nome: str, tom: int, vel: int):
    import numpy as np
    p = 2 ** (tom * 0.6 / 12)                       # cada passo de tom = 0,6 semitom
    speed = max(0.5, min(2.0, (vel / 100) / p))     # a mudança de tom acelera o som: compensa aqui
    with _klock:                                    # uma frase por vez (não trava o PC)
        k = _kokoro_obj()
        try:
            samples, sr = k.create(text, voice=nome, speed=speed, lang=KOKORO_LANG)
        except TypeError:
            samples, sr = k.create(text, nome, speed, KOKORO_LANG)
        _k["usado"] = time.time()
    x = np.asarray(samples, dtype=np.float32).reshape(-1)
    if x.size < 100:
        raise RuntimeError("a Kokoro voltou sem som")
    if abs(p - 1) > 1e-3:                           # tom: reamostra (sobe ou desce sem mudar o ritmo, já compensado)
        n = max(1, int(len(x) / p))
        x = np.interp(np.arange(n) * p, np.arange(len(x)), x).astype(np.float32)
    pico = float(np.max(np.abs(x))) or 1.0
    if pico > 0.98:
        x *= 0.98 / pico
    pcm = (np.clip(x, -1, 1) * 32767).astype("<i2")
    with wave.open(path, "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(int(sr))
        w.writeframes(pcm.tobytes())


# instalação pelo botão do Provador: pacote (pip) → modelo (download) → teste
_inst = {"ativo": False, "fase": "", "progresso": 0.0, "erro": "", "feito": False}


def kokoro_estado() -> dict:
    return {"pacote": kokoro_pacote(), "modelo": kokoro_modelo(), "pronta": kokoro_pronta(),
            "carregada": _k["obj"] is not None, "instalacao": dict(_inst),
            "python": "%d.%d" % sys.version_info[:2]}


def kokoro_instalar() -> dict:
    with _lock:
        if _inst["ativo"]:
            return kokoro_estado()
        _inst.update(ativo=True, fase="começando", progresso=0.0, erro="", feito=False)
    threading.Thread(target=_instalar, daemon=True).start()
    return kokoro_estado()


def _instalar():
    try:
        if not kokoro_pacote():
            if not ((3, 10) <= sys.version_info[:2] <= (3, 13)):
                raise RuntimeError("a Kokoro precisa do Python 3.10 a 3.13, e o da Athena é o %d.%d" % sys.version_info[:2])
            _inst.update(fase="instalando o programa da voz (pip)", progresso=0.02)
            flags = 0x08000000 if os.name == "nt" else 0      # sem janela preta no Windows
            import pip_extra
            r = subprocess.run([sys.executable, "-m", "pip", "install", "--disable-pip-version-check", *pip_extra.args(), "kokoro-onnx"],
                               capture_output=True, text=True, timeout=1800, creationflags=flags)
            if r.returncode != 0:
                fim = (r.stderr or r.stdout or "").strip().splitlines()[-3:]
                raise RuntimeError("o pip não conseguiu instalar: " + " | ".join(fim)[:400])
            importlib.invalidate_caches()
            if not kokoro_pacote():
                raise RuntimeError("o pip terminou, mas o pacote não apareceu (reinicie a Athena e tente de novo)")
        _inst.update(fase="baixando a voz (~115 MB)", progresso=0.1)
        _baixar_modelo()
        _inst.update(fase="testando a voz", progresso=0.97)
        os.makedirs(DIR, exist_ok=True)
        teste = os.path.join(DIR, "_teste_kokoro.wav")
        _kokoro("Olá, Senhor. Estou pronta.", teste, "pf_dora", 0, 100)
        os.remove(teste)
        _inst.update(fase="pronta", progresso=1.0, feito=True)
    except Exception as e:
        _inst.update(erro=str(e)[:500], fase="erro")
    finally:
        _inst["ativo"] = False


def _baixar_modelo():
    import requests
    os.makedirs(KOKORO_DIR, exist_ok=True)
    faltam = [n for n in (KOKORO_MODELO, KOKORO_ESTILOS) if not os.path.exists(os.path.join(KOKORO_DIR, n))]
    if not faltam:
        return
    tamanhos, total = {}, 0
    for n in faltam:
        try:
            h = requests.head(KOKORO_URL + n, allow_redirects=True, timeout=20)
            tamanhos[n] = int(h.headers.get("Content-Length") or 0)
        except Exception:
            tamanhos[n] = 0
        total += tamanhos[n]
    total = total or 115_000_000
    feito = 0
    for n in faltam:
        destino = os.path.join(KOKORO_DIR, n)
        parte = destino + ".part"
        with requests.get(KOKORO_URL + n, stream=True, timeout=30) as r:
            r.raise_for_status()
            esperado = int(r.headers.get("Content-Length") or tamanhos[n] or 0)
            recebido = 0
            with open(parte, "wb") as f:
                for bloco in r.iter_content(1 << 16):
                    if not bloco:
                        continue
                    f.write(bloco)
                    recebido += len(bloco)
                    _inst["progresso"] = 0.1 + 0.85 * min(1.0, (feito + recebido) / total)
        if esperado and recebido != esperado:
            os.remove(parte)
            raise RuntimeError(f"o download de {n} veio incompleto ({recebido} de {esperado} bytes); tente de novo")
        if recebido < 1_000_000:
            os.remove(parte)
            raise RuntimeError(f"o arquivo {n} veio pequeno demais; tente de novo")
        os.replace(parte, destino)
        feito += recebido


# ------------------------------------------------------------------ lista de vozes
def _edge_lista() -> list:
    cache = os.path.join(VOZES_DIR, "edge_vozes.json")
    try:
        if time.time() - os.path.getmtime(cache) < 7 * 86400:
            with open(cache, encoding="utf-8") as f:
                return json.load(f)
    except (OSError, ValueError):
        pass
    if edge_tts is None:
        return _EDGE_RESERVA
    try:
        lista = asyncio.run(asyncio.wait_for(edge_tts.list_voices(), timeout=10))
        lista = [v for v in lista if isinstance(v, dict) and v.get("ShortName")]
        if lista:
            os.makedirs(VOZES_DIR, exist_ok=True)
            with open(cache, "w", encoding="utf-8") as f:
                json.dump(lista, f, ensure_ascii=False)
            return lista
    except Exception:
        pass
    return _EDGE_RESERVA


def _desc_edge(v: dict) -> str:
    nome = v.get("ShortName", "")
    if nome in DESC:
        return DESC[nome]
    tags = ((v.get("VoiceTag") or {}).get("VoicePersonalities") or [])
    pt = []
    for t in tags:
        w = _PERSON.get(str(t).lower())
        if w and w not in pt:
            pt.append(w)
    base = "feminina" if v.get("Gender") == "Female" else "masculina"
    return ", ".join([base] + pt[:2])


def _nome_edge(short: str) -> str:
    m = re.match(r"^[a-z]{2,3}-[A-Z]{2,4}-(.+?)(Multilingual)?Neural$", short)
    return m.group(1) if m else short


def vozes() -> dict:
    lista = _edge_lista()
    br = [v for v in lista if v.get("Locale") == "pt-BR"]
    br.sort(key=lambda v: (v.get("Gender") != "Female", v["ShortName"] not in JOVEM, v["ShortName"]))
    multi = [v for v in lista if v.get("Locale") != "pt-BR" and "Multilingual" in v.get("ShortName", "")
             and v.get("Gender") == "Female" and str(v.get("Locale", "")).startswith(("en-", "es-", "fr-", "it-", "de-", "pt-"))]
    multi.sort(key=lambda v: v["ShortName"])
    def item(v):
        s = v["ShortName"]
        return {"id": "edge:" + s, "nome": _nome_edge(s), "genero": "F" if v.get("Gender") == "Female" else "M",
                "desc": _desc_edge(v), "jovem": s in JOVEM, "local": v.get("Locale", "")}
    k = [dict(x, jovem=x["id"].endswith("pf_dora")) for x in KOKORO_VOZES]
    return {"grupos": [
        {"id": "edge", "titulo": "Online · Microsoft", "sub": "grátis, precisam de internet", "vozes": [item(v) for v in br]},
        {"id": "kokoro", "titulo": "No PC · Kokoro", "sub": "baixada no seu PC, funciona sem internet", "vozes": k,
         "estado": kokoro_estado()},
        {"id": "multi", "titulo": "Online · multilíngues", "sub": "falam português com um leve sotaque",
         "vozes": [item(v) for v in multi[:14]]},
    ], "edge_ok": edge_tts is not None}


# ------------------------------------------------------------------ falar
def speak(text: str, voz: str | None = None, tom: int | None = None, vel: int | None = None,
          guardar: bool = True, fixa: bool = False) -> tuple[str | bytes, str]:
    """Devolve (caminho do áudio, tipo) com a frase falada (gera se ainda não existir).
    voz/tom/vel vazios = os da configuração (o Provador passa os dele para experimentar sem salvar).
    guardar=False (modo anônimo): não grava nada no cache — devolve (bytes do áudio, tipo) e apaga o arquivo na hora."""
    c = config()
    voz = voz if voz and re.match(r"^(edge|kokoro):.+", voz) else c["voz"]
    tom = c["tom"] if tom is None else max(-5, min(5, int(tom)))
    vel = c["velocidade"] if vel is None else max(70, min(140, int(vel)))
    if os.environ.get("TTS_OFF", "").strip().lower() in ("1", "true", "sim"):
        raise RuntimeError("voz neural desligada (TTS_OFF)")
    if motor(voz) == "nav":
        raise LookupError("esta voz é falada pelo navegador")
    text = clean(text)
    if not text:
        raise ValueError("texto vazio")
    os.makedirs(REACOES_DIR if fixa else DIR, exist_ok=True)
    tentativas = [voz]
    if motor(voz) == "kokoro":                 # reserva: se a Kokoro falhar, fala pelo Edge (voz jovem parecida)
        tentativas.append("edge:pt-BR-ThalitaMultilingualNeural" if voz.endswith("pf_dora") else "edge:pt-BR-AntonioNeural")
    erro = None
    for v in tentativas:
        path = _path(text, v, tom, vel, fixa)
        tipo = "audio/wav" if path.endswith(".wav") else "audio/mpeg"
        if guardar and os.path.exists(path) and os.path.getsize(path) > 500:
            os.utime(path, None)
            if not fixa:
                entregue(path)
            return path, tipo
        tmp = path + f".{threading.get_ident()}.part"
        try:
            nome = v.split(":", 1)[1]
            if motor(v) == "kokoro":
                if not kokoro_pronta():
                    raise RuntimeError("a Kokoro ainda não está instalada")
                _kokoro(text, tmp, nome, tom, vel)
            else:
                _edge(text, tmp, nome, tom, vel)
            if not os.path.exists(tmp) or os.path.getsize(tmp) < 500:
                raise RuntimeError("a voz voltou vazia")
            if not guardar:
                with open(tmp, "rb") as f:
                    dados = f.read()
                os.remove(tmp)
                return dados, tipo
            with _lock:
                os.replace(tmp, path)
            if fixa:
                _prune()
            else:
                entregue(path)
                _faxineira()
            return path, tipo
        except Exception as e:
            erro = e
            try:
                os.remove(tmp)
            except OSError:
                pass
    raise RuntimeError(f"voz falhou: {erro}") from erro
