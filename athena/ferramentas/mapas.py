"""Mapa vetorial offline da Athena (GPS).

O que este arquivo faz, sem nenhuma biblioteca extra:
  - lê arquivos PMTiles v3 (um arquivo único com o mapa inteiro em "quadradinhos" vetoriais);
  - recorta uma região (Pernambuco, Noronha, o mundo em pouco detalhe) do mapa do planeta
    publicado todo dia pelo Protomaps (dados do OpenStreetMap), baixando só os pedaços necessários;
  - entrega cada quadradinho ao navegador vindo de onde for mais rápido:
        1) arquivo da região no PC   2) cache em disco   3) internet (e guarda no cache);
  - baixa e guarda o motor do mapa (MapLibre GL JS), as letras (glyphs) e o relevo;
  - pré-carrega o caminho de uma rota antes de a câmera sair.

Nada aqui roda sozinho: tudo é pedido pelo web_ui.py.
"""
from __future__ import annotations

import bisect
import datetime
import gzip
import json
import math
import os
import shutil
import sqlite3
import struct
import threading
import time
import uuid
from array import array
from collections import OrderedDict
from concurrent.futures import ThreadPoolExecutor, as_completed

import requests
import caminhos

DIR = os.environ.get("ATHENA_MAPAS_DIR") or os.path.join(caminhos.DADOS, "mapas")
VEND = os.path.join(DIR, "vendor")
UA = {"User-Agent": "Athena/1.0 (assistente pessoal; mapa offline do GPS)"}

BUILD_HOST = (os.environ.get("MAPA_BUILD_HOST") or "https://build.protomaps.com").rstrip("/")
CDNS = [c.strip().rstrip("/") for c in (os.environ.get("MAPA_CDNS") or "https://unpkg.com,https://cdn.jsdelivr.net/npm").split(",") if c.strip()]
ML_VERSOES = [v.strip() for v in (os.environ.get("MAPLIBRE_VERSAO") or "5.6.0,5.5.0,5.3.0,5.0.0,4.7.1").split(",") if v.strip()]
FONTES = [f.strip().rstrip("/") for f in (os.environ.get("MAPA_FONTES") or
          "https://protomaps.github.io/basemaps-assets/fonts,https://tiles.openfreemap.org/fonts").split(",") if f.strip()]
DEM_URL = os.environ.get("MAPA_DEM_URL") or "https://s3.amazonaws.com/elevation-tiles-prod/terrarium/{z}/{x}/{y}.png"
CACHE_MB = int(os.environ.get("MAPA_CACHE_MB") or 500)
MAXZ = 15            # o mapa do planeta vai até o zoom 15 (dali para a frente o navegador amplia o desenho, sem borrar)

# regiões que ficam guardadas no PC (bbox = oeste, sul, leste, norte)
REGIOES = {
    "mundo": {"nome": "Mundo (visão geral)", "bbox": (-180.0, -85.0511, 180.0, 85.0511), "minz": 0, "maxz": 6},
    "pernambuco": {"nome": "Pernambuco", "bbox": (-41.36, -9.49, -34.80, -7.27), "minz": 7, "maxz": 15},
    "noronha": {"nome": "Fernando de Noronha", "bbox": (-32.48, -3.90, -32.36, -3.80), "minz": 7, "maxz": 15},
}
ORDEM = ["mundo", "pernambuco", "noronha"]


class Cancelado(Exception):
    pass


def _motivo(e: Exception) -> str:
    """Erro em português claro (sem o texto técnico da biblioteca de rede)."""
    if isinstance(e, (requests.ConnectionError, requests.Timeout)):
        return "sem conexão com a internet"
    t = str(e) or type(e).__name__
    return t if len(t) < 160 else t[:157] + "…"


# ============================================================ contas de quadradinhos
def tile_de(lat: float, lon: float, z: int) -> tuple[int, int]:
    n = 1 << z
    lat = max(-85.0511, min(85.0511, lat))
    x = int((lon + 180.0) / 360.0 * n)
    s = math.sin(math.radians(lat))
    y = int((0.5 - math.log((1 + s) / (1 - s)) / (4 * math.pi)) * n)
    return max(0, min(n - 1, x)), max(0, min(n - 1, y))


def bbox_do_tile(z: int, x: int, y: int) -> tuple[float, float, float, float]:
    n = 1 << z
    lat = lambda yy: math.degrees(math.atan(math.sinh(math.pi * (1 - 2 * yy / n))))
    return x / n * 360 - 180, lat(y + 1), (x + 1) / n * 360 - 180, lat(y)


def tile_id(z: int, x: int, y: int) -> int:
    """Número do quadradinho no PMTiles: zooms em sequência e, dentro de cada um, a curva de Hilbert."""
    acc = ((1 << (2 * z)) - 1) // 3
    n = 1 << z
    d = 0
    s = n >> 1
    while s > 0:
        rx = 1 if x & s else 0
        ry = 1 if y & s else 0
        d += s * s * ((3 * rx) ^ ry)
        if ry == 0:
            if rx == 1:
                x = n - 1 - x
                y = n - 1 - y
            x, y = y, x
        s >>= 1
    return acc + d


# ============================================================ formato PMTiles v3
_H = struct.Struct("<7sBQQQQQQQQQQQBBBBBBiiiiBii")       # 127 bytes


def _varints(b: bytes) -> list:
    out, v, sh = [], 0, 0
    for c in b:
        v |= (c & 0x7F) << sh
        if c & 0x80:
            sh += 7
        else:
            out.append(v)
            v = sh = 0
    return out


def _put(out: bytearray, v: int) -> None:
    while v >= 0x80:
        out.append((v & 0x7F) | 0x80)
        v >>= 7
    out.append(v)


def _unz(data: bytes, comp: int) -> bytes:
    if comp in (0, 1):
        return data
    if comp == 2:
        return gzip.decompress(data)
    raise IOError("este arquivo de mapa usa uma compressão que a Athena não lê (só gzip)")


def dir_decode(raw: bytes) -> tuple:
    """Diretório → (ids, runs, tamanhos, posições). run 0 = aponta para outro diretório (folha)."""
    v = _varints(raw)
    n = v[0] if v else 0
    if len(v) < 1 + 4 * n:
        raise IOError("diretório do mapa incompleto")
    ids = array("Q", [0]) * n
    acc = 0
    for i in range(n):
        acc += v[1 + i]
        ids[i] = acc
    runs = array("L", v[1 + n:1 + 2 * n])
    lens = array("L", v[1 + 2 * n:1 + 3 * n])
    offs = array("Q", [0]) * n
    base = 1 + 3 * n
    for i in range(n):
        o = v[base + i]
        offs[i] = offs[i - 1] + lens[i - 1] if (o == 0 and i > 0) else o - 1
    return ids, runs, lens, offs


def dir_encode(ents: list) -> bytes:
    """[(id, run, pos, tam)] em ordem de id → diretório comprimido."""
    b = bytearray()
    _put(b, len(ents))
    last = 0
    for e in ents:
        _put(b, e[0] - last)
        last = e[0]
    for e in ents:
        _put(b, e[1])
    for e in ents:
        _put(b, e[3])
    for i, e in enumerate(ents):
        if i > 0 and e[2] == ents[i - 1][2] + ents[i - 1][3]:
            _put(b, 0)
        else:
            _put(b, e[2] + 1)
    return gzip.compress(bytes(b), 6)


def _dirs(ents: list, alvo: int = 16384 - 127) -> tuple[bytes, bytes]:
    """Raiz (tem de caber nos primeiros 16 KB) + folhas."""
    raiz = dir_encode(ents)
    if len(raiz) <= alvo:
        return raiz, b""
    tam = 4096
    while True:
        folhas, rz = bytearray(), []
        for i in range(0, len(ents), tam):
            d = dir_encode(ents[i:i + tam])
            rz.append((ents[i][0], 0, len(folhas), len(d)))
            folhas += d
        raiz = dir_encode(rz)
        if len(raiz) <= alvo:
            return raiz, bytes(folhas)
        tam *= 2


class PM:
    """Leitor de um PMTiles. `ler(pos, n)` devolve bytes (de um arquivo no PC ou da internet)."""

    def __init__(self, ler, guarda_dir=None, max_folhas: int = 10):
        self.ler = ler
        self._guarda = guarda_dir            # (pega(pos), põe(pos, bytes)) para não baixar a mesma folha duas vezes
        self._max = max_folhas
        self._folhas: OrderedDict = OrderedDict()
        self._lk = threading.Lock()
        h = ler(0, 16384)
        if len(h) < 127 or h[:7] != b"PMTiles":
            raise IOError("não é um arquivo PMTiles")
        f = _H.unpack(h[:127])
        if f[1] != 3:
            raise IOError(f"PMTiles versão {f[1]} (a Athena lê a versão 3)")
        (self.raiz_pos, self.raiz_tam, self.meta_pos, self.meta_tam, self.folhas_pos, self.folhas_tam,
         self.dados_pos, self.dados_tam, self.n_end, self.n_ent, self.n_cont) = f[2:13]
        self.agrupado, self.comp_int, self.comp_tile, self.tipo, self.minz, self.maxz = f[13:19]
        self.bbox = tuple(v / 1e7 for v in f[19:23])
        raw = h[self.raiz_pos:self.raiz_pos + self.raiz_tam]
        if len(raw) < self.raiz_tam:
            raw = ler(self.raiz_pos, self.raiz_tam)
        self.raiz = dir_decode(_unz(raw, self.comp_int))

    def meta(self) -> dict:
        if not self.meta_tam:
            return {}
        try:
            return json.loads(_unz(self.ler(self.meta_pos, self.meta_tam), self.comp_int))
        except Exception:
            return {}

    def folha(self, pos: int, tam: int, raw: bytes | None = None) -> tuple:
        with self._lk:
            d = self._folhas.get(pos)
            if d is not None:
                self._folhas.move_to_end(pos)
                return d
        if raw is None and self._guarda:
            raw = self._guarda[0](pos)
        if raw is None:
            raw = self.ler(self.folhas_pos + pos, tam)
            if self._guarda:
                self._guarda[1](pos, raw)
        d = dir_decode(_unz(raw, self.comp_int))
        with self._lk:
            self._folhas[pos] = d
            while len(self._folhas) > self._max:
                self._folhas.popitem(last=False)
        return d

    def acha(self, tid: int) -> tuple[int, int] | None:
        """(posição absoluta, tamanho) do quadradinho, ou None se ele não existe no arquivo."""
        d = self.raiz
        for _ in range(4):
            ids, runs, lens, offs = d
            i = bisect.bisect_right(ids, tid) - 1
            if i < 0:
                return None
            if runs[i] == 0:
                d = self.folha(offs[i], lens[i])
                continue
            if tid < ids[i] + runs[i] and lens[i]:
                return self.dados_pos + offs[i], lens[i]
            return None
        return None

    def tile(self, z: int, x: int, y: int) -> bytes | None:
        e = self.acha(tile_id(z, x, y))
        return self.ler(*e) if e else None


# ============================================================ rede
_tl = threading.local()


def _sess() -> requests.Session:
    s = getattr(_tl, "s", None)
    if s is None:
        s = _tl.s = requests.Session()
        s.headers.update(UA)
    return s


def _faixa(url: str, pos: int, n: int, timeout: int = 45) -> bytes:
    """Baixa só um pedaço do arquivo (HTTP Range). Nunca baixa o arquivo inteiro por engano."""
    r = _sess().get(url, headers={"Range": f"bytes={pos}-{pos + n - 1}"}, timeout=timeout, stream=True)
    try:
        if r.status_code != 206:
            raise IOError(f"o servidor do mapa respondeu {r.status_code}")
        return r.content
    finally:
        r.close()


def _tenta(fn, vezes: int = 3):
    err = None
    for k in range(vezes):
        try:
            return fn()
        except Exception as e:      # noqa: BLE001
            err = e
            time.sleep(0.6 * (k + 1))
    raise err


# ============================================================ cache em disco (um arquivo SQLite)
_db = None
_dbl = threading.Lock()
_puts = 0


def _pasta() -> None:
    os.makedirs(VEND, exist_ok=True)


def _con():
    global _db
    if _db is None:
        _pasta()
        _db = sqlite3.connect(os.path.join(DIR, "cache.sqlite"), check_same_thread=False, timeout=20)
        _db.execute("PRAGMA journal_mode=WAL")
        _db.execute("PRAGMA synchronous=OFF")
        _db.execute("CREATE TABLE IF NOT EXISTS t (k TEXT PRIMARY KEY, d BLOB, ts INTEGER)")
        _db.commit()
    return _db


def c_get(k: str) -> bytes | None:
    with _dbl:
        r = _con().execute("SELECT d FROM t WHERE k=?", (k,)).fetchone()
    return None if r is None else bytes(r[0])


def c_tem(ks: list) -> set:
    out = set()
    with _dbl:
        c = _con()
        for i in range(0, len(ks), 400):
            part = ks[i:i + 400]
            out |= {r[0] for r in c.execute(f"SELECT k FROM t WHERE k IN ({','.join('?' * len(part))})", part)}
    return out


def c_put(k: str, d: bytes) -> None:
    global _puts
    with _dbl:
        c = _con()
        c.execute("INSERT OR REPLACE INTO t (k, d, ts) VALUES (?,?,?)", (k, sqlite3.Binary(d), int(time.time())))
        c.commit()
        _puts += 1
        if _puts % 400 == 0:                     # de vez em quando: o cache não cresce para sempre
            tot = c.execute("SELECT COALESCE(SUM(LENGTH(d)),0) FROM t").fetchone()[0]
            if tot > CACHE_MB * 1024 * 1024:
                n = c.execute("SELECT COUNT(*) FROM t").fetchone()[0]
                c.execute("DELETE FROM t WHERE k IN (SELECT k FROM t ORDER BY ts LIMIT ?)", (max(1, n // 4),))
                c.commit()


def cache_mb() -> float:
    try:
        with _dbl:
            return _con().execute("SELECT COALESCE(SUM(LENGTH(d)),0) FROM t").fetchone()[0] / 1048576
    except Exception:
        return 0.0


def cache_limpa() -> None:
    with _dbl:
        c = _con()
        c.execute("DELETE FROM t")
        c.commit()
        try:
            c.execute("VACUUM")
        except Exception:
            pass


# ============================================================ estado guardado (mapas/estado.json)
_est_lk = threading.Lock()


def _est() -> dict:
    try:
        with open(os.path.join(DIR, "estado.json"), encoding="utf-8") as f:
            return json.load(f)
    except Exception:
        return {}


def _est_salva(muda: dict) -> dict:
    with _est_lk:
        _pasta()
        e = _est()
        e.update(muda)
        with open(os.path.join(DIR, "estado.json"), "w", encoding="utf-8") as f:
            json.dump(e, f, ensure_ascii=False, indent=1)
        return e


# ============================================================ mapa do planeta (na internet)
_rem = {"pm": None, "url": None, "build": None, "t": 0.0, "off": 0.0}
_rem_lk = threading.Lock()


def _acha_build() -> tuple[str, str]:
    """O arquivo do planeta mais novo que existir (o Protomaps publica um por dia e guarda os últimos)."""
    fixo = os.environ.get("MAPA_BUILD_URL")
    if fixo:
        return fixo, "fixo"
    e = _est()
    cands = []
    if e.get("build") and time.time() - e.get("build_t", 0) < 36 * 3600:
        cands.append(e["build"])
    hoje = datetime.datetime.now(datetime.timezone.utc).date()
    cands += [(hoje - datetime.timedelta(days=d)).strftime("%Y%m%d") for d in range(0, 15)]
    err = None
    for b in dict.fromkeys(cands):
        url = f"{BUILD_HOST}/{b}.pmtiles"
        try:
            if _faixa(url, 0, 127, 15)[:7] == b"PMTiles":
                if b != e.get("build"):
                    _est_salva({"build": b, "build_t": time.time()})
                return url, b
        except Exception as ex:      # noqa: BLE001
            err = ex
    raise IOError(f"não achei o mapa do planeta no Protomaps ({_motivo(err) if err else 'sem resposta'})")


def remoto(forca: bool = False) -> PM:
    with _rem_lk:
        if _rem["pm"] is not None and not forca and time.time() - _rem["t"] < 12 * 3600:
            return _rem["pm"]
        if not forca and time.time() < _rem["off"]:
            raise IOError("sem internet para o mapa (nova tentativa em instantes)")
        try:
            url, build = _acha_build()
            guarda = (lambda pos: c_get(f"dir/{build}/{pos}"), lambda pos, raw: c_put(f"dir/{build}/{pos}", raw))
            pm = PM(lambda pos, n: _tenta(lambda: _faixa(url, pos, n), 2), guarda, 10)
        except Exception:
            _rem["off"] = time.time() + 60
            raise
        _rem.update(pm=pm, url=url, build=build, t=time.time(), off=0.0)
        return pm


# ============================================================ arquivos das regiões (no PC)
_loc: dict = {}
_loc_lk = threading.Lock()


def _arq(rid: str) -> str:
    return os.path.join(DIR, rid + ".pmtiles")


class _Arquivo:
    def __init__(self, path: str):
        self.f = open(path, "rb")
        self.lk = threading.Lock()
        self.mt = os.path.getmtime(path)
        self.pm = PM(self._ler, None, 48)

    def _ler(self, pos: int, n: int) -> bytes:
        with self.lk:
            self.f.seek(pos)
            return self.f.read(n)

    def fecha(self) -> None:
        try:
            self.f.close()
        except Exception:
            pass


def _local(rid: str) -> PM | None:
    p = _arq(rid)
    with _loc_lk:
        a = _loc.get(rid)
        if a is not None:
            return a.pm
        if not os.path.exists(p):
            return None
        try:
            a = _loc[rid] = _Arquivo(p)
            return a.pm
        except Exception as e:      # noqa: BLE001
            print(f"[mapa] {rid}.pmtiles com problema: {e}")
            return None


def _solta(rid: str) -> None:
    with _loc_lk:
        a = _loc.pop(rid, None)
        if a:
            a.fecha()


def _cobre(rid: str, z: int, x: int, y: int) -> bool:
    r = REGIOES[rid]
    if z < r["minz"] or z > r["maxz"]:
        return False
    w, s, e, n = bbox_do_tile(z, x, y)
    b = r["bbox"]
    return w < b[2] and e > b[0] and s < b[3] and n > b[1]


def tile(z: int, x: int, y: int, rede: bool = True) -> tuple[bytes | None, str]:
    """O quadradinho e de onde veio: 'local', 'cache', 'rede', 'vazio' (não existe) ou 'erro' (sem internet)."""
    n = 1 << z
    if z < 0 or z > MAXZ or not (0 <= x < n and 0 <= y < n):
        return None, "vazio"
    for rid in ORDEM:
        if _cobre(rid, z, x, y):
            pm = _local(rid)
            if pm is not None:
                try:
                    d = pm.tile(z, x, y)
                    return (d, "local") if d else (None, "vazio")
                except Exception as e:      # noqa: BLE001
                    print(f"[mapa] lendo {rid} {z}/{x}/{y}: {e}")
    k = f"t/{z}/{x}/{y}"
    d = c_get(k)
    if d is not None:
        return (d, "cache") if d else (None, "vazio")
    if not rede:
        return None, "erro"
    try:
        pm = remoto()
        e = pm.acha(tile_id(z, x, y))
        d = pm.ler(*e) if e else b""
        c_put(k, d)
        return (d, "rede") if d else (None, "vazio")
    except Exception as ex:      # noqa: BLE001
        _rem["off"] = max(_rem["off"], time.time() + 20)
        if time.time() - _rem.get("avisou", 0) > 60:
            _rem["avisou"] = time.time()
            print(f"[mapa] quadradinho {z}/{x}/{y} pela internet: {type(ex).__name__}: {ex}")
        return None, "erro"


def comprimido() -> bool:
    return True      # os quadradinhos do Protomaps vêm em gzip (o navegador abre sozinho com Content-Encoding)


# ============================================================ letras (glyphs) e relevo
RANGES = ["0-255", "256-511", "7680-7935", "8192-8447"]


def glyph(stack: str, faixa: str) -> bytes | None:
    stack = stack.split(",")[0].strip() or "Noto Sans Regular"
    if not all(ch.isalnum() or ch in " -_" for ch in stack) or not all(ch.isdigit() or ch == "-" for ch in faixa):
        return None
    k = f"g/{stack}/{faixa}"
    d = c_get(k)
    if d is not None:
        return d or None
    nomes = [stack] + (["Noto Sans Regular"] if stack != "Noto Sans Regular" else [])
    for nome in nomes:
        for base in FONTES:
            try:
                r = _sess().get(f"{base}/{requests.utils.quote(nome)}/{faixa}.pbf", timeout=15)
                if r.status_code == 200 and r.content:
                    c_put(k, r.content)
                    return r.content
                if r.status_code == 404 and nome == nomes[-1] and base == FONTES[-1] and faixa not in RANGES:
                    c_put(k, b"")            # faixa que não existe nessa letra: não pergunta de novo
            except Exception:
                pass
    return None


def dem(z: int, x: int, y: int) -> bytes | None:
    if z < 0 or z > 15:
        return None
    k = f"d/{z}/{x}/{y}"
    d = c_get(k)
    if d is not None:
        return d or None
    try:
        r = _sess().get(DEM_URL.format(z=z, x=x, y=y), timeout=20)
        if r.status_code == 200 and r.content:
            c_put(k, r.content)
            return r.content
    except Exception:
        pass
    return None


# ============================================================ o motor do mapa (MapLibre GL JS)
def lib_ok() -> bool:
    p = os.path.join(VEND, "maplibre-gl.js")
    return os.path.exists(p) and os.path.getsize(p) > 200_000


def baixa_lib(prog=None) -> str:
    _pasta()
    err = None
    for v in ML_VERSOES:
        for cdn in CDNS:
            try:
                prog and prog(f"Baixando o motor do mapa (MapLibre {v})…")
                js = _sess().get(f"{cdn}/maplibre-gl@{v}/dist/maplibre-gl.js", timeout=60)
                if js.status_code != 200 or len(js.content) < 200_000 or b"maplibregl" not in js.content[:400_000] + js.content[-4000:]:
                    raise IOError(f"resposta {js.status_code}")
                css = _sess().get(f"{cdn}/maplibre-gl@{v}/dist/maplibre-gl.css", timeout=30)
                with open(os.path.join(VEND, "maplibre-gl.js.part"), "wb") as f:
                    f.write(js.content)
                os.replace(os.path.join(VEND, "maplibre-gl.js.part"), os.path.join(VEND, "maplibre-gl.js"))
                with open(os.path.join(VEND, "maplibre-gl.css"), "wb") as f:
                    f.write(css.content if css.status_code == 200 else b"")
                _est_salva({"lib": v})
                return v
            except Exception as e:      # noqa: BLE001
                err = e
    raise IOError(f"não consegui baixar o motor do mapa ({_motivo(err)})")


# ============================================================ recorte de uma região
def _intervalos(bbox: tuple, minz: int, maxz: int) -> list:
    """Os números (ids) de todos os quadradinhos da região, em intervalos [a, b)."""
    ids = []
    ivs = []
    for z in range(minz, maxz + 1):
        x0, y1 = tile_de(bbox[1], bbox[0], z)
        x1, y0 = tile_de(bbox[3], bbox[2], z)
        if x0 == 0 and y0 == 0 and x1 == (1 << z) - 1 and y1 == (1 << z) - 1:
            a = ((1 << (2 * z)) - 1) // 3
            ivs.append((a, a + (1 << (2 * z))))
            continue
        for x in range(x0, x1 + 1):
            for y in range(y0, y1 + 1):
                ids.append(tile_id(z, x, y))
    ids.sort()
    i = 0
    while i < len(ids):
        j = i
        while j + 1 < len(ids) and ids[j + 1] == ids[j] + 1:
            j += 1
        ivs.append((ids[i], ids[j] + 1))
        i = j + 1
    ivs.sort()
    out = []
    for a, b in ivs:
        if out and a <= out[-1][1]:
            out[-1] = (out[-1][0], max(out[-1][1], b))
        else:
            out.append((a, b))
    return out


def _grupos(spans: list, gap: int, teto: int = 6 << 20) -> list:
    """Junta pedaços vizinhos num pedido só. spans = [(pos, tam)] em ordem → [(pos, tam, [spans])]."""
    out = []
    for s in spans:
        if out and s[0] - (out[-1][0] + out[-1][1]) <= gap and (s[0] + s[1] - out[-1][0]) <= teto:
            g = out[-1]
            out[-1] = (g[0], s[0] + s[1] - g[0], g[2] + [s])
        else:
            out.append((s[0], s[1], [s]))
    return out


def _agrupa(spans: list, max_pedidos: int = 1800) -> list:
    gap = 32 << 10
    g = _grupos(spans, gap)
    while len(g) > max_pedidos and gap < (2 << 20):
        gap *= 2
        g = _grupos(spans, gap)
    return g


def planeja(pm: PM, ivs: list, prog=None, cancel=None) -> list:
    """Anda pelos diretórios do arquivo e devolve [(id, run, pos, tam)] só dos quadradinhos da região."""
    out = []
    pend = [pm.raiz]
    nivel = 0
    while pend and nivel < 4:
        folhas = {}
        for ids, runs, lens, offs in pend:
            n = len(ids)
            for a, b in ivs:
                i = max(0, bisect.bisect_right(ids, a) - 1)
                while i < n and ids[i] < b:
                    if runs[i] == 0:
                        folhas[offs[i]] = lens[i]
                    else:
                        s, e = max(a, ids[i]), min(b, ids[i] + runs[i])
                        if s < e and lens[i]:
                            out.append((s, e - s, offs[i], lens[i]))
                    i += 1
        pend = []
        if folhas:
            spans = sorted(folhas.items())
            grupos = _agrupa(spans, 400)
            feito = 0

            def pega(g):
                raw = _tenta(lambda: pm.ler(pm.folhas_pos + g[0], g[1]))
                return [(p, raw[p - g[0]:p - g[0] + t]) for p, t in g[2]]
            with ThreadPoolExecutor(4) as ex:
                for fut in as_completed([ex.submit(pega, g) for g in grupos]):
                    if cancel and cancel():
                        raise Cancelado()
                    for p, raw in fut.result():
                        pend.append(dir_decode(_unz(raw, pm.comp_int)))
                    feito += 1
                    prog and prog(feito / len(grupos))
        nivel += 1
    out.sort()
    return out


def extrai(pm: PM, ents: list, destino: str, rid: str, prog=None, cancel=None) -> int:
    """Monta um PMTiles novo só com `ents`, baixando os dados em poucos pedidos grandes. Devolve o tamanho."""
    reg = REGIOES[rid]
    spans = sorted({(e[2], e[3]) for e in ents})
    novo, pos = {}, 0
    for p, t in spans:
        novo[p] = pos
        pos += t
    total = pos
    novos = [(e[0], e[1], novo[e[2]], e[3]) for e in ents]
    raiz, folhas = _dirs(novos)
    meta = pm.meta()
    meta["athena"] = {"regiao": rid, "quando": time.strftime("%Y-%m-%d %H:%M")}
    metab = gzip.compress(json.dumps(meta, ensure_ascii=False).encode("utf-8"))
    raiz_pos = 127
    meta_pos = raiz_pos + len(raiz)
    folhas_pos = meta_pos + len(metab)
    dados_pos = folhas_pos + len(folhas)
    b = reg["bbox"]
    e7 = lambda v: int(round(v * 1e7))
    head = _H.pack(b"PMTiles", 3, raiz_pos, len(raiz), meta_pos, len(metab), folhas_pos, len(folhas), dados_pos, total,
                   sum(e[1] for e in ents), len(ents), len(spans), 1, 2, pm.comp_tile, pm.tipo, reg["minz"], reg["maxz"],
                   e7(b[0]), e7(b[1]), e7(b[2]), e7(b[3]), min(reg["maxz"], max(reg["minz"], 10)), e7((b[0] + b[2]) / 2), e7((b[1] + b[3]) / 2))
    part = destino + ".part"
    lk = threading.Lock()
    feito = [0]
    with open(part, "wb") as f:
        f.write(head + raiz + metab + folhas)
        f.truncate(dados_pos + total)

        def pega(g):
            if cancel and cancel():
                raise Cancelado()
            raw = _tenta(lambda: pm.ler(pm.dados_pos + g[0], g[1]), 4)
            if len(raw) != g[1]:
                raise IOError("pedaço do mapa veio incompleto")
            with lk:
                for p, t in g[2]:
                    f.seek(dados_pos + novo[p])
                    f.write(raw[p - g[0]:p - g[0] + t])
                    feito[0] += t
            prog and prog(feito[0], total)
        with ThreadPoolExecutor(4) as ex:
            futs = [ex.submit(pega, g) for g in _agrupa(spans)]
            try:
                for fut in as_completed(futs):
                    fut.result()
            except BaseException:
                for x in futs:
                    x.cancel()
                raise
    _solta(rid)                       # no Windows não dá para trocar um arquivo aberto
    os.replace(part, destino)
    return dados_pos + total


# ============================================================ tarefas (com progresso)
_jobs: dict = {}
_jl = threading.Lock()


def _novo(tipo: str) -> dict:
    j = {"id": uuid.uuid4().hex[:12], "tipo": tipo, "fase": "Começando…", "pct": 0.0, "pronto": False, "erro": None,
         "confirmar": None, "resultado": None, "_cancel": False, "_ev": threading.Event(), "_ok": False, "t": time.time()}
    with _jl:
        for k in [k for k, v in _jobs.items() if v["pronto"] and time.time() - v["t"] > 900]:
            _jobs.pop(k, None)
        _jobs[j["id"]] = j
    return j


def job(jid: str) -> dict | None:
    j = _jobs.get(jid)
    return None if j is None else {k: v for k, v in j.items() if not k.startswith("_")}


def responde(jid: str, ok: bool) -> bool:
    j = _jobs.get(jid)
    if not j:
        return False
    j["_ok"] = bool(ok)
    if not ok:
        j["_cancel"] = True
    j["_ev"].set()
    return True


def ocupado() -> str | None:
    with _jl:
        for j in _jobs.values():
            if j["tipo"] == "preparar" and not j["pronto"]:
                return j["id"]
    return None


def _mb(n: float) -> float:
    return round(n / 1048576, 1)


def prepara(regioes: list | None = None) -> str:
    """Baixa (ou atualiza) o motor do mapa e as regiões. Para na metade para mostrar o tamanho e pedir o OK."""
    j0 = ocupado()
    if j0:
        return j0
    regs = [r for r in (regioes or ORDEM) if r in REGIOES]
    j = _novo("preparar")
    cancel = lambda: j["_cancel"]

    def run():
        try:
            _pasta()
            if not lib_ok():
                baixa_lib(lambda t: j.update(fase=t))
            j.update(fase="Guardando as letras do mapa…", pct=0.03)
            for fx in RANGES:
                glyph("Noto Sans Regular", fx)
            j.update(fase="Procurando o mapa mais recente do planeta…", pct=0.05)
            pm = remoto(True)
            planos = {}
            for i, rid in enumerate(regs):
                nome = REGIOES[rid]["nome"]
                j.update(fase=f"Medindo o tamanho: {nome}…")
                r = REGIOES[rid]
                ivs = _intervalos(r["bbox"], max(r["minz"], pm.minz), min(r["maxz"], pm.maxz))
                base = 0.05 + 0.15 * i / len(regs)
                ents = planeja(pm, ivs, lambda p: j.update(pct=base + 0.15 / len(regs) * p), cancel)
                if not ents:
                    raise IOError(f"o mapa do planeta veio sem dados para {nome}")
                planos[rid] = ents
            tam = {rid: sum(t for _, t in {(e[2], e[3]) for e in planos[rid]}) for rid in regs}
            total = sum(tam.values())
            livre = shutil.disk_usage(DIR).free
            j["confirmar"] = {"regioes": [{"id": rid, "nome": REGIOES[rid]["nome"], "mb": _mb(tam[rid]), "quadrados": sum(e[1] for e in planos[rid])} for rid in regs],
                              "total_mb": _mb(total), "livre_mb": _mb(livre), "build": _rem["build"], "cabe": livre > total * 1.15 + (200 << 20)}
            j.update(fase="Esperando a sua confirmação…", pct=0.2)
            if not j["_ev"].wait(900) or not j["_ok"]:
                raise Cancelado()
            if not j["confirmar"]["cabe"]:
                raise IOError("não há espaço livre suficiente no disco para o mapa")
            j["confirmar"] = None
            feito = 0
            res = {}
            for rid in regs:
                nome = REGIOES[rid]["nome"]

                def prog(a, b, _f=feito, _n=nome):
                    j.update(fase=f"Baixando {_n}: {_mb(a):.0f} de {_mb(b):.0f} MB".replace(".", ","), pct=0.2 + 0.8 * (_f + a) / max(1, total))
                n = extrai(pm, planos[rid], _arq(rid), rid, prog, cancel)
                planos[rid] = None
                feito += tam[rid]
                res[rid] = {"mb": _mb(n), "build": _rem["build"], "quando": time.strftime("%d/%m/%Y %H:%M")}
            e = _est()
            rg = e.get("regioes", {})
            rg.update(res)
            _est_salva({"regioes": rg})
            j.update(fase="Mapa pronto no PC.", pct=1.0, resultado={"regioes": res, "total_mb": _mb(total)})
        except Cancelado:
            j.update(erro="cancelado", fase="Cancelado.")
        except Exception as e:      # noqa: BLE001
            print(f"[mapa] preparar: {type(e).__name__}: {e}")
            j.update(erro=_motivo(e), fase="Não deu certo.")
        finally:
            for rid in regs:
                try:
                    os.remove(_arq(rid) + ".part")
                except OSError:
                    pass
            j["pronto"] = True

    threading.Thread(target=run, daemon=True).start()
    return j["id"]


def apaga(rid: str) -> bool:
    if rid == "cache":
        cache_limpa()
        return True
    if rid not in REGIOES:
        return False
    _solta(rid)
    try:
        os.remove(_arq(rid))
    except OSError:
        pass
    e = _est()
    rg = e.get("regioes", {})
    rg.pop(rid, None)
    _est_salva({"regioes": rg})
    return True


# ============================================================ pré-carregar o caminho de uma rota
def _corredor(pts: list, zooms: dict) -> list:
    """Os quadradinhos que a câmera vai ver: em volta da rota, no zoom do percurso e nos zooms de cima."""
    zd = max(0, min(MAXZ, int(zooms.get("percurso", 14))))
    zf = max(0, min(zd, int(zooms.get("geral", 10))))
    out = set()

    def em_volta(z, lat, lon, r):
        x, y = tile_de(lat, lon, z)
        n = 1 << z
        for dx in range(-r, r + 1):
            for dy in range(-r, r + 1):
                if 0 <= x + dx < n and 0 <= y + dy < n:
                    out.add((z, x + dx, y + dy))
    # pontos da rota, com reforço nos trechos compridos (não pular quadradinho)
    dens = []
    for i, p in enumerate(pts):
        if i:
            a = pts[i - 1]
            passo = 360 / (1 << zd) / 3
            k = int(max(abs(p[0] - a[0]), abs(p[1] - a[1])) / passo)
            for q in range(1, min(k, 400) + 1):
                dens.append((a[0] + (p[0] - a[0]) * q / (k + 1), a[1] + (p[1] - a[1]) * q / (k + 1)))
        dens.append((p[0], p[1]))
    if len(dens) > 20000:
        dens = dens[::len(dens) // 20000 + 1]
    for z, r in ((zd, 2), (zd - 1, 1), (zd - 2, 1)):
        if z >= 0:
            for la, lo in dens:
                em_volta(z, la, lo, r)
    for z in range(zf, max(zf, zd - 2)):           # a descida da câmera: do mapa geral até o ponto de partida
        em_volta(z, pts[0][0], pts[0][1], 2)
        em_volta(z, pts[-1][0], pts[-1][1], 1)
    for la, lo in dens[::max(1, len(dens) // 300)]:  # a visão geral da rota inteira
        em_volta(zf, la, lo, 1)
        if zf > 0:
            em_volta(zf - 1, la, lo, 1)
    return sorted(out)[:2500]


def precarrega(pts: list, zooms: dict) -> str:
    """Baixa de uma vez o que falta do caminho (fora das regiões guardadas). Devolve o id da tarefa."""
    j = _novo("precarga")

    def run():
        try:
            tiles = _corredor(pts, zooms or {})
            falta = [t for t in tiles if not any(_cobre(rid, *t) and _local(rid) is not None for rid in ORDEM)]
            tem = c_tem([f"t/{z}/{x}/{y}" for z, x, y in falta])
            falta = [t for t in falta if f"t/{t[0]}/{t[1]}/{t[2]}" not in tem]
            j["resultado"] = {"total": len(tiles), "local": len(tiles) - len(falta), "baixados": 0}
            if not falta:
                j.update(fase="O caminho já está no PC.", pct=1.0)
                return
            j.update(fase="Preparando o caminho…", pct=0.05)
            pm = remoto()
            ents = {}
            for i, t in enumerate(falta):
                if j["_cancel"]:
                    raise Cancelado()
                e = pm.acha(tile_id(*t))
                if e:
                    ents.setdefault((e[0], e[1]), []).append(t)
                else:
                    c_put(f"t/{t[0]}/{t[1]}/{t[2]}", b"")
                if i % 40 == 0:
                    j["pct"] = 0.05 + 0.25 * i / len(falta)
            grupos = _agrupa(sorted(ents), 300)
            feito = [0]

            def pega(g):
                if j["_cancel"]:
                    return
                raw = _tenta(lambda: pm.ler(g[0], g[1]), 2)
                for p, tm in g[2]:
                    d = raw[p - g[0]:p - g[0] + tm]
                    for t in ents[(p, tm)]:
                        c_put(f"t/{t[0]}/{t[1]}/{t[2]}", d)
                        feito[0] += 1
                j.update(pct=0.3 + 0.7 * feito[0] / max(1, len(falta)), fase=f"Preparando o caminho… {feito[0]} de {len(falta)}")
            with ThreadPoolExecutor(4) as ex:
                for fut in as_completed([ex.submit(pega, g) for g in grupos]):
                    fut.result()
            j["resultado"]["baixados"] = feito[0]
            j.update(fase="Caminho pronto.", pct=1.0)
        except Cancelado:
            j.update(erro="cancelado")
        except Exception as e:      # noqa: BLE001
            _rem["off"] = max(_rem["off"], time.time() + 20)
            j.update(erro=_motivo(e), fase="Sem internet para preparar o caminho.")
        finally:
            j["pronto"] = True

    threading.Thread(target=run, daemon=True).start()
    return j["id"]


def cancela(jid: str) -> None:
    j = _jobs.get(jid)
    if j:
        j["_cancel"] = True
        j["_ev"].set()


# ============================================================ resumo para a tela
def estado() -> dict:
    e = _est()
    regs = {}
    for rid in ORDEM:
        p = _arq(rid)
        info = (e.get("regioes") or {}).get(rid) or {}
        ok = os.path.exists(p)
        regs[rid] = {"nome": REGIOES[rid]["nome"], "ok": ok, "mb": _mb(os.path.getsize(p)) if ok else 0,
                     "quando": info.get("quando", ""), "build": info.get("build", ""), "bbox": REGIOES[rid]["bbox"], "maxz": REGIOES[rid]["maxz"]}
    return {"lib": {"ok": lib_ok(), "versao": e.get("lib", "")}, "regioes": regs, "cache_mb": round(cache_mb(), 1) if os.path.isdir(DIR) else 0,
            "ocupado": ocupado(), "pronto": lib_ok() and any(r["ok"] for r in regs.values()), "maxz": MAXZ}
