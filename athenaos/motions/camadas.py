#!/usr/bin/env python3
"""Ícones da Athena em camadas (para os motions).

Usa o mesmo desenho dos ícones (motor.py / icones.py, versão 7), mas em vez de um SVG único,
exporta cada peça separada, já com a própria sombra:
  fundo           RGB, opaco
  solido  <nome>  RGBA (forma + sombra projetada)
  vidro   <nome>  máscara (alfa da forma), sombra (RGBA, desenhada por baixo), brilho (RGBA: brilho interno + aresta)
                  e os números do vidro (tom, corpo, refr, clarear, satur)
  acabamento      RGBA (brilho do topo, sombra da base, grão, aresta do ícone, contorno), recortado no squircle
  recorte         alfa do squircle
O compositor (compor.py) junta as peças do mesmo jeito que o SVG original — e é o que o QML faz ao vivo.
"""
import json, os, subprocess, sys, math
from PIL import Image

AQUI = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.join(AQUI, "fonte"))
import motor  # noqa: E402
from motor import BASE, AR, SQ, lg  # noqa: E402

TAM = 1024


def rsvg(svg, saida, tam=TAM):
    tmp = saida + ".svg"
    open(tmp, "w").write(svg)
    subprocess.run(["rsvg-convert", "-w", str(tam), "-h", str(tam), "-o", saida, tmp], check=True)
    os.remove(tmp)


class Pilha:
    """Mesma API do motor.Icone, mas guarda as peças em vez de um SVG só."""

    def __init__(s, nome, fundo, defs=""):
        s.nome = nome
        s.defs = [defs]
        s.fundo = fundo
        s.pecas = []          # (tipo, nome, dados)
        s.k = 0
        s.esps = set()

    def solido(s, svg, sombra=None, sombra_op=.28, sombra_y=14, sombra_b=16, nome=None, recorte=None, sombra_separada=False, repouso=None, degrade=None, forma=None, giro=None, revelar=False):
        s.k += 1; k = s.k
        s.defs.append(f'<g id="S{k}">{svg}</g>')
        corpo = f'<use href="#S{k}"/>'
        if sombra:
            s.defs.append(f'<filter id="ss{k}" x="-30%" y="-30%" width="160%" height="170%" color-interpolation-filters="sRGB">'
                          f'<feGaussianBlur in="SourceAlpha" stdDeviation="{sombra_b}"/><feOffset dy="{sombra_y}" result="o"/>'
                          f'<feFlood flood-color="{sombra}" flood-opacity="{sombra_op}"/><feComposite in2="o" operator="in" result="a"/>'
                          f'<feGaussianBlur in="SourceAlpha" stdDeviation="3"/><feOffset dy="3" result="o2"/>'
                          f'<feFlood flood-color="{sombra}" flood-opacity="{sombra_op*.6}"/><feComposite in2="o2" operator="in" result="b"/>'
                          f'<feMerge><feMergeNode in="a"/><feMergeNode in="b"/></feMerge></filter>')
            if sombra_separada:
                # a sombra vira uma peça própria (para girar uma peça sem girar o deslocamento da sombra)
                s.pecas.append(("solido", (nome or f"s{k}") + "_sombra", {"svg": f'<use href="#S{k}" filter="url(#ss{k})"/>', "recorte": recorte}))
            else:
                corpo = f'<use href="#S{k}" filter="url(#ss{k})"/>' + corpo
        s.pecas.append(("solido", nome or f"s{k}", {"svg": corpo, "recorte": recorte, "repouso": repouso, "degrade": degrade, "forma": forma, "giro": giro, "revelar": revelar}))

    def vidro(s, forma, tom="#fff", corpo=.38, refr=24, clarear=.18, satur=1.35,
              sombra="#000", sombra_op=.3, sombra_y=18, sombra_b=20, aresta=1, esp=5,
              brilho_int=.9, tom_op=None, extra="", nome=None, repouso=None):
        s.k += 1; k = s.k
        s.esps.add(esp)
        s.defs.append(f'<g id="F{k}">{forma}</g>')
        s.defs.append(f'<filter id="sv{k}" x="-30%" y="-30%" width="160%" height="170%" color-interpolation-filters="sRGB">'
                      f'<feGaussianBlur in="SourceAlpha" stdDeviation="{sombra_b}"/><feOffset dy="{sombra_y}" result="o"/>'
                      f'<feFlood flood-color="{sombra}" flood-opacity="{sombra_op}"/><feComposite in2="o" operator="in" result="a"/>'
                      f'<feGaussianBlur in="SourceAlpha" stdDeviation="4"/><feOffset dy="4" result="o2"/>'
                      f'<feFlood flood-color="{sombra}" flood-opacity="{sombra_op*.5}"/><feComposite in2="o2" operator="in" result="b"/>'
                      f'<feMerge><feMergeNode in="a"/><feMergeNode in="b"/></feMerge></filter>')
        if extra:
            raise ValueError("extra no vidro ainda não é suportado nas camadas")
        s.pecas.append(("vidro", nome or f"v{k}", {
            "sombra": f'<use href="#F{k}" filter="url(#sv{k})"/>',
            "mascara": f'<use href="#F{k}"/>',
            "brilho": f'<use href="#F{k}" filter="url(#brilhoInt)" opacity="{brilho_int}"/><use href="#F{k}" filter="url(#ar{esp})" opacity="{aresta}"/>',
            "tom": tom, "corpo": corpo, "refr": refr, "clarear": clarear, "satur": satur, "repouso": repouso}))

    def folha(s, svg, nome):
        """página que vira (só o calendário): imagem opaca da página inteira"""
        s.pecas.append(("folha", nome, {"svg": svg}))

    # ── exportação ──
    def _svg(s, corpo):
        esps = "".join(AR.replace("ESP", str(e)) for e in sorted(s.esps or {5}))
        return (f'<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 1024 1024" width="1024" height="1024">'
                f'<defs>{BASE}{esps}{"".join(s.defs)}</defs>{corpo}</svg>')

    def exportar(s, pasta, tam=TAM):
        os.makedirs(pasta, exist_ok=True)
        spec = {"nome": s.nome, "tam": tam, "camadas": []}
        rsvg(s._svg(s.fundo), os.path.join(pasta, "fundo.png"), tam)
        spec["camadas"].append({"tipo": "fundo", "img": "fundo.png"})
        for tipo, nome, d in s.pecas:
            if tipo == "folha":
                rsvg(s._svg(d["svg"]), os.path.join(pasta, f"{nome}.png"), tam)
                spec["camadas"].append({"tipo": "folha", "nome": nome, "img": f"{nome}.png", "repouso": {"op": 0}})
                continue
            if tipo == "solido":
                rsvg(s._svg(d["svg"]), os.path.join(pasta, f"{nome}.png"), tam)
                c = {"tipo": "solido", "nome": nome, "img": f"{nome}.png"}
                if d.get("revelar"):
                    c["revelar"] = True   # parâmetro rx: o traço aparece até x = rx
                if d.get("giro"):
                    c["giro"] = d["giro"]   # centro do giro (o QML gira e borra no shader)
                if d.get("forma"):
                    # luz fixa: a imagem não gira; só a forma (máscara) se mexe — como um objeto girando sob a mesma luz
                    rsvg(s._svg(d["forma"]), os.path.join(pasta, f"{nome}-forma.png"), tam)
                    c["forma"] = f"{nome}-forma.png"
                if d.get("degrade"):
                    c["degrade"] = d["degrade"]   # [y do topo, y da base]: o parâmetro gv apaga o topo aos poucos
                if d.get("repouso"):
                    c["repouso"] = d["repouso"]   # valores da peça parada (ex.: opacidade .55)
                if d.get("recorte"):
                    c["recorte"] = d["recorte"]   # só aparece dentro da forma deste vidro (que pode se mexer)
                spec["camadas"].append(c)
            else:
                for parte in ("sombra", "mascara", "brilho"):
                    rsvg(s._svg(d[parte]), os.path.join(pasta, f"{nome}-{parte}.png"), tam)
                spec["camadas"].append({"tipo": "vidro", "nome": nome, "sombra": f"{nome}-sombra.png", "mascara": f"{nome}-mascara.png",
                                        "brilho": f"{nome}-brilho.png", **{k: d[k] for k in ("tom", "corpo", "refr", "clarear", "satur")},
                                        **({"repouso": d["repouso"]} if d.get("repouso") else {})})
        # acabamento (igual ao salvar() do motor), recortado no squircle
        acab = (f'<g clip-path="url(#sq)"><rect width="1024" height="1024" fill="url(#brilhoTopo)" opacity=".28"/>'
                f'<rect width="1024" height="1024" fill="url(#sombraBase)"/>'
                f'<rect width="1024" height="1024" filter="url(#grao)" opacity=".045"/></g>'
                f'<path d="{SQ}" fill="#fff" filter="url(#arIcone)" opacity=".75" clip-path="url(#sq)"/>'
                f'<path d="{SQ}" fill="none" stroke="#000" stroke-opacity=".08" stroke-width="2"/>')
        rsvg(s._svg(acab), os.path.join(pasta, "acabamento.png"), tam)
        rsvg(s._svg(f'<path d="{SQ}" fill="#fff"/>'), os.path.join(pasta, "recorte.png"), tam)
        spec["viva"] = 1.08
        json.dump(spec, open(os.path.join(pasta, "pilha.json"), "w"), ensure_ascii=False, indent=1)
        return spec
