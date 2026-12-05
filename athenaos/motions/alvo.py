"""Quadros do flipbook aprovado (atlas do pacote de motions) e o encaixe do nosso desenho neles."""
import numpy as np, cv2
from PIL import Image
CNT = {"arquivos": 413, "navegador": 538, "musica": 547, "fotos": 301, "videos": 496, "calendario": 506, "notas": 618, "calculadora": 525,
       "terminal": 464, "loja": 528, "monitor": 538, "configuracoes": 502, "downloads": 538, "lixeira": 538}
FULL = {"calendario", "notas"}
PACOTE = "/home/claude/motions/menu/assets"
FPS = 192


def geo(k):
    m = 0 if k in FULL else (13 if k == "fotos" else 4)
    fp = 96 - 2 * m; st = fp + 4
    return m, fp, st, 2048 // st


_at = {}
def quadro(k, i):
    """quadro i do flipbook, RGBA float, na área m..96-m do ícone de 96 px"""
    if k not in _at:
        _at[k] = np.asarray(Image.open(f"{PACOTE}/{k}/atlas.png").convert("RGBA")).astype(np.float32) / 255
    m, fp, st, cols = geo(k)
    x = (i % cols) * st + 2; y = (i // cols) * st + 2
    return _at[k][y:y + fp, x:x + fp]


def para96(im1024, s, ox, oy):
    """nosso desenho (1024) colocado no ícone de 96 px do pacote: escala s (px/unidade) e deslocamento"""
    from compor import premult, despremult
    pm = premult(im1024)
    r = 384
    pq = cv2.resize(pm, (r, r), interpolation=cv2.INTER_AREA)
    k = s * 1024 / r
    M = np.float32([[k, 0, ox], [0, k, oy]])
    out = cv2.warpAffine(pq, M, (96, 96), flags=cv2.INTER_LINEAR, borderMode=cv2.BORDER_CONSTANT)
    return out  # pré-multiplicada
