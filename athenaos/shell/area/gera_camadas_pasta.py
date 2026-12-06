#!/usr/bin/env python3
"""Camadas da pasta da área de trabalho para o motion de abrir (o mesmo desenho de tema/icones-fonte/gera_arquivos.py):
sombra, parte de trás, papel e o recorte da frente (a frente de verdade vem do próprio ícone, com o símbolo de
cada pasta). Mesmo enquadramento do ícone (256 unidades), exportado a 256 px."""
import os, subprocess, sys
AQUI = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.join(AQUI, "..", "..", "tema", "icones-fonte"))
import importlib.util
spec = importlib.util.spec_from_file_location("ga", os.path.join(AQUI, "..", "..", "tema", "icones-fonte", "gera_arquivos.py"))
src = open(spec.origin).read().split("# ── pasta")[1].split("\ndef pasta(")[0]     # só as definições do desenho
ns = {}; exec("DEFS_PASTA" + src.split("DEFS_PASTA", 1)[1], ns)
DEFS, TRAS, PAPEL, FRENTE = ns["DEFS_PASTA"], ns["TRAS"], ns["PAPEL"], ns["FRENTE"]
SAIDA = os.path.join(AQUI, "athena-pasta")


def exporta(nome, corpo):
    s = f"/tmp/athena-pasta-{nome}.svg"
    open(s, "w").write(f'<svg xmlns="http://www.w3.org/2000/svg" width="256" height="256" viewBox="0 0 256 256"><defs>{DEFS}</defs>{corpo}</svg>')
    subprocess.run(["rsvg-convert", "-w", "256", "-h", "256", "-o", os.path.join(SAIDA, nome + ".png"), s], check=True)


os.makedirs(SAIDA, exist_ok=True)
silhueta = f'<path d="{TRAS}"/><path d="{PAPEL}"/><path d="{FRENTE}"/>'
# só a sombra (a mesma do ícone: deslocada 4, desfoque 4,5, azul escuro a 16%)
so_sombra = ('<filter id="so-sombra" x="-20%" y="-20%" width="140%" height="150%"><feGaussianBlur in="SourceAlpha" stdDeviation="4.5"/>'
             '<feOffset dy="4" result="b"/><feFlood flood-color="#00447F" flood-opacity=".16"/><feComposite operator="in" in2="b"/></filter>')
DEFS += so_sombra
exporta("sombra", f'<g filter="url(#so-sombra)">{silhueta}</g>')
exporta("tras", f'<path d="{TRAS}" fill="url(#tras)"/>')
exporta("papel", f'<path d="{PAPEL}" fill="url(#papel)"/>')
exporta("frente-mascara", f'<path d="{FRENTE}" fill="#000"/>')
print("camadas em", SAIDA)
