#!/usr/bin/env python3
"""Cada ícone com motion, montado em camadas. O desenho é o mesmo de fonte/icones.py (v7);
só muda que as peças que se mexem viram camadas com nome próprio."""
import math, os, sys
AQUI = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, AQUI)
from camadas import Pilha  # noqa: E402
import motor  # noqa: E402
motor.Icone = Pilha
import icones  # noqa: E402   (as funções originais, usando Pilha no lugar de Icone)
from icones import fundo, BLOOM  # noqa: E402
from motor import lg  # noqa: E402

PILHAS = {}
def pilha(f): PILHAS[f.__name__] = f; return f


@pilha
def arquivos():
    I = Pilha("arquivos", fundo("bg"), lg("bg", "#1FE3FF", "#0047FF") + BLOOM + lg("tras", "#0030D6", "#0A6BFF") + lg("papel", "#FFFFFF", "#E6ECF5"))
    I.solido('<path d="M232 286 h176 a34 34 0 0 1 25 11 l46 52 h314 a48 48 0 0 1 48 48 v356 H184 V334 a48 48 0 0 1 48-48z" fill="url(#tras)"/>',
             sombra="#0A3290", sombra_op=.25, nome="pasta")
    I.solido('<rect x="250" y="352" width="524" height="250" rx="24" fill="url(#papel)" transform="rotate(-4 512 480)"/>',
             sombra="#0A3290", sombra_op=.22, sombra_y=8, sombra_b=12, nome="papel1")
    I.solido('<rect x="262" y="372" width="512" height="240" rx="24" fill="#F7FBFF" transform="rotate(3 512 480)"/>',
             sombra="#0A3290", sombra_op=.22, sombra_y=8, sombra_b=12, nome="papel2")
    I.vidro('<path d="M176 446 h672 a42 42 0 0 1 41.6 47.8 l-37.4 266 A50 50 0 0 1 802.7 803 H221.3 A50 50 0 0 1 171.8 759.8 l-37.4-266 A42 42 0 0 1 176 446z" fill="#fff"/>',
            tom="#9EE8FF", corpo=.52, refr=16, clarear=.08, sombra="#06297A", sombra_op=.32, esp=6, nome="frente")
    return I


if __name__ == "__main__":
    # uso: icones_camadas.py <saida> [tamanho] [icone ...]
    tam = int(sys.argv[2]) if len(sys.argv) > 2 and sys.argv[2].isdigit() else 1024
    nomes = [a for a in sys.argv[2:] if not a.isdigit()] or list(PILHAS)
    for n in nomes:
        PILHAS[n]().exportar(os.path.join(sys.argv[1], n), tam)
        print("ok", n, tam)
