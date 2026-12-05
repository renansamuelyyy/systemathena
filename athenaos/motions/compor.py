#!/usr/bin/env python3
"""Compositor das camadas (referência em Python do que o QML faz).
compor(pasta, params, res) -> imagem RGBA (numpy float 0..1) na resolução res.
params[nome] = dict(tx, ty, rot, sx, sy, ox, oy, op)   (tx/ty/ox/oy em unidades do desenho, 0..1024)
"""
import json, os
import numpy as np
import cv2

_cache = {}


def carregar(pasta, arq, res):
    chave = (pasta, arq, res)
    if chave not in _cache:
        im = cv2.imread(os.path.join(pasta, arq), cv2.IMREAD_UNCHANGED)
        if im.shape[2] == 3:
            im = np.dstack([im, np.full(im.shape[:2], 255, np.uint8)])
        im = cv2.cvtColor(im, cv2.COLOR_BGRA2RGBA).astype(np.float32) / 255
        if im.shape[0] != res:
            # reduz com média de área (igual a um mipmap bom)
            im = cv2.resize(premult(im), (res, res), interpolation=cv2.INTER_AREA)
            im = despremult(im)
        _cache[chave] = im
    return _cache[chave]


def premult(im):
    o = im.copy(); o[..., :3] *= o[..., 3:4]; return o


def despremult(im):
    o = im.copy(); a = np.maximum(o[..., 3:4], 1e-6); o[..., :3] = np.where(o[..., 3:4] > 0, o[..., :3] / a, 0); return o


def matriz(p, res):
    """matriz afim 2x3 (pixels) de uma transformação: escala/giro em torno de (ox, oy), depois translada"""
    k = res / 1024.0
    ox, oy = p.get("ox", 512) * k, p.get("oy", 512) * k
    sx, sy = p.get("sx", 1.0), p.get("sy", 1.0)
    a = np.radians(p.get("rot", 0.0))
    c, s = np.cos(a), np.sin(a)
    # x' = R*S*(x - o) + o + t
    M = np.array([[c * sx, -s * sy], [s * sx, c * sy]])
    t = np.array([ox, oy]) - M @ np.array([ox, oy]) + np.array([p.get("tx", 0) * k, p.get("ty", 0) * k])
    return np.hstack([M, t[:, None]]).astype(np.float32)


def transformar(im, p, res):
    """im RGBA não pré-multiplicada -> pré-multiplicada transformada"""
    pm = premult(im)
    if p is None or all(abs(p.get(c, d) - d) < 1e-9 for c, d in (("tx", 0), ("ty", 0), ("rot", 0), ("sx", 1), ("sy", 1))):
        out = pm
    else:
        out = cv2.warpAffine(pm, matriz(p, res), (res, res), flags=cv2.INTER_LINEAR, borderMode=cv2.BORDER_CONSTANT, borderValue=0)
    if p is not None and "op" in p:
        out = out * p["op"]
    return out


def sobre(fundo_pm, cima_pm):
    return cima_pm + fundo_pm * (1 - cima_pm[..., 3:4])


def saturar(rgb, s):
    m = np.array([[0.213 + 0.787 * s, 0.715 - 0.715 * s, 0.072 - 0.072 * s],
                  [0.213 - 0.213 * s, 0.715 + 0.285 * s, 0.072 - 0.072 * s],
                  [0.213 - 0.213 * s, 0.715 - 0.715 * s, 0.072 + 0.928 * s]], np.float32)
    return np.clip(rgb @ m.T, 0, 1)


def cor(h):
    h = h.lstrip("#")
    if len(h) == 3: h = "".join(c * 2 for c in h)
    return np.array([int(h[i:i + 2], 16) / 255 for i in (0, 2, 4)], np.float32)


def folha(L, pag, p, res):
    """Página virando (curl em cilindro). p: op, ang (graus, direção em que a página levanta), d0 (posição da dobra,
    em unidades a partir do centro), R (raio), bw (verso esbranquiçado), sv (sombra no verso), so (sombra na página de baixo).
    L = página de baixo (opaca, pré-multiplicada); pag = página que vira (RGBA)."""
    op = p.get("op", 0.0)
    if op <= 0:
        return L
    k = res / 1024.0
    a = np.radians(p.get("ang", 45.0)); n = np.array([np.cos(a), np.sin(a)], np.float32)
    d0 = p.get("d0", 2000.0) * k; R = max(p.get("R", 60.0) * k, 0.5)
    bw = p.get("bw", .8); sv = p.get("sv", .3); so = p.get("so", .3)
    yy, xx = np.mgrid[0:res, 0:res].astype(np.float32) + 0.5
    c = res / 2
    d = (xx - c) * n[0] + (yy - c) * n[1] - d0
    def amostra(sdist):
        X = xx + (sdist - d) * n[0]; Y = yy + (sdist - d) * n[1]
        im = cv2.remap(premult(pag), X, Y, cv2.INTER_LINEAR, borderMode=cv2.BORDER_CONSTANT, borderValue=0)
        return im
    under = L.copy()
    # sombra da parte levantada sobre a página de baixo (perto da dobra, do lado já descoberto)
    sh = so * np.exp(-np.maximum(d - R, 0) / (40 * k)) * (d >= 0)
    under[..., :3] *= (1 - sh)[..., None]
    out = under
    # frente plana (d < 0): a própria página
    frente = premult(pag) * (d < 0)[..., None]
    # frente no cilindro (0 <= d < R)
    dentro = (d >= 0) & (d < R)
    asn = np.arcsin(np.clip(d / R, -1, 1))
    f1 = amostra(R * asn) * dentro[..., None]
    f1[..., :3] *= (1 - 0.35 * np.clip(d / R, 0, 1) ** 2)[..., None]
    frente = frente + f1
    out = sobre(out, frente * op)
    # verso: no cilindro (0 <= d < R) e deitado por cima (d < 0)
    s2 = np.where(dentro, R * (np.pi - asn), R * np.pi - d)
    verso = amostra(s2) * ((d < R))[..., None]
    a_ = verso[..., 3:4]
    rgb = np.where(a_ > 0, verso[..., :3] / np.maximum(a_, 1e-6), 0)
    rgb = rgb * (1 - bw) + bw
    luz = 1 - sv * np.clip(1 - np.abs(d) / (R * 2.0), 0, 1)
    rgb = rgb * luz[..., None]
    verso = np.dstack([rgb * a_, a_])
    return sobre(out, verso * op)


def compor(pasta, params=None, res=1024, spec=None):
    params = params or {}
    spec = spec or json.load(open(os.path.join(pasta, "pilha.json")))
    k = res / 1024.0
    L = None  # pré-multiplicada, opaca
    mascaras = {}
    yy = (np.arange(res, dtype=np.float32) + 0.5) / res
    topo = np.clip(0.2 * (1 - yy / 0.45), 0, 1)[:, None, None] * np.ones((1, res, 1), np.float32)
    for c in spec["camadas"]:
        p = params.get(c.get("nome", c["tipo"]))
        if c.get("repouso"):
            p = {**c["repouso"], **(p or {})}
        if c["tipo"] == "fundo":
            L = transformar(carregar(pasta, c["img"], res), p, res)
        elif c["tipo"] == "folha":
            L = folha(L, carregar(pasta, c["img"], res), p or {}, res)
        elif c["tipo"] == "solido":
            base_img = carregar(pasta, c["img"], res)
            if c.get("revelar") and p and (p.get("rx", 1024) < 1024 or p.get("lx", 0) > 0):
                # traço sendo escrito: só aparece até x = rx (borda suave de 8 unidades);
                # e/ou aparecendo da direita para a esquerda: só a partir de x = lx (borda suave de lw unidades)
                x = (np.arange(res, dtype=np.float32) + 0.5) * 1024 / res
                g = np.clip((p.get("rx", 4096) - x) / 8 + 0.5, 0, 1)
                g = g * np.clip((x - p.get("lx", 0)) / max(p.get("lw", 8), 1) + 0.5, 0, 1)
                base_img = base_img.copy(); base_img[..., 3] *= g[None, :]
            if c.get("degrade") and p and p.get("gv", 0) > 0:
                ya, yb = c["degrade"]
                y = (np.arange(res, dtype=np.float32) + 0.5) * 1024 / res
                g = 1 - p["gv"] * np.clip((yb - y) / (yb - ya), 0, 1)
                base_img = base_img.copy(); base_img[..., 3] *= g[:, None]
            if p and p.get("gb", 0) > 0.05:
                # borrão de giro (peça girando rápido): média de cópias espalhadas no ângulo
                N = int(p.get("gn", c.get("giro_n", 24))); acc = 0
                for j in range(N):
                    pj = dict(p); pj["rot"] = p.get("rot", 0) + p["gb"] * (j / (N - 1) - 0.5)
                    acc = acc + transformar(base_img, pj, res)
                img = acc / N
            elif c.get("forma"):
                img = premult(base_img) * transformar(carregar(pasta, c["forma"], res), p, res)[..., 3:4]
            else:
                img = transformar(base_img, p, res)
            if c.get("recorte"):
                nm = c["recorte"]
                if nm not in mascaras:
                    cv_ = next(x for x in spec["camadas"] if x.get("nome") == nm)
                    mascaras[nm] = transformar(carregar(pasta, cv_["mascara"], res), params.get(nm), res)[..., 3:4]
                img = img * mascaras[nm]
            L = sobre(L, img)
        else:
            som = transformar(carregar(pasta, c["sombra"], res), p, res)
            m = transformar(carregar(pasta, c["mascara"], res), p, res)[..., 3:4]
            mascaras[c["nome"]] = m
            bri = transformar(carregar(pasta, c["brilho"], res), p, res)
            abaixo = L[..., :3]  # opaca: pré-multiplicada = cor
            sig = c["refr"] * k
            ref = cv2.GaussianBlur(abaixo, (0, 0), sigmaX=sig, sigmaY=sig, borderType=cv2.BORDER_REPLICATE) if sig > 0 else abaixo
            ref = saturar(ref, c["satur"])
            cl = c["clarear"]
            ref = ref * (1 - cl) + cl
            dentro = ref * (1 - c["corpo"]) + cor(c["tom"]) * c["corpo"]
            dentro = dentro * (1 - topo) + topo
            fora = sobre(L, som)[..., :3]
            rgb = fora * (1 - m) + dentro * m
            L = sobre(np.dstack([rgb, np.ones((res, res, 1), np.float32)]), bri)
    rgb = saturar(L[..., :3], spec.get("viva", 1.08))
    rec = carregar(pasta, "recorte.png", res)[..., 3:4]
    final = np.dstack([rgb * rec, rec])
    final = sobre(final, premult(carregar(pasta, "acabamento.png", res)))
    return despremult(final)


def salvar(im, arq):
    cv2.imwrite(arq, cv2.cvtColor((np.clip(im, 0, 1) * 255 + 0.5).astype(np.uint8), cv2.COLOR_RGBA2BGRA))
