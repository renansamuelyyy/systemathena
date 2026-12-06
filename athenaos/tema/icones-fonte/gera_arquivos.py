#!/usr/bin/env python3
"""Pastas e ícones de arquivo da Athena OS (os mesmos do desenho do app Arquivos e da área de trabalho).
Desenho em grade de 256, exportado a 512 px (rsvg-convert) para icones-fonte/arquivos/."""
import os, subprocess

AQUI = os.path.dirname(os.path.abspath(__file__))
SAIDA = os.path.join(AQUI, "arquivos")
os.makedirs(SAIDA, exist_ok=True)

def svg(corpo, defs=""):
    return (f'<svg xmlns="http://www.w3.org/2000/svg" width="512" height="512" viewBox="0 0 256 256">'
            f'<defs>{defs}</defs>{corpo}</svg>')

def exporta(nome, conteudo):
    s = os.path.join("/tmp", f"athena-{nome}.svg")
    open(s, "w").write(conteudo)
    subprocess.run(["rsvg-convert", "-w", "512", "-h", "512", "-o", os.path.join(SAIDA, nome + ".png"), s], check=True)

# ── pasta ─────────────────────────────────────────────────────────────
DEFS_PASTA = '''
<linearGradient id="tras" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="#49A6F5"/><stop offset="1" stop-color="#4299EE"/></linearGradient>
<linearGradient id="frente" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="#8CCFFF"/><stop offset="1" stop-color="#55AEF8"/></linearGradient>
<linearGradient id="papel" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="#FFFFFF"/><stop offset="1" stop-color="#EAF4FF"/></linearGradient>
<linearGradient id="brilho" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="#fff" stop-opacity=".75"/><stop offset="1" stop-color="#fff" stop-opacity="0"/></linearGradient>
<filter id="sombra" x="-20%" y="-20%" width="140%" height="150%"><feGaussianBlur in="SourceAlpha" stdDeviation="4.5"/><feOffset dy="4"/>
 <feComponentTransfer><feFuncA type="linear" slope=".16"/></feComponentTransfer><feFlood flood-color="#003F80"/><feComposite operator="in" in2="SourceAlpha"/>
 <feComposite operator="in"/></filter>
<filter id="sombra2" x="-20%" y="-20%" width="140%" height="150%"><feDropShadow dx="0" dy="4" stdDeviation="4.5" flood-color="#00447F" flood-opacity=".16"/></filter>
'''
TRAS = "M28 58 Q28 43 43 43 L90 43 Q96 43 100 47 L109 57 Q113 61 119 61 L213 61 Q227 61 227 75 L227 180 L28 180 Z"
PAPEL = "M38 78 Q38 72 44 72 L212 72 Q218 72 218 78 L218 140 L38 140 Z"
# frente levemente mais estreita embaixo (perspectiva do desenho): 22–233 em cima, 28–227 embaixo
FRENTE = "M33 83.5 L222 83.5 Q234 83.5 233.3 95.5 L228.6 200 Q228 212 216 212 L40 212 Q28 212 27.4 200 L22.7 95.5 Q22 83.5 33 83.5 Z"

def pasta(glifo=""):
    corpo = (f'<g filter="url(#sombra2)"><path d="{TRAS}" fill="url(#tras)"/>'
             f'<path d="{PAPEL}" fill="url(#papel)"/>'
             f'<path d="{FRENTE}" fill="url(#frente)"/></g>'
             # aresta de luz em cima da frente
             f'<path d="M33 84.3 L222 84.3 Q231 84.3 232.6 91" fill="none" stroke="#E2F2FF" stroke-width="1.6" stroke-linecap="round" opacity=".9"/>'
             f'<path d="M33 84.3 L222 84.3 M33 84.3 Q24 84.3 23.4 91" fill="none" stroke="#E2F2FF" stroke-width="1.6" stroke-linecap="round" opacity=".9"/>')
    if glifo:
        # símbolo gravado na frente, num azul mais fundo (como uma marca em baixo-relevo)
        # símbolo grande gravado na frente (como no desenho de referência): ~1/3 da largura da pasta,
        # azul mais fundo e translúcido, com uma luz fina por baixo (baixo-relevo)
        corpo += (f'<g transform="translate(128 151.6) scale(1.5)" fill="#D6EEFF" stroke="#D6EEFF" opacity=".6">{glifo}</g>'
                  f'<g transform="translate(128 149.6) scale(1.5)" fill="#2B7FD6" stroke="#2B7FD6" opacity=".72">{glifo}</g>')
    return svg(corpo, DEFS_PASTA)

L = 'stroke-linecap="round" stroke-linejoin="round" fill="none" stroke-width="7"'
GLIFOS = {
    "pasta-fotos": '<g stroke="none"><circle cx="0.0" cy="-16.0" r="15.5" fill-opacity=".68"/><circle cx="13.9" cy="-8.0" r="15.5" fill-opacity=".68"/><circle cx="13.9" cy="8.0" r="15.5" fill-opacity=".68"/><circle cx="0.0" cy="16.0" r="15.5" fill-opacity=".68"/><circle cx="-13.9" cy="8.0" r="15.5" fill-opacity=".68"/><circle cx="-13.9" cy="-8.0" r="15.5" fill-opacity=".68"/></g>',
    "pasta-documentos": f'<g {L}><path d="M-18 -26 H8 L20 -14 V26 H-18 Z"/><path d="M8 -26 V-14 H20"/><path d="M-8 -2 H10 M-8 10 H10"/></g>',
    "pasta-downloads": f'<g {L}><path d="M0 -28 V10 M-15 -4 L0 11 L15 -4"/><path d="M-24 18 V26 H24 V18"/></g>',
    "pasta-musica": '<g stroke="none" transform="translate(-2 0) scale(1.15)"><path d="M-8 -26 L19 -31 V13 A9.5 8.5 0 1 1 12.5 5 V-18 L-1.5 -15.5 V19 A9.5 8.5 0 1 1 -8 11 Z"/></g>',
    "pasta-imagens": f'<g {L}><rect x="-26" y="-22" width="52" height="44" rx="7"/><path d="M-22 16 L-6 0 L6 11 L13 4 L24 15"/></g><circle cx="10" cy="-9" r="5.5" stroke="none"/>',
    "pasta-videos": f'<g {L}><rect x="-27" y="-21" width="54" height="42" rx="7"/></g><path d="M-7 -11 L11 0 L-7 11 Z" stroke="none"/>',
    "pasta-modelos": f'<g {L}><rect x="-24" y="-24" width="48" height="48" rx="7"/><path d="M-24 -8 H24 M-6 -8 V24"/></g>',
    "pasta-publica": '<g stroke="none"><circle cx="-11" cy="-14" r="9"/><path d="M-29 22 Q-29 -1 -11 -1 Q7 -1 7 22 Z"/><circle cx="14" cy="-10" r="7.5" opacity=".85"/><path d="M4 22 Q6 4 14 4 Q29 4 29 22 Z" opacity=".85"/></g>',
    "pasta-area-de-trabalho": f'<g {L}><rect x="-28" y="-24" width="56" height="36" rx="5"/><path d="M-10 24 H10 M0 12 V24"/></g>',
    "pasta-inicio": f'<g {L}><path d="M-26 -2 L0 -26 L26 -2"/><path d="M-18 -9 V24 H18 V-9"/><path d="M-6 24 V8 H6 V24"/></g>',
    "pasta-rede": f'<g {L}><circle r="25"/><path d="M-25 0 H25 M0 -25 Q-14 0 0 25 M0 -25 Q14 0 0 25"/></g>',
    "pasta-recentes": f'<g {L}><circle r="25"/><path d="M0 -13 V1 L10 9"/></g>',
}

# ── páginas (arquivos) ────────────────────────────────────────────────
DEFS_PAG = '''
<linearGradient id="pag" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="#FFFFFF"/><stop offset="1" stop-color="#F1F3F7"/></linearGradient>
<filter id="sombra" x="-25%" y="-20%" width="150%" height="140%"><feDropShadow dx="0" dy="3" stdDeviation="3.5" flood-color="#000033" flood-opacity=".14"/></filter>
'''
PAG = "M62 21 L156 21 L202 67 L202 225 Q202 233 194 233 L62 233 Q54 233 54 225 L54 29 Q54 21 62 21 Z"
DOBRA = "M156 21 L202 67 L164 67 Q156 67 156 59 Z"

def pagina(dentro=""):
    return svg(f'<g filter="url(#sombra)"><path d="{PAG}" fill="url(#pag)"/></g>'
               f'<path d="{PAG}" fill="none" stroke="#000" stroke-opacity=".06" stroke-width="1"/>'
               f'<path d="{DOBRA}" fill="#DDE2EA"/>{dentro}', DEFS_PAG)

def linha(y, x2, cor="#C9D0DC"):
    return f'<rect x="74" y="{y}" width="{x2 - 74}" height="6" rx="3" fill="{cor}"/>'

LINHAS = "".join(linha(y, x) for y, x in ((92, 182), (110, 170), (128, 182), (146, 154), (164, 178), (182, 166)))
DOC = f'<rect x="74" y="72" width="60" height="8" rx="4" fill="#3478F6"/>' + LINHAS
PDF = (LINHAS + '<rect x="40" y="168" width="84" height="38" rx="9" fill="#FF3B30"/>'
       '<text x="82" y="194.5" text-anchor="middle" font-family="Inter" font-weight="700" font-size="21" fill="#fff" letter-spacing=".3">PDF</text>')
NOTA = '<path d="M-8 -26 L19 -31 V13 A9.5 8.5 0 1 1 12.5 5 V-18 L-1.5 -15.5 V19 A9.5 8.5 0 1 1 -8 11 Z" fill="#fff"/>'
AUDIO = f'<circle cx="127.5" cy="146" r="45" fill="#FA233B"/><g transform="translate(125 148) scale(1.02)">{NOTA}</g>'
def grade():
    s = ""
    for r in range(5):
        for c in range(3):
            x = 72 + c * 34; y = 92 + r * 20
            s += f'<rect x="{x}" y="{y}" width="30" height="16" rx="3" fill="{"#34C759" if r == 0 else "#8DDEA3"}"/>'
    return s
PLANILHA = grade()
APRESENTACAO = ('<rect x="72" y="88" width="112" height="72" rx="6" fill="#FF9500"/>'
                '<rect x="84" y="128" width="14" height="22" rx="2" fill="#fff" opacity=".95"/><rect x="106" y="114" width="14" height="36" rx="2" fill="#fff" opacity=".95"/>'
                '<rect x="128" y="102" width="14" height="48" rx="2" fill="#fff" opacity=".95"/><rect x="150" y="120" width="14" height="30" rx="2" fill="#fff" opacity=".95"/>'
                + linha(176, 170) + linha(194, 146))
IMAGEM = ('<defs><linearGradient id="ceu" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="#5AC8FA"/><stop offset="1" stop-color="#A8E2FF"/></linearGradient></defs>'
          '<clipPath id="q"><rect x="72" y="92" width="112" height="90" rx="8"/></clipPath>'
          '<g clip-path="url(#q)"><rect x="72" y="92" width="112" height="90" fill="url(#ceu)"/>'
          '<circle cx="158" cy="114" r="10" fill="#FFD60A"/><path d="M60 190 L108 128 L140 166 L156 150 L196 190 Z" fill="#34C759"/>'
          '<path d="M60 190 L108 128 L124 148 L92 190 Z" fill="#30B350"/></g>')
VIDEO = '<circle cx="127.5" cy="146" r="45" fill="#AF52DE"/><path d="M114 124 L148 146 L114 168 Z" fill="#fff"/>'
COMPACTADO = "".join(f'<rect x="{120 if i % 2 else 128}" y="{30 + i * 12}" width="8" height="8" rx="1.5" fill="#8E95A3"/>' for i in range(8)) + \
             '<rect x="114" y="128" width="28" height="40" rx="7" fill="#8E95A3"/><rect x="121" y="146" width="14" height="14" rx="3" fill="#F1F3F7"/>'
CODIGO = (f'<g {L.replace("7", "8")} stroke="#5856D6"><path d="M104 122 L82 144 L104 166 M152 122 L174 144 L152 166"/><path d="M138 114 L118 174"/></g>')
EXECUTAVEL = ('<rect x="80" y="104" width="96" height="76" rx="10" fill="#1C1F26"/><rect x="80" y="104" width="96" height="16" rx="8" fill="#3A3F4B"/>'
              '<rect x="80" y="112" width="96" height="8" fill="#3A3F4B"/><path d="M96 138 L110 150 L96 162" fill="none" stroke="#fff" stroke-width="6" stroke-linecap="round" stroke-linejoin="round"/>'
              '<rect x="118" y="158" width="26" height="6" rx="3" fill="#fff"/>')

if __name__ == "__main__":
    exporta("pasta", pasta())
    for n, g in GLIFOS.items():
        exporta(n, pasta(g))
    for n, d in (("documento", DOC), ("pdf", PDF), ("audio", AUDIO), ("planilha", PLANILHA), ("apresentacao", APRESENTACAO),
                 ("imagem", IMAGEM), ("video", VIDEO), ("compactado", COMPACTADO), ("codigo", CODIGO), ("executavel", EXECUTAVEL),
                 ("generico", "")):
        exporta(n, pagina(d))
    print("ok:", sorted(os.listdir(SAIDA)))
