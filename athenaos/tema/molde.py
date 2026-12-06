#!/usr/bin/env python3
"""Molde dos ícones da Athena OS (proporções da grade de ícones de app de desktop):

- o corpo do ícone (o quadrado de cantos contínuos) ocupa 824/1024 da tela, centrado — sobra a mesma
  margem em volta, e é nela que cai a sombra;
- sombra própria do desenho: uma de contato (curta e mais escura) e uma de ambiente (longa e suave),
  ambas para baixo;
- pilha: o ícone na frente e dois cartões atrás, com a cor do próprio ícone aparecendo no topo
  (para "várias coisas juntas": seleção múltipla, pilhas na área de trabalho);
- pasta estampada: a pasta da Athena preenchida por uma arte (atrás mais escura, frente clara),
  com um símbolo branco no meio.

Uso por gerar.py (tema de ícones) e por motions/flipbook.py (os quadros do motion seguem o mesmo molde).
"""
import os, subprocess, tempfile
from PIL import Image, ImageChops, ImageEnhance, ImageFilter

CORPO = 824 / 1024                 # lado do corpo / lado da tela
SOMBRAS = ((6 / 1024, 9 / 1024, .26), (16 / 1024, 30 / 1024, .20))   # (desce, desfoque, opacidade) — contato, ambiente


def _sombra(alfa, S):
    """sombra (RGBA preta) a partir da forma, já deslocada; S = lado da tela"""
    tot = Image.new("L", alfa.size, 0)
    for dy, bl, op in SOMBRAS:
        a = alfa.point(lambda v: int(v * op))
        a = ImageChops.offset(a, 0, max(1, round(dy * S))).filter(ImageFilter.GaussianBlur(bl * S))
        tot = ImageChops.add(tot, a)
    s = Image.new("RGBA", alfa.size, (8, 10, 22, 0)); s.putalpha(tot)
    return s


def moldar(img, sombra=True, corpo=CORPO):
    """ícone de corpo inteiro (0..lado) → ícone no molde, do mesmo tamanho"""
    img = img.convert("RGBA"); S = img.width
    G = S * 2                                              # trabalha no dobro e reduz: borda limpa
    b = round(G * corpo)
    if b % 2: b += 1
    corpo_img = img.resize((b, b), Image.LANCZOS)
    tela = Image.new("RGBA", (G, G), (0, 0, 0, 0))
    o = (G - b) // 2
    tela.paste(corpo_img, (o, o))
    if sombra:
        fundo = _sombra(tela.getchannel("A"), G)
        fundo.alpha_composite(tela); tela = fundo
    return tela.resize((S, S), Image.LANCZOS)


def _cartao(lado, raio):
    m = Image.new("L", (lado * 4, lado * 4), 0)
    from PIL import ImageDraw
    ImageDraw.Draw(m).rounded_rectangle((0, 0, lado * 4 - 1, lado * 4 - 1), raio * 4, fill=255)
    return m.resize((lado, lado), Image.LANCZOS)


def faixa_de_cor(img):
    """as cores vivas do ícone, da esquerda para a direita (cada coluna: média das cores mais saturadas)"""
    import numpy as np
    a = np.asarray(img.convert("RGBA").resize((64, 64), Image.LANCZOS), np.float32) / 255
    rgb = a[..., :3]; mx = rgb.max(-1); mn = rgb.min(-1); sat = (mx - mn) * a[..., 3]
    col = []
    for x in range(64):
        w = sat[:, x] ** 3 + 1e-6
        col.append((rgb[:, x] * w[:, None]).sum(0) / w.sum())
    col = np.array(col)
    if sat.max() < .15:                       # ícone sem cor viva: cartões no tom do próprio ícone
        col[:] = rgb.reshape(-1, 3).mean(0)
    k = np.exp(-0.5 * (np.arange(-6, 7) / 3) ** 2); k /= k.sum()
    col = np.stack([np.convolve(np.pad(col[:, i], 6, mode="edge"), k, "valid") for i in range(3)], -1)
    linha = (np.clip(col, 0, 1) * 255).astype(np.uint8)[None].repeat(8, 0)
    return Image.fromarray(linha, "RGB")


def pilha(img, sombra=True):
    """ícone (corpo inteiro, já com o fundo dele) na frente de dois cartões com a cor dele"""
    img = img.convert("RGBA"); S = img.width
    G = S * 2; b = round(G * CORPO * .94)
    raio = round(b * .2237)
    frente = img.resize((b, b), Image.LANCZOS)
    # cor dos cartões de trás: o próprio ícone, bem desfocado e mais saturado (o topo colorido do desenho)
    cor = faixa_de_cor(img).resize((b, b))
    tela = Image.new("RGBA", (G, G), (0, 0, 0, 0))
    x0 = (G - b) // 2; y0 = round(G * .5 - b * .5 + G * .045)
    for k, (enc, sobe, esc) in enumerate(((.86, .105, .92), (.93, .055, 1.0))):
        lado = round(b * enc)
        c = cor.resize((lado, lado)).convert("RGBA")
        c = ImageEnhance.Brightness(c).enhance(esc)
        # um véu branco por cima (cartão de papel), deixando a cor viva só na beirada de cima
        veu = Image.new("RGBA", (lado, lado), (250, 251, 253, 0))
        grad = Image.linear_gradient("L").resize((lado, lado)).point(lambda v: min(255, int(max(0, v - 40) * 4.5)))
        veu.putalpha(grad); c.alpha_composite(veu)
        c.putalpha(_cartao(lado, round(raio * enc)))
        cam = Image.new("RGBA", (G, G), (0, 0, 0, 0)); cam.paste(c, ((G - lado) // 2, y0 - round(G * sobe)))
        if sombra:
            s = _sombra(cam.getchannel("A"), G * .6); s.alpha_composite(cam); cam = s
        tela.alpha_composite(cam)
    f = Image.new("RGBA", (G, G), (0, 0, 0, 0)); f.paste(frente, (x0, y0))
    if sombra:
        s = _sombra(f.getchannel("A"), G); s.alpha_composite(f); f = s
    tela.alpha_composite(f)
    return tela.resize((S, S), Image.LANCZOS)


# pasta: as mesmas formas do desenho de pasta (grade de 256, ver icones-fonte/gera_arquivos.py)
TRAS = "M28 58 Q28 43 43 43 L90 43 Q96 43 100 47 L109 57 Q113 61 119 61 L213 61 Q227 61 227 75 L227 180 L28 180 Z"
FRENTE = "M33 83.5 L222 83.5 Q234 83.5 233.3 95.5 L228.6 200 Q228 212 216 212 L40 212 Q28 212 27.4 200 L22.7 95.5 Q22 83.5 33 83.5 Z"


def _mascara(d, S):
    with tempfile.NamedTemporaryFile("w", suffix=".svg", delete=False) as f:
        f.write(f'<svg xmlns="http://www.w3.org/2000/svg" width="{S}" height="{S}" viewBox="0 0 256 256"><path d="{d}" fill="#fff"/></svg>')
    png = f.name[:-4] + ".png"
    subprocess.run(["rsvg-convert", "-w", str(S), "-h", str(S), "-o", png, f.name], check=True)
    m = Image.open(png).getchannel("A"); os.remove(png); os.remove(f.name)
    return m


def pasta_estampada(arte, simbolo=None, S=512):
    """arte: imagem que preenche a pasta (cobre a pasta inteira); simbolo: RGBA branco opcional, no centro da frente"""
    G = S * 2
    a = arte.convert("RGB")
    esc = max(G * .84 / a.width, G * .7 / a.height)
    a = a.resize((round(a.width * esc), round(a.height * esc)), Image.LANCZOS)
    cheia = Image.new("RGB", (G, G)); cheia.paste(a, ((G - a.width) // 2, round(G * .5 - a.height * .5 + G * .02)))
    tras_m, frente_m = _mascara(TRAS, G), _mascara(FRENTE, G)
    tras = ImageEnhance.Brightness(ImageEnhance.Color(cheia).enhance(1.15)).enhance(.72).convert("RGBA"); tras.putalpha(tras_m)
    frente = ImageEnhance.Brightness(cheia).enhance(1.04).convert("RGBA")
    # luz de vidro: clareia de leve o alto da frente e uma aresta clara em cima
    luz = Image.new("RGBA", (G, G), (255, 255, 255, 0))
    luz.putalpha(Image.linear_gradient("L").rotate(180).resize((G, G)).point(lambda v: int(v * .16)))
    frente.alpha_composite(luz); frente.putalpha(frente_m)
    tela = Image.new("RGBA", (G, G), (0, 0, 0, 0))
    tela.alpha_composite(tras)
    sf = _sombra(frente_m, G * .5); sf.putalpha(sf.getchannel("A").point(lambda v: int(v * .7)))
    tela.alpha_composite(sf); tela.alpha_composite(frente)
    aresta = ImageChops.subtract(frente_m, ImageChops.offset(frente_m, 0, round(G * .006)))
    br = Image.new("RGBA", (G, G), (255, 255, 255, 0)); br.putalpha(aresta.point(lambda v: int(v * .55)))
    tela.alpha_composite(br)
    if simbolo is not None:
        s = simbolo.convert("RGBA"); lado = round(G * .3)
        s = s.resize((lado, round(lado * s.height / s.width)), Image.LANCZOS)
        sm = _sombra(s.getchannel("A"), G * .4)
        pos = ((G - s.width) // 2, round(G * 148 / 256 - s.height / 2))
        c = Image.new("RGBA", (G, G), (0, 0, 0, 0)); c.paste(sm, pos); c.alpha_composite(s, pos)
        tela.alpha_composite(c)
    ts = _sombra(tela.getchannel("A"), G * .5); ts.putalpha(ts.getchannel("A").point(lambda v: int(v * .6)))
    ts.alpha_composite(tela)
    return ts.resize((S, S), Image.LANCZOS)
