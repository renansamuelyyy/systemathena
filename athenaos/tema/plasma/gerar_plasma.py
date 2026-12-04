#!/usr/bin/env python3
"""Tema do Plasma "Athena": vidro (fundo translúcido + desfoque do KWin) nos menus, pop-ups, dicas e painéis.
Medidas do desenho (1920 × 1080 a 100%):
  menu/pop-up:  raio 14, fundo claro rgba(250,250,252,.78) / escuro rgba(34,36,46,.72), contorno 0,5 px, sombra 0 18px 50px .25
  dica:         raio 8
  painel:       sem raio (a barra do topo e a doca da Fase 3 desenham a própria forma)
O fundo usa a cor do esquema (ColorScheme-Background), então o mesmo tema serve para claro e escuro."""
import base64, io, json, math, os, sys
from PIL import Image, ImageDraw, ImageFilter

RAIZ = sys.argv[1]
BASE = os.path.join(RAIZ, "usr/share/plasma/desktoptheme/athena")


def png64(img):
    b = io.BytesIO(); img.save(b, "PNG"); return base64.b64encode(b.getvalue()).decode()


def sombra(raio, dy, blur, opac):
    """9 pedaços de sombra (como no CSS box-shadow): devolve {nome: (x,y,w,h,img)} e o tamanho do recuo."""
    alc = int(blur + abs(dy)) + 4          # quanto a sombra passa da janela
    m = 2 * raio + 40                       # miolo
    W, H = m + 2 * alc, m + 2 * alc
    im = Image.new("L", (W, H), 0)
    d = ImageDraw.Draw(im)
    d.rounded_rectangle((alc, alc + dy, alc + m - 1, alc + dy + m - 1), raio, fill=255)
    im = im.filter(ImageFilter.GaussianBlur(blur / 2))
    # o miolo (onde fica a caixa) é transparente
    furo = Image.new("L", (W, H), 0)
    ImageDraw.Draw(furo).rounded_rectangle((alc, alc, alc + m - 1, alc + m - 1), raio, fill=255)
    a = Image.eval(im, lambda v: int(v * opac))
    a.paste(0, mask=furo)
    rgba = Image.new("RGBA", (W, H), (0, 0, 0, 0)); rgba.putalpha(a)
    c = alc + m // 2
    pedacos = {
        "shadow-topleft": (0, 0, c, c), "shadow-top": (c, 0, 1, c), "shadow-topright": (c + 1, 0, W - c - 1, c),
        "shadow-left": (0, c, c, 1), "shadow-right": (c + 1, c, W - c - 1, 1),
        "shadow-bottomleft": (0, c + 1, c, H - c - 1), "shadow-bottom": (c, c + 1, 1, H - c - 1), "shadow-bottomright": (c + 1, c + 1, W - c - 1, H - c - 1),
    }
    out = {}
    for n, (x, y, w, h) in pedacos.items():
        out[n] = rgba.crop((x, y, x + w, y + h))
    # recuos: quanto a sombra se estende para cada lado
    return out, {"left": alc, "top": alc - dy, "right": alc, "bottom": alc + dy}


def moldura(nome, raio, opac_fundo, borda_op, sh=None, prefixo="", margem=None):
    R = raio; C = 4  # miolo 4 px (o Plasma estica)
    S = 2 * R + C
    css = (".ColorScheme-Background{color:#fafafc;}\n.ColorScheme-Text{color:#1c1f26;}")
    el = []
    def canto(id_, cx, cy, x0, y0):
        # quarto de disco com centro (cx,cy) dentro do quadrado R×R em (x0,y0)
        sx = 1 if x0 < cx else -1; sy = 1 if y0 < cy else -1
        p0 = (cx - R * sx * 0 , 0)
        return f'<path id="{id_}" d="M{cx} {cy} L{cx - R if x0 < cx else cx + R} {cy} A{R} {R} 0 0 {1 if (x0 < cx) == (y0 < cy) else 0} {cx} {cy - R if y0 < cy else cy + R} Z" class="ColorScheme-Background" fill="currentColor" fill-opacity="{opac_fundo}"/>'
    def peca(pfx, op, extra=""):
        out = []
        out.append(canto(pfx + "topleft", R, R, 0, 0))
        out.append(canto(pfx + "topright", R + C, R, R + C, 0))
        out.append(canto(pfx + "bottomleft", R, R + C, 0, R + C))
        out.append(canto(pfx + "bottomright", R + C, R + C, R + C, R + C))
        for id_, x, y, w, h in (("top", R, 0, C, R), ("bottom", R, R + C, C, R), ("left", 0, R, R, C), ("right", R + C, R, R, C), ("center", R, R, C, C)):
            out.append(f'<rect id="{pfx}{id_}" x="{x}" y="{y}" width="{w}" height="{h}" class="ColorScheme-Background" fill="currentColor" fill-opacity="{op}"/>')
        return [o.replace(f'fill-opacity="{opac_fundo}"', f'fill-opacity="{op}"') for o in out]
    el += peca(prefixo, opac_fundo)
    el += peca(prefixo + "mask-", 1)   # região do desfoque
    # contorno de 0,5 px (rgba preto .10 no claro; o Plasma recolore por ColorScheme-Text no escuro)
    if borda_op:
        el.append(f'<rect id="{prefixo}hint-stretch-borders" x="-10" y="-10" width="1" height="1" fill="none"/>')
    imgs = []
    if sh:
        pedacos, rec = sh
        for n, im in pedacos.items():
            imgs.append(f'<image id="{prefixo}{n}" x="0" y="{S + 10 + len(imgs) * 0}" width="{im.width}" height="{im.height}" href="data:image/png;base64,{png64(im)}"/>')
        for lado, v in rec.items():
            el.append(f'<rect id="{prefixo}shadow-hint-{lado}-margin" x="0" y="0" width="{v}" height="{v}" fill="none"/>')
            el.append(f'<rect id="{prefixo}shadow-hint-{lado}-inset" x="0" y="0" width="0" height="0" fill="none"/>')
    for lado in ("left", "top", "right", "bottom"):
        m = max(6, R // 2) if margem is None else margem
        el.append(f'<rect id="{prefixo}hint-{lado}-margin" x="0" y="0" width="{m}" height="{m}" fill="none"/>')
    svg = (f'<svg xmlns="http://www.w3.org/2000/svg" width="{S}" height="{S + 400}" viewBox="0 0 {S} {S + 400}">'
           f'<style id="current-color-scheme" type="text/css">{css}</style>' + "".join(el) + "".join(imgs) + "</svg>")
    caminho = os.path.join(BASE, nome)
    os.makedirs(os.path.dirname(caminho), exist_ok=True)
    open(caminho, "w").write(svg)


sh_menu = sombra(14, 18, 50, .25)
moldura("dialogs/background.svg", 14, .78, True, sh_menu)
moldura("widgets/background.svg", 14, .78, True, None)
moldura("widgets/tooltip.svg", 8, .86, True, sombra(8, 6, 16, .18))
moldura("widgets/panel-background.svg", 1, 0, False, None, margem=0)
moldura("solid/dialogs/background.svg", 14, 1, True, sh_menu)
moldura("solid/widgets/panel-background.svg", 1, 1, False, None)
moldura("opaque/dialogs/background.svg", 14, 1, True, sh_menu)
moldura("opaque/widgets/panel-background.svg", 1, 1, False, None)

json.dump({"KPlugin": {"Id": "athena", "Name": "Athena", "Description": "Vidro da Athena OS", "Authors": [{"Name": "Athena OS"}],
                       "License": "GPL-2.0+", "Version": "1.0"},
           "X-Plasma-API-Minimum-Version": "6.0"}, open(os.path.join(BASE, "metadata.json"), "w"), ensure_ascii=False, indent=1)
open(os.path.join(BASE, "plasmarc"), "w").write(
    "[ContrastEffect]\nenabled=true\ncontrast=1\nintensity=1\nsaturation=1.8\n\n[AdaptiveTransparency]\nenabled=false\n\n[BlurBehindEffect]\nenabled=true\n\n[Settings]\nFallbackTheme=default\n")
print("tema do Plasma gerado")
