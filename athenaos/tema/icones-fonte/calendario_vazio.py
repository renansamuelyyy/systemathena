#!/usr/bin/env python3
"""Ícones do Calendário sem o dia (o sistema escreve o dia de verdade por cima): tira "DOM 29" e "DEZ 11" dos desenhos aprovados.
A folha só varia na vertical: cada linha de texto recebe a cor da folha ao lado dela, com o mesmo grão. Roda uma vez, à mão."""
import cv2, numpy as np
rng = np.random.default_rng(7)
def limpa(im, m, folga=14):
    """im BGRA float, m = texto; preenche cada linha com a média da folha na mesma altura (à esquerda e à direita do texto)"""
    r = im.copy(); H, W = m.shape
    m = cv2.dilate(m.astype(np.uint8), np.ones((folga, folga))) > 0
    for y in np.where(m.any(1))[0]:
        xs = np.where(m[y])[0]; a, b = xs[0], xs[-1]
        e = im[y, max(0, a - 34):a - 2, :3]; d = im[y, b + 3:b + 35, :3]
        t = ((xs - a) / max(1, b - a))[:, None]
        r[y, xs, :3] = e.mean(0) * (1 - t) + d.mean(0) * t
    suave = r.copy(); suave[..., :3] = cv2.GaussianBlur(r[..., :3], (0, 0), 2.2)
    grao = im[..., :3] - cv2.GaussianBlur(im[..., :3], (0, 0), 2.2); ok = ~cv2.dilate(m.astype(np.uint8), np.ones((9, 9))).astype(bool) & (im[..., 3] > .99)
    s = float(np.std(grao[H // 3:H * 9 // 10][ok[H // 3:H * 9 // 10]])); g = rng.normal(0, min(s, .008), (H, W, 1))
    r[m, :3] = (suave[..., :3] + g)[m]
    return np.clip(r, 0, 1)
for arq, sai in (("vidro/calendario", "vidro/calendario-vazio"), ("vidro/calendario-escuro", "vidro/calendario-vazio-escuro"), ("plano/calendario", "plano/calendario-vazio")):
    im = cv2.imread(arq + ".png", cv2.IMREAD_UNCHANGED).astype(np.float32) / 255
    cinza = im[..., :3].mean(2); ref = np.median(cinza[:, [70, 80, 430, 440]], 1)[:, None]
    m = (np.abs(im[..., :3] - ref[..., None]).max(2) > .09); jan = np.zeros_like(m); jan[95:425, 100:412] = True; m &= jan
    cv2.imwrite(sai + ".png", (limpa(im, m) * 255 + .5).astype(np.uint8))
# Clássico: a folhinha é inclinada; endireita, limpa e volta
im = cv2.imread("classicos/calendario.png", cv2.IMREAD_UNCHANGED).astype(np.float32) / 255
M = cv2.getRotationMatrix2D((256, 256), -9.6, 1); inv = cv2.invertAffineTransform(M)
R = cv2.warpAffine(im, M, (512, 512), flags=cv2.INTER_CUBIC)
m = np.zeros((512, 512), bool)
dig = R[..., :3].mean(2) < .45; m[215:385, 145:345] = dig[215:385, 145:345]                       # 11
bra = R[..., :3].min(2) > .42; m[136:192, 90:212] = bra[136:192, 90:212]                         # DEZ
L = R.copy(); a = m.copy(); a[:200] = False; b = m.copy(); b[200:] = False
def limpa_reto(im, m, viz, folga):   # como limpa(), com a vizinhança mais curta (a folhinha é estreita)
    r = im.copy(); m = cv2.dilate(m.astype(np.uint8), np.ones((folga, folga))) > 0; col = im[..., :3]
    for y in np.where(m.any(1))[0]:
        xs = np.where(m[y])[0]; p, q = xs[0], xs[-1]; t = ((xs - p) / max(1, q - p))[:, None]
        r[y, xs, :3] = np.median(col[y - 1:y + 2, p - viz:p - 2].reshape(-1, 3), 0) * (1 - t) + np.median(col[y - 1:y + 2, q + 3:q + viz].reshape(-1, 3), 0) * t
    s = cv2.GaussianBlur(r[..., :3], (0, 0), 1.6); g = rng.normal(0, .007, m.shape + (1,)); r[m, :3] = (s + g)[m]; return np.clip(r, 0, 1), m
L, ma = limpa_reto(L, a, 26, 9); L, mb = limpa_reto(L, b, 14, 7)
volta = cv2.warpAffine(L, inv, (512, 512), flags=cv2.INTER_CUBIC); mv = cv2.warpAffine(cv2.dilate((ma | mb).astype(np.float32), np.ones((3, 3))), inv, (512, 512))
mv = np.clip(mv, 0, 1)[..., None]; r = im.copy(); r[..., :3] = im[..., :3] * (1 - mv) + volta[..., :3] * mv
cv2.imwrite("classicos/calendario-vazio.png", (np.clip(r, 0, 1) * 255 + .5).astype(np.uint8))
