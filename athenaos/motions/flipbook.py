#!/usr/bin/env python3
"""Motions da Athena em flipbook: os quadros do motion aprovado (atlas do pacote, 192 quadros por segundo),
já no tamanho exato em que aparecem na doca, numa folha por ícone e por tamanho.

Cada quadro é montado como o tocador do pacote monta (ícone do pacote + o quadro do atlas por cima; no
Calendário e no Notas o quadro é o ícone inteiro), sem a borda escura da exportação do pacote (sem_borda),
encaixado no quadrado do nosso ícone e reduzido com filtro de área; a forma (transparência) é a do nosso ícone.
Quadros separados por 2 px vazios, para a redução da placa de vídeo nunca puxar o vizinho.

uso: flipbook.py <pasta-do-pacote> <pasta-dos-nossos-ícones-png> <saída> <tamanho>...
saída: <ícone>-<tamanho>.png e quadros.js (quantos quadros, colunas, tamanho)"""
import json, os, sys
import numpy as np
from PIL import Image
sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "tema"))
from molde import moldar, CORPO   # o mesmo molde dos ícones do tema

CNT = {"arquivos": 413, "navegador": 538, "musica": 547, "fotos": 301, "videos": 496, "calendario": 506, "notas": 618,
       "calculadora": 525, "terminal": 464, "loja": 528, "monitor": 538, "configuracoes": 502, "downloads": 538, "lixeira": 538}
INTEIRO = {"calendario", "notas"}      # o quadro do atlas é o ícone todo
FPS = 192
VAO = 2


def margem(k):
    return 0 if k in INTEIRO else (13 if k == "fotos" else 4)


def forma(img):
    """área e centro da forma (pela transparência), em pixels"""
    a = np.asarray(img.getchannel("A"), np.float64) / 255
    yy, xx = np.mgrid[0:a.shape[0], 0:a.shape[1]] + 0.5
    s = a.sum()
    return s, (xx * a).sum() / s, (yy * a).sum() / s


def encaixe(icone_pacote, nosso):
    """escala e deslocamento que levam o quadrado do nosso ícone (0..1) para os pixels do ícone do pacote"""
    ap, cxp, cyp = forma(icone_pacote)
    an, cxn, cyn = forma(nosso)
    n = nosso.width
    esc = np.sqrt(ap / (an / (n * n)))            # px do pacote por lado do nosso ícone
    return esc, cxp - esc * cxn / n, cyp - esc * cyn / n


def _borrar(x, r=3, sigma=1.2):
    k = np.exp(-0.5 * (np.arange(-r, r + 1) / sigma) ** 2); k /= k.sum()
    pad = np.pad(x, [(r, r), (r, r)] + [(0, 0)] * (x.ndim - 2), mode="edge")
    out = sum(k[i] * pad[i:i + x.shape[0]] for i in range(2 * r + 1))
    return sum(k[i] * out[:, i:i + x.shape[1]] for i in range(2 * r + 1))


def sem_borda(img):
    """Tira a borda escura dos quadros do pacote: na exportação deles, os pixels semitransparentes da beirada
    ficaram com a cor misturada com preto. Aqui a cor desses pixels vira a cor do próprio ícone logo ao lado
    (a cor de dentro "escorre" para fora), e a forma passa a ser dada pela transparência do nosso ícone."""
    a = np.asarray(img, np.float32) / 255
    rgb = a[..., :3].copy(); w = (a[..., 3] >= 250 / 255).astype(np.float32)
    for _ in range(6):                      # cada passada leva a cor de dentro ~2 px para fora
        num = _borrar(rgb * w[..., None]); den = _borrar(w)
        novo = den > 0.02
        fora = (w < 1) & novo
        rgb[fora] = num[fora] / den[fora, None]
        w = np.where(novo, 1.0, w).astype(np.float32)
    return Image.fromarray((np.clip(rgb, 0, 1) * 255 + 0.5).astype(np.uint8), "RGB")


def gerar(pacote, nossos, saida, tamanhos):
    os.makedirs(saida, exist_ok=True)
    info = {}
    for k, n in CNT.items():
        # Calendário: os quadros sem número (calendario_vivo.py) + uma folha com as partes à vista das páginas de ontem e de hoje;
        # o tocador escreve os dias de verdade
        vivo = os.path.exists(f"{pacote}/{k}/branco.png")
        atlas = Image.open(f"{pacote}/{k}/{'branco' if vivo else 'atlas'}.png").convert("RGBA")
        masc = Image.open(f"{pacote}/{k}/mascara.png").convert("RGB") if vivo else None
        base = Image.open(f"{pacote}/{k}/icon.png").convert("RGBA")
        nosso = Image.open(f"{nossos}/{k}.png").convert("RGBA")
        esc, ox, oy = encaixe(base, nosso)
        m = margem(k); fp = 96 - 2 * m; st = fp + 4; cols_at = 2048 // st
        quadros96 = []; masc96 = []
        for i in range(n):
            x = (i % cols_at) * st + 2; y = (i // cols_at) * st + 2
            q = atlas.crop((x, y, x + fp, y + fp))
            if masc: masc96.append(masc.crop((x, y, x + fp, y + fp)))
            if k in INTEIRO:
                quadros96.append(q)
            else:                                   # como o tocador do pacote: ícone + quadro por cima
                c = base.copy(); c.alpha_composite(q, (m, m)); quadros96.append(c)
        info[k] = {"n": n, "fps": FPS}
        for S in tamanhos:
            G = 4 * S                                 # amplia para 4× o tamanho final e reduz por área (pré-multiplicado)
            inv = (esc / G, 0, ox, 0, esc / G, oy)     # pixel do destino → pixel do quadro do pacote
            cols = int(np.ceil(np.sqrt(n))); lin = int(np.ceil(n / cols)); p = S + VAO
            folha = Image.new("RGBa", (cols * p, lin * p))
            # a mesma forma do ícone parado, no mesmo molde (corpo 824/1024 no centro; a sombra fica no ícone de baixo)
            forma_s = moldar(nosso, sombra=False).getchannel("A").resize((S, S), Image.Resampling.BOX)
            for i, q in enumerate(quadros96):
                g = sem_borda(q).transform((G, G), Image.Transform.AFFINE, inv, resample=Image.Resampling.BICUBIC)
                g = moldar(g.convert("RGBA"), sombra=False)
                r = g.resize((S, S), Image.Resampling.BOX).convert("RGBA"); r.putalpha(forma_s)
                folha.paste(r.convert("RGBa"), ((i % cols) * p, (i // cols) * p))
            folha.convert("RGBA").save(f"{saida}/{k}-{S}.png", optimize=True)
            info[k][f"c{S}"] = cols
            if masc:
                fm = Image.new("RGB", (cols * p, lin * p)); b = round(G * CORPO); b += b % 2; o = (G - b) // 2
                for i, q in enumerate(masc96):
                    g = q.transform((G, G), Image.Transform.AFFINE, inv, resample=Image.Resampling.BILINEAR).resize((b, b), Image.Resampling.BILINEAR)
                    t = Image.new("RGB", (G, G)); t.paste(g, (o, o))
                    fm.paste(t.resize((S, S), Image.Resampling.BOX), ((i % cols) * p, (i // cols) * p))
                fm.save(f"{saida}/{k}-mascara-{S}.png", optimize=True); info[k]["data"] = True
        print(f"{k}: {n} quadros, encaixe {esc:.2f} px ({ox:+.2f}, {oy:+.2f})", flush=True)
    with open(f"{saida}/quadros.js", "w") as f:
        f.write(".pragma library\n// gerado por flipbook.py: quadros de cada motion e colunas da folha em cada tamanho\n")
        f.write("var tamanhos = " + json.dumps(tamanhos) + "\nvar vao = " + str(VAO) + "\n")
        f.write("var info = " + json.dumps(info, indent=1) + "\n")


if __name__ == "__main__":
    gerar(sys.argv[1], sys.argv[2], sys.argv[3], [int(t) for t in sys.argv[4:]])
