#!/bin/bash
# mede a memória dos apps da Loja (parte 1): com a placa de vídeo de mentira e bastante memória para caber as bases
export PLACA=1 MEM=11000; exec "$(dirname "$0")/ao-vivo.sh" "$1" "$(dirname "$0")/roteiro-e-medir-1.py" "$2"
