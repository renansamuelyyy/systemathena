import os, sys
from motor import Icone, lg, rg

# variante escura (como no modo escuro do sistema): os ícones de fundo claro ganham fundo grafite;
# o desenho de dentro é o mesmo. Saída com o sufixo -escuro.
ESCURO = os.environ.get("ATHENA_ESCURO") == "1"
def F(claro, escuro): return escuro if ESCURO else claro
def N(nome): return nome + "-escuro" if ESCURO else nome
FUNDO_ESCURO = ("#3A3A3D", "#141416")

def fundo(id_grad, brilho=(.28, .06, .8, .32)):
    cx, cy, r, op = brilho
    return (f'<rect width="1024" height="1024" fill="url(#{id_grad})"/>'
            f'<rect width="1024" height="1024" fill="url(#bloom)" opacity="{op/0.32:.2f}"/>')

BLOOM = rg("bloom", "#fff", "#fff", cx=.28, cy=.02, r=.8, extra='<stop offset="0" stop-color="#fff" stop-opacity=".1"/>').replace(
    '<stop offset="1" stop-color="#fff"/>', '<stop offset="1" stop-color="#fff" stop-opacity="0"/>')

TODOS = {}
def icone(f): TODOS[f.__name__] = f; return f

# ───────────────────────── Arquivos
@icone
def arquivos(nome="arquivos", a="#1FE3FF", b="#0047FF", tras=("#0030D6", "#0A6BFF"), vid="#9EE8FF", glifo=""):
    I = Icone(nome, fundo("bg"), lg("bg", a, b) + BLOOM + lg("tras", *tras) + lg("papel", "#FFFFFF", "#E6ECF5"))
    I.solido('<path d="M232 286 h176 a34 34 0 0 1 25 11 l46 52 h314 a48 48 0 0 1 48 48 v356 H184 V334 a48 48 0 0 1 48-48z" fill="url(#tras)"/>',
             sombra="#0A3290", sombra_op=.25)
    I.solido('<rect x="250" y="352" width="524" height="250" rx="24" fill="url(#papel)" transform="rotate(-4 512 480)"/>'
             '<rect x="262" y="372" width="512" height="240" rx="24" fill="#F7FBFF" transform="rotate(3 512 480)"/>',
             sombra="#0A3290", sombra_op=.22, sombra_y=8, sombra_b=12)
    I.vidro('<path d="M176 446 h672 a42 42 0 0 1 41.6 47.8 l-37.4 266 A50 50 0 0 1 802.7 803 H221.3 A50 50 0 0 1 171.8 759.8 l-37.4-266 A42 42 0 0 1 176 446z" fill="#fff"/>',
            tom=vid, corpo=.52, refr=16, clarear=.08, sombra="#06297A", sombra_op=.32, esp=6)
    if glifo:
        I.solido(glifo, sombra="#0A3290", sombra_op=.3, sombra_y=6, sombra_b=8)
    I.salvar()

@icone
def downloads():
    seta = ('<path d="M512 548 v150" stroke="#0050F0" stroke-width="54" stroke-linecap="round" fill="none"/>'
            '<path d="M446 640 l66 66 66-66" stroke="#0050F0" stroke-width="54" stroke-linecap="round" stroke-linejoin="round" fill="none"/>')
    I = Icone("downloads", fundo("bg"), lg("bg", "#24F2FF", "#006CFF") + BLOOM + lg("tras", "#0040D9", "#0A78FF")
              + lg("papel", "#FFFFFF", "#E6F2F8") + lg("seta", "#1E8FE0", "#0B5FB4"))
    I.solido('<path d="M232 286 h176 a34 34 0 0 1 25 11 l46 52 h314 a48 48 0 0 1 48 48 v356 H184 V334 a48 48 0 0 1 48-48z" fill="url(#tras)"/>',
             sombra="#06406E", sombra_op=.25)
    I.solido('<rect x="262" y="366" width="500" height="240" rx="24" fill="url(#papel)" transform="rotate(-3 512 480)"/>',
             sombra="#06406E", sombra_op=.2, sombra_y=8, sombra_b=12)
    I.vidro('<path d="M176 446 h672 a42 42 0 0 1 41.6 47.8 l-37.4 266 A50 50 0 0 1 802.7 803 H221.3 A50 50 0 0 1 171.8 759.8 l-37.4-266 A42 42 0 0 1 176 446z" fill="#fff"/>',
            tom="#C2E6FF", corpo=.52, refr=16, clarear=.08, sombra="#043E6E", sombra_op=.32, esp=6)
    I.solido(seta, sombra="#FFFFFF", sombra_op=.6, sombra_y=4, sombra_b=6)
    I.salvar()

# ───────────────────────── Música
@icone
def musica():
    sulcos = "".join(f'<circle cx="660" cy="380" r="{r}" fill="none" stroke="#fff" stroke-opacity="{.035 + (i % 3) * .015:.3f}" stroke-width="2"/>'
                     for i, r in enumerate(range(104, 222, 8)))
    defs = (lg("bg", "#FF3D8B", "#FF0A2E", 0, 0, 1, 1) + BLOOM
            + rg("disco", "#2B2338", "#0C0A12", cx=.42, cy=.36, r=.7)
            + lg("selo", "#FF3D6E", "#E0002A", 0, 0, 1, 1)
            + lg("refl", "#fff", "#fff", 0, 0, 1, 1, '<stop offset="0" stop-color="#fff" stop-opacity="0"/><stop offset=".5" stop-color="#fff" stop-opacity=".22"/><stop offset="1" stop-color="#fff" stop-opacity="0"/>'))
    I = Icone("musica", fundo("bg"), defs)
    I.solido(f'''<circle cx="660" cy="380" r="226" fill="url(#disco)"/>{sulcos}
<path d="M660 380 L820 220 A226 226 0 0 1 878 300z" fill="#fff" opacity=".10"/>
<path d="M660 380 L500 540 A226 226 0 0 1 442 460z" fill="#fff" opacity=".07"/>
<circle cx="660" cy="380" r="86" fill="url(#selo)"/><circle cx="660" cy="380" r="86" fill="none" stroke="#fff" stroke-opacity=".25" stroke-width="3"/>
<circle cx="660" cy="380" r="13" fill="#1A1422"/>
<circle cx="660" cy="380" r="226" fill="none" stroke="#fff" stroke-opacity=".14" stroke-width="3"/>''',
             sombra="#7A0014", sombra_op=.4, sombra_y=22, sombra_b=26)
    nota = ('<ellipse cx="330" cy="716" rx="124" ry="96" transform="rotate(-24 330 716)" fill="#fff"/>'
            '<rect x="386" y="250" width="66" height="476" rx="22" fill="#fff"/>'
            '<path d="M386 276 C386 254 402 242 424 246 C452 252 452 300 500 336 C560 382 600 430 596 512 C594 548 584 572 572 590 C580 510 548 462 496 430 C478 418 462 408 452 402 L386 396 Z" fill="#fff"/>')
    I.vidro(nota, tom="#FFF0F3", corpo=.5, refr=22, clarear=.22, sombra="#7A0014", sombra_op=.34, esp=6)
    I.salvar()

# ───────────────────────── Fotos
@icone
def fotos():
    I = Icone(N("fotos"), '<rect width="1024" height="1024" fill="url(#bg)"/>', lg("bg", *F(("#FFFFFF", "#E9ECF3"), FUNDO_ESCURO)))
    cores = [("#FF1F3D", "#A3001A"), ("#FF8A00", "#9A4A00"), ("#FFD600", "#8F7000"), ("#00E05A", "#007A2E"), ("#0A6CFF", "#00308A"), ("#B620FF", "#5E0090")]
    for n, (tom, somb) in enumerate(cores):
        a = math.radians(-90 + n * 60); cx = 512 + 214 * math.cos(a); cy = 512 + 214 * math.sin(a)
        I.vidro(f'<circle cx="{cx:.1f}" cy="{cy:.1f}" r="184" fill="#fff"/>', tom=tom, corpo=.9, refr=12, clarear=0, satur=1.4,
                sombra=somb, sombra_op=.22, sombra_y=18, sombra_b=24, esp=6, brilho_int=.6)
    I.salvar()

# ───────────────────────── Terminal
@icone
def terminal():
    defs = lg("bg", "#3A3A3C", "#000000") + rg("halo", "#FFFFFF", "#FFFFFF", cx=.32, cy=.62, r=.55,
              extra='<stop offset="0" stop-color="#FFFFFF" stop-opacity=".14"/>').replace('<stop offset="1" stop-color="#FFFFFF"/>', '<stop offset="1" stop-color="#FFFFFF" stop-opacity="0"/>')
    linhas = "".join(f'<rect x="0" y="{y}" width="1024" height="2" fill="#fff" opacity=".025"/>' for y in range(0, 1024, 12))
    I = Icone("terminal", f'<rect width="1024" height="1024" fill="url(#bg)"/><rect width="1024" height="1024" fill="url(#halo)"/>{linhas}', defs)
    I.solido('<g filter="url(#nevoa2)" opacity=".55"><path d="M292 372 L438 512 L292 652" stroke="#E5E5EA" stroke-width="100" stroke-linecap="round" stroke-linejoin="round" fill="none"/>'
             '<rect x="484" y="594" width="256" height="96" rx="48" fill="#E5E5EA"/></g>', None)
    # o brilho acima vira halo: o vidro por cima refrata essa luz verde
    I.vidro('<path d="M292 372 L438 512 L292 652" stroke="#fff" stroke-width="80" stroke-linecap="round" stroke-linejoin="round" fill="none"/>'
            '<rect x="494" y="604" width="236" height="76" rx="38" fill="#fff"/>',
            tom="#F2F2F7", corpo=.55, refr=10, clarear=.12, sombra="#000000", sombra_op=.5, esp=5)
    I.salvar()

import math
def engr(cx, cy, r1, r2, n):
    pts = []; N = n * 4
    for i in range(N):
        a = 2 * math.pi * i / N - math.pi / 2 + math.pi / N
        r = r2 if i % 4 in (1, 2) else r1
        pts.append((cx + r * math.cos(a), cy + r * math.sin(a)))
    return "M" + " L".join(f"{x:.1f} {y:.1f}" for x, y in pts) + "Z"

def sem_fim(id, cor):
    return f'<linearGradient id="{id}"><stop offset="0" stop-color="{cor}"/></linearGradient>'

# ───────────────────────── Navegador
@icone
def navegador():
    defs = (lg("bg", *F(("#FFFFFF", "#E5E8EE"), FUNDO_ESCURO)) + BLOOM
            + rg("esf", "#4FF0FF", "#0030D0", cx=.36, cy=.3, r=.78, extra='<stop offset=".5" stop-color="#0A6CFF"/>')
            + '<clipPath id="bola"><circle cx="512" cy="520" r="250"/></clipPath>')
    I = Icone(N("navegador"), fundo("bg"), defs)
    # metade de trás da órbita
    I.solido('<ellipse cx="512" cy="520" rx="370" ry="118" transform="rotate(-22 512 520)" fill="none" stroke="#007AFF" stroke-opacity=".3" stroke-width="26"/>')
    continentes = ('<g clip-path="url(#bola)" fill="#E3F4FF" opacity=".5">'
                   '<path d="M300 380 c40-60 140-80 190-40 s10 80-40 100 -30 70-90 60 -100-60-60-120z"/>'
                   '<path d="M560 300 c70-30 170 0 200 60 s-30 70-80 60 -60 50-120 26 -60-120 0-146z"/>'
                   '<path d="M520 560 c60-14 126 30 136 100 s-46 120-100 112 -66-90-66-130 -14-74 30-82z"/>'
                   '<path d="M286 600 c34-24 92 0 100 46 s-34 66-66 56 -60-80-34-102z"/></g>')
    I.solido(f'<circle cx="512" cy="520" r="250" fill="url(#esf)"/>{continentes}', sombra="#0B3D91", sombra_op=.3, sombra_y=24, sombra_b=28)
    I.vidro('<circle cx="512" cy="520" r="250" fill="#fff"/>', tom="#E6F8FF", corpo=.1, refr=5, clarear=.08, sombra="#04206E", sombra_op=0, esp=9, brilho_int=1)
    mer = ('<g clip-path="url(#bola)" fill="none" stroke="#fff" stroke-opacity=".42" stroke-width="5">'
           '<ellipse cx="512" cy="520" rx="110" ry="250"/><ellipse cx="512" cy="520" rx="200" ry="250"/><path d="M512 270 V770"/>'
           '<path d="M262 520 H762"/><path d="M290 410 Q512 450 734 410"/><path d="M290 630 Q512 590 734 630"/></g>'
           '<ellipse cx="430" cy="400" rx="110" ry="58" transform="rotate(-32 430 400)" fill="#fff" opacity=".35" filter="url(#nevoa2)"/>')
    I.solido(mer)
    # frente da órbita, em vidro
    I.vidro('<path d="M150 668 A370 118 -22 0 0 870 372" transform="rotate(0)" fill="none" stroke="#fff" stroke-width="30" stroke-linecap="round"/>',
            tom="#2F95FF", corpo=.85, refr=8, clarear=0, sombra="#0B3D91", sombra_op=.3, sombra_y=10, sombra_b=12, esp=4)
    I.salvar()

# ───────────────────────── Vídeos
@icone
def videos():
    defs = lg("bg", "#3A3A3C", "#000000", 0, 0, .6, 1) + BLOOM
    luzes = ('<g filter="url(#nevoa)"><circle cx="380" cy="420" r="170" fill="#FF0A54" opacity=".95"/>'
             '<circle cx="660" cy="610" r="190" fill="#0066FF"/><circle cx="640" cy="380" r="120" fill="#C21FFF"/></g>')
    I = Icone("videos", fundo("bg") + luzes, defs)
    I.vidro('<rect x="196" y="292" width="632" height="440" rx="70" fill="#fff"/>', tom="#F4F2FF", corpo=.2, refr=34, clarear=.12,
            sombra="#000000", sombra_op=.5, sombra_y=24, sombra_b=28, esp=7)
    I.solido('<path d="M452 418 c0-26 28-42 51-29 l154 94 c22 13 22 45 0 58 l-154 94 c-23 13-51-3-51-29z" fill="url(#play)"/>',
             sombra="#1A1A40", sombra_op=.45, sombra_y=10, sombra_b=14)
    I.defs.append(lg("play", "#FFFFFF", "#E6E4FF"))
    I.salvar()

# ───────────────────────── Calendário
@icone
def calendario():
    defs = lg("bg", *F(("#FFFFFF", "#ECEEF3"), FUNDO_ESCURO)) + lg("num", *F(("#2C2C2E", "#1C1C1E"), ("#FFFFFF", "#DCDCE0")))
    I = Icone(N("calendario"), '<rect width="1024" height="1024" fill="url(#bg)"/>', defs)
    I.solido(f'<text x="512" y="318" text-anchor="middle" font-family="Inter Display" font-weight="600" font-size="128" letter-spacing="10" fill="{F('#FF1F2E', '#FF453A')}">DOM</text>'
             '<text x="512" y="806" text-anchor="middle" font-family="Inter Display" font-weight="400" font-size="500" letter-spacing="-26" fill="url(#num)">29</text>',
             sombra=F("#3A3F50", "#000"), sombra_op=F(.12, .35), sombra_y=6, sombra_b=8)
    I.salvar()

# ───────────────────────── Notas
@icone
def notas():
    defs = lg("bg", *F(("#FFFFFF", "#EEF0F5"), ("#323234", "#1A1A1C"))) + lg("capa", "#FFE600", "#FFB300")
    linhas = "".join(f'<rect x="150" y="{y}" width="724" height="6" rx="3" fill="{F('#D1D1D6', '#4A4A4E')}" opacity=".9"/>' for y in (446, 546, 646, 746))
    I = Icone(N("notas"), f'<rect width="1024" height="1024" fill="url(#bg)"/>{linhas}', defs)
    I.solido('<rect x="0" y="0" width="1024" height="296" fill="url(#capa)"/>'
             + "".join(f'<circle cx="{x}" cy="296" r="14" fill="#FFFFFF" opacity=".9"/>' for x in range(170, 900, 76)),
             sombra="#8A6A00", sombra_op=.22, sombra_y=8, sombra_b=14)
    I.solido(f'<path d="M214 596 c34-50 62 10 92-10 s30-60 64-56 26 52 58 46 34-58 70-58 30 40 60 30" stroke="{F('#3A3A3C', '#E5E5EA')}" stroke-width="15" fill="none" stroke-linecap="round" stroke-linejoin="round"/>')
    T = 'translate(560 610) rotate(135) scale(1.16) translate(-600 -600)'
    lapis = (f'<g transform="{T}">'
             '<rect x="530" y="540" width="400" height="120" rx="34" fill="#fff"/>'
             '<path d="M546 545 L420 600 L546 655 Z" fill="#fff" stroke="#fff" stroke-width="20" stroke-linejoin="round"/></g>')
    I.vidro(lapis, tom="#FFF1B8", corpo=.5, refr=10, clarear=.08, sombra="#6B5200", sombra_op=.3, esp=5)
    I.solido(f'<g transform="{T}"><path d="M448 588 L414 600 L448 612 Z" fill="#3A3A3C"/>'
             '<rect x="852" y="540" width="78" height="120" rx="34" fill="#FF8FA3" opacity=".75"/>'
             '<rect x="830" y="540" width="20" height="120" fill="#fff" opacity=".7"/></g>')
    I.salvar()

# ───────────────────────── Calculadora
@icone
def calculadora():
    defs = lg("bg", "#48484A", "#1C1C1E") + lg("op", "#FFB800", "#FF7000")
    I = Icone("calculadora", '<rect width="1024" height="1024" fill="url(#bg)"/>', defs)
    I.solido('<text x="834" y="320" text-anchor="end" font-family="Inter Display" font-weight="300" font-size="168" letter-spacing="-4" fill="#F4F6FA">1.024</text>')
    X = [196, 362, 528, 694]; Y = [400, 566, 732]; T = 140
    teclas = "".join(f'<rect x="{x}" y="{y}" width="{T}" height="{T}" rx="46" fill="#fff"/>' for x in X[:3] for y in Y)
    I.vidro(teclas, tom="#D1D1D6", corpo=.2, refr=10, clarear=.14, sombra="#000", sombra_op=.45, sombra_y=10, sombra_b=12, esp=5, brilho_int=.6)
    I.solido("".join(f'<rect x="{X[3]}" y="{y}" width="{T}" height="{T}" rx="46" fill="url(#op)"/>' for y in Y), sombra="#000", sombra_op=.4, sombra_y=10, sombra_b=12)
    I.vidro("".join(f'<rect x="{X[3]}" y="{y}" width="{T}" height="{T}" rx="46" fill="#fff"/>' for y in Y), tom="#FFE3B8", corpo=.12, refr=4, clarear=.05,
            sombra="#000", sombra_op=0, esp=5, brilho_int=.8)
    s = '#fff'; cx = X[3] + 70
    I.solido(f'<g stroke="{s}" stroke-width="19" stroke-linecap="round"><path d="M{cx-30} 470 h60 M{cx} 440 v60"/><path d="M{cx-30} 636 h60"/>'
             f'<path d="M{cx-30} 788 h60 M{cx-30} 816 h60"/></g>')
    I.salvar()

# ───────────────────────── Loja — varetas de vidro que se cruzam (o método da Apple, desenho nosso)
def vareta(x1, y1, x2, y2, w):
    return f'<path d="M{x1} {y1} L{x2} {y2}" stroke="#fff" stroke-width="{w}" stroke-linecap="round" fill="none"/>'
@icone
def loja():
    defs = lg("bg", "#00E8FF", "#0038FF", 0, 0, .55, 1, '<stop offset=".5" stop-color="#0084FF"/>') + BLOOM
    I = Icone("loja", fundo("bg") + '<g filter="url(#nevoa)"><circle cx="512" cy="560" r="230" fill="#FFFFFF" opacity=".18"/></g>', defs)
    kw = dict(tom="#EEF8FF", corpo=.5, refr=12, clarear=.2, sombra="#0A3FA8", sombra_op=.32, sombra_y=14, sombra_b=16, esp=5)
    # sacola desenhada só com varetas: alça, dois lados que abrem para cima, fundo
    I.vidro('<path d="M418 404 V356 a94 94 0 0 1 188 0 V404" stroke="#fff" stroke-width="54" stroke-linecap="round" fill="none"/>', **kw)
    I.vidro(vareta(268, 430, 318, 772, 88), **kw)
    I.vidro(vareta(756, 430, 706, 772, 88), **kw)
    I.vidro(vareta(318, 772, 706, 772, 88), **kw)
    I.vidro(vareta(268, 430, 756, 430, 88), **kw)
    I.salvar()

@icone
def loja_b():
    defs = lg("bg", "#00E8FF", "#0038FF", 0, 0, .55, 1, '<stop offset=".5" stop-color="#0084FF"/>') + BLOOM
    I = Icone("loja_b", fundo("bg") + '<g filter="url(#nevoa)"><circle cx="512" cy="540" r="230" fill="#FFFFFF" opacity=".18"/></g>', defs)
    kw = dict(tom="#EEF8FF", corpo=.5, refr=12, clarear=.2, sombra="#0A3FA8", sombra_op=.32, sombra_y=14, sombra_b=16, esp=5)
    for ang in (90, 30, -30):
        a = math.radians(ang); dx, dy = 290 * math.cos(a), 290 * math.sin(a)
        I.vidro(vareta(round(512 - dx), round(512 - dy), round(512 + dx), round(512 + dy), 104), **kw)
    I.salvar()

@icone
def loja_c():
    """Sacola de vidro maciça + alça de vareta + um brilho de quatro pontas em relevo."""
    defs = lg("bg", "#00E8FF", "#0038FF", 0, 0, .55, 1, '<stop offset=".5" stop-color="#0084FF"/>') + BLOOM
    I = Icone("loja_c", fundo("bg"), defs)
    kw = dict(tom="#EEF8FF", corpo=.55, refr=14, clarear=.2, sombra="#0A3FA8", sombra_op=.34, sombra_y=16, sombra_b=18, esp=6)
    I.vidro('<path d="M404 420 V350 a108 108 0 0 1 216 0 V420" stroke="#fff" stroke-width="56" stroke-linecap="round" fill="none"/>', **kw)
    I.vidro('<path d="M286 392 h452 a40 40 0 0 1 39.8 36 l32 336 A52 52 0 0 1 758 820 H266 a52 52 0 0 1-51.8-56 l32-336 A40 40 0 0 1 286 392z" fill="#fff"/>', **kw)
    I.vidro('<path d="M512 488 c12 84 46 118 130 130 c-84 12-118 46-130 130 c-12-84-46-118-130-130 c84-12 118-46 130-130z" fill="#fff"/>',
            tom="#FFFFFF", corpo=.85, refr=6, clarear=.1, sombra="#0A54D8", sombra_op=.45, sombra_y=8, sombra_b=10, esp=4)
    I.salvar()

# ───────────────────────── Monitor
@icone
def monitor():
    defs = lg("bg", "#3A3A3C", "#000000") + lg("linha", "#5CF5C8", "#36C7FF", 0, 0, 1, 0)
    I = Icone("monitor", '<rect width="1024" height="1024" fill="url(#bg)"/>'
              + "".join(f'<rect x="150" y="{y}" width="724" height="2" fill="#fff" opacity=".06"/>' for y in (300, 420, 540, 660, 780)), defs)
    barras = [(226, 650, "#00F060"), (369, 560, "#3DFF8A"), (512, 680, "#00F060"), (655, 520, "#3DFF8A"), (798, 610, "#00F060")]
    I.solido('<g filter="url(#nevoa2)">' + "".join(f'<rect x="{x-46}" y="{y}" width="92" height="{820-y}" rx="30" fill="{c}" opacity=".85"/>' for x, y, c in barras) + '</g>')
    I.vidro("".join(f'<rect x="{x-46}" y="{y}" width="92" height="{820-y}" rx="30" fill="#fff"/>' for x, y, c in barras),
            tom="#D9FBE3", corpo=.18, refr=10, clarear=.1, sombra="#000", sombra_op=.4, esp=5)
    I.solido('<path d="M170 400 L330 400 L390 300 L460 470 L530 230 L600 430 L660 360 L854 360" stroke="#fff" stroke-width="18" fill="none" stroke-linejoin="round" stroke-linecap="round"/>'
             '<circle cx="530" cy="230" r="20" fill="#fff"/>', sombra="#00FF66", sombra_op=.9, sombra_y=0, sombra_b=14)
    I.salvar()

# ───────────────────────── Configurações
@icone
def configuracoes():
    defs = (lg("bg", *F(("#F2F4F7", "#B7BFCB"), FUNDO_ESCURO)) + lg("metal", "#FAFBFC", "#8C95A3", 0, 0, .3, 1, '<stop offset=".5" stop-color="#D3D8E0"/>')
            + lg("chanfro", "#7A8494", "#F5F7FA") + '<clipPath id="eng"><path d="' + engr(512, 512, 300, 372, 12) + '"/></clipPath>')
    escovado = '<g clip-path="url(#eng)" fill="none" stroke="#fff" stroke-width="2">' + "".join(
        f'<circle cx="512" cy="512" r="{r}" stroke-opacity="{.06 + (r % 7) * .012:.3f}"/>' for r in range(190, 372, 5)) + '</g>'
    I = Icone(N("configuracoes"), '<rect width="1024" height="1024" fill="url(#bg)"/>', defs)
    I.solido(f'<path d="{engr(512, 512, 300, 372, 12)} M512 334 a178 178 0 1 0 0.1 0z" fill="url(#metal)" fill-rule="evenodd" stroke="url(#metal)" stroke-width="18" stroke-linejoin="round"/>{escovado}'
             '<circle cx="512" cy="512" r="178" fill="none" stroke="url(#chanfro)" stroke-width="14"/>', sombra="#2A3040", sombra_op=.35, sombra_y=22, sombra_b=24)
    I.solido('<g filter="url(#nevoa2)"><circle cx="512" cy="512" r="120" fill="#0A6CFF" opacity=".35"/></g>')
    I.vidro('<circle cx="512" cy="512" r="150" fill="#fff"/>', tom="#EEF2FA", corpo=.3, refr=14, clarear=.1, sombra="#2A3040", sombra_op=.3, esp=7)
    I.solido('<circle cx="512" cy="512" r="46" fill="url(#metal)"/><circle cx="512" cy="512" r="46" fill="none" stroke="#fff" stroke-opacity=".7" stroke-width="3"/>'
             '<circle cx="512" cy="512" r="16" fill="#5E6878"/>', sombra="#2A3040", sombra_op=.35, sombra_y=6, sombra_b=8)
    I.salvar()

# ───────────────────────── Lixeira
@icone
def lixeira():
    defs = lg("bg", *F(("#F5F7FA", "#C3CAD6"), FUNDO_ESCURO)) + lg("tampa", "#FFFFFF", "#C9D0DC") + lg("papel", "#FFFFFF", "#AAB5C8")
    I = Icone(N("lixeira"), '<rect width="1024" height="1024" fill="url(#bg)"/>', defs)
    import random
    def bola(cx, cy, r, sem):
        rnd = random.Random(sem); n = 9
        pts = [(cx + r * (0.86 + rnd.random() * .2) * math.cos(2 * math.pi * k / n + sem), cy + r * (0.86 + rnd.random() * .2) * math.sin(2 * math.pi * k / n + sem)) for k in range(n)]
        c = (cx - r * .12 + rnd.random() * r * .24, cy - r * .12 + rnd.random() * r * .24)
        out = ""
        for k in range(n):
            a, b = pts[k], pts[(k + 1) % n]
            ang = math.atan2((a[1] + b[1]) / 2 - cy, (a[0] + b[0]) / 2 - cx)
            luz = .5 + .5 * math.cos(ang - math.radians(-120))
            v = int(170 + 85 * luz - rnd.random() * 18)
            out += f'<path d="M{c[0]:.1f} {c[1]:.1f} L{a[0]:.1f} {a[1]:.1f} L{b[0]:.1f} {b[1]:.1f}Z" fill="rgb({v-6},{v-2},{min(255,v+6)})" stroke="rgb({v-6},{v-2},{min(255,v+6)})" stroke-width="1.5" stroke-linejoin="round"/>'
        return out
    I.solido(bola(536, 598, 64, 3) + bola(430, 690, 86, 1) + bola(594, 704, 76, 2), sombra="#3A4256", sombra_op=.25, sombra_y=8, sombra_b=10)
    I.vidro('<path d="M288 352 h448 l-34 430 a56 56 0 0 1-55.8 51.6 H377.8 a56 56 0 0 1-55.8-51.6z" fill="#fff"/>',
            tom="#EEF3FA", corpo=.16, refr=3, clarear=.1, sombra="#3A4256", sombra_op=.28, esp=7)
    I.solido('<g stroke="#fff" stroke-opacity=".75" stroke-width="10" stroke-linecap="round"><path d="M420 420 l12 330 M512 420 v330 M604 420 l-12 330"/></g>'
             '<g stroke="#8F99AA" stroke-opacity=".22" stroke-width="10" stroke-linecap="round"><path d="M424 432 l12 330 M516 432 v330 M608 432 l-12 330"/></g>')
    I.solido('<rect x="252" y="288" width="520" height="78" rx="39" fill="url(#tampa)"/><rect x="440" y="238" width="144" height="64" rx="28" fill="none" stroke="url(#tampa)" stroke-width="26"/>'
             '<rect x="268" y="296" width="488" height="18" rx="9" fill="#fff" opacity=".9"/>', sombra="#3A4256", sombra_op=.3, sombra_y=12, sombra_b=14)
    I.salvar()

ESCUROS = ["fotos", "navegador", "calendario", "notas", "configuracoes", "lixeira"]

if __name__ == "__main__":
    for n in (sys.argv[1:] or (ESCUROS if ESCURO else TODOS)):
        TODOS[n]()
