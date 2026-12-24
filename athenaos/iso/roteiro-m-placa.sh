#!/bin/bash
# memória parada e em uso, como no PC de verdade (com placa de vídeo), no sistema da própria ISO
A=$(dirname "$(realpath "$0")"); export PLACA=1 X11=1
exec "$A/ao-vivo.sh" "$1" "$A/roteiro-m-v.py" "$2"
