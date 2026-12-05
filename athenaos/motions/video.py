#!/usr/bin/env python3
"""Vídeo lado a lado: flipbook aprovado × motion em camadas (mesmo instante em cada quadro)."""
import json, sys, os, subprocess
import numpy as np, cv2
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from avaliar import render96, params_em
from alvo import quadro, geo, CNT, FPS
from PIL import Image, ImageDraw, ImageFont

def video(k, pasta, saida, z=4, fps=60):
    mov = json.load(open(f"movimentos/{k}.movimento.json")); enc = json.load(open(f"movimentos/{k}.json"))["encaixe"]
    m = geo(k)[0]; L = 96 - 2 * m
    fonte = ImageFont.truetype("/usr/share/fonts/opentype/inter/Inter-SemiBold.otf", 22)
    tmp = f"/tmp/vid_{k}"; os.makedirs(tmp, exist_ok=True)
    n = CNT[k]; dur = n / FPS; total = int(dur * fps) + 1
    fundo = np.array([236, 236, 240], np.float32) / 255
    for j in range(total):
        ms = j * 1000 / fps; i = min(n - 1, round(ms * FPS / 1000))
        q = quadro(k, i); r = render96(pasta, k, enc, params_em(mov, ms))
        def rgb(pm, premul):
            a = pm[..., 3:4]; c = pm[..., :3] if premul else pm[..., :3] * a
            return np.clip(c + fundo * (1 - a), 0, 1)
        A = Image.fromarray((rgb(q, False) * 255).astype(np.uint8)).resize((L * z, L * z), Image.NEAREST)
        B = Image.fromarray((rgb(r, True) * 255).astype(np.uint8)).resize((L * z, L * z), Image.NEAREST)
        W = Image.new("RGB", (2 * L * z + 60, L * z + 70), (236, 236, 240)); g = ImageDraw.Draw(W)
        g.text((20, 14), "aprovado (flipbook)", fill=(28, 31, 38), font=fonte)
        g.text((L * z + 40, 14), "Athena (camadas, ao vivo)", fill=(28, 31, 38), font=fonte)
        W.paste(A, (20, 50)); W.paste(B, (L * z + 40, 50))
        W.save(f"{tmp}/{j:05d}.png")
    subprocess.run(["ffmpeg", "-y", "-loglevel", "error", "-framerate", str(fps), "-i", f"{tmp}/%05d.png", "-vf", "pad=ceil(iw/2)*2:ceil(ih/2)*2",
                    "-c:v", "libx264", "-pix_fmt", "yuv420p", "-crf", "12", "-preset", "veryfast", saida], check=True)

if __name__ == "__main__":
    video(sys.argv[1], sys.argv[2], sys.argv[3])
