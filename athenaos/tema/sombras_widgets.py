#!/usr/bin/env python3
"""Sombra dos cartões de widget como imagem de 9 partes (desenho: 0 12px 30px + 0 1px 2px).
blur(30px) do CSS = desvio de 15 px. Imagem: retângulo de 140×140, raio 22, margem 48, +12 embaixo."""
import sys
from PIL import Image, ImageChops, ImageDraw, ImageFilter

def sombra(cor, a1, a2, saida):
    M, S, R = 48, 140, 22
    W, H = S + 2 * M, S + 2 * M + 12
    def camada(dy, sigma, alfa):
        mask = Image.new("L", (W * 4, H * 4), 0)
        ImageDraw.Draw(mask).rounded_rectangle([M * 4, (M + dy) * 4, (M + S) * 4 - 1, (M + S + dy) * 4 - 1], radius=R * 4, fill=255)
        mask = mask.resize((W, H), Image.LANCZOS).filter(ImageFilter.GaussianBlur(sigma))
        return mask.point(lambda v: round(v * alfa))
    m1, m2 = camada(12, 15, a1), camada(1, 1, a2)
    total = ImageChops.screen(m1, m2)                      # uma sombra por cima da outra
    # tira o miolo debaixo do cartão (o cartão é opaco; a sombra só aparece por fora)
    furo = Image.new("L", (W * 4, H * 4), 0)
    ImageDraw.Draw(furo).rounded_rectangle([M * 4, M * 4, (M + S) * 4 - 1, (M + S) * 4 - 1], radius=R * 4, fill=255)
    furo = furo.resize((W, H), Image.LANCZOS)
    total = ImageChops.multiply(total, ImageChops.invert(furo))
    img = Image.new("RGBA", (W, H), cor + (0,))
    img.putalpha(total)
    img.save(saida, optimize=True)

if __name__ == "__main__":
    d = sys.argv[1]
    sombra((20, 25, 45), .12, .06, d + "/sombra-claro.png")
    sombra((0, 0, 0), .35, .30, d + "/sombra-escuro.png")
