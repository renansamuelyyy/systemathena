#!/bin/bash
# os desenhos 21 a 27, na ISO de verdade (SOMENTE TESTE)
A=$(dirname "$(realpath "$0")"); . "$A/f-camada.sh"
MEM=4096 exec "$A/ao-vivo.sh" "$1" "$A/roteiro-j-desenhos.py" "$2"
