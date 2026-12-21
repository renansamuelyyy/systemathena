#!/usr/bin/env python3
# Telas da partida da Athena OS (desenho "Athena OS · Instalador", pranchas 11, 12 e 13):
#  · menu ao ligar o PC (Athena ou Windows): tema do rEFInd, que o instalador grava na partição EFI
#  · destrancar o disco: tema do Plymouth (o pedido de senha do disco trancado com LUKS)
# uso: gerar_partida.py <raiz>   (grava em <raiz>/usr/share/athena/partida e <raiz>/usr/share/plymouth/themes/athena)
import os, sys, glob
from PIL import Image, ImageDraw, ImageFont, ImageFilter

AQUI = os.path.dirname(os.path.abspath(__file__))
RAIZ = sys.argv[1] if len(sys.argv) > 1 else "/tmp/partida"
REFIND = os.path.join(RAIZ, "usr/share/athena/partida")
PLY = os.path.join(RAIZ, "usr/share/plymouth/themes/athena")
os.makedirs(os.path.join(REFIND, "temas"), exist_ok=True)
os.makedirs(PLY, exist_ok=True)
K = 4   # desenha em 4× e reduz: bordas lisas

def fonte(peso, px):
    nomes = {400: "Inter-Regular", 500: "Inter-Medium", 600: "Inter-SemiBold", 650: "Inter-SemiBold", 700: "Inter-Bold"}
    for d in ("/usr/share/fonts/opentype/inter", "/usr/share/fonts/truetype/inter"):
        for ext in ("otf", "ttf"):
            f = os.path.join(d, f"{nomes[peso]}.{ext}")
            if os.path.exists(f): return ImageFont.truetype(f, px)
    return ImageFont.truetype(glob.glob("/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf")[0], px)

ESFERA = [[93.9,573.2,44.8],[903.3,372.9,44.8],[191.0,746.6,52.9],[892.0,573.2,59.1],[349.1,172.5,62.5],[370.6,846.7,67.1],[611.3,172.5,70.0],
          [775.3,746.6,70.4],[584.5,846.7,73.1],[206.1,385.1,75.9],[730.4,385.1,89.7],[325.2,597.6,95.0],[456.5,350.9,98.0],[587.4,597.6,101.4]]
def esfera(lado, cor=(255, 255, 255, 255)):
    im = Image.new("RGBA", (lado * K, lado * K), (0, 0, 0, 0)); d = ImageDraw.Draw(im); f = lado * K / 1024
    for x, y, r in ESFERA: d.ellipse([(x - r) * f, (y - r) * f, (x + r) * f, (y + r) * f], fill=cor)
    return im.resize((lado, lado), Image.LANCZOS)

def windows(lado):
    im = Image.new("RGBA", (lado * K, lado * K), (0, 0, 0, 0)); d = ImageDraw.Draw(im); f = lado * K / 20
    for pts in ([(3, 4.5), (9, 3.6), (9, 9.6), (3, 9.6)], [(10, 3.4), (17, 2.4), (17, 9.5), (10, 9.5)],
                [(3, 10.5), (9, 10.5), (9, 16.5), (3, 15.6)], [(10, 10.5), (17, 10.5), (17, 17.6), (10, 16.6)]):
        d.polygon([(x * f, y * f) for x, y in pts], fill=(255, 255, 255, 255))
    return im.resize((lado, lado), Image.LANCZOS)

def caixa(w, h, raio, fundo, borda=None, larg=1):
    im = Image.new("RGBA", (w * K, h * K), (0, 0, 0, 0)); d = ImageDraw.Draw(im)
    d.rounded_rectangle([0, 0, w * K - 1, h * K - 1], raio * K, fill=fundo)
    if borda: d.rounded_rectangle([larg * K / 2, larg * K / 2, w * K - 1 - larg * K / 2, h * K - 1 - larg * K / 2], raio * K, outline=borda, width=round(larg * K))
    return im.resize((w, h), Image.LANCZOS)

def texto_centro(im, y, t, f, cor):
    d = ImageDraw.Draw(im); w = d.textlength(t, font=f)
    d.text(((im.width - w) / 2, y), t, font=f, fill=cor)

fundo = Image.open(os.path.join(AQUI, "fundo.jpg")).convert("RGB").resize((1920, 1080), Image.LANCZOS)

# ── menu do rEFInd (prancha 11): fundo escurecido, cartões de vidro de 300×220, dica embaixo ──
# O rEFInd desenha cada ícone num quadrado (big_icon_size 256) e põe a "seleção" por trás do escolhido.
# Os cartões vão dentro do quadrado (256×188, a proporção do desenho); o nome e o disco vão desenhados no cartão.
banner = Image.blend(fundo, Image.new("RGB", fundo.size, (0, 0, 0)), 0.28).convert("RGBA")
texto_centro(banner, 1080 * 0.86, "←  →  para escolher   ·   Enter para abrir", fonte(500, 19), (255, 255, 255, 190))
banner.convert("RGB").save(os.path.join(REFIND, "temas/fundo.png"))

L, CW, CH = 256, 256, 188
def cartao(icone, nome, sel):
    im = Image.new("RGBA", (L, L), (0, 0, 0, 0))
    c = caixa(CW, CH, 19, (255, 255, 255, 56 if sel else 15), (255, 255, 255, 140 if sel else 26), 1.5 if sel else 1)
    im.alpha_composite(c, (0, (L - CH) // 2))
    ic = icone(72)
    im.alpha_composite(ic, ((L - 72) // 2, (L - CH) // 2 + 40))
    texto_centro(im, (L - CH) // 2 + 128, nome, fonte(650, 15), (255, 255, 255, 255))
    return im
# ícones pelo tipo de sistema (o rEFInd escolhe sozinho: os_linux/os_debian para a Athena, os_win8/os_win para o Windows)
for n in ("os_linux", "os_debian", "os_athena"):
    cartao(esfera, "Athena OS", False).save(os.path.join(REFIND, f"temas/{n}.png"))
for n in ("os_win8", "os_win"):
    cartao(windows, "Windows", False).save(os.path.join(REFIND, f"temas/{n}.png"))
# a seleção: o vidro mais claro com contorno, por trás do cartão escolhido
sel = Image.new("RGBA", (L, L), (0, 0, 0, 0))
sel.alpha_composite(caixa(CW, CH, 19, (255, 255, 255, 46), (255, 255, 255, 140), 1.5), (0, (L - CH) // 2))
sel.save(os.path.join(REFIND, "temas/selecao.png"))
caixa(64, 64, 32, (255, 255, 255, 60), (255, 255, 255, 140), 1.5).save(os.path.join(REFIND, "temas/selecao-peq.png"))
Image.new("RGBA", (64, 64), (0, 0, 0, 0)).save(os.path.join(REFIND, "temas/vazio.png"))
deslig = Image.new("RGBA", (48, 48), (0, 0, 0, 0))
deslig.alpha_composite(caixa(48, 48, 24, (255, 255, 255, 30), (255, 255, 255, 60), 1))
g = Image.new("RGBA", (48 * K, 48 * K), (0, 0, 0, 0)); dg = ImageDraw.Draw(g); f = 48 * K / 24
dg.arc([7.5 * f, 7.5 * f, 16.5 * f, 16.5 * f], 300, 240, fill=(255, 255, 255, 230), width=round(1.8 * f))
dg.line([(12 * f, 6 * f), (12 * f, 12 * f)], fill=(255, 255, 255, 230), width=round(1.8 * f))
deslig.alpha_composite(g.resize((48, 48), Image.LANCZOS))
deslig.save(os.path.join(REFIND, "temas/func_shutdown.png"))
with open(os.path.join(REFIND, "tema.conf"), "w") as f:
    f.write("# tema da Athena OS para o rEFInd (desenho do instalador, prancha 11)\n"
            "timeout 5\nhideui singleuser,hints,arrows,label,badges,editor,safemode\nshowtools shutdown\n"
            "icons_dir temas\nbanner temas/fundo.png\nbanner_scale fillscreen\n"
            "selection_big temas/selecao.png\nselection_small temas/selecao-peq.png\nbig_icon_size 256\nsmall_icon_size 48\n"
            "use_graphics_for linux,windows\nscanfor internal,manual\nfold_linux_kernels true\n"
            "dont_scan_dirs ESP:/EFI/BOOT,ESP:/EFI/athena\ndont_scan_files shim.efi,MokManager.efi,mmx64.efi,fbx64.efi,bootmgfw.efi,bootmgr.efi\n"
            "default_selection vmlinuz\n")

# ── Plymouth (pranchas 12 e 13): destrancar o disco ──
fundo.save(os.path.join(PLY, "fundo.png"))
esfera(78).save(os.path.join(PLY, "esfera.png"))
# campo de senha: 300×40, vidro, contorno (normal e de erro), e a bolinha da seta
caixa(300, 40, 20, (255, 255, 255, 46), (255, 255, 255, 71), 1).save(os.path.join(PLY, "campo.png"))
caixa(300, 40, 20, (255, 255, 255, 46), (255, 255, 255, 230), 1).save(os.path.join(PLY, "campo-erro.png"))
# a bolinha da seta: feita em 56 px (o Plymouth reduz para 28 × escala; em telas 2K/4K fica nítida) e a seta
# centrada na bolinha, numa grade de 28: haste de 9 a 19, ponta em 19 com abas de 4,5; pontas arredondadas
bola = caixa(56, 56, 28, (255, 255, 255, 230))
S = 4; seta = Image.new("RGBA", (56 * S, 56 * S), (0, 0, 0, 0)); ds = ImageDraw.Draw(seta); f = 56 * S / 28
cor = (28, 31, 38, 255); w = 2.2 * f
def traco(a, b):
    ds.line([a, b], fill=cor, width=round(w))
    for x, y in (a, b): ds.ellipse([x - w / 2, y - w / 2, x + w / 2, y + w / 2], fill=cor)
traco((9 * f, 14 * f), (19 * f, 14 * f))
traco((14.5 * f, 9.5 * f), (19 * f, 14 * f))
traco((19 * f, 14 * f), (14.5 * f, 18.5 * f))
seta = seta.resize((56, 56), Image.LANCZOS)
bola.alpha_composite(seta)
bola.save(os.path.join(PLY, "seta.png"))
ponto = caixa(10, 10, 5, (255, 255, 255, 255)); ponto.save(os.path.join(PLY, "ponto.png"))
cad = Image.new("RGBA", (14 * K, 14 * K), (0, 0, 0, 0)); dc = ImageDraw.Draw(cad); f = 14 * K / 20
dc.rounded_rectangle([5 * f, 9 * f, 15 * f, 16.5 * f], 1.6 * f, fill=(255, 255, 255, 191))
dc.arc([7 * f, 4 * f, 13 * f, 14 * f], 180, 360, fill=(255, 255, 255, 191), width=round(1.5 * f))
dc.line([(7 * f, 9 * f), (7 * f, 7 * f)], fill=(255, 255, 255, 191), width=round(1.5 * f))
dc.line([(13 * f, 9 * f), (13 * f, 7 * f)], fill=(255, 255, 255, 191), width=round(1.5 * f))
cad.resize((14, 14), Image.LANCZOS).save(os.path.join(PLY, "cadeado.png"))
# o modelo fica guardado (com @TRANCADO@, @DICA@, @RODAPE@); o athena.script vem com os textos do disco instalado
# (a ISO troca pelos do pendrive; o instalador gera de novo a partir do modelo, com o nome do disco)
modelo = open(os.path.join(AQUI, "athena.script")).read()
open(os.path.join(PLY, "athena.script.modelo"), "w").write(modelo)
open(os.path.join(PLY, "athena.script"), "w").write(modelo.replace("@TRANCADO@", "Disco trancado").replace(
    "@DICA@", "Digite a senha do disco para ligar a Athena").replace("@RODAPE@", "Esqueceu a senha? Digite o código de recuperação no lugar dela, com os tracinhos"))
with open(os.path.join(AQUI, "athena.plymouth")) as a, open(os.path.join(PLY, "athena.plymouth"), "w") as b: b.write(a.read())
print("partida ok:", REFIND, PLY)
