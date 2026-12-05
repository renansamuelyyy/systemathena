"""Motor de ícones 3ª geração — camadas de vidro com refração real.

Cada ícone é uma pilha de camadas. Uma camada de vidro desfoca e clareia
tudo o que foi desenhado antes dela (refração), recebe corpo leitoso,
aresta de luz dupla (cima-esquerda forte, baixo-direita suave) e uma
sombra colorida no tom do fundo.
"""
import math, os
OUT = "/tmp/ic3/svg"; os.makedirs(OUT, exist_ok=True)

def squircle(n=5.0, s=1024, m=0, pts=320):
    a = (s - 2 * m) / 2; c = s / 2; P = []
    for i in range(pts):
        t = 2 * math.pi * i / pts; ct, st = math.cos(t), math.sin(t)
        P.append((c + a * math.copysign(abs(ct) ** (2 / n), ct), c + a * math.copysign(abs(st) ** (2 / n), st)))
    return "M" + " L".join(f"{x:.1f} {y:.1f}" for x, y in P) + "Z"
SQ = squircle()

def lg(id, a, b, x1=0, y1=0, x2=0, y2=1, extra=""):
    return (f'<linearGradient id="{id}" x1="{x1}" y1="{y1}" x2="{x2}" y2="{y2}">'
            f'<stop offset="0" stop-color="{a}"/>{extra}<stop offset="1" stop-color="{b}"/></linearGradient>')

def rg(id, a, b, cx=.5, cy=.5, r=.5, extra="", fx=None, fy=None):
    f = f' fx="{fx}" fy="{fy}"' if fx is not None else ""
    return (f'<radialGradient id="{id}" cx="{cx}" cy="{cy}" r="{r}"{f}>'
            f'<stop offset="0" stop-color="{a}"/>{extra}<stop offset="1" stop-color="{b}"/></radialGradient>')

AR = '''<filter id="arESP" x="-15%" y="-15%" width="130%" height="130%" color-interpolation-filters="sRGB">
 <feGaussianBlur in="SourceAlpha" stdDeviation="ESP" result="b"/>
 <feSpecularLighting in="b" surfaceScale="6" specularConstant="1.15" specularExponent="20" lighting-color="#fff" result="s1"><feDistantLight azimuth="235" elevation="28"/></feSpecularLighting>
 <feSpecularLighting in="b" surfaceScale="6" specularConstant=".7" specularExponent="20" lighting-color="#fff" result="s2"><feDistantLight azimuth="55" elevation="28"/></feSpecularLighting>
 <feComposite in="s1" in2="s2" operator="arithmetic" k2="1" k3="1" result="s"/>
 <feComposite in="s" in2="SourceAlpha" operator="in" result="si"/>
 <feMorphology in="SourceAlpha" operator="erode" radius="2.5" result="er"/>
 <feComposite in="SourceAlpha" in2="er" operator="out" result="anel"/>
 <feFlood flood-color="#fff" flood-opacity=".26"/><feComposite in2="anel" operator="in" result="anelc"/>
 <feOffset in="SourceAlpha" dy="5" result="desce"/><feComposite in="SourceAlpha" in2="desce" operator="out" result="topo"/>
 <feGaussianBlur in="topo" stdDeviation=".8" result="topoB"/>
 <feFlood flood-color="#fff" flood-opacity=".85"/><feComposite in2="topoB" operator="in" result="topoC"/>
 <feOffset in="SourceAlpha" dy="-4" result="sobe"/><feComposite in="SourceAlpha" in2="sobe" operator="out" result="base"/>
 <feGaussianBlur in="base" stdDeviation="1" result="baseB"/>
 <feFlood flood-color="#fff" flood-opacity=".35"/><feComposite in2="baseB" operator="in" result="baseC"/>
 <feMerge><feMergeNode in="anelc"/><feMergeNode in="baseC"/><feMergeNode in="si"/><feMergeNode in="topoC"/></feMerge>
</filter>'''
BASE = f'''
<clipPath id="sq"><path d="{SQ}"/></clipPath>

<filter id="brilhoInt" x="-10%" y="-10%" width="120%" height="120%" color-interpolation-filters="sRGB">
 <feOffset in="SourceAlpha" dy="-22" result="o"/><feGaussianBlur in="o" stdDeviation="16" result="ob"/>
 <feComposite in="SourceAlpha" in2="ob" operator="out" result="banda"/>
 <feFlood flood-color="#fff" flood-opacity=".5"/><feComposite in2="banda" operator="in"/>
</filter>
<filter id="viva" x="0" y="0" width="100%" height="100%" color-interpolation-filters="sRGB"><feColorMatrix type="saturate" values="1.08"/></filter>
<filter id="grao" x="0" y="0" width="100%" height="100%"><feTurbulence type="fractalNoise" baseFrequency=".9" numOctaves="2" seed="11" stitchTiles="stitch"/><feColorMatrix values="0 0 0 0 .5  0 0 0 0 .5  0 0 0 0 .5  0 0 0 .6 0"/></filter>
<filter id="nevoa" x="-50%" y="-50%" width="200%" height="200%"><feGaussianBlur stdDeviation="40"/></filter>
<filter id="nevoa2" x="-50%" y="-50%" width="200%" height="200%"><feGaussianBlur stdDeviation="14"/></filter>
<filter id="arIcone" x="0" y="0" width="100%" height="100%" color-interpolation-filters="sRGB">
 <feGaussianBlur in="SourceAlpha" stdDeviation="7" result="b"/>
 <feSpecularLighting in="b" surfaceScale="5" specularConstant=".9" specularExponent="16" lighting-color="#fff" result="s1"><feDistantLight azimuth="250" elevation="25"/></feSpecularLighting>
 <feSpecularLighting in="b" surfaceScale="5" specularConstant=".45" specularExponent="16" lighting-color="#fff" result="s2"><feDistantLight azimuth="70" elevation="25"/></feSpecularLighting>
 <feComposite in="s1" in2="s2" operator="arithmetic" k2="1" k3="1" result="s"/>
 <feComposite in="s" in2="SourceAlpha" operator="in"/>
</filter>
<linearGradient id="vt" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="#fff" stop-opacity="1"/><stop offset="1" stop-color="#fff" stop-opacity=".55"/></linearGradient>
<linearGradient id="brilhoTopo" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="#fff" stop-opacity=".2"/><stop offset=".45" stop-color="#fff" stop-opacity="0"/></linearGradient>
<linearGradient id="sombraBase" x1="0" y1="0" x2="0" y2="1"><stop offset=".6" stop-color="#000" stop-opacity="0"/><stop offset="1" stop-color="#000" stop-opacity=".12"/></linearGradient>
'''

class Icone:
    def __init__(s, nome, fundo, defs=""):
        s.nome = nome; s.defs = [defs]; s.camadas = [fundo]; s.k = 0

    def solido(s, svg, sombra=None, sombra_op=.28, sombra_y=14, sombra_b=16):
        """Camada opaca. sombra=cor da sombra projetada (opcional)."""
        s.k += 1; k = s.k
        if sombra:
            s.defs.append(f'<g id="S{k}">{svg}</g>')
            s.defs.append(f'<filter id="ss{k}" x="-30%" y="-30%" width="160%" height="170%" color-interpolation-filters="sRGB">'
                          f'<feGaussianBlur in="SourceAlpha" stdDeviation="{sombra_b}"/><feOffset dy="{sombra_y}" result="o"/>'
                          f'<feFlood flood-color="{sombra}" flood-opacity="{sombra_op}"/><feComposite in2="o" operator="in" result="a"/>'
                          f'<feGaussianBlur in="SourceAlpha" stdDeviation="3"/><feOffset dy="3" result="o2"/>'
                          f'<feFlood flood-color="{sombra}" flood-opacity="{sombra_op*.6}"/><feComposite in2="o2" operator="in" result="b"/>'
                          f'<feMerge><feMergeNode in="a"/><feMergeNode in="b"/></feMerge></filter>')
            s.camadas.append(f'<use href="#S{k}" filter="url(#ss{k})"/><use href="#S{k}"/>')
        else:
            s.camadas.append(svg)

    def vidro(s, forma, tom="#fff", corpo=.38, refr=24, clarear=.18, satur=1.35,
              sombra="#000", sombra_op=.3, sombra_y=18, sombra_b=20, aresta=1, esp=5,
              brilho_int=.9, tom_op=None, extra=""):
        """forma: SVG desenhado em branco (fill/stroke #fff).
        tom: cor do corpo do vidro; corpo: opacidade do corpo leitoso."""
        s.k += 1; k = s.k
        s.defs.append(f'<g id="F{k}">{forma}</g>')
        s.defs.append(f'<mask id="M{k}" maskUnits="userSpaceOnUse" x="0" y="0" width="1024" height="1024"><use href="#F{k}"/></mask>')
        s.defs.append(f'<filter id="rf{k}" filterUnits="userSpaceOnUse" x="0" y="0" width="1024" height="1024" color-interpolation-filters="sRGB">'
                      f'<feGaussianBlur stdDeviation="{refr}" edgeMode="duplicate"/>'
                      f'<feColorMatrix type="saturate" values="{satur}"/>'
                      f'<feComponentTransfer><feFuncR type="linear" slope="{1-clarear}" intercept="{clarear}"/>'
                      f'<feFuncG type="linear" slope="{1-clarear}" intercept="{clarear}"/>'
                      f'<feFuncB type="linear" slope="{1-clarear}" intercept="{clarear}"/></feComponentTransfer></filter>')
        s.defs.append(f'<filter id="sv{k}" x="-30%" y="-30%" width="160%" height="170%" color-interpolation-filters="sRGB">'
                      f'<feGaussianBlur in="SourceAlpha" stdDeviation="{sombra_b}"/><feOffset dy="{sombra_y}" result="o"/>'
                      f'<feFlood flood-color="{sombra}" flood-opacity="{sombra_op}"/><feComposite in2="o" operator="in" result="a"/>'
                      f'<feGaussianBlur in="SourceAlpha" stdDeviation="4"/><feOffset dy="4" result="o2"/>'
                      f'<feFlood flood-color="{sombra}" flood-opacity="{sombra_op*.5}"/><feComposite in2="o2" operator="in" result="b"/>'
                      f'<feMerge><feMergeNode in="a"/><feMergeNode in="b"/></feMerge></filter>')
        s.defs.append(lg(f"tc{k}", tom, tom, extra=""))
        anterior = f'<use href="#L{k-1}"/>'
        s.camadas.append(
            f'<use href="#F{k}" filter="url(#sv{k})"/>'
            f'<g mask="url(#M{k})"><use href="#L{k-1}" filter="url(#rf{k})"/>'
            f'<rect width="1024" height="1024" fill="{tom}" opacity="{corpo}" style="mix-blend-mode:normal"/>'
            f'<rect width="1024" height="1024" fill="url(#brilhoTopo)" opacity="1.4"/>{extra}</g>'
            f'<use href="#F{k}" filter="url(#brilhoInt)" opacity="{brilho_int}"/>'
            f'<use href="#F{k}" filter="url(#ar{esp})" opacity="{aresta}"/>')
        s.esps = getattr(s, "esps", set()) | {esp}

    def salvar(s, acabamento=""):
        esps = getattr(s, "esps", set())
        base = BASE
        filtros_ar = "".join(AR.replace("ESP", str(e)) for e in sorted(esps))
        # monta camadas encadeadas: L0 = fundo; Lk = L(k-1) + camada k
        grupos = [f'<g id="L0">{s.camadas[0]}</g>']
        for k in range(1, len(s.camadas)):
            grupos.append(f'<g id="L{k}"><use href="#L{k-1}"/>{s.camadas[k]}</g>')
        ultimo = len(s.camadas) - 1
        svg = f'''<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 1024 1024" width="1024" height="1024">
<defs>{base}{filtros_ar}
{"".join(s.defs)}
{"".join(grupos)}
</defs>
<g clip-path="url(#sq)">
<g filter="url(#viva)"><use href="#L{ultimo}"/></g>
{acabamento}
<rect width="1024" height="1024" fill="url(#brilhoTopo)" opacity=".28"/>
<rect width="1024" height="1024" fill="url(#sombraBase)"/>
<rect width="1024" height="1024" filter="url(#grao)" opacity=".045"/>
</g>
<path d="{SQ}" fill="#fff" filter="url(#arIcone)" opacity=".75" clip-path="url(#sq)"/>
<path d="{SQ}" fill="none" stroke="#000" stroke-opacity=".08" stroke-width="2"/>
</svg>'''
        open(f"{OUT}/{s.nome}.svg", "w").write(svg)
