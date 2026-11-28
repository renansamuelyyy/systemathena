# Papéis de parede do Athena System

Cada papel é um shader (WebGL2) desenhado aqui; `render.py` abre `render.html` num Chromium sem tela e grava o PNG.

    python3 render.py aurora 3840 2160          # → out/aurora-claro.png e out/aurora-escuro.png

Depois, em `athena/web/shell/papeis/`: `<nome>-<tema>.jpg` (3840×2160, JPEG 92 4:4:4), `-fhd.jpg` (1920×1080)
e `-mini.jpg` (512×288, para as Configurações). `T` = 0 claro, 1 escuro.
Cores: ciano/azul/verde/branco (sem amarelo, laranja ou roxo).
