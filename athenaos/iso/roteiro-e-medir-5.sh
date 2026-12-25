#!/bin/bash
# mede a memória dos apps da Loja (parte 5): com a placa de vídeo de mentira e bastante memória para caber as bases
export PLACA=1 MEM=11000; exec "$(dirname "$0")/ao-vivo.sh" "$1" "$(dirname "$0")/roteiro-e-medir-5.py" "$2"
